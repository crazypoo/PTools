//  PooTools_Example
//
//  Created by 邓杰豪 on 10/13/24.
//  Copyright © 2024 crazypoo. All rights reserved.
//

import UIKit
#if SWIFT_PACKAGE
import ptools
#endif

// MARK: - ElementInspectorCoordinatorDelegate

protocol ElementInspectorCoordinatorDelegate: ViewHierarchyActionableProtocol & AnyObject {
    func elementInspectorCoordinator(
        _ coordinator: ElementInspectorCoordinator,
        didFinishInspecting element: ViewHierarchyElementReference,
        with reason: ElementInspectorDismissReason
    )
}

// MARK: - ElementInspectorCoordinator

struct ElementInspectorDependencies {
    var catalog: ViewHierarchyElementCatalog
    var initialPanel: ElementInspectorPanel?
    var rootElement: ViewHierarchyElementReference
    var snapshot: ViewHierarchySnapshot
    var sourceView: UIView
}

@MainActor
final class ElementInspectorCoordinator: Coordinator<ElementInspectorDependencies, UIWindow, UINavigationController> {
    weak var delegate: ElementInspectorCoordinatorDelegate?

    private(set) lazy var slidingPanelAnimator = ElementInspectorSlidingPanelAnimator()

    private(set) lazy var transitionPresenter = UIViewControllerTransitionPresenter().then {
        $0.delegate = self
    }

    @MainActor private var formPanelController: ElementInspectorFormPanelViewController? { currentPanelViewController as? ElementInspectorFormPanelViewController }

    @MainActor private(set) lazy var adaptiveModalPresenter = AdaptiveModalPresenter(
        presentationStyle: { presentationController, _ in
            switch presentationController.presentedViewController {
            case let navigationController as ElementInspectorNavigationController where navigationController.shouldAdaptModalPresentation == false:
                return .none
            default:
                if presentationController is UIPopoverPresentationController {
                    return presentationController.presentationStyle
                }
                return .formSheet
            }
        },
        onChangeSelectedDetent: { [weak self] detent in
            guard let self = self else { return }
            self.formPanelController?.isFullHeightPresentation = detent == .large
        },
        onDismiss: { [weak self] presentationController in
            guard let self = self else { return }
            if self.navigationController === presentationController.presentedViewController {
                self.finish(with: .dismiss)
            }
        }
    )

    private(set) lazy var colorPicker = ColorPickerPresenter(
        onColorSelected: { [weak self] selectedColor in
            guard let self = self,let formPanelController = self.formPanelController else { return }
            Task { @MainActor in
                formPanelController.selectColor(selectedColor)
            }
        },
        onDimiss: { [weak self] in
            Task { @MainActor [weak self] in
                guard let self = self else { return }
                self.formPanelController?.finishColorSelection()
            }
        }
    )

    private(set) lazy var documentPicker = DocumentPickerPresenter { [weak self] urls in
        guard let self = self,let formPanelController = self.formPanelController else { return }

        for url in urls {
            guard let data = try? Data(contentsOf: url) else { continue }
            Task { @MainActor in
                let image = UIImage(data: data)
                formPanelController.selectImage(image)
            }
            break
        }
    }

    @MainActor var isCapableOfSidePresentation: Bool {
        guard Inspector.sharedInstance.configuration.elementInspectorConfiguration.panelSidePresentationAvailable else { return false }
        let minimumSize = Inspector.sharedInstance.configuration.elementInspectorConfiguration.panelSidePresentationMinimumContainerSize
        return presenter.frame.width >= minimumSize.width && presenter.frame.height >= minimumSize.height
    }

    @MainActor func transitionDelegate(for viewController: UIViewController) -> UIViewControllerTransitioningDelegate? {
        switch viewController {
        case is ElementInspectorNavigationController where isCapableOfSidePresentation:
            return transitionPresenter
        default:
            return nil
        }
    }

    @MainActor private(set) lazy var navigationController: ElementInspectorNavigationController = {
        let navigationController = makeNavigationController(from: dependencies.sourceView)

        injectElementInspectorsForViewHierarchy(inside: navigationController, dependencies: dependencies)

        return navigationController
    }()

    private(set) lazy var operationQueue = OperationQueue.main

    override func loadContent() -> UINavigationController {
        navigationController
    }

    func finish(with reason: ElementInspectorDismissReason) {
        operationQueue.cancelAllOperations()
        operationQueue.isSuspended = true

        delegate?.elementInspectorCoordinator(self, didFinishInspecting: dependencies.rootElement, with: reason)
    }

    @MainActor func setPopoverModalPresentationStyle(for viewController: UIViewController, from sourceView: UIView) {
        viewController.setPopoverModalPresentationStyle(
            delegate: adaptiveModalPresenter,
            transitionDelegate: transitionDelegate(for: viewController),
            from: sourceView
        )
    }

    @MainActor static func makeElementInspectorViewController(
        element: ViewHierarchyElementReference,
        preferredPanel: ElementInspectorPanel?,
        initialPanel: ElementInspectorPanel?,
        delegate: ElementInspectorViewControllerDelegate,
        catalog: ViewHierarchyElementCatalog
    ) -> ElementInspectorViewController {
        let availablePanels = ElementInspectorPanel.allCases(for: element)

        let selectedPanel: ElementInspectorPanel?

        if let preferredPanel = preferredPanel, availablePanels.contains(preferredPanel) {
            selectedPanel = preferredPanel
        } else {
            selectedPanel = initialPanel
        }

        return ElementInspectorViewController(
            viewModel: ElementInspectorViewModel(
                catalog: catalog,
                element: element,
                preferredPanel: selectedPanel,
                availablePanels: availablePanels
            )
        ).then {
            $0.delegate = delegate
        }
    }

