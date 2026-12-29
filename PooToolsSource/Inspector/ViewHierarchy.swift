//  PooTools_Example
//
//  Created by 邓杰豪 on 10/13/24.
//  Copyright © 2024 crazypoo. All rights reserved.
//

import UIKit

@MainActor
final class ViewHierarchy {
    static let shared = ViewHierarchy(application: .shared)

    let application: UIApplication
    private(set) var selectedSceneIdentifier: String?

    init(application: UIApplication) {
        self.application = application
        self.selectedSceneIdentifier = nil
    }

    // English: Inspect only windows belonging to connected foreground scenes.
    // The old UIApplication.currentWindows projection could mix scenes and
    // silently select a window from another display.
    // 中文：只采集已连接前台 scene 的窗口，避免 currentWindows 把不同 scene
    // 或外接屏窗口混在一起后误选。
    static func windows(for application: UIApplication,
                        sceneIdentifier: String? = nil) -> [UIWindow] {
        application.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .filter {
                guard sceneIdentifier == nil || $0.session.persistentIdentifier == sceneIdentifier else {
                    return false
                }
                return $0.activationState == .foregroundActive ||
                $0.activationState == .foregroundInactive
            }
            .sorted { $0.session.persistentIdentifier < $1.session.persistentIdentifier }
            .flatMap { scene in
                scene.windows.sorted {
                    if $0.windowLevel != $1.windowLevel {
                        return $0.windowLevel.rawValue < $1.windowLevel.rawValue
                    }
                    return ($0.isKeyWindow ? 0 : 1) < ($1.isKeyWindow ? 0 : 1)
                }
            }
    }

    func selectScene(_ scene: UIWindowScene?) {
        selectedSceneIdentifier = scene?.session.persistentIdentifier
    }
}

// MARK: - ViewHierarchyRepresentable

extension ViewHierarchy: @MainActor ViewHierarchyRepresentable {
    var windows: [UIWindow] {
        Self.windows(for: application, sceneIdentifier: selectedSceneIdentifier)
    }

    var keyWindow: UIWindow? { windows.first(where: \.isKeyWindow) }

    var topPresentableViewController: UIViewController? {
        presentedViewControllers?.last ?? keyWindow?.rootViewController
    }

    var presentedViewControllers: [UIViewController]? {
        keyWindow?.rootViewController?.allPresentedViewControllers
            .filter { $0 is InternalViewProtocol == false }
            .filter { $0._isInternalView == false }
    }
}
