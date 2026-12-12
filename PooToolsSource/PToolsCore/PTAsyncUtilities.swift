//
//  PTAsyncUtilities.swift
//  PToolsCore
//
// English: Compose lifecycle, generation, completion, and bounded-task primitives without a feature dependency.
// Español: Compone primitivas de ciclo de vida, generación, finalización y tareas limitadas sin depender de una función.
// 中文：在不依赖具体业务模块的前提下，组合生命周期、代次、完成和并发上限基础能力。
//

import Foundation

// English: Carry the identities needed to reject stale asynchronous work.
// Español: Transporta las identidades necesarias para rechazar trabajo asíncrono obsoleto.
// 中文：携带拒绝陈旧异步任务所需的身份信息。
public struct PTAsyncOperationToken: Sendable, Hashable {
    public let id: UUID
    public let session: PTSessionToken?
    public let generation: PTLoadGenerationToken?

    fileprivate init(session: PTSessionToken?, generation: PTLoadGenerationToken?) {
        self.id = UUID()
        self.session = session
        self.generation = generation
    }
}

// English: Join session, generation, lifecycle, and local task cancellation under one owner.
// Español: Une la cancelación de sesión, generación, ciclo de vida y tareas locales bajo un propietario.
// 中文：将会话、代次、生命周期和本地任务取消统一归属到一个所有者。
public final class PTAsyncOperationScope: Sendable, PTInvalidating {
    private let session: PTSessionCoordinator?
    private let generation: PTLoadGenerationCoordinator?
    private let lifecycle: PTLifecycleToken
    private let tasks = PTTaskStore()
    private let taskIDs = PTLocked([UUID: UUID]())

    public init(session: PTSessionCoordinator? = nil,
                generation: PTLoadGenerationCoordinator? = nil,
                lifecycle: PTLifecycleToken = PTLifecycleToken()) {
        self.session = session
        self.generation = generation
        self.lifecycle = lifecycle
    }

    @discardableResult
    public func begin() -> PTAsyncOperationToken {
        PTAsyncOperationToken(session: session?.begin(), generation: generation?.begin())
    }

    public func isCurrent(_ token: PTAsyncOperationToken) -> Bool {
        guard !lifecycle.isCancelled else { return false }
        if let sessionToken = token.session, !(session?.isCurrent(sessionToken) ?? false) {
            return false
        }
        if let generationToken = token.generation, !(generation?.isCurrent(generationToken) ?? false) {
            return false
        }
        return true
    }

    // English: Replace an owned task only while its operation token is still current.
    // Español: Reemplaza una tarea propia solo mientras su token de operación siga vigente.
    // 中文：只有操作令牌仍然有效时，才替换所有者持有的任务。
    public func replaceTask(_ task: Task<Void, Never>, for token: PTAsyncOperationToken) {
        guard isCurrent(token) else {
            task.cancel()
            return
        }

        if let generationToken = token.generation {
            generation?.replaceTask(task, for: generationToken)
            return
        }

        let oldIdentifier = taskIDs.withLock { $0.removeValue(forKey: token.id) }
        if let oldIdentifier {
            tasks.cancel(oldIdentifier)
        }
        let identifier = tasks.insert(task)
        taskIDs.withLock { $0[token.id] = identifier }
    }

    public func end(_ token: PTAsyncOperationToken) {
        if let generationToken = token.generation {
            generation?.removeTask(for: generationToken)
        } else {
            if let identifier = taskIDs.withLock({ $0.removeValue(forKey: token.id) }) {
                tasks.remove(identifier)
            }
        }
    }

    public func invalidate() {
        session?.invalidate()
        generation?.invalidate()
        lifecycle.invalidate()
        tasks.cancelAll()
        taskIDs.replace(with: [:])
    }

    deinit {
        invalidate()
    }
}

// English: Guarantee a completion closure runs at most once across callbacks and cancellation paths.
// Español: Garantiza que un cierre de finalización se ejecute como máximo una vez entre callbacks y cancelación.
// 中文：保证完成闭包在回调和取消路径中最多执行一次。
public final class PTCompletionGate: Sendable {
    private let completed = PTAtomic(false)

    public init() {}

    @discardableResult
    public func complete(_ action: @escaping @Sendable () -> Void) -> Bool {
        guard completed.compareExchange(expected: false, desired: true) else { return false }
        action()
        return true
    }

    public var isCompleted: Bool { completed.value }
}

public enum PTBoundedTaskFailureStrategy: Sendable {
    case failFast
    case collect
}

// English: Bound structured concurrency so a large collection cannot create unbounded work.
// Español: Limita la concurrencia estructurada para que una colección grande no cree trabajo ilimitado.
// 中文：限制结构化并发，避免大集合创建无限任务。
public enum PTBoundedTaskScheduler {
    public static func map<Input: Sendable, Output: Sendable>(
        _ inputs: [Input],
        maxConcurrent: Int,
        operation: @escaping @Sendable (Input) async throws -> Output
    ) async throws -> [Output] {
        guard !inputs.isEmpty else { return [] }
        let limit = max(1, maxConcurrent)

        return try await withThrowingTaskGroup(of: (Int, Output).self) { group in
            var nextIndex = 0
            var values = Array<Output?>(repeating: nil, count: inputs.count)

            while nextIndex < min(limit, inputs.count) {
                let index = nextIndex
                group.addTask { (index, try await operation(inputs[index])) }
                nextIndex += 1
            }

            while let result = try await group.next() {
                values[result.0] = result.1
                if nextIndex < inputs.count {
                    let index = nextIndex
                    group.addTask { (index, try await operation(inputs[index])) }
                    nextIndex += 1
                }
            }

            return values.compactMap { $0 }
        }
    }

    public static func collect<Input: Sendable, Output: Sendable>(
        _ inputs: [Input],
        maxConcurrent: Int,
        operation: @escaping @Sendable (Input) async throws -> Output
    ) async -> [PTResult<Output>] {
        do {
            let values = try await map(inputs, maxConcurrent: maxConcurrent, operation: operation)
            return values.map { .success($0) }
        } catch is CancellationError {
            return [.failure(.cancelled)]
        } catch {
            return [.failure(.underlying(error.localizedDescription))]
        }
    }
}

public struct PTLeaseToken: Sendable, Hashable {
    public let id: UUID
    public let owner: String

    fileprivate init(owner: String) {
        self.id = UUID()
        self.owner = owner
    }
}

// English: Keep resource leases bounded and explicitly releasable.
// Español: Mantiene los arrendamientos de recursos limitados y liberables explícitamente.
// 中文：限制资源租约数量，并提供显式释放能力。
public actor PTLeaseCoordinator {
    private let limit: Int
    private var leases: Set<PTLeaseToken> = []

    public init(limit: Int) {
        self.limit = max(1, limit)
    }

    public func acquire(owner: String) -> PTLeaseToken? {
        guard leases.count < limit else { return nil }
        let token = PTLeaseToken(owner: owner)
        leases.insert(token)
        return token
    }

    public func release(_ token: PTLeaseToken) {
        leases.remove(token)
    }

    public func releaseAll() {
        leases.removeAll(keepingCapacity: false)
    }

    public var activeCount: Int { leases.count }
}
