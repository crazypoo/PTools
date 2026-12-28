//
//  PTKeyboardAnimation.swift
//  PToolsUIFoundation
//
// English: Shared, scene-aware keyboard notification values and animation driver.
// Español: Valores compartidos y controlador de animación para el teclado, conscientes de la escena.
// 中文：共享键盘通知值和动画驱动器，并保留 scene 坐标转换能力。
//

#if canImport(UIKit)
import UIKit

/// A validated, Sendable snapshot of the keyboard notification payload.
public struct PTKeyboardAnimationSnapshot: Sendable {
    public let duration: TimeInterval
    public let keyboardFrame: CGRect
    public let curveRawValue: Int

    public init?(notification: Notification) {
        guard
            notification.userInfo?[UIResponder.keyboardIsLocalUserInfoKey] as? Bool == true,
            let duration = notification.userInfo?[UIResponder.keyboardAnimationDurationUserInfoKey] as? Double,
            let keyboardFrame = notification.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect,
            let curveRawValue = notification.userInfo?[UIResponder.keyboardAnimationCurveUserInfoKey] as? Int,
            duration.isFinite,
            duration >= 0,
            keyboardFrame.origin.x.isFinite,
            keyboardFrame.origin.y.isFinite,
            keyboardFrame.size.width.isFinite,
            keyboardFrame.size.height.isFinite,
            UIView.AnimationCurve(rawValue: curveRawValue) != nil
        else {
            return nil
        }

        self.duration = duration
        self.keyboardFrame = keyboardFrame
        self.curveRawValue = curveRawValue
    }

    public var curve: UIView.AnimationCurve {
        UIView.AnimationCurve(rawValue: curveRawValue) ?? .easeInOut
    }

    /// Converts the notification's screen-space frame into the consumer view's
    /// coordinate system without consulting a global key window.
    @MainActor
    public func frame(in view: UIView?) -> CGRect {
        guard let view else { return keyboardFrame }
        return view.convert(keyboardFrame, from: nil)
    }
}

@MainActor
public enum PTKeyboardAnimationDriver {
    public static func animate(
        duration: TimeInterval,
        curve: UIView.AnimationCurve,
        animations: @escaping @MainActor () -> Void,
        completion: (@MainActor (UIViewAnimatingPosition) -> Void)? = nil
    ) {
        let animator = UIViewPropertyAnimator(duration: duration, curve: curve)
        animator.addAnimations {
            animations()
        }
        if let completion {
            animator.addCompletion(completion)
        }
        animator.startAnimation()
    }
}
#endif
