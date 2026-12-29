//  PooTools_Example
//
//  Created by 邓杰豪 on 10/13/24.
//  Copyright © 2024 crazypoo. All rights reserved.
//

import UIKit
#if SWIFT_PACKAGE
import PToolsDebugInspectorCore
import PToolsDebugInspectorRuntime
#endif

@MainActor
final class ViewHierarchyRoot {
    weak var parent: ViewHierarchyElementReference?

    lazy var children: [ViewHierarchyElementReference] = makeChildren()

    private func makeChildren() -> [ViewHierarchyElementReference] {
        #if SWIFT_PACKAGE
        if let runtimeSnapshot {
            // Runtime is the bounded source of truth.  The local Inspector
            // only adapts those already-collected IDs into its UIKit tree;
            // it never performs a second unbounded subview traversal.
            return makeChildren(from: runtimeSnapshot)
        }
        #endif
        return makeChildrenFromUIKit()
    }

    private func makeChildrenFromUIKit() -> [ViewHierarchyElementReference] {
        return windows
            .filter { !$0.isHidden }
            .sorted { $0.windowLevel < $1.windowLevel }
            .map { window -> ViewHierarchyElementReference in
            let windowReference = catalog.makeElement(from: window)
            windowReference.parent = self
            windowReference.isCollapsed = true

            guard let root = window.rootViewController else {
                return windowReference
            }

            let viewControllerReferences = allViewControllers(with: root).map {
                catalog.makeElement(from: $0)
            }

            Self.connect(viewControllers: viewControllerReferences, with: windowReference)

            return windowReference
        }
    }

    #if SWIFT_PACKAGE
    private func makeChildren(from snapshot: PTDebugInspectorSnapshot) -> [ViewHierarchyElementReference] {
        guard !snapshot.nodes.isEmpty, snapshot.isValid else { return [] }
        let runtime = PTDebugInspectorRuntime.shared
        var elements: [String: ViewHierarchyElement] = [:]
        elements.reserveCapacity(snapshot.nodes.count)

        for node in snapshot.nodes {
            guard let view = runtime.registry.view(for: node.id) else { continue }
            let element = ViewHierarchyElement(
                with: view,
                iconProvider: catalog.iconProvider,
                depth: node.depth,
                isCollapsed: true
            )
            // Prevent the adapter from recursively rediscovering UIKit
            // subviews. Children are linked solely from snapshot parent IDs.
            element.children = []
            elements[node.id] = element
        }

        var roots: [ViewHierarchyElement] = []
        for node in snapshot.nodes {
            guard let element = elements[node.id] else { continue }
            if let parentID = node.parentID, let parent = elements[parentID] {
                element.parent = parent
                parent.children.append(element)
            } else if node.parentID == nil {
                element.parent = self
                roots.append(element)
            }
        }

        return roots.compactMap { root in
            guard let window = root.underlyingView as? UIWindow,
                  let viewController = window.rootViewController else {
                return root as ViewHierarchyElementReference
            }
            let controllers = allViewControllers(with: viewController).map {
                catalog.makeElement(from: $0)
            }
            return Self.connect(viewControllers: controllers, with: root).first
        }
    }
    #endif

    var depth: Int = -1

    var isHidden: Bool = false

    var isCollapsed: Bool = true

    let latestSnapshotIdentifier: UUID = .init()

    let windows: [UIWindow]

    #if SWIFT_PACKAGE
    /// Local Inspector adapters and Studio now share this bounded collector
    /// snapshot and its registry identity graph.
    private(set) var runtimeSnapshot: PTDebugInspectorSnapshot?
    #endif

    private let catalog: ViewHierarchyElementCatalog

    private(set) lazy var bundleInfo: BundleInfo? = {
        guard
            let infoDictionary = Bundle.main.infoDictionary
        else {
            return nil
        }
        do {
            let data = try JSONSerialization.data(withJSONObject: infoDictionary, options: [])
            return try JSONDecoder().decode(BundleInfo.self, from: data)
        }
        catch {
            PTInspectorLogger.error(error)
            return nil
        }
    }()

    private let application: UIApplication

    init(
        _ application: UIApplication,
        catalog: ViewHierarchyElementCatalog
    ) {
        self.application = application
        windows = ViewHierarchy.shared.application === application
            ? ViewHierarchy.shared.windows
            : ViewHierarchy.windows(for: application)
        self.catalog = catalog
        #if SWIFT_PACKAGE
        runtimeSnapshot = nil
        if PTDebugInspectorRuntime.shared.isRunning {
            runtimeSnapshot = PTDebugInspectorRuntime.shared.snapshot()
        }
        #endif
    }

