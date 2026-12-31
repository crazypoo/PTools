// English: Shared UIKit modal routing for feature coordinators.
// Español: Enrutamiento modal UIKit compartido para los coordinadores de funciones.
// 中文：为功能 Coordinator 提供共享的 UIKit Modal 路由能力。

import UIKit

/// English: The small set of modal properties that a feature route is allowed to own.
/// Español: El pequeño conjunto de propiedades modales que una ruta de función puede poseer.
/// 中文：功能路由可以管理的最小 Modal 属性集合。
@MainActor
public struct PTModalRouteConfiguration {
    public var presentationStyle: UIModalPresentationStyle?
    public var transitionStyle: UIModalTransitionStyle?
    public var definesPresentationContext: Bool?

    public init(presentationStyle: UIModalPresentationStyle? = nil,
                transitionStyle: UIModalTransitionStyle? = nil,
                definesPresentationContext: Bool? = nil) {
        self.presentationStyle = presentationStyle
        self.transitionStyle = transitionStyle
        self.definesPresentationContext = definesPresentationContext
    }

    func apply(to viewController: UIViewController) {
        if let presentationStyle {
            viewController.modalPresentationStyle = presentationStyle
        }
        if let transitionStyle {
            viewController.modalTransitionStyle = transitionStyle
        }
        if let definesPresentationContext {
            viewController.definesPresentationContext = definesPresentationContext
        }
    }
}

/// English: Resolves the visible UIKit presenter without duplicating navigation/tab/sheet traversal in each feature.
/// Español: Resuelve el presentador UIKit visible sin duplicar el recorrido de navegación/tab/sheet en cada función.
/// 中文：统一解析当前可见的 UIKit Presenter，避免各功能重复实现导航、Tab 和已展示控制器遍历。
@MainActor
public enum PTModalRouteResolver {
    public static func topViewController(from root: UIViewController) -> UIViewController {
        var current = root
        var visited = Set<ObjectIdentifier>()

        while visited.insert(ObjectIdentifier(current)).inserted {
            if let presented = current.presentedViewController,
               !presented.isBeingDismissed {
                current = presented
                continue
            }

            if let navigationController = current as? UINavigationController,
               let visible = navigationController.visibleViewController,
               visible !== current {
                current = visible
                continue
            }

            if let tabBarController = current as? UITabBarController,
               let selected = tabBarController.selectedViewController,
               selected !== current {
                current = selected
                continue
            }

            if let splitViewController = current as? UISplitViewController,
               let visible = splitViewController.viewControllers.last,
               visible !== current {
                current = visible
                continue
            }

            break
        }

        return current
    }
}

/// English: Owns one modal presentation lifecycle and prevents duplicate presentation/dismissal races.
/// Español: Posee un ciclo de vida modal y evita carreras de presentación/cierre duplicadas.
/// 中文：统一管理一次 Modal 展示生命周期，防止重复展示和重复 dismiss 竞态。
@MainActor
public final class PTModalRoute {
    public let id: PTOverlayID
    public private(set) var state: PTOverlayState = .idle

    private weak var presenter: UIViewController?
    private weak var presentedViewController: UIViewController?
    private var lifecycleGeneration: UInt64 = 0

    public init(id: PTOverlayID = PTOverlayID()) {
        self.id = id
    }

    @discardableResult
    public func present(_ viewController: UIViewController,
                        from presenter: UIViewController,
                        configuration: PTModalRouteConfiguration = PTModalRouteConfiguration(),
                        animated: Bool = true,
                        completion: (@MainActor () -> Void)? = nil) -> Bool {
        guard state == .idle || state == .dismissed else {
            PTOverlayDiagnostics.shared.record(.invalidState)
            return false
        }

        let resolvedPresenter = PTModalRouteResolver.topViewController(from: presenter)
        guard resolvedPresenter.presentedViewController == nil,
              viewController.presentingViewController == nil else {
            PTOverlayDiagnostics.shared.record(.invalidState)
            return false
        }

        configuration.apply(to: viewController)
        self.presenter = resolvedPresenter
        self.presentedViewController = viewController
        lifecycleGeneration &+= 1
        let generation = lifecycleGeneration
        state = .presenting

        resolvedPresenter.present(viewController, animated: animated) { [weak self] in
            guard let self,
                  self.lifecycleGeneration == generation,
                  self.state == .presenting else { return }
            self.state = .visible
            completion?()
        }
        return true
    }

    public func dismiss(animated: Bool = true,
                        completion: (@MainActor () -> Void)? = nil) {
        guard state == .presenting || state == .visible else {
            if state != .dismissed {
                state = .dismissed
            }
            completion?()
            return
        }

        lifecycleGeneration &+= 1
        let generation = lifecycleGeneration
        state = .dismissing
        guard let viewController = presentedViewController else {
            finishDismissal(generation: generation, completion: completion)
            return
        }

        viewController.dismiss(animated: animated) { [weak self] in
            self?.finishDismissal(generation: generation, completion: completion)
        }
    }

    public func invalidate() {
        lifecycleGeneration &+= 1
        presenter = nil
        presentedViewController = nil
        state = .dismissed
    }

    private func finishDismissal(generation: UInt64,
                                 completion: (@MainActor () -> Void)?) {
        guard lifecycleGeneration == generation else { return }
        presenter = nil
        presentedViewController = nil
        state = .dismissed
        completion?()
    }
}
