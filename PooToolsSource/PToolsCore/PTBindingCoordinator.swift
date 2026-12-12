//
//  PTBindingCoordinator.swift
//  PToolsCore
//
// English: Coordinate reusable async bindings by stable identity, generation, visibility, and cancellation.
// Español: Coordina bindings asíncronos reutilizables por identidad estable, generación, visibilidad y cancelación.
// 中文：按稳定身份、代次、可见性和取消统一协调可复用异步绑定。
//

import Foundation

public struct PTBindingToken: Sendable, Hashable {
    public let stableID: String
    public let generation: UInt64

    fileprivate init(stableID: String, generation: UInt64) {
        self.stableID = stableID
        self.generation = generation
    }
}

private struct PTBindingState: Sendable {
    var generation: UInt64 = 0
    var visible = true
    var task: Task<Void, Never>?
}

// English: Keep cell reuse state outside UIKit so list modules can share one cancellation contract.
// Español: Mantiene el estado de reutilización fuera de UIKit para compartir un contrato de cancelación entre listas.
// 中文：将 Cell 复用状态放在 UIKit 之外，让不同列表模块共享同一取消契约。
public final class PTBindingCoordinator: Sendable {
    private let states = PTLocked([String: PTBindingState]())

    public init() {}

    @discardableResult
    public func begin(stableID: String) -> PTBindingToken {
        let result = states.withLock { states -> (PTBindingToken, Task<Void, Never>?) in
            var state = states[stableID] ?? PTBindingState()
            let oldTask = state.task
            state.task = nil
            state.generation &+= 1
            states[stableID] = state
            return (PTBindingToken(stableID: stableID, generation: state.generation), oldTask)
        }
        result.1?.cancel()
        return result.0
    }

    public func isCurrent(_ token: PTBindingToken) -> Bool {
        states.withLock { state in
            guard let value = state[token.stableID] else { return false }
            return value.generation == token.generation && value.visible
        }
    }

    public func setVisible(_ visible: Bool, for token: PTBindingToken) {
        let task = states.withLock { states -> Task<Void, Never>? in
            guard var state = states[token.stableID], state.generation == token.generation else { return nil }
            state.visible = visible
            if !visible {
                let task = state.task
                state.task = nil
                states[token.stableID] = state
                return task
            }
            states[token.stableID] = state
            return nil
        }
        task?.cancel()
    }

    public func replaceTask(_ task: Task<Void, Never>, for token: PTBindingToken) {
        let result = states.withLock { states -> (Task<Void, Never>?, Bool) in
            guard var state = states[token.stableID],
                  state.generation == token.generation,
                  state.visible else { return (nil, false) }
            let oldTask = state.task
            state.task = task
            states[token.stableID] = state
            return (oldTask, true)
        }
        result.0?.cancel()
        if !result.1 { task.cancel() }
    }

    public func end(_ token: PTBindingToken) {
        states.withLock { states in
            guard let state = states[token.stableID], state.generation == token.generation else { return }
            state.task?.cancel()
            states.removeValue(forKey: token.stableID)
        }
    }

    public func invalidateAll() {
        let tasks = states.withLock { states -> [Task<Void, Never>] in
            let tasks = states.values.compactMap(\.task)
            states.removeAll(keepingCapacity: false)
            return tasks
        }
        tasks.forEach { $0.cancel() }
    }

    deinit {
        invalidateAll()
    }
}
