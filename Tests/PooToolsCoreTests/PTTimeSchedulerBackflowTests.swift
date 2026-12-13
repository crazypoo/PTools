import Foundation
import XCTest
@testable import PToolsCore

private struct PTManualSleeper: Sendable {
    let deadline: UInt64
    let continuation: CheckedContinuation<Void, Error>
}

private struct PTManualClockState: Sendable {
    var now: UInt64 = 0
    var sleepers: [UUID: PTManualSleeper] = [:]
    var cancelledBeforeRegistration: Set<UUID> = []
}

private final class PTManualClock: Sendable {
    private let state = PTLocked(PTManualClockState())

    func nowNanoseconds() -> UInt64 {
        state.withLock { $0.now }
    }

    func sleep(nanoseconds: UInt64) async throws {
        let identifier = UUID()
        let deadline = PTManualClock.adding(nowNanoseconds(), nanoseconds)

        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                let action = state.withLock { state -> Action in
                    if state.cancelledBeforeRegistration.remove(identifier) != nil {
                        return .cancel
                    }
                    if state.now >= deadline {
                        return .resume
                    }
                    state.sleepers[identifier] = PTManualSleeper(deadline: deadline,
                                                                 continuation: continuation)
                    return .wait
                }

                switch action {
                case .cancel:
                    continuation.resume(throwing: CancellationError())
                case .resume:
                    continuation.resume()
                case .wait:
                    break
                }
            }
        } onCancel: {
            let continuation = state.withLock { state -> CheckedContinuation<Void, Error>? in
                state.cancelledBeforeRegistration.insert(identifier)
                return state.sleepers.removeValue(forKey: identifier)?.continuation
            }
            continuation?.resume(throwing: CancellationError())
        }
    }

    func advance(by nanoseconds: UInt64) {
        let continuations = state.withLock { state -> [CheckedContinuation<Void, Error>] in
            state.now = PTManualClock.adding(state.now, nanoseconds)
            let ready = state.sleepers.filter { $0.value.deadline <= state.now }
            ready.forEach { state.sleepers.removeValue(forKey: $0.key) }
            return ready.map(\.value.continuation)
        }
        continuations.forEach { $0.resume() }
    }

    private enum Action {
        case wait
        case resume
        case cancel
    }

    private static func adding(_ lhs: UInt64, _ rhs: UInt64) -> UInt64 {
        let (value, overflow) = lhs.addingReportingOverflow(rhs)
        return overflow ? UInt64.max : value
    }
}

private actor PTTestGate {
    private var open = false
    private var waiters: [CheckedContinuation<Void, Never>] = []

    func wait() async {
        if open { return }
        await withCheckedContinuation { continuation in
            if open {
                continuation.resume()
            } else {
                waiters.append(continuation)
            }
        }
    }

    func release() {
        open = true
        let currentWaiters = waiters
        waiters.removeAll(keepingCapacity: false)
        currentWaiters.forEach { $0.resume() }
    }
}

final class PTTimeSchedulerBackflowTests: XCTestCase {
    func testTimeConversionIsFiniteSaturatingAndWallClockSafe() {
        let clock = PTClosureClock(now: { UInt64.max - 2 }, sleeper: { _ in })

        XCTAssertEqual(PTDeadline(after: -1, clock: clock).nanoseconds, UInt64.max - 2)
        XCTAssertEqual(PTDeadline(after: .nan, clock: clock).nanoseconds, UInt64.max - 2)
        XCTAssertEqual(PTDeadline(after: .infinity, clock: clock).nanoseconds, UInt64.max)
        XCTAssertEqual(PTDeadline(after: 10, clock: clock).nanoseconds, UInt64.max)

        let wallClock = PTClosureWallClock { Date(timeIntervalSince1970: 100) }
        XCTAssertEqual(PTWallDeadline(date: Date(timeIntervalSince1970: 99))
            .remainingNanoseconds(using: wallClock), 0)
        XCTAssertEqual(PTWallDeadline(date: Date(timeIntervalSince1970: 101))
            .remainingNanoseconds(using: wallClock), 1_000_000_000)
    }

