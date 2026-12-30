//
//  PTCrashHandler.swift
//  PooTools_Example
//
//  Created by 邓杰豪 on 2024/5/27.
//  Copyright © 2024 crazypoo. All rights reserved.
//

import Foundation
#if canImport(Darwin)
import Darwin
#endif
#if SWIFT_PACKAGE
import ptools
#endif

// MARK: - 辅助工具

private struct PTSafeExceptionBox: @unchecked Sendable {
    let exception: NSException
}

/**
 获取主执行文件的内存偏移量 (ASLR Slide)
 用于在符号化崩溃堆栈时计算真实的内存地址
 */
func calculate() -> Int {
    // English: Reuse the lock-protected image registry instead of walking a mutable dyld index.
    // Español: Reutiliza el registro protegido por bloqueo en lugar de recorrer un índice mutable de dyld.
    // 中文：复用受锁保护的镜像 Registry，不再遍历可变的 dyld 索引。
    return PTLoadedImageRegistry.mainExecutableSlide() ?? 0
}

// 定义需要捕获的严重 Unix 崩溃信号
private let fatalSignals: [Int32] = [
    SIGABRT, SIGBUS, SIGFPE, SIGILL, SIGPIPE, SIGSEGV, SIGSYS, SIGTRAP
]

// MARK: - NSException 异常捕获

// 保存系统原有的未捕获异常处理器。这个状态会被异常线程读取，因此不放在
// MainActor 隔离变量中，也不在崩溃路径上等待主线程。用一个锁保护的引用
// 类型承载可变状态，避免把裸的全局可变变量暴露给 Swift 并发检查。
private final class PTUncaughtExceptionHandlerStore: @unchecked Sendable {
    private let lock = NSLock()
    private var handler: NSUncaughtExceptionHandler?
    private var forwardingHandlerInstalled = false
    private var ownerCount = 0

    func acquire(previous: NSUncaughtExceptionHandler?) -> Bool {
        lock.lock()
        if ownerCount == 0, !forwardingHandlerInstalled {
            self.handler = previous
        }
        ownerCount += 1
        forwardingHandlerInstalled = false
        let shouldInstall = ownerCount == 1
        lock.unlock()
        return shouldInstall
    }

    func release() -> Bool {
        lock.lock()
        guard ownerCount > 0 else {
            lock.unlock()
            return false
        }
        ownerCount -= 1
        let shouldRestore = ownerCount == 0
        lock.unlock()
        return shouldRestore
    }

    func current() -> NSUncaughtExceptionHandler? {
        lock.lock()
        let handler = self.handler
        lock.unlock()
        return handler
    }

    func forward(_ exception: NSException) {
        current()?(exception)
    }

    func markForwardingHandlerInstalled() {
        lock.lock()
        forwardingHandlerInstalled = true
        lock.unlock()
    }
}

private let preUncaughtExceptionHandlerStore = PTUncaughtExceptionHandlerStore()

public class CrashUncaughtExceptionHandler {
    /// 接收异常的闭包回调
    @MainActor public static var exceptionReceiveClosure: ((Int32?, NSException?, String, [String]) -> Void)?
    @MainActor private var isPrepared = false

    /// 准备并注册异常捕获
    @MainActor public func prepare() {
        guard !isPrepared else { return }
        isPrepared = true
        let shouldInstall = preUncaughtExceptionHandlerStore.acquire(previous: NSGetUncaughtExceptionHandler())
        if shouldInstall {
            NSSetUncaughtExceptionHandler { exception in
                ptoolsUncaughtExceptionHandler(exception: exception)
            }
        }
    }

    @MainActor public func restore() {
        guard isPrepared else { return }
        isPrepared = false
        guard preUncaughtExceptionHandlerStore.release() else { return }
        if preUncaughtExceptionHandlerStore.current() != nil {
            // Swift cannot pass an optional function value variable back into
            // a C function-pointer parameter. Use a non-capturing literal
            // closure that forwards through the lock-protected store instead.
            NSSetUncaughtExceptionHandler { exception in
                preUncaughtExceptionHandlerStore.forward(exception)
            }
            preUncaughtExceptionHandlerStore.markForwardingHandlerInstalled()
        } else {
            NSSetUncaughtExceptionHandler(nil)
        }
    }
}

