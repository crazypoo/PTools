//  PooTools_Example
//
//  Created by 邓杰豪 on 10/13/24.
//  Copyright © 2024 crazypoo. All rights reserved.
//

import UIKit
#if SWIFT_PACKAGE
import ptools
#endif

struct ManagerDependencies {
    var configuration: InspectorConfiguration
    var coordinatorFactory: ViewHierarchyCoordinatorFactoryProtocol.Type
    var customization: InspectorCustomizationProviding?
    var viewHierarchy: ViewHierarchyRepresentable
    var swiftUIhost: InspectorSwiftUIHost?
}

@MainActor
final class Manager: Coordinator<ManagerDependencies, OperationQueue, Void> {
    private var isTornDown = false

    var snapshot: ViewHierarchySnapshot { viewHierarchyCoordinator.latestSnapshot() }
    var keyWindow: UIWindow? { dependencies.viewHierarchy.keyWindow }
    var catalog: ViewHierarchyElementCatalog { viewHierarchyCoordinator.dependencies.catalog }

    lazy var keyCommandsStore = ExpirableStore<[UIKeyCommand]>(lifespan: dependencies.configuration.snapshotExpirationTimeInterval)

    func dismissInspectorViewIfNeeded(_ closure: @escaping PTInspectorActionTask) {
        let coordinators = children.compactMap { $0 as? InspectorViewCoordinator }

        if coordinators.isEmpty { return closure() }

        for coordinator in coordinators {
            coordinator.removeFromParent()
            coordinator.start().dismiss(animated: false)
        }

        DispatchQueue.main.async(execute: closure)
    }

    private(set) lazy var viewHierarchyCoordinator: ViewHierarchyCoordinator = {
        let coordinator = dependencies.coordinatorFactory.makeCoordinator(
            with: dependencies.viewHierarchy.windows,
            operationQueue: operationQueue,
            customization: dependencies.customization,
            defaultLayers: dependencies.configuration.defaultLayers.sorted(by: <)
        )
        coordinator.delegate = self
        return coordinator
    }()

    // MARK: - Init

    override init(
        _ dependencies: ManagerDependencies,
        presentedBy presenter: OperationQueue,
        parent: CoordinatorProtocol? = nil,
        children: [CoordinatorProtocol] = []
    ) {
        super.init(
            dependencies,
            presentedBy: presenter,
            parent: parent,
            children: children
        )

        if dependencies.configuration.enableLayoutSubviewsSwizzling {
            Task { @MainActor in
                UIView.startSwizzling()
            }
        }
    }

    func teardown() {
        guard !isTornDown else { return }
        isTornDown = true

        // This is the Manager-owned queue, never OperationQueue.main.  A
        // session can therefore cancel its own work without touching host
        // application operations.
        operationQueue.cancelAllOperations()
        operationQueue.isSuspended = true

        viewHierarchyCoordinator.dismissPresentation(animated: false)
        viewHierarchyCoordinator.clearData()

        let currentChildren = children
        currentChildren.forEach { child in
            (child as? DismissablePresentationProtocol)?.dismissPresentation(animated: false)
            child.removeFromParent()
        }
        removeAllChildren()
    }

    override func loadContent() -> Void? {
        viewHierarchyCoordinator.start()
    }
}

// MARK: - AsyncOperationProtocol

extension Manager: @MainActor AsyncOperationProtocol {
    func asyncOperation(name: String = #function, execute closure: @escaping Closure) {
        operationQueue.addOperation(
            MainThreadAsyncOperation(name: name, closure: closure)
        )
    }
}
