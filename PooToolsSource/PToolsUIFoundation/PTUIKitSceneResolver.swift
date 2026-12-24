//
//  PTUIKitSceneResolver.swift
//  PToolsUIFoundation
//
// English: The narrow UIKit owner for deterministic connected-scene discovery.
// Español: El propietario UIKit estrecho para descubrir escenas conectadas de forma determinista.
// 中文：负责确定性发现已连接场景的窄 UIKit 所有者。
//

#if canImport(UIKit)
import UIKit

@MainActor
public enum PTUIKitSceneResolver {
    /// Returns connected window scenes using the same priority contract as the
    /// legacy PTSceneContext facade.
    public static func connectedWindowScenes() -> [UIWindowScene] {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .sorted { lhs, rhs in
                let lhsPriority = activationPriority(lhs.activationState)
                let rhsPriority = activationPriority(rhs.activationState)
                if lhsPriority != rhsPriority {
                    return lhsPriority < rhsPriority
                }
                return lhs.session.persistentIdentifier < rhs.session.persistentIdentifier
            }
    }

    /// Resolves a visible application window in the requested scene, or in the
    /// highest-priority foreground scene when no scene is supplied.
    /// 在指定场景或优先级最高的前台场景中解析可见应用窗口。
    public static func activeWindow(in scene: UIWindowScene? = nil) -> UIWindow? {
        let scenes: [UIWindowScene]
        if let scene {
            scenes = [scene]
        } else {
            scenes = connectedWindowScenes().filter {
                $0.activationState == .foregroundActive || $0.activationState == .foregroundInactive
            }
        }

        return scenes
            .flatMap(\.windows)
            .sorted { lhs, rhs in
                if lhs.isKeyWindow != rhs.isKeyWindow {
                    return lhs.isKeyWindow
                }
                if lhs.windowLevel != rhs.windowLevel {
                    return lhs.windowLevel.rawValue < rhs.windowLevel.rawValue
                }
                let lhsHasRoot = lhs.rootViewController != nil
                let rhsHasRoot = rhs.rootViewController != nil
                if lhsHasRoot != rhsHasRoot {
                    return lhsHasRoot
                }
                return lhs.windowScene?.session.persistentIdentifier ?? ""
                    < rhs.windowScene?.session.persistentIdentifier ?? ""
            }
            .first { window in
                !window.isHidden && window.alpha > 0.01 && window.rootViewController != nil
            }
    }

    /// Resolves the display scale from the consuming view/scene first. The
    /// main screen is only a last-resort fallback for detached/headless setup.
    public static func displayScale(for view: UIView? = nil,
                                    scene: UIWindowScene? = nil) -> CGFloat {
        let viewWindow = (view as? UIWindow) ?? view?.window
        let scale = viewWindow?.screen.scale
            ?? scene?.screen.scale
            ?? activeWindow(in: scene)?.screen.scale
            ?? UIScreen.main.scale
        guard scale.isFinite, scale > 0 else { return 1 }
        return scale
    }

    private static func activationPriority(_ state: UIScene.ActivationState) -> Int {
        switch state {
        case .foregroundActive: return 0
        case .foregroundInactive: return 1
        case .background: return 2
        case .unattached: return 3
        @unknown default: return 4
        }
    }
}
#endif
