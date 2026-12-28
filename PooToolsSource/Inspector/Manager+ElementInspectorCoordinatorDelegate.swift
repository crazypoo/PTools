//  PooTools_Example
//
//  Created by 邓杰豪 on 10/13/24.
//  Copyright © 2024 crazypoo. All rights reserved.
//

import UIKit
#if SWIFT_PACKAGE
import ptools
#endif

extension Manager: @MainActor ElementInspectorCoordinatorDelegate {
    @MainActor func elementInspectorCoordinator(_ coordinator: ElementInspectorCoordinator,
                                     didFinishInspecting element: ViewHierarchyElementReference,
                                     with reason: ElementInspectorDismissReason)
    {
        coordinator.removeFromParent()
        coordinator.dismissPresentation(animated: true)
    }
}

extension Manager {
    @MainActor func startElementInspectorCoordinator(for view: UIView,
                                          panel: ElementInspectorPanel,
                                          from sourceView: UIView?,
                                          animated: Bool)
    {
        let reference = catalog.makeElement(from: view)
        startElementInspectorCoordinator(for: reference, panel: panel, from: sourceView, animated: animated)
    }

    @MainActor func startElementInspectorCoordinator(for element: ViewHierarchyElementReference,
                                          panel: ElementInspectorPanel,
                                          from sourceView: UIView?,
                                          animated: Bool)
    {
        guard let keyWindow = keyWindow else { return }

        let coordinator = ElementInspectorCoordinator(
            .init(
                catalog: catalog,
                initialPanel: panel,
                rootElement: element,
                snapshot: snapshot,
                sourceView: sourceView ?? keyWindow
            ),
            presentedBy: keyWindow
        )
        coordinator.delegate = self

        guard let presenter = keyWindow.rootViewController?.topPresentedViewController else { return }

        coordinator.presentContent(coordinator.start(), from: presenter, animated: animated) { [weak self] in
            self?.addChild(coordinator)
        }
    }
}