    @discardableResult
    private static func connect(
        viewControllers: [ViewHierarchyElementController],
        with window: ViewHierarchyElement
    ) -> [ViewHierarchyElementReference] {
        var viewHierarchy = [ViewHierarchyElementReference]()

        window.viewHierarchy.reversed().enumerated().forEach { _, element in
            viewHierarchy.insert(element, at: .zero)

            guard
                let viewController = viewControllers.first(where: { $0.underlyingView === element.underlyingView }),
                let element = element as? ViewHierarchyElement
            else {
                return
            }

            let depth = element.depth
            let parent = element.parent

            element.parent = viewController

            if let index = parent?.children.firstIndex(where: { $0 === element }) {
                parent?.children[index] = viewController
            }

            viewController.parent = parent
            viewController.rootElement = element
            viewController.children = [element]
            // must set depth as last step
            viewController.depth = depth

            viewHierarchy.insert(viewController, at: .zero)
        }
        return viewHierarchy
    }
}

extension ViewHierarchyRoot: @MainActor ViewHierarchyElementReference {
    var viewHierarchy: [ViewHierarchyElementReference] { children.flatMap(\.viewHierarchy) }

    var underlyingObject: NSObject? { application }

    var underlyingView: UIView? { windows.first(where: \.isKeyWindow) }

    var underlyingViewController: UIViewController? { windows.first(where: \.isKeyWindow)?.rootViewController }

    func hasChanges(inRelationTo identifier: UUID) -> Bool { false }

    var cachedIconImage: UIImage? { iconImage }

    var iconImage: UIImage? {
        guard
            let iconName = bundleInfo?.icons?.primaryIcon.files.last,
            let appIcon = UIImage(named: iconName),
            let appIconTemplate = UIImage.icon("app-icon-template")
        else {
            return .applicationIcon
        }

        return appIcon.maskImage(with: appIconTemplate)
    }

    var canHostContextMenuInteraction: Bool { false }

    var objectIdentifier: ObjectIdentifier { ObjectIdentifier(application) }

    var canHostInspectorView: Bool { false }

    var isInternalView: Bool { false }

    var isSystemContainer: Bool { false }

    var className: String { application._className }

    var classNameWithoutQualifiers: String { className }

    var elementName: String {
        bundleInfo?.displayName ?? bundleInfo?.executableName ?? className
    }

    var displayName: String { elementName }

    var canPresentOnTop: Bool { false }

    var isUserInteractionEnabled: Bool { false }

    // English: The inspector root follows the inspected window, including secondary scenes.
    // Español: La raíz del inspector sigue la ventana inspeccionada, incluidas las escenas secundarias.
    // 中文：Inspector 根节点跟随被检查 Window，支持多 Scene 和非主显示器。
    var frame: CGRect {
        windows.first(where: \.isKeyWindow)?.bounds ?? windows.first?.bounds ?? .zero
    }

    var accessibilityIdentifier: String? { nil }

    var issues: [ViewHierarchyIssue] { [] }

    var constraintElements: [LayoutConstraintElement] { [] }

    var shortElementDescription: String {
        guard
            let bundleInfo = bundleInfo,
            let identifier = bundleInfo.identifier,
            let minimumOSVersion = bundleInfo.minimumOSVersion
        else {
            return String()
        }

        return [
            className,
            "Identifier: \(identifier)",
            "Version: \(bundleInfo.version) (\(bundleInfo.build))",
            {
                switch bundleInfo.interfaceStyle {
                case .light:
                    return "Appearance: Light"
                case .dark:
                    return "Appearance: Dark"
                default:
                    return "Appearance: Dark and Light"
                }
            }(),
            "Requirement: iOS \(minimumOSVersion)+"
        ]
        .joined(separator: .newLine)
    }

    var elementDescription: String { shortElementDescription }

    var overrideViewHierarchyInterfaceStyle: ViewHierarchyInterfaceStyle { .unspecified }

    var traitCollection: UITraitCollection { UITraitCollection() }

    private func allViewControllers(with rootViewController: UIViewController?) -> [UIViewController] {
        guard let rootViewController = rootViewController else { return [] }

        let viewControllers = [rootViewController] + rootViewController.allChildren + rootViewController.allPresentedViewControllers

        return viewControllers
            .flatMap { [$0] + $0.allChildren }
    }
}
