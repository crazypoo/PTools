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

// English: The one checked conversion used by UI timers and Foundation-backed schedulers.
// It never performs a trapping floating-point-to-UInt64 conversion: invalid values return nil,
// and finite values at or above the representable boundary saturate to UInt64.max.
// Español: Conversión comprobada única para temporizadores de UI y planificadores basados en Foundation.
// 中文：UI 定时器和 Foundation 调度器共用的安全转换；非法值返回 nil，超出边界的有限值饱和到 UInt64.max，绝不触发转换陷阱。
public enum PTTimeSchedulerDuration {
    public static let nanosecondsPerSecond: Double = 1_000_000_000

    public static func nanoseconds(for interval: TimeInterval) -> UInt64? {
        guard interval.isFinite, interval >= 0 else { return nil }
        let rawNanoseconds = interval * nanosecondsPerSecond
        guard rawNanoseconds.isFinite, rawNanoseconds >= 0 else { return nil }
        let upperBound = Double(UInt64.max)
        guard rawNanoseconds < upperBound else { return UInt64.max }
        let roundedDown = rawNanoseconds.rounded(.down)
        guard roundedDown < upperBound else { return UInt64.max }
        return UInt64(roundedDown)
    }

    public static func clamped(_ interval: TimeInterval,
                               minimum: TimeInterval,
                               maximum: TimeInterval) -> TimeInterval? {
        guard interval.isFinite,
              minimum.isFinite,
              maximum.isFinite,
              minimum >= 0,
              maximum >= minimum,
              interval >= minimum else { return nil }
        return min(interval, maximum)
    }
}

// English: Wall-clock deadlines are kept separate from the monotonic scheduler clock. Callers
// can recompute the remaining interval after foregrounding or a wall-clock change.
// Español: Los plazos de reloj civil se mantienen separados del reloj monótono del planificador.
// 中文：墙钟截止时间与调度器单调时钟分离，前后台切换或墙钟变化后由调用方重新计算剩余时间。
public protocol PTWallClock: Sendable {
    func nowDate() -> Date
}

public struct PTSystemWallClock: PTWallClock {
    public init() {}

    public func nowDate() -> Date { Date() }
}

public struct PTClosureWallClock: PTWallClock {
    private let now: @Sendable () -> Date

    public init(now: @escaping @Sendable () -> Date) {
        self.now = now
    }

    public func nowDate() -> Date { now() }
}

public struct PTWallDeadline: Sendable, Hashable {
    public let date: Date

    public init(date: Date) {
        self.date = date
    }

    // English: Past and invalid wall-clock values become an immediate monotonic deadline.
    // Español: Los valores civiles pasados o no válidos se convierten en un plazo monótono inmediato.
    // 中文：过去的或无效的墙钟值转换为立即到期的单调截止时间。
    public func remainingNanoseconds(using clock: any PTWallClock = PTSystemWallClock()) -> UInt64 {
        PTTimeSchedulerValueConversion.nanoseconds(for: date.timeIntervalSince(clock.nowDate()))
    }
}

fileprivate enum PTTimeSchedulerValueConversion {
    static let nanosecondsPerSecond = 1_000_000_000.0

    static func nanoseconds(for interval: TimeInterval) -> UInt64 {
        if interval.isNaN || interval <= 0 { return 0 }
        if interval == .infinity { return UInt64.max }

        let rawNanoseconds = interval * nanosecondsPerSecond
        if !rawNanoseconds.isFinite || rawNanoseconds >= Double(UInt64.max) {
            return UInt64.max
        }
        let roundedDown = rawNanoseconds.rounded(.down)
        return roundedDown >= Double(UInt64.max) ? UInt64.max : UInt64(roundedDown)
    }

    static func adding(_ lhs: UInt64, _ rhs: UInt64) -> UInt64 {
        let (result, overflow) = lhs.addingReportingOverflow(rhs)
        return overflow ? UInt64.max : result
    }

    static func subtracting(_ lhs: UInt64, _ rhs: UInt64) -> UInt64 {
        lhs >= rhs ? lhs - rhs : 0
    }
}

