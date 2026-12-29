//
//  UIScreen+PTEX.swift
//  PooTools_Example
//
//  Created by 邓杰豪 on 9/2/23.
//  Copyright © 2023 crazypoo. All rights reserved.
//

import UIKit

extension UIScreen: PTProtocolCompatible {}

public enum UIScreenShotType {
    case Normal
    case Video
}

/// Owns screenshot and capture observers for one window scene. Notification
/// center tokens are removed on cancellation and during deallocation.
public final class PTUIScreenCaptureSubscription: @unchecked Sendable {
    private let lock = NSLock()
    private var observerTokens: [NSObjectProtocol] = []
    private var cancelled = false
    private weak var scene: UIWindowScene?
    private let action: @MainActor @Sendable (UIScreenShotType) -> Void

    init(scene: UIWindowScene?, action: @escaping @MainActor @Sendable (UIScreenShotType) -> Void) {
        self.scene = scene
        self.action = action

        let screenshotToken = NotificationCenter.default.addObserver(
            forName: UIApplication.userDidTakeScreenshotNotification,
            object: nil,
            queue: .main) { [weak self] _ in
                PTMainActorBridge.perform { [weak self] in
                    self?.emit(.Normal, screenIdentifier: nil)
                }
            }
        let captureToken = NotificationCenter.default.addObserver(
            forName: UIScreen.capturedDidChangeNotification,
            object: nil,
            queue: .main) { [weak self] notification in
                let identifier = (notification.object as? UIScreen).map(ObjectIdentifier.init)
                PTMainActorBridge.perform { [weak self, identifier] in
                    self?.emit(.Video, screenIdentifier: identifier)
                }
            }
        observerTokens = [screenshotToken, captureToken]

        PTMainActorBridge.perform { [weak self] in
            guard let self, let scene = self.scene, scene.screen.isCaptured else { return }
            self.emit(.Video, screenIdentifier: ObjectIdentifier(scene.screen))
        }
    }

    public func cancel() {
        lock.lock()
        guard !cancelled else {
            lock.unlock()
            return
        }
        cancelled = true
        let tokens = observerTokens
        observerTokens.removeAll(keepingCapacity: false)
        lock.unlock()

        for token in tokens {
            NotificationCenter.default.removeObserver(token)
        }
    }

    deinit {
        cancel()
    }

    @MainActor
    private func emit(_ type: UIScreenShotType, screenIdentifier: ObjectIdentifier?) {
        lock.lock()
        let isCancelled = cancelled
        lock.unlock()
        guard !isCancelled else { return }
        if let scene {
            guard scene.activationState != .unattached else { return }
            if let screenIdentifier,
               ObjectIdentifier(scene.screen) != screenIdentifier {
                return
            }
        }
        action(type)
    }
}

public extension UIScreen {
    
    //MARK: 獲取屏幕的Size
    /// 获取主显示器的逻辑尺寸，仅用于显示器元数据，不用于布局。
    /// Obtiene el tamaño lógico de la pantalla principal; solo para metadatos de hardware, no para layout.
    /// Returns the main display's logical size for display metadata only; do not use it for layout.
    static var size: CGSize {
        UIScreen.main.bounds.size
    }

    /// Returns the logical size owned by a specific window scene.
    /// Devuelve el tamaño lógico perteneciente a la escena de una ventana concreta.
    /// 返回指定 Window Scene 所属的逻辑尺寸。
    @MainActor
    static func size(for window: UIWindow?) -> CGSize {
        window?.bounds.size ?? .zero
    }
    
    //MARK: 獲取豎屏的尺寸
    ///獲取豎屏的尺寸
    static var portraitSize: CGSize {
        CGSize(width: UIScreen.main.nativeBounds.width / UIScreen.main.nativeScale,
               height: UIScreen.main.nativeBounds.height / UIScreen.main.nativeScale)
    }
    
    @MainActor
    static var hasRoundedCorners: Bool {
        let activeWindow = PTSceneContext.activeWindow()
        guard let safeAreaInsets = activeWindow?.safeAreaInsets else { return false }
        return safeAreaInsets.bottom > 0 || safeAreaInsets.left > 0 || safeAreaInsets.right > 0
    }
    
}

public extension PTPOP where Base: UIScreen {
    // MARK: 截屏或者录屏通知
    /// 截屏或者录屏通知
    /// - Parameter action: 事件
    // English: Screenshot notifications are delivered to MainActor because every consumer updates UIKit state.
    // Español: Las notificaciones de captura se entregan en MainActor porque todos los consumidores actualizan UIKit.
    // 中文：截图通知统一回到 MainActor，因为所有调用方都会更新 UIKit 状态。
    @discardableResult
    static func detectScreenShot(in scene: UIWindowScene? = nil,
                                 _ action: @escaping @MainActor @Sendable (UIScreenShotType) -> Void) -> PTUIScreenCaptureSubscription {
        PTUIScreenCaptureSubscription(scene: scene, action: action)
    }
}