// 实际处理 NSException 的 C 回调。必须保留为真正的 nonisolated func，
// 不能先存进 Swift 闭包变量，否则 Swift 不能把变量重新形成 C 函数指针。
private nonisolated func ptoolsUncaughtExceptionHandler(exception: NSException) {
    let arr = exception.callStackSymbols
    let reason = exception.reason ?? "未知原因"
    let name = exception.name.rawValue
    let crash = "\nName: \(name)\nReason: \(reason)"
    
    // 2. 🌟 将非线程安全的 exception 装入盒子
    let safeBox = PTSafeExceptionBox(exception: exception)

    // Persist a Foundation-only journal before scheduling any UI callback.
    // The callback remains useful for the open Debug console, but process
    // termination must not be able to erase the only crash evidence.
    PTCrashManager.appendBestEffortJournal(type: .nsexception,
                                           name: name,
                                           reason: reason,
                                           traces: arr)
    
    // NSException handlers are already on the exception thread. Schedule the
    // optional UI callback without synchronously waiting for MainActor; waiting
    // here can deadlock when the main thread is the one that crashed.
    DispatchQueue.main.async { @MainActor in
        let safeException = safeBox.exception
        CrashUncaughtExceptionHandler.exceptionReceiveClosure?(nil, safeException, crash, arr)
    }

    // Preserve the previous handler synchronously, but never wait for a
    // second callback or create a Swift task from a fatal signal path.
    let previous = preUncaughtExceptionHandlerStore.current()
    previous?(exception)
}


// MARK: - Unix 信号捕获 (Signal)

public class CrashSignalExceptionHandler {
    /// 接收信号崩溃的闭包回调
    @MainActor public static var exceptionReceiveClosure: ((Int32?, NSException?, String) -> Void)?
    @MainActor private var isPrepared = false
    @MainActor private var previousActions: [Int32: sigaction] = [:]

    /// 准备并注册信号捕获
    @MainActor public func prepare() {
        guard !isPrepared else { return }
        isPrepared = true
        signalNewRegister()
    }

    @MainActor public func restore() {
        guard isPrepared else { return }
        for signalType in fatalSignals {
            guard var action = previousActions[signalType] else { continue }
            sigaction(signalType, &action, nil)
        }
        previousActions.removeAll(keepingCapacity: false)
        isPrepared = false
    }

    /// 注册我们自己的信号处理器
    @MainActor private func signalNewRegister() {
        for signalType in fatalSignals {
            var previousAction = sigaction()
            guard sigaction(signalType, nil, &previousAction) == 0 else { continue }
            previousActions[signalType] = previousAction
            var action = sigaction()
            action.__sigaction_u.__sa_sigaction = { signal, info, context in
                // POSIX signal handlers may only perform async-signal-safe
                // operations. Do not touch Swift/Objective-C state here.
                _ = info
                _ = context
                Darwin.signal(signal, SIG_DFL)
                Darwin.raise(signal)
            }
            action.sa_flags = SA_NODEFER | SA_SIGINFO
            sigemptyset(&action.sa_mask)
            
            // 注册新的 action
            sigaction(signalType, &action, nil)
        }
    }
}

// MARK: - 对外暴露的 Crash Handler 门面类

public class PTCrashHandler {
    /// 统一对外的异常回调
    public var exceptionReceiveClosure: ((Int32?, NSException?, String) -> Void)?

    /// 是否接管 Unix 信号。默认关闭，避免与 Bugly 等崩溃 SDK 互相覆盖处理器。
    @MainActor public var capturesSignals = false

    @MainActor public static let shared = PTCrashHandler()

    private let uncaughtExceptionHandler: CrashUncaughtExceptionHandler
    private let signalExceptionHandler: CrashSignalExceptionHandler
    private var isPrepared = false
    @MainActor private var didPrepareSignals = false

    @MainActor private init() {
        self.uncaughtExceptionHandler = CrashUncaughtExceptionHandler()
        self.signalExceptionHandler = CrashSignalExceptionHandler()

        // 监听 NSException 崩溃
        CrashUncaughtExceptionHandler.exceptionReceiveClosure = { [weak self] signal, exception, info, arr in
            self?.exceptionReceiveClosure?(signal, exception, info)
            
            // 使用前面优化过的 Thread.simpleCallStackSymbols 来格式化堆栈
            let trace = PTCrashModel(type: .nsexception,
                                     details: .builder(name: info),
                                     traces: .builder(Thread.simpleCallStackSymbols(arr)))
            PTCrashManager.save(crash: trace)
        }

        // 监听 Signal 崩溃
        CrashSignalExceptionHandler.exceptionReceiveClosure = { [weak self] signal, exception, info in
            self?.exceptionReceiveClosure?(signal, exception, info)
            
            // 信号崩溃无法直接从 exception 中获取堆栈，因此获取当前线程的堆栈
            let trace = PTCrashModel(type: .signal,
                                     details: .builder(name: info),
                                     traces: .builder(Thread.simpleCallStackSymbols()))
            PTCrashManager.save(crash: trace)
        }
    }

    /// 启动崩溃捕获监听（建议在 App 启动的尽早阶段调用，如 AppDelegate）
    @MainActor public func prepare() {
        guard !isPrepared else { return }
        isPrepared = true
        uncaughtExceptionHandler.prepare()
        if capturesSignals {
            signalExceptionHandler.prepare()
            didPrepareSignals = true
        }
    }

    @MainActor public func restore() {
        guard isPrepared else { return }
        isPrepared = false
        uncaughtExceptionHandler.restore()
        if didPrepareSignals {
            signalExceptionHandler.restore()
            didPrepareSignals = false
        }
    }
}
