// English: Shared MainActor loading lifecycle for independent UIKit controls.
// Español: Ciclo de carga compartido en MainActor para controles UIKit independientes.
// 中文：为不同 UIKit 控件提供统一的 MainActor 加载生命周期。

import Foundation

#if canImport(UIKit)
import UIKit

@MainActor
internal final class PTControlLoadingCoordinator {
    private let isInteractionEnabled: @MainActor () -> Bool
    private let setInteractionEnabled: @MainActor (Bool) -> Void
    private let beginPresentation: @MainActor () -> Void
    private let endPresentation: @MainActor () -> Void
    private let shouldDisableInteraction: @MainActor () -> Bool
    private var task: Task<Void, Never>?
    private var taskSessionID: UInt64?
    private var nextSessionID: UInt64 = 0
    private var activeSessionID: UInt64?
    private var previousInteractionEnabled = true

    private(set) var isLoading = false

    init(isInteractionEnabled: @escaping @MainActor () -> Bool,
         setInteractionEnabled: @escaping @MainActor (Bool) -> Void,
         beginPresentation: @escaping @MainActor () -> Void,
         endPresentation: @escaping @MainActor () -> Void,
         shouldDisableInteraction: @escaping @MainActor () -> Bool = { true }) {
        self.isInteractionEnabled = isInteractionEnabled
        self.setInteractionEnabled = setInteractionEnabled
        self.beginPresentation = beginPresentation
        self.endPresentation = endPresentation
        self.shouldDisableInteraction = shouldDisableInteraction
    }

    @discardableResult
    func start() -> Bool {
        guard !isLoading else { return false }
        nextSessionID &+= 1
        activeSessionID = nextSessionID
        taskSessionID = nil
        previousInteractionEnabled = isInteractionEnabled()
        isLoading = true
        if shouldDisableInteraction() {
            setInteractionEnabled(false)
        }
        beginPresentation()
        return true
    }

    func stop() {
        guard let sessionID = activeSessionID else { return }
        finish(sessionID: sessionID)
    }

    @discardableResult
    func perform(_ operation: @escaping @MainActor @Sendable () async throws -> Void,
                 completion: @escaping @MainActor @Sendable (Bool) -> Void) -> Task<Void, Never> {
        guard start() else {
            // A rejected duplicate request must still receive one terminal
            // result. This keeps callers from waiting forever while leaving
            // the active request untouched.
            return Task { @MainActor in
                completion(false)
            }
        }

        guard let sessionID = activeSessionID else {
            completion(false)
            return Task { @MainActor in }
        }

        let task = Task { @MainActor [weak self] in
            guard let self else { return }
            var succeeded = false
            do {
                try await operation()
                succeeded = !Task.isCancelled
            } catch {
                succeeded = false
            }
            self.finish(sessionID: sessionID)
            completion(succeeded)
        }
        self.task = task
        self.taskSessionID = sessionID
        return task
    }

    func cancel() {
        guard let sessionID = activeSessionID else { return }
        finish(sessionID: sessionID)
    }

    // A completion from an earlier task is allowed to arrive after a new
    // request has started. It must never cancel the new request or restore
    // the old interaction state, so every teardown is session-scoped.
    private func finish(sessionID: UInt64) {
        guard activeSessionID == sessionID else { return }
        if taskSessionID == sessionID {
            task?.cancel()
        }
        task = nil
        taskSessionID = nil
        activeSessionID = nil
        isLoading = false
        endPresentation()
        setInteractionEnabled(previousInteractionEnabled)
    }

}
#endif
