//
//  PTTimeScheduler.swift
//  PToolsCore
//
// English: Provide one injectable, cancellable scheduler for deadlines and repeating work.
// Español: Proporciona un único planificador inyectable y cancelable para plazos y trabajo repetitivo.
// 中文：为截止时间和重复任务提供统一、可注入、可取消的调度器。
//

import Foundation

// English: A clock abstraction keeps time-dependent tests deterministic without importing a test framework.
// Español: Una abstracción de reloj mantiene deterministas las pruebas dependientes del tiempo sin importar un framework de tests.
// 中文：时钟抽象让时间相关测试保持确定性，同时不引入测试框架。
public protocol PTClock: Sendable {
    func nowNanoseconds() -> UInt64
    func sleep(nanoseconds: UInt64) async throws
}

public struct PTSystemClock: PTClock {
    public init() {}

    public func nowNanoseconds() -> UInt64 {
        DispatchTime.now().uptimeNanoseconds
    }

    public func sleep(nanoseconds: UInt64) async throws {
        try await Task.sleep(nanoseconds: nanoseconds)
    }
}

// English: A closure-backed clock is useful for deterministic host and integration tests.
// Español: Un reloj basado en cierres sirve para pruebas deterministas de host e integración.
// 中文：闭包时钟便于主机和集成测试使用确定性时间。
public struct PTClosureClock: PTClock {
    private let now: @Sendable () -> UInt64
    private let sleeper: @Sendable (UInt64) async throws -> Void

    public init(now: @escaping @Sendable () -> UInt64,
                sleeper: @escaping @Sendable (UInt64) async throws -> Void) {
        self.now = now
        self.sleeper = sleeper
    }

    public func nowNanoseconds() -> UInt64 { now() }

    public func sleep(nanoseconds: UInt64) async throws {
        try await sleeper(nanoseconds)
    }
}

public struct PTDeadline: Sendable, Hashable {
    public let nanoseconds: UInt64

    public init(after interval: TimeInterval,
                clock: PTClock = PTSystemClock()) {
        let safeInterval = interval.isFinite ? max(0, interval) : 0
        let delta = UInt64((safeInterval * 1_000_000_000).rounded(.down))
        nanoseconds = clock.nowNanoseconds() &+ delta
    }

    public init(nanoseconds: UInt64) {
        self.nanoseconds = nanoseconds
    }
}

// English: One actor owns all scheduled tasks so cancellation and replacement stay serialized.
// Español: Un único actor posee todas las tareas programadas para serializar cancelación y reemplazo.
// 中文：由一个 actor 统一持有调度任务，保证取消和替换串行化。
public actor PTSharedTimeScheduler {
    private let clock: any PTClock
    private var tasks: [UUID: Task<Void, Never>] = [:]

    public init(clock: any PTClock = PTSystemClock()) {
        self.clock = clock
    }

    @discardableResult
    public func schedule(after delay: TimeInterval,
                         operation: @escaping @Sendable () async -> Void) -> PTCancellationRegistration {
        let identifier = UUID()
        let nanoseconds = PTSharedTimeScheduler.nanoseconds(for: delay)
        let task = Task { [clock] in
            do {
                try await clock.sleep(nanoseconds: nanoseconds)
                guard !Task.isCancelled else { return }
                await operation()
            } catch {
                return
            }
        }
        tasks[identifier] = task
        return registration(for: identifier)
    }

    @discardableResult
    public func scheduleRepeating(every interval: TimeInterval,
                                  immediately: Bool = false,
                                  operation: @escaping @Sendable () async -> Void) -> PTCancellationRegistration {
        let identifier = UUID()
        let nanoseconds = max(1, PTSharedTimeScheduler.nanoseconds(for: interval))
        let task = Task { [clock] in
            do {
                if immediately {
                    guard !Task.isCancelled else { return }
                    await operation()
                }
                while !Task.isCancelled {
                    try await clock.sleep(nanoseconds: nanoseconds)
                    guard !Task.isCancelled else { return }
                    await operation()
                }
            } catch {
                return
            }
        }
        tasks[identifier] = task
        return registration(for: identifier)
    }

    public func cancelAll() {
        let currentTasks = tasks.values
        tasks.removeAll(keepingCapacity: false)
        currentTasks.forEach { $0.cancel() }
    }

    private func registration(for identifier: UUID) -> PTCancellationRegistration {
        PTCancellationRegistration { [weak self] in
            Task { await self?.cancel(identifier) }
        }
    }

    private func cancel(_ identifier: UUID) {
        tasks.removeValue(forKey: identifier)?.cancel()
    }

    private static func nanoseconds(for interval: TimeInterval) -> UInt64 {
        guard interval.isFinite else { return UInt64.max }
        let bounded = min(max(0, interval), TimeInterval(UInt64.max) / 1_000_000_000)
        return UInt64((bounded * 1_000_000_000).rounded(.down))
    }

    deinit {
        tasks.values.forEach { $0.cancel() }
    }
}