public struct PTDeadline: Sendable, Hashable {
    public let nanoseconds: UInt64

    public init(after interval: TimeInterval,
                clock: PTClock = PTSystemClock()) {
        let delta = PTTimeSchedulerValueConversion.nanoseconds(for: interval)
        nanoseconds = PTTimeSchedulerValueConversion.adding(clock.nowNanoseconds(), delta)
    }

    public init(nanoseconds: UInt64) {
        self.nanoseconds = nanoseconds
    }
}

// English: Fixed delay waits after the callback completes. Fixed period follows the original
// monotonic timeline and skips missed slots rather than replaying a catch-up storm.
// Español: El retraso fijo espera después de terminar el callback. El período fijo sigue la línea
// monótona original y salta los intervalos perdidos en vez de crear una tormenta de catch-up.
// 中文：固定延迟在回调完成后等待；固定周期沿单调时间线推进，跳过错过的周期，避免追赶风暴。
public enum PTRepeatingScheduleStrategy: Sendable, Equatable {
    case fixedDelay
    case fixedPeriod
}

public struct PTTimeSchedulerDiagnostics: Sendable, Equatable {
    public let active: Int
    public let pending: Int
    public let running: Int
    public let finished: Int
    public let cancelled: Int

    public init(active: Int,
                pending: Int,
                running: Int,
                finished: Int,
                cancelled: Int) {
        self.active = active
        self.pending = pending
        self.running = running
        self.finished = finished
        self.cancelled = cancelled
    }
}

