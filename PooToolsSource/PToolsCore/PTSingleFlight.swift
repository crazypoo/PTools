//
//  PTSingleFlight.swift
//  PToolsCore
//
// English: Merge concurrent requests for the same key while preserving per-caller cancellation.
// Español: Fusiona solicitudes concurrentes de la misma clave y conserva la cancelación por llamador.
// 中文：合并同一键的并发请求，同时保留每个调用方的取消能力。
//

import Foundation

private struct PTSingleFlightEntry<Value: Sendable>: Sendable {
    let task: Task<Value, Error>
    var waiters: Set<UUID>
}

// English: Run one underlying operation per key and cancel it when its last waiter leaves.
// Español: Ejecuta una operación subyacente por clave y la cancela cuando se va el último suscriptor.
// 中文：每个键只执行一个底层任务，最后一个等待者离开时取消底层任务。
public actor PTSingleFlight<Key: Hashable & Sendable, Value: Sendable> {
    private var entries: [Key: PTSingleFlightEntry<Value>] = [:]

    public init() {}

    public func value(for key: Key,
                      operation: @escaping @Sendable () async throws -> Value) async throws -> Value {
        let acquisition = acquire(key, operation: operation)
        return try await withTaskCancellationHandler {
            defer { release(key: key, waiter: acquisition.waiter) }
            return try await acquisition.task.value
        } onCancel: {
            Task { await self.release(key: key, waiter: acquisition.waiter) }
        }
    }

    public func cancelAll() {
        let current = entries.values.map(\.task)
        entries.removeAll(keepingCapacity: false)
        current.forEach { $0.cancel() }
    }

    private func acquire(_ key: Key,
                         operation: @escaping @Sendable () async throws -> Value) -> (task: Task<Value, Error>, waiter: UUID) {
        let waiter = UUID()
        if var entry = entries[key] {
            entry.waiters.insert(waiter)
            entries[key] = entry
            return (entry.task, waiter)
        }

        let task = Task { try await operation() }
        entries[key] = PTSingleFlightEntry(task: task, waiters: [waiter])
        return (task, waiter)
    }

    private func release(key: Key, waiter: UUID) {
        guard var entry = entries[key], entry.waiters.remove(waiter) != nil else { return }
        guard entry.waiters.isEmpty else {
            entries[key] = entry
            return
        }
        entries.removeValue(forKey: key)
        entry.task.cancel()
    }

    deinit {
        entries.values.forEach { $0.task.cancel() }
    }
}
