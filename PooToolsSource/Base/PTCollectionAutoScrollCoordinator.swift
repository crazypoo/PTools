//
//  PTCollectionAutoScrollCoordinator.swift
//  PooTools
//
// English: Own one cancellable MainActor auto-scroll task per collection.
// Español: Posee una única tarea cancelable de MainActor por colección.
// 中文：每个列表只拥有一个可取消的 MainActor 自动滚动任务。
//

import Foundation
import UIKit

@MainActor
final class PTCollectionAutoScrollCoordinator {
    private var task: Task<Void, Never>?
    private var isPaused = false
    private var isVisible = true
    private var isInteracting = false
    private var configuration = PTCollectionAutoScrollConfiguration()
    private var tickHandler: (@MainActor () -> Void)?
    private var taskGeneration: UInt64 = 0

    func configure(_ configuration: PTCollectionAutoScrollConfiguration,
                   onTick: (@MainActor () -> Void)?) {
        let configurationChanged = self.configuration != configuration
        self.configuration = configuration
        self.tickHandler = onTick
        // Do not reset the countdown on every layout/data refresh. A changed
        // contract restarts the task; an identical contract only repairs a
        // missing task, preserving the user's auto-scroll cadence.
        if configurationChanged || task == nil {
            restartIfNeeded()
        } else if !canRun {
            task?.cancel()
            task = nil
        }
    }

    func setVisible(_ visible: Bool) {
        guard isVisible != visible else { return }
        isVisible = visible
        restartIfNeeded()
    }

    func setInteracting(_ interacting: Bool) {
        guard isInteracting != interacting else { return }
        isInteracting = interacting
        restartIfNeeded()
    }

    func pause() {
        isPaused = true
        task?.cancel()
        task = nil
    }

    func resume() {
        isPaused = false
        restartIfNeeded()
    }

    func stop() {
        taskGeneration &+= 1
        if taskGeneration == 0 { taskGeneration = 1 }
        task?.cancel()
        task = nil
    }

    deinit {
        task?.cancel()
    }

    private func restartIfNeeded() {
        taskGeneration &+= 1
        if taskGeneration == 0 { taskGeneration = 1 }
        let generation = taskGeneration
        task?.cancel()
        task = nil
        guard canRun else { return }

        let interval = configuration.interval
        task = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                do {
                    try await Task.sleep(for: .seconds(interval))
                } catch {
                    return
                }
                guard let self,
                      !Task.isCancelled,
                      self.taskGeneration == generation else { return }
                guard self.configuration.isEnabled,
                      !self.isPaused,
                      (!self.configuration.pausesWhenNotVisible || self.isVisible),
                      (!self.configuration.pausesWhileInteracting || !self.isInteracting),
                      (!self.configuration.respectsReduceMotion || !UIAccessibility.isReduceMotionEnabled) else {
                    return
                }
                self.tickHandler?()
            }
        }
    }

    private var canRun: Bool {
        configuration.isEnabled
            && !isPaused
            && (!configuration.pausesWhenNotVisible || isVisible)
            && (!configuration.pausesWhileInteracting || !isInteracting)
            && (!configuration.respectsReduceMotion || !UIAccessibility.isReduceMotionEnabled)
    }
}