// English: A single actor owns the heap and the one wakeable worker. Callback tasks are detached
// from the actor so a slow operation never blocks deadline insertion, cancellation, or diagnostics.
// Español: Un único actor posee el heap y el worker despertable. Los callbacks se ejecutan fuera
// del actor para que una operación lenta no bloquee inserciones, cancelación ni diagnósticos.
// 中文：单一 actor 持有堆和可唤醒 worker；回调脱离 actor 执行，慢回调不会阻塞插入、取消和诊断。
public actor PTSharedTimeScheduler {
    private enum RecordState {
        case pending
        case running
        case cancelled
    }

    private enum Repetition {
        case oneShot
        case repeating(period: UInt64, strategy: PTRepeatingScheduleStrategy)
    }

    private final class ScheduledRecord {
        let identifier: UUID
        let operation: @Sendable () async -> Void
        let repetition: Repetition
        var deadline: UInt64
        var sequence: UInt64
        var state: RecordState = .pending

        init(identifier: UUID,
             operation: @escaping @Sendable () async -> Void,
             repetition: Repetition,
             deadline: UInt64,
             sequence: UInt64) {
            self.identifier = identifier
            self.operation = operation
            self.repetition = repetition
            self.deadline = deadline
            self.sequence = sequence
        }
    }

    private struct HeapNode {
        let identifier: UUID
        let deadline: UInt64
        let sequence: UInt64
    }

    private struct DeadlineHeap {
        private(set) var nodes: [HeapNode] = []
        private(set) var indices: [UUID: Int] = [:]

        var isEmpty: Bool { nodes.isEmpty }

        func peek() -> HeapNode? { nodes.first }

        mutating func insert(_ node: HeapNode) {
            if indices[node.identifier] != nil {
                update(node)
                return
            }
            indices[node.identifier] = nodes.count
            nodes.append(node)
            siftUp(from: nodes.count - 1)
        }

        mutating func update(_ node: HeapNode) {
            guard let index = indices[node.identifier] else {
                insert(node)
                return
            }
            nodes[index] = node
            if !siftUp(from: index) {
                siftDown(from: index)
            }
        }

        @discardableResult
        mutating func remove(identifier: UUID) -> HeapNode? {
            guard let index = indices[identifier] else { return nil }
            return remove(at: index)
        }

        @discardableResult
        mutating func pop() -> HeapNode? {
            guard !nodes.isEmpty else { return nil }
            return remove(at: 0)
        }

        mutating func removeAll() {
            nodes.removeAll(keepingCapacity: false)
            indices.removeAll(keepingCapacity: false)
        }

        private func precedes(_ lhs: HeapNode, _ rhs: HeapNode) -> Bool {
            if lhs.deadline != rhs.deadline { return lhs.deadline < rhs.deadline }
            if lhs.sequence != rhs.sequence { return lhs.sequence < rhs.sequence }
            return lhs.identifier.uuidString < rhs.identifier.uuidString
        }

        @discardableResult
        private mutating func siftUp(from start: Int) -> Bool {
            var index = start
            var moved = false
            while index > 0 {
                let parent = (index - 1) / 2
                guard precedes(nodes[index], nodes[parent]) else { break }
                nodes.swapAt(index, parent)
                indices[nodes[index].identifier] = index
                indices[nodes[parent].identifier] = parent
                index = parent
                moved = true
            }
            return moved
        }

        private mutating func siftDown(from start: Int) {
            var index = start
            while true {
                let left = index * 2 + 1
                let right = left + 1
                var candidate = index
                if left < nodes.count && precedes(nodes[left], nodes[candidate]) {
                    candidate = left
                }
                if right < nodes.count && precedes(nodes[right], nodes[candidate]) {
                    candidate = right
                }
                guard candidate != index else { return }
                nodes.swapAt(index, candidate)
                indices[nodes[index].identifier] = index
                indices[nodes[candidate].identifier] = candidate
                index = candidate
            }
        }

        private mutating func remove(at index: Int) -> HeapNode {
            let lastIndex = nodes.count - 1
            let removed = nodes[index]
            indices.removeValue(forKey: removed.identifier)
            if index == lastIndex {
                nodes.removeLast()
                return removed
            }

            nodes[index] = nodes[lastIndex]
            nodes.removeLast()
            indices[nodes[index].identifier] = index
            if !siftUp(from: index) {
                siftDown(from: index)
            }
            return removed
        }
    }

    private let clock: any PTClock
    private let wakeSignal = PTTimeSchedulerWakeSignal()
    private var heap = DeadlineHeap()
    private var records: [UUID: ScheduledRecord] = [:]
    private var runningTasks: [UUID: Task<Void, Never>] = [:]
    private var worker: Task<Void, Never>?
    private var sequence: UInt64 = 0
    private var runningCount = 0
    private var finishedCount = 0
    private var cancelledCount = 0

    public init(clock: any PTClock = PTSystemClock()) {
        self.clock = clock
    }

    @discardableResult
    public func schedule(after delay: TimeInterval,
                         operation: @escaping @Sendable () async -> Void) -> PTCancellationRegistration {
        let deadline = PTDeadline(after: delay, clock: clock)
        return schedule(at: deadline, operation: operation)
    }

    @discardableResult
    public func schedule(at deadline: PTDeadline,
                         operation: @escaping @Sendable () async -> Void) -> PTCancellationRegistration {
        let identifier = UUID()
        insert(identifier: identifier,
               deadline: deadline.nanoseconds,
               repetition: .oneShot,
               operation: operation)
        return registration(for: identifier)
    }

    @discardableResult
    public func scheduleRepeating(every interval: TimeInterval,
                                  immediately: Bool = false,
                                  operation: @escaping @Sendable () async -> Void) -> PTCancellationRegistration {
        scheduleRepeating(every: interval,
                           immediately: immediately,
                           strategy: .fixedDelay,
                           operation: operation)
    }

    @discardableResult
    public func scheduleRepeating(every interval: TimeInterval,
                                  immediately: Bool = false,
                                  strategy: PTRepeatingScheduleStrategy,
                                  operation: @escaping @Sendable () async -> Void) -> PTCancellationRegistration {
        let identifier = UUID()
        let period = max(1, PTTimeSchedulerValueConversion.nanoseconds(for: interval))
        let now = clock.nowNanoseconds()
        let deadline = immediately ? now : PTTimeSchedulerValueConversion.adding(now, period)
        insert(identifier: identifier,
               deadline: deadline,
               repetition: .repeating(period: period, strategy: strategy),
               operation: operation)
        return registration(for: identifier)
    }

    @discardableResult
    public func scheduleRepeating(at deadline: PTDeadline,
                                  every interval: TimeInterval,
                                  strategy: PTRepeatingScheduleStrategy = .fixedDelay,
                                  operation: @escaping @Sendable () async -> Void) -> PTCancellationRegistration {
        let identifier = UUID()
        let period = max(1, PTTimeSchedulerValueConversion.nanoseconds(for: interval))
        insert(identifier: identifier,
               deadline: deadline.nanoseconds,
               repetition: .repeating(period: period, strategy: strategy),
               operation: operation)
        return registration(for: identifier)
    }

    public func cancelAll() {
        let activeRecords = Array(records.values)
        for record in activeRecords {
            switch record.state {
            case .pending:
                _ = heap.remove(identifier: record.identifier)
                records.removeValue(forKey: record.identifier)
                cancelledCount += 1
            case .running:
                record.state = .cancelled
                runningTasks[record.identifier]?.cancel()
                cancelledCount += 1
            case .cancelled:
                break
            }
        }
        if !heap.isEmpty {
            heap.removeAll()
        }
        signalWake()
    }

    // English: Explicitly re-evaluate the queue after foregrounding or an external clock change.
    // Español: Reevalúa explícitamente la cola después de volver al frente o cambiar el reloj externo.
    // 中文：前台恢复或外部时钟变化后显式重新检查队列。
    public func wake() {
        signalWake()
    }

    public func diagnostics() -> PTTimeSchedulerDiagnostics {
        PTTimeSchedulerDiagnostics(active: heap.nodes.count + runningCount,
                                   pending: heap.nodes.count,
                                   running: runningCount,
                                   finished: finishedCount,
                                   cancelled: cancelledCount)
    }

    private func insert(identifier: UUID,
                        deadline: UInt64,
                        repetition: Repetition,
                        operation: @escaping @Sendable () async -> Void) {
        sequence = sequence &+ 1
        let record = ScheduledRecord(identifier: identifier,
                                      operation: operation,
                                      repetition: repetition,
                                      deadline: deadline,
                                      sequence: sequence)
        records[identifier] = record
        heap.insert(HeapNode(identifier: identifier, deadline: deadline, sequence: sequence))
        ensureWorker()
        signalWake()
    }

    private func ensureWorker() {
        guard worker == nil else { return }
        worker = Task { [weak self] in
            await self?.runLoop()
        }
    }

    private func runLoop() async {
        while !Task.isCancelled {
            guard let next = heap.peek() else {
                worker = nil
                return
            }

            let now = clock.nowNanoseconds()
            if next.deadline <= now {
                dispatchDue(now: now)
                continue
            }

            let delay = PTTimeSchedulerValueConversion.subtracting(next.deadline, now)
            let generation = await wakeSignal.currentGeneration()
            await waitForNextEvent(delay: delay, generation: generation)
        }

        worker = nil
    }

    private func waitForNextEvent(delay: UInt64, generation: UInt64) async {
        let clock = self.clock
        let wakeSignal = self.wakeSignal
        await withTaskGroup(of: Void.self) { group in
            group.addTask {
                try? await clock.sleep(nanoseconds: delay)
            }
            group.addTask {
                _ = await wakeSignal.wait(after: generation)
            }
            _ = await group.next()
            group.cancelAll()
        }
    }

    private func dispatchDue(now: UInt64) {
        while let next = heap.peek(), next.deadline <= now {
            guard let node = heap.pop(),
                  let record = records[node.identifier],
                  record.state == .pending else {
                continue
            }

            record.state = .running
            runningCount += 1
            let identifier = record.identifier
            let operation = record.operation
            let task = Task.detached { [weak self, operation] in
                await operation()
                await self?.complete(identifier: identifier)
            }
            runningTasks[identifier] = task
        }
    }

    private func complete(identifier: UUID) {
        runningTasks.removeValue(forKey: identifier)
        runningCount = max(0, runningCount - 1)

        guard let record = records[identifier] else { return }
        guard record.state != .cancelled else {
            records.removeValue(forKey: identifier)
            return
        }

        switch record.repetition {
        case .oneShot:
            records.removeValue(forKey: identifier)
            finishedCount += 1
        case let .repeating(period, strategy):
            let now = clock.nowNanoseconds()
            switch strategy {
            case .fixedDelay:
                record.deadline = PTTimeSchedulerValueConversion.adding(now, period)
            case .fixedPeriod:
                record.deadline = nextFixedPeriodDeadline(after: record.deadline,
                                                          period: period,
                                                          now: now)
            }
            sequence = sequence &+ 1
            record.sequence = sequence
            record.state = .pending
            heap.insert(HeapNode(identifier: identifier,
                                 deadline: record.deadline,
                                 sequence: record.sequence))
            ensureWorker()
            signalWake()
        }
    }

    private func nextFixedPeriodDeadline(after previous: UInt64,
                                         period: UInt64,
                                         now: UInt64) -> UInt64 {
        let first = PTTimeSchedulerValueConversion.adding(previous, period)
        guard first <= now else { return first }

        let elapsed = now - first
        let missed = elapsed / period + 1
        let advance = missed.multipliedReportingOverflow(by: period)
        return advance.overflow
            ? UInt64.max
            : PTTimeSchedulerValueConversion.adding(first, advance.partialValue)
    }

    private func registration(for identifier: UUID) -> PTCancellationRegistration {
        PTCancellationRegistration { [weak self] in
            Task.detached {
                await self?.cancel(identifier: identifier)
            }
        }
    }

    private func signalWake() {
        let wakeSignal = self.wakeSignal
        Task.detached {
            await wakeSignal.signal()
        }
    }

    private func cancel(identifier: UUID) {
        guard let record = records[identifier] else { return }
        switch record.state {
        case .pending:
            _ = heap.remove(identifier: identifier)
            records.removeValue(forKey: identifier)
            cancelledCount += 1
        case .running:
            record.state = .cancelled
            runningTasks[identifier]?.cancel()
            cancelledCount += 1
        case .cancelled:
            break
        }
        signalWake()
    }

    deinit {
        worker?.cancel()
        runningTasks.values.forEach { $0.cancel() }
    }
}

