// English: Shared MainActor loading lifecycle for independent UIKit controls.
// Español: Ciclo de carga compartido en MainActor para controles UIKit independientes.
// 中文：为不同 UIKit 控件提供统一的 MainActor 加载生命周期。

import Foundation

#if canImport(UIKit)
import UIKit

@MainActor
internal final class PTControlLoadingCoordinator {
    private enum SessionPhase {
        case running
        case finished
    }

    private enum FinishReason {
        case completed
        case cancelled
    }

    private let isInteractionEnabled: @MainActor () -> Bool
    private let setInteractionEnabled: @MainActor (Bool) -> Void
    private let beginPresentation: @MainActor () -> Void
    private let endPresentation: @MainActor () -> Void
    private let shouldDisableInteraction: @MainActor () -> Bool
    private var task: Task<Void, Never>?
    private var taskSessionID: UInt64?
    private var nextSessionID: UInt64 = 0
    private var activeSessionID: UInt64?
    private var activeSessionPhase: SessionPhase?
    // The control owns this value. The coordinator only applies a temporary
    // loading mask and must never mistake that mask for the host's preference.
    private var hostInteractionEnabled = true
    private var coordinatorChangedInteraction = false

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

    deinit {
        task?.cancel()
    }

    @discardableResult
    func start() -> Bool {
        guard !isLoading else { return false }
        nextSessionID &+= 1
        activeSessionID = nextSessionID
        activeSessionPhase = .running
        taskSessionID = nil
        hostInteractionEnabled = isInteractionEnabled()
        coordinatorChangedInteraction = false
        isLoading = true
        if shouldDisableInteraction(), hostInteractionEnabled {
            setInteractionEnabled(false)
            coordinatorChangedInteraction = true
        }
        beginPresentation()
        return true
    }

    func stop() {
        guard let sessionID = activeSessionID else { return }
        _ = finish(sessionID: sessionID, reason: .cancelled)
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
            var succeeded = false
            do {
                try await operation()
                succeeded = !Task.isCancelled
            } catch {
                succeeded = false
            }
            let didFinish = self?.finish(sessionID: sessionID, reason: .completed) ?? false
            completion(succeeded && didFinish)
        }
        self.task = task
        self.taskSessionID = sessionID
        return task
    }

    func cancel() {
        guard let sessionID = activeSessionID else { return }
        _ = finish(sessionID: sessionID, reason: .cancelled)
    }

    /// Re-evaluates the effective interaction policy while the same session is
    /// still active. This is used when a host changes `loadingCanTap` without
    /// creating a new loading request.
    func updateInteractionPolicy() {
        guard isLoading,
              activeSessionPhase == .running else { return }

        if shouldDisableInteraction() {
            if isInteractionEnabled() {
                setInteractionEnabled(false)
                coordinatorChangedInteraction = true
            }
        } else if coordinatorChangedInteraction {
            setInteractionEnabled(hostInteractionEnabled)
            coordinatorChangedInteraction = false
        }
    }

    /// Records a host-side interaction change without allowing the temporary
    /// loading mask to become the new host preference.
    func hostInteractionDidChange(_ isEnabled: Bool) {
        hostInteractionEnabled = isEnabled
        updateInteractionPolicy()
    }

    // A completion from an earlier task is allowed to arrive after a new
    // request has started. It must never cancel the new request or restore
    // the old interaction state, so every teardown is session-scoped.
    @discardableResult
    private func finish(sessionID: UInt64, reason: FinishReason) -> Bool {
        guard activeSessionID == sessionID,
              activeSessionPhase == .running else { return false }
        if reason == .cancelled, taskSessionID == sessionID {
            task?.cancel()
        }
        let shouldRestoreInteraction = coordinatorChangedInteraction
        let interactionToRestore = hostInteractionEnabled
        activeSessionPhase = .finished
        task = nil
        taskSessionID = nil
        activeSessionID = nil
        isLoading = false
        coordinatorChangedInteraction = false
        if shouldRestoreInteraction {
            setInteractionEnabled(interactionToRestore)
        }
        endPresentation()
        return true
    }

}
#endif
