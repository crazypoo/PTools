//
//  KeyboardAnimatable.swift
//  PooTools_Example
//
//  Created by 邓杰豪 on 10/13/24.
//  Copyright © 2024 crazypoo. All rights reserved.
//

import UIKit
#if SWIFT_PACKAGE
import PToolsUIFoundation
#endif

public typealias KeyboardAnimationInfo = (duration: TimeInterval, keyboardFrame: CGRect, curve: UIView.AnimationCurve)

// 1. 将闭包别名移到外部，并加上 @MainActor 和 @Sendable 以符合 Swift 6 严格并发检查
public typealias KeyboardAnimations = @MainActor @Sendable (KeyboardAnimationInfo) -> Void
public typealias KeyboardCompletion = @MainActor @Sendable (UIViewAnimatingPosition) -> Void

// English: Own observer tokens and the generation gate together so the token
// is removed when the conforming object is released and queued callbacks from
// an older registration cannot animate a new session.
// Español: Mantén los tokens y la generación juntos para retirar el observer
// al liberar el objeto y bloquear callbacks pendientes de una sesión anterior.
// 中文：把 observer token 和代际门闩放在同一个 owner 中；对象释放时移除
// token，旧注册排队的回调也不能驱动新会话。
private final class PTKeyboardObserverStore: @unchecked Sendable {
    private let lock = NSLock()
    private let center: NotificationCenter
    private var generationValue = 0
    private var tokens: [String: NSObjectProtocol] = [:]

    init(center: NotificationCenter) {
        self.center = center
    }

    deinit {
        lock.lock()
        let currentTokens = Array(tokens.values)
        tokens.removeAll()
        lock.unlock()

        currentTokens.forEach(center.removeObserver)
    }

    func nextGeneration() -> Int {
        lock.lock()
        defer { lock.unlock() }
        generationValue &+= 1
        return generationValue
    }

    func isCurrent(_ generation: Int) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return generationValue == generation
    }

    func insert(_ token: NSObjectProtocol, for key: String) {
        lock.lock()
        let oldToken = tokens.updateValue(token, forKey: key)
        lock.unlock()
        if let oldToken {
            center.removeObserver(oldToken)
        }
    }

    func remove(for key: String) -> NSObjectProtocol? {
        lock.lock()
        defer { lock.unlock() }
        return tokens.removeValue(forKey: key)
    }
}

// 2. 添加 @MainActor 隔离，因为协议处理的全是 UI 动画逻辑
@MainActor
@objc public protocol KeyboardAnimatable: AnyObject {
    // 保持协议整洁，具体实现在 extension 中
}

// 定义一个静态 Key 用于关联对象存储
private enum AssociatedKeys {
    @MainActor static var keyboardObserverStore: UInt8 = 0
}

// MARK: - KeyboardAnimatable Extension
public extension KeyboardAnimatable {
    
    private var notificationCenter: NotificationCenter { NotificationCenter.default }
    
    // 3. 核心修复：使用关联对象在 Protocol Extension 中存储 Observer Token
    // 这解决了原生 Block 形式的通知无法通过 removeObserver(self) 移除的 Bug
    private var observerStore: PTKeyboardObserverStore {
        get {
            if let store = objc_getAssociatedObject(self, &AssociatedKeys.keyboardObserverStore) as? PTKeyboardObserverStore {
                return store
            }
            let store = PTKeyboardObserverStore(center: notificationCenter)
            objc_setAssociatedObject(self, &AssociatedKeys.keyboardObserverStore, store, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
            return store
        }
    }
    
    func animateWhenKeyboard(_ notificationName: KeyboardNotificationName,
                                 animations: @escaping KeyboardAnimations,
                                 completion: KeyboardCompletion? = nil) {
            
        // 添加前先尝试移除旧的，防止多次注册导致动画错乱
        stopAnimatingWhenKeyboard(notificationName)

        let store = observerStore
        let generation = store.nextGeneration()
        let key = String(describing: notificationName.rawValue)
        
        let token = notificationCenter.addObserver(
            forName: notificationName.rawValue,
            object: nil,
            queue: .main // 运行时仍然保证投递到主队列
        ) { [weak store] notification in
            guard let store, store.isCurrent(generation) else { return }
            guard let snapshot = PTKeyboardAnimationSnapshot(notification: notification) else { return }

            Task { @MainActor in
                guard store.isCurrent(generation) else { return }
                let info = KeyboardAnimationInfo(
                    duration: snapshot.duration,
                    keyboardFrame: snapshot.keyboardFrame,
                    curve: snapshot.curve
                )
                PTKeyboardAnimationDriver.animate(
                    duration: info.duration,
                    curve: info.curve,
                    animations: { animations(info) },
                    completion: completion
                )
            }
        }

        store.insert(token, for: key)
    }

    func stopAnimatingWhenKeyboard(_ notificationNames: KeyboardNotificationName...) {
        let store = observerStore
        _ = store.nextGeneration()

        notificationNames.forEach { notificationName in
            let key = String(describing: notificationName.rawValue)
            
            // 6. 查找我们之前保存的 Token 并用它来正确移除监听
            if let token = store.remove(for: key) {
                notificationCenter.removeObserver(token)
            }
        }
    }
}