// English: One waiter is enough because the scheduler has one worker. The generation check closes
// the insertion/wait race; cancellation resumes a cancelled waiter so the worker can exit promptly.
// Español: Un solo waiter basta porque el planificador tiene un worker. La generación evita la
// carrera entre insertar y esperar; la cancelación reanuda el waiter para salir con rapidez.
// 中文：调度器只有一个 worker，因此一个 waiter 足够；generation 消除插入与等待竞争，取消会唤醒 waiter。
private actor PTTimeSchedulerWakeSignal {
    private var generation: UInt64 = 0
    private var waiter: (UUID, CheckedContinuation<UInt64, Never>)?

    func currentGeneration() -> UInt64 { generation }

    func signal() {
        generation = generation &+ 1
        let currentWaiter = waiter
        waiter = nil
        currentWaiter?.1.resume(returning: generation)
    }

    func wait(after expectedGeneration: UInt64) async -> UInt64 {
        if generation != expectedGeneration { return generation }
        let identifier = UUID()
        return await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                if generation != expectedGeneration {
                    continuation.resume(returning: generation)
                } else {
                    waiter = (identifier, continuation)
                }
            }
        } onCancel: {
            Task {
                await self.cancelWaiter(identifier)
            }
        }
    }

    private func cancelWaiter(_ identifier: UUID) {
        guard waiter?.0 == identifier else { return }
        let currentWaiter = waiter
        waiter = nil
        currentWaiter?.1.resume(returning: generation)
    }
}