    func panelViewController(for panel: ElementInspectorPanel, with element: ViewHierarchyElementReference) -> ElementInspectorPanelViewController {
        switch panel {
        case .identity, .attributes, .size:
            let dataSource = DefaultFormPanelDataSource(
                sections: {
                    guard let libraries = dependencies.catalog.libraries[panel] else { return [] }
                    return libraries.formItems(for: element.underlyingObject)
                }()
            )

            return ElementInspectorFormPanelViewController().then {
                $0.dataSource = dataSource
                $0.formDelegate = self
                $0.initialCompactListState = .allCollapsed
                $0.initialListState = .firstExpanded
            }

        case .children:
            return ElementChildrenPanelViewController(
                viewModel: ElementChildrenPanelViewModel(
                    element: element,
                    snapshot: dependencies.snapshot
                )
            ).then {
                $0.delegate = self
            }
        }
    }

    @MainActor var topElementInspectorViewController: ElementInspectorViewController? {
        navigationController.topViewController as? ElementInspectorViewController
    }

    @MainActor var currentPanelViewController: ElementInspectorPanelViewController? {
        topElementInspectorViewController?.currentPanelViewController
    }

    @MainActor func makeNavigationController(from sourceView: UIView) -> ElementInspectorNavigationController {
        let navigationController = ElementInspectorNavigationController()
        navigationController.dismissDelegate = self

        setPopoverModalPresentationStyle(for: navigationController, from: sourceView)

        return navigationController
    }
}

// MARK: - ViewHierarchyActionableProtocol

extension ElementInspectorCoordinator: @MainActor ViewHierarchyActionableProtocol {
    func canPerform(action: ViewHierarchyElementAction) -> Bool {
        switch action {
        case .inspect:
            return true
        case .copy, .layer:
            return false
        }
    }

    @MainActor func perform(action: ViewHierarchyElementAction, with element: ViewHierarchyElementReference, from sourceView: UIView) {
        guard canPerform(action: action) else {
            delegate?.perform(action: action, with: element, from: sourceView)
            return
        }

        guard case let .inspect(preferredPanel) = action else {
            assertionFailure("should not happen")
            return
        }

        if element.objectIdentifier == topElementInspectorViewController?.viewModel.element.objectIdentifier {
            topElementInspectorViewController?.selectPanelIfAvailable(preferredPanel)
            return
        }

        operationQueue.cancelAllOperations()

        let pushOperation = MainThreadOperation(name: "Push \(element.displayName)") { [weak self] in
            guard let self = self else { return }

            let elementInspectorViewController = Self.makeElementInspectorViewController(
                element: element,
                preferredPanel: preferredPanel,
                initialPanel: self.dependencies.initialPanel,
                delegate: self,
                catalog: self.dependencies.catalog
            )

            self.navigationController.pushViewController(elementInspectorViewController, animated: true)
        }

        addOperationToQueue(pushOperation)
    }
}

// MARK: - DismissablePresentationProtocol

extension ElementInspectorCoordinator: @MainActor DismissablePresentationProtocol {
    @MainActor func dismissPresentation(animated: Bool) {
        dismissPresentedContent(animated: animated) { [weak self] in
            guard let self, navigationController.presentingViewController != nil else { return }
            navigationController.presentingViewController?.dismiss(animated: false)
        }
    }
}

// MARK: - Private Helpers

private extension ElementInspectorCoordinator {
    @MainActor func injectElementInspectorsForViewHierarchy(
        inside navigationController: ElementInspectorNavigationController,
        dependencies: ElementInspectorDependencies
    ) {
        let allElements = [dependencies.snapshot.root] + dependencies.snapshot.root.viewHierarchy

        let populatedElements = allElements.filter { $0.underlyingObject === dependencies.rootElement.underlyingObject }

        guard let populatedElement = populatedElements.first else {
            let rootViewController = Self.makeElementInspectorViewController(
                element: dependencies.snapshot.root,
                preferredPanel: dependencies.initialPanel,
                initialPanel: dependencies.initialPanel,
                delegate: self,
                catalog: dependencies.catalog
            )

            navigationController.viewControllers = [rootViewController]

            return
        }

        navigationController.viewControllers = {
            var array = [UIViewController]()

            var element: ViewHierarchyElementReference? = populatedElement

            while element != nil {
                guard let currentElement = element else {
                    break
                }

                let viewController = Self.makeElementInspectorViewController(
                    element: currentElement,
                    preferredPanel: dependencies.initialPanel,
                    initialPanel: dependencies.initialPanel,
                    delegate: self,
                    catalog: dependencies.catalog
                )

                array.append(viewController)

                element = currentElement.parent
            }

            return array.reversed()
        }()
    }
}

extension ElementInspectorCoordinator: @MainActor UIViewControllerTransitionPresenterDelegate {
    @MainActor func animationController(forPresented presented: UIViewController,
                             presenting: UIViewController,
                             source: UIViewController) -> UIViewControllerAnimatedTransitioning?
    {
        guard transitionDelegate(for: presented) != nil else { return nil }

        switch presented {
        case is ElementInspectorNavigationController:
            slidingPanelAnimator.isPresenting = true
            return slidingPanelAnimator
        default:
            return nil
        }
    }

    @MainActor func animationController(forDismissed dismissed: UIViewController) -> UIViewControllerAnimatedTransitioning? {
        guard transitionDelegate(for: dismissed) != nil else { return nil }

        switch dismissed {
        case is ElementInspectorNavigationController:
            slidingPanelAnimator.isPresenting = false
            return slidingPanelAnimator
        default:
            return nil
        }
    }
}
