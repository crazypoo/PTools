//  PooTools_Example
//
//  Created by 邓杰豪 on 10/13/24.
//  Copyright © 2024 crazypoo. All rights reserved.
//

import Foundation
#if SWIFT_PACKAGE
import ptools
#endif

// English: Foundation's Operation is imported with an unchecked Sendable boundary; the work closure is MainActor-isolated and Sendable.
// Español: Operation de Foundation se importa con un límite Sendable no verificado; el cierre de trabajo está aislado en MainActor y es Sendable.
// 中文：Foundation 的 Operation 带有未检查的 Sendable 边界；实际工作闭包由 MainActor 隔离并满足 Sendable。
class MainThreadOperation: Operation, @unchecked Sendable {
    let closure: Closure

    private let stateLock = NSLock()
    private var executingState = false
    private var finishedState = false

    init(name: String, closure: @escaping Closure) {
        self.closure = closure

        super.init()

        self.name = name
    }

    override var isAsynchronous: Bool { true }

    override var isExecuting: Bool {
        stateLock.lock()
        defer { stateLock.unlock() }
        return executingState
    }

    override var isFinished: Bool {
        stateLock.lock()
        defer { stateLock.unlock() }
        return finishedState
    }

    override func start() {
        guard beginExecuting() else {
            return
        }

        if isCancelled {
            finish()
            return
        }

        Task { @MainActor [weak self] in
            guard let self, !self.isCancelled else {
                self?.finish()
                return
            }
            self.closure()
            self.finish()
        }
    }

    private func beginExecuting() -> Bool {
        stateLock.lock()
        guard !executingState, !finishedState else {
            stateLock.unlock()
            return false
        }
        executingState = true
        stateLock.unlock()

        willChangeValue(forKey: #keyPath(isExecuting))
        didChangeValue(forKey: #keyPath(isExecuting))
        return true
    }

    private func finish() {
        stateLock.lock()
        guard !finishedState else {
            stateLock.unlock()
            return
        }
        executingState = false
        finishedState = true
        stateLock.unlock()

        willChangeValue(forKey: #keyPath(isExecuting))
        willChangeValue(forKey: #keyPath(isFinished))
        didChangeValue(forKey: #keyPath(isFinished))
        didChangeValue(forKey: #keyPath(isExecuting))
    }
}