    func testEarlierDeadlineWakesTheSingleWaitLoopAndKeepsDeadlineOrder() async {
        let clock = PTManualClock()
        let scheduler = PTSharedTimeScheduler(clock: PTClosureClock(
            now: { clock.nowNanoseconds() },
            sleeper: { nanoseconds in try await clock.sleep(nanoseconds: nanoseconds) }
        ))
        let fired = PTLocked([String]())
        let longRegistration = await scheduler.schedule(after: 10) {
            fired.withLock { $0.append("long") }
        }
        let shortRegistration = await scheduler.schedule(after: 2) {
            fired.withLock { $0.append("short") }
        }

        await yieldUntil {
            let diagnostics = await scheduler.diagnostics()
            return fired.value.count == 0 && diagnostics.pending == 2
        }
        clock.advance(by: 2_000_000_000)
        await yieldUntil { fired.value.count == 1 }
        clock.advance(by: 8_000_000_000)
        await yieldUntil { fired.value.count == 2 }

        XCTAssertEqual(fired.value, ["short", "long"])
        _ = longRegistration
        _ = shortRegistration
    }

    func testNaturalCompletionAutomaticallyReclaimsOneShotTask() async {
        let clock = PTManualClock()
        let scheduler = PTSharedTimeScheduler(clock: PTClosureClock(
            now: { clock.nowNanoseconds() },
            sleeper: { nanoseconds in try await clock.sleep(nanoseconds: nanoseconds) }
        ))
        let registration = await scheduler.schedule(after: 0) {}

        await yieldUntil { (await scheduler.diagnostics()).finished == 1 }
        let diagnostics = await scheduler.diagnostics()
        XCTAssertEqual(diagnostics.active, 0)
        XCTAssertEqual(diagnostics.pending, 0)
        XCTAssertEqual(diagnostics.running, 0)
        XCTAssertEqual(diagnostics.finished, 1)
        XCTAssertEqual(diagnostics.cancelled, 0)
        _ = registration
    }

    func testCancellationRemovesPendingEntryAndUpdatesDiagnostics() async {
        let clock = PTManualClock()
        let scheduler = PTSharedTimeScheduler(clock: PTClosureClock(
            now: { clock.nowNanoseconds() },
            sleeper: { nanoseconds in try await clock.sleep(nanoseconds: nanoseconds) }
        ))
        let registration = await scheduler.schedule(after: 100) {}
        registration.cancel()

        await yieldUntil { (await scheduler.diagnostics()).cancelled == 1 }
        let diagnostics = await scheduler.diagnostics()
        XCTAssertEqual(diagnostics.active, 0)
        XCTAssertEqual(diagnostics.pending, 0)
        XCTAssertEqual(diagnostics.cancelled, 1)
        clock.advance(by: 100_000_000_000)
    }

    func testSlowCallbackDoesNotBlockAnotherDueCallback() async {
        let clock = PTManualClock()
        let scheduler = PTSharedTimeScheduler(clock: PTClosureClock(
            now: { clock.nowNanoseconds() },
            sleeper: { nanoseconds in try await clock.sleep(nanoseconds: nanoseconds) }
        ))
        let gate = PTTestGate()
        let events = PTLocked([String]())
        let first = await scheduler.schedule(after: 0) {
            events.withLock { $0.append("first-start") }
            await gate.wait()
            events.withLock { $0.append("first-end") }
        }

        await yieldUntil { (await scheduler.diagnostics()).running == 1 }
        let second = await scheduler.schedule(after: 0) {
            events.withLock { $0.append("second") }
        }
        await yieldUntil { events.value.contains("second") }
        XCTAssertFalse(events.value.contains("first-end"))

        await gate.release()
        await yieldUntil { events.value.count == 3 }
        XCTAssertEqual(events.value, ["first-start", "second", "first-end"])
        _ = first
        _ = second
    }

    func testFixedPeriodSkipsMissedSlotsInsteadOfCatchingUp() async {
        let clock = PTManualClock()
        let scheduler = PTSharedTimeScheduler(clock: PTClosureClock(
            now: { clock.nowNanoseconds() },
            sleeper: { nanoseconds in try await clock.sleep(nanoseconds: nanoseconds) }
        ))
        let count = PTLocked(0)
        let registration = await scheduler.scheduleRepeating(every: 1,
                                                              immediately: true,
                                                              strategy: .fixedPeriod) {
            count.withLock { $0 += 1 }
        }

        await yieldUntil { count.value == 1 }
        clock.advance(by: 10_000_000_000)
        await yieldUntil { count.value == 2 }
        XCTAssertEqual(count.value, 2)

        clock.advance(by: 1_000_000_000)
        await yieldUntil { count.value == 3 }
        registration.cancel()
        await yieldUntil { (await scheduler.diagnostics()).cancelled == 1 }
    }

    private func yieldUntil(_ predicate: @escaping @Sendable () async -> Bool) async {
        for _ in 0..<2_000 {
            if await predicate() { return }
            await Task.yield()
        }
        XCTFail("Timed out waiting for deterministic scheduler fixture")
    }
}
