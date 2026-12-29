//
//  UIView+PTEX.swift
//  PooTools_Example
//
//  Created by 邓杰豪 on 10/13/24.
//  Copyright © 2024 crazypoo. All rights reserved.
//

import UIKit
import SnapKit
#if SWIFT_PACKAGE
import PToolsDebugInspectorCore
import PToolsUIFoundation
#endif

extension UIView {
    convenience init(_ options: Option...) {
        self.init(options)
    }
    
    convenience init(_ options: Options) {
        self.init(frame: .zero)
        apply(viewOptions: options)
    }
    
    convenience init(_ layoutCompressionOptions: LayoutCompressionOption...) {
        self.init(layoutCompressionOptions)
    }
    
    convenience init(_ layoutCompressionOptions: LayoutCompressionOptions) {
        self.init(frame: .zero)
        apply(layoutCompressionOptions: layoutCompressionOptions)
    }
    
    convenience init(_ layerOptions: CALayer.Option...) {
        self.init(layerOptions)
    }
    
    convenience init(_ layerOptions: CALayer.Options) {
        self.init(frame: .zero)
        layer.apply(layerOptions: layerOptions)
    }
}

extension UIView {
    /// Applies the layout compression options to the view instance.
    /// - Parameter layoutCompressionOptions: The view layout compresison options.
    func apply(layoutCompressionOptions: LayoutCompressionOption...) {
        apply(layoutCompressionOptions: layoutCompressionOptions)
    }
    
    /// Applies the layout compression options to the view instance.
    /// - Parameter layoutCompressionOptions: The view layout compresison options.
    func apply(layoutCompressionOptions: LayoutCompressionOptions) {
        layoutCompressionOptions.forEach { option in
            switch option {
            case let .compressionResistance(priority, for: axis):
                setContentCompressionResistancePriority(priority, for: axis)
                
            case let .huggingPriority(priority, for: axis):
                setContentHuggingPriority(priority, for: axis)
            }
        }
    }
    
    typealias LayoutCompressionOptions = [LayoutCompressionOption]
    
    /// Describes the view's layout compression and hugging priorities.
    enum LayoutCompressionOption: Equatable {
        /// The priority with which a view resists being made smaller than its intrinsic width or height.
        case compressionResistance(UILayoutPriority, for: NSLayoutConstraint.Axis)
        
        /// The priority with which a view resists being made larger than its intrinsic width or height.
        case huggingPriority(UILayoutPriority, for: NSLayoutConstraint.Axis)
    }
}

extension UIView {
    /// Applies the appearance options to the view instance.
    /// - Parameter viewOptions: The view appearance options.
    func apply(viewOptions: Option...) {
        apply(viewOptions: viewOptions)
    }
    
    /// Applies the appearance options to the view instance.
    /// - Parameter viewOptions: The view appearance options.
    func apply(viewOptions: Options) {
        viewOptions.forEach { option in
            switch option {
            case let .backgroundColor(backgroundColor):
                self.backgroundColor = backgroundColor
                
            case let .contentMode(contentMode):
                self.contentMode = contentMode
                
            case let .clipsToBounds(clipsToBounds):
                self.clipsToBounds = clipsToBounds
                
            case let .isHidden(isHidden):
                self.isHidden = isHidden
                
            case let .tintColor(tintColor):
                self.tintColor = tintColor
                
            case let .alpha(alpha):
                self.alpha = alpha.isFinite ? min(1, max(0, alpha)) : 0
                
            case let .isUserInteractionEnabled(isUserInteractionEnabled):
                self.isUserInteractionEnabled = isUserInteractionEnabled
                
            case let .layoutCompression(layoutCompressionOptions):
                self.apply(layoutCompressionOptions: layoutCompressionOptions)
                
            case let .layerOptions(layerOptions):
                layer.apply(layerOptions: layerOptions)
            
            case let .frame(frame):
                self.frame = ptInspectorFiniteRect(frame, fallback: self.frame)
                
            case let .bounds(bounds):
                self.bounds = ptInspectorFiniteRect(bounds, fallback: self.bounds)
                
            case let .center(center):
                self.center = ptInspectorFinitePoint(center, fallback: self.center)
                
            case let .transform(transform):
                self.transform = transform
                
            case let .directionalLayoutMargins(directionalLayoutMargins):
                self.directionalLayoutMargins = ptInspectorFiniteInsets(directionalLayoutMargins,
                                                                         fallback: self.directionalLayoutMargins)
                
            case let .preservesSuperviewLayoutMargins(preservesSuperviewLayoutMargins):
                self.preservesSuperviewLayoutMargins = preservesSuperviewLayoutMargins
                
            case let .insetsLayoutMarginsFromSafeArea(insetsLayoutMarginsFromSafeArea):
                self.insetsLayoutMarginsFromSafeArea = insetsLayoutMarginsFromSafeArea
                
            case let .tintAdjustmentMode(tintAdjustmentMode):
                self.tintAdjustmentMode = tintAdjustmentMode
                
            case let .mask(mask):
                self.mask = mask
                
            case let .tag(tag):
                self.tag = tag
                
            case let .semanticContentAttribute(semanticContentAttribute):
                self.semanticContentAttribute = semanticContentAttribute
                
            case let .isOpaque(isOpaque):
                self.isOpaque = isOpaque
                
            case let .translatesAutoresizingMaskIntoConstraints(translatesAutoresizingMaskIntoConstraints):
                self.translatesAutoresizingMaskIntoConstraints = translatesAutoresizingMaskIntoConstraints
                
            case let .accessibilityIdentifier(accessibilityIdentifier):
                self.accessibilityIdentifier = accessibilityIdentifier
            
            case let .focusGroupIdentifier(focusGroupIdentifier):
                self.focusGroupIdentifier = focusGroupIdentifier            
            }
        }
    }
    
    typealias Options = [Option]
    
    /// An object that defines the appearance of a view.
    enum Option {
        /// The frame rectangle, which describes the view’s location and size in its superview’s coordinate system.
        case frame(CGRect)
        
        /// The bounds rectangle, which describes the view’s location and size in its own coordinate system.
        case bounds(CGRect)
        
        /// The center point of the view's frame rectangle.
        case center(CGPoint)
        
        /// Specifies the transform applied to the view, relative to the center of its bounds.
        case transform(CGAffineTransform)
        
        /// The default spacing to use when laying out content in a view, taking into account the current language direction.
        case directionalLayoutMargins(NSDirectionalEdgeInsets)
        
        /// A Boolean value indicating whether the current view also respects the margins of its superview.
        case preservesSuperviewLayoutMargins(Bool)
        
        /// A Boolean value indicating whether the view's layout margins are updated automatically to reflect the safe area.
        case insetsLayoutMarginsFromSafeArea(Bool)
        
        /// The view’s background color.
        case backgroundColor(UIColor?)
        
        /// A flag used to determine how a view lays out its content when its bounds change.
        case contentMode(ContentMode)
        
        /// A Boolean value that determines whether subviews are confined to the bounds of the view.
        case clipsToBounds(Bool)
        
        /// A Boolean value that determines whether the view is hidden.
        case isHidden(Bool)
        
        /// A Boolean value that determines whether the view is opaque.
        case isOpaque(Bool)
        
        /// The view's tint color.
        case tintColor(UIColor)
        
        /// A Boolean value that determines whether the view’s autoresizing mask is translated into Auto Layout constraints.
        case translatesAutoresizingMaskIntoConstraints(Bool)
        
        /// The first non-default tint adjustment mode value in the view’s hierarchy, ascending from and starting with the view itself.
        case tintAdjustmentMode(UIView.TintAdjustmentMode)
        
        /// An optional view whose alpha channel is used to mask a view’s content.
        case mask(UIView?)
        
        /// The view’s alpha value.
        case alpha(CGFloat)
        
        /// An integer that you can use to identify view objects in your application.
        case tag(Int)
        
        /// A string that identifies the element.
        case accessibilityIdentifier(String?)
        
        /// A semantic description of the view’s contents, used to determine whether the view should be flipped when switching between left-to-right and right-to-left layouts.
        case semanticContentAttribute(UISemanticContentAttribute)
        
        /// The identifier of the focus group that this view belongs to. If this is nil, subviews inherit their superview's focus group.
        case focusGroupIdentifier(String?)
        
        /// A Boolean value that determines whether user events are ignored and removed from the event queue.
        case isUserInteractionEnabled(Bool)
        
        /// Describes the view's layout compression and hugging priorities.
        case layoutCompression(LayoutCompressionOptions)
        
        /// Describes the layer's appearance.
        case layerOptions(CALayer.Options)
        
        // MARK: - Convenience
        
        /// The priority with which a view resists being made smaller than its intrinsic width or height.
        static func compressionResistance(_ priority: UILayoutPriority, for axis: NSLayoutConstraint.Axis) -> Self {
            .layoutCompression(.compressionResistance(priority, for: axis))
        }
        
        /// The priority with which a view resists being made larger than its intrinsic width or height.
        static func huggingPriority(_ priority: UILayoutPriority, for axis: NSLayoutConstraint.Axis) -> Self {
            .layoutCompression(.huggingPriority(priority, for: axis))
        }
        
        /// Describes the layer's appearance.
        static func layerOptions(_ layerOptions: CALayer.Option...) -> Self {
            .layerOptions(layerOptions)
        }
        
        /// Describes the view's layout compression and hugging priorities.
        static func layoutCompression(_ options: LayoutCompressionOption...) -> Self {
            .layoutCompression(options)
        }
        
        /// The default spacing to use when laying out content in a view, taking into account the current language direction.
        static func directionalLayoutMargins(top: CGFloat = .zero, leading: CGFloat = .zero, bottom: CGFloat = .zero, trailing: CGFloat = .zero) -> Self {
            .directionalLayoutMargins(NSDirectionalEdgeInsets(top: top, leading: leading, bottom: bottom, trailing: trailing))
        }
        
        /// The default spacing to use when laying out content in a view, taking into account the current language direction.
        static func directionalLayoutMargins(horizontal: CGFloat = .zero, vertical: CGFloat = .zero) -> Self {
            .directionalLayoutMargins(top: vertical, leading: horizontal, bottom: vertical, trailing: horizontal)
        }
        
        /// The default spacing to use when laying out content in a view, taking into account the current language direction.
        static func directionalLayoutMargins<T: RawRepresentable>(top: T? = nil, leading: T? = nil, bottom: T? = nil, trailing: T? = nil) -> Self where T.RawValue == CGFloat {
            .directionalLayoutMargins(top: top?.rawValue ?? .zero, leading: leading?.rawValue ?? .zero, bottom: bottom?.rawValue ?? .zero, trailing: trailing?.rawValue ?? .zero)
        }
        
        /// The default spacing to use when laying out content in a view, taking into account the current language direction.
        static func directionalLayoutMargins<T: RawRepresentable>(horizontal: T? = nil, vertical: T? = nil) -> Self where T.RawValue == CGFloat {
            .directionalLayoutMargins(top: vertical?.rawValue ?? .zero, leading: horizontal?.rawValue ?? .zero, bottom: vertical?.rawValue ?? .zero, trailing: horizontal?.rawValue ?? .zero)
        }
    }
}

extension UIView {
    
    /// Animate changes to one or more views using the keyboard animation's duration and animation curve.
    ///
    /// - Parameters:
    ///   - notification: A notification containing keyboard animation information, others will be ignored.
    ///   - animations: The specified animation block to the animator. The duration, final frame, and animation curve are provided inside.
    ///   - completion: An optional block to execute when the animations finish. This block takes the parameter `finalPosition`, which describes the position where the animations stopped. Use this value to specify whether the animations stopped at their starting point, their end point, or their current position.
    @MainActor
    static func animate(withKeyboardNotification notification: Notification,
                        animations: @escaping (KeyboardAnimationInfo) -> Void,
                        completion: KeyboardCompletion? = nil) {
        guard let snapshot = PTKeyboardAnimationSnapshot(notification: notification) else { return }
        let keyboardAnimationInfo = KeyboardAnimationInfo(
            duration: snapshot.duration,
            keyboardFrame: snapshot.keyboardFrame,
            curve: snapshot.curve
        )
        PTKeyboardAnimationDriver.animate(
            duration: keyboardAnimationInfo.duration,
            curve: keyboardAnimationInfo.curve,
            animations: { animations(keyboardAnimationInfo) },
            completion: completion
        )
    }
}

extension UIView.AutoresizingMask: CustomStringConvertible {
    var name: String {
        switch self {
        case .flexibleWidth:
            return "Width"
        case .flexibleLeftMargin:
            return "Left Margin"
        case .flexibleWidth:
            return "Width"
        case .flexibleRightMargin:
            return "Right Margin"
        case .flexibleTopMargin:
            return "Top Margin"
        case .flexibleHeight:
            return "Height"
        case .flexibleBottomMargin:
            return "Bottom Margin"
        default:
            return String(describing: rawValue)
        }
    }

    var description: String {
        var strings = [String]()

        for mask in InspectorUIKitOptionCatalog.autoresizingMasks where contains(mask) {
            strings.append(mask.name)
        }

        return "Flexible \(strings.joined(separator: ", "))"
    }
}

extension UIView.ContentMode: CustomStringConvertible {
    var description: String {
        switch self {
        case .scaleToFill:
            return "Scale To Fill"

        case .scaleAspectFit:
            return "Scale Aspect Fit"

        case .scaleAspectFill:
            return "Scale Aspect Fill"

        case .redraw:
            return "Redraw"

        case .center:
            return "Center"

        case .top:
            return "Top"

        case .bottom:
            return "Bottom"

        case .left:
            return "Left"

        case .right:
            return "Right"

        case .topLeft:
            return "Top Left"

        case .topRight:
            return "Top Right"

        case .bottomLeft:
            return "Bottom Left"

        case .bottomRight:
            return "Bottom Right"

        @unknown default:
            return "\(self) (unsupported)"
        }
    }
}

enum ViewInstallationPosition {
    case inFront, behind
}

enum ViewBinding {
    case centerX

    case centerXY

    case centerY

    case spacing(
        top: CGFloat? = nil,
        leading: CGFloat? = nil,
        bottom: CGFloat? = nil,
        trailing: CGFloat? = nil
    )

    case autoResizingMask(UIView.AutoresizingMask)

    static let autoResizingMask = ViewBinding.autoResizingMask([.flexibleWidth, .flexibleHeight])

    static func spacing(all: CGFloat) -> ViewBinding {
        .spacing(top: all, leading: all, bottom: all, trailing: all)
    }

    static func spacing(horizontal: CGFloat, vertical: CGFloat) -> ViewBinding {
        .spacing(top: vertical, leading: horizontal, bottom: vertical, trailing: horizontal)
    }

    static func spacing(_ edgeInsets: UIEdgeInsets) -> ViewBinding {
        .spacing(top: edgeInsets.top, leading: edgeInsets.left, bottom: edgeInsets.bottom, trailing: edgeInsets.right)
    }

    static func spacing(_ directionalEdgeInsets: NSDirectionalEdgeInsets) -> ViewBinding {
        .spacing(top: directionalEdgeInsets.top, leading: directionalEdgeInsets.leading, bottom: directionalEdgeInsets.bottom, trailing: directionalEdgeInsets.trailing)
    }
}

extension UIView {
    func wrappedInside<View: UIView>(_ type: View.Type) -> View {
        let view = type.init(frame: .zero)
        view.installView(self, priority: .required)

        return view
    }

    var allSubviews: [UIView] {
        subviews.reversed().flatMap { [$0] + $0.allSubviews }
    }

    var inspectableSubviews: [UIView] {
        subviews.filter { $0 is NonInspectableView == false }
    }

    var allInspectableSubviews: [UIView] {
        inspectableSubviews.reversed().flatMap { [$0] + $0.allInspectableSubviews }
    }

    func installView(
        _ view: UIView,
        _ viewBinding: ViewBinding = .spacing(all: .zero),
        position: ViewInstallationPosition = .inFront,
        priority: UILayoutPriority = .defaultHigh
    ) {
        switch position {
        case .inFront:
            addSubview(view)

        case .behind:
            insertSubview(view, at: .zero)
        }

        switch viewBinding {
        case let .autoResizingMask(mask):
            view.autoresizingMask = mask

        case .centerX,
             .centerY,
             .centerXY,
             .spacing:
            view.snp.makeConstraints { make in
                switch viewBinding {
                case .centerX:
                    make.centerX.equalToSuperview().priority(priority)

                case .centerY:
                    make.centerY.equalToSuperview().priority(priority)

                case .centerXY:
                    make.center.equalToSuperview().priority(priority)

                case let .spacing(top, leading, bottom, trailing):
                    if let top {
                        make.top.equalToSuperview().offset(top).priority(priority)
                    }
                    if let leading {
                        make.leading.equalToSuperview().offset(leading).priority(priority)
                    }
                    if let bottom {
                        make.bottom.equalToSuperview().offset(-bottom).priority(priority)
                    }
                    if let trailing {
                        make.trailing.equalToSuperview().offset(-trailing).priority(priority)
                    }

                case .autoResizingMask:
                    break
                }
            }
        }
    }

    /**
     A Boolean value that determines whether the view is hidden and works around a [UIStackView bug](http://www.openradar.me/25087688) affecting iOS 9.2+.
     */
    var isSafelyHidden: Bool {
        get {
            isHidden
        }
        set {
            isHidden = false
            isHidden = newValue
        }
    }
}

extension UIView {
    var _highlightView: InspectorHighlightView? {
        subviews.compactMap { $0 as? InspectorHighlightView }.first
    }

    var _layerView: LayerView? {
        subviews.compactMap { $0 as? LayerView }.first
    }
}

extension UIView {
    func maskFromTop(margin: CGFloat) {
        layer.mask = visibilityMaskWithLocation(location: margin / frame.size.height)
        layer.masksToBounds = true
    }

    func visibilityMaskWithLocation(location: CGFloat) -> CAGradientLayer {
        let mask = CAGradientLayer()
        mask.frame = bounds
        mask.locations = [
            NSNumber(value: Float(location)),
            NSNumber(value: Float(location))
        ]
        mask.colors = [
            UIColor(white: 1, alpha: 0).cgColor,
            UIColor(white: 1, alpha: 1).cgColor
        ]

        return mask
    }
}

extension UIView {
    func enableRasterization(maxScale: CGFloat = 2) {
        layer.rasterizationScale = max(maxScale, window?.screen.scale ?? maxScale)
        layer.shouldRasterize = true
    }

    func snapshot(afterScreenUpdates: Bool, with size: CGSize? = nil) -> UIImage {
        let requestedSize = size ?? bounds.size
        let displayScale = window?.windowScene?.screen.scale ?? 1
#if SWIFT_PACKAGE
        guard let pixelBudget = PTDebugInspectorPixelBudget.fitting(
            width: Double(requestedSize.width),
            height: Double(requestedSize.height),
            scale: Double(displayScale)
        ) else { return UIImage() }
        let renderSize = CGSize(width: pixelBudget.pointWidth,
                                height: pixelBudget.pointHeight)
#else
        guard requestedSize.width.isFinite,
              requestedSize.height.isFinite,
              requestedSize.width > 0,
              requestedSize.height > 0,
              requestedSize.width <= 4096,
              requestedSize.height <= 4096,
              requestedSize.width * requestedSize.height <= 16_777_216 else {
            return UIImage()
        }
        let renderSize = requestedSize
#endif
        let format = UIGraphicsImageRendererFormat()
        format.scale = displayScale
        let renderer = UIGraphicsImageRenderer(size: renderSize, format: format)

        let image = renderer.image { context in
            let drawn = drawHierarchy(in: CGRect(origin: .zero, size: renderSize), afterScreenUpdates: afterScreenUpdates)
            if !drawn {
                layer.render(in: context.cgContext)
            }
        }

        return image
    }
}

extension UIView {
    // MARK: - Did Move To didMoveToWindow

    @MainActor
    private static let performSwizzling: Void = {
        PTInspectorMethodSwizzler.exchange(
            UIView.self,
            original: #selector(UIView.didMoveToWindow),
            swizzled: #selector(UIView.swizzled_didMoveToWindow)
        )
    }()
    
    @MainActor
    @objc func swizzled_didMoveToWindow() {
        swizzled_didMoveToWindow()

        // The process-wide hook is intentionally never undone: reversing a
        // UIKit swizzle can race another feature that registered after us.
        // It is nevertheless session-gated so a stopped Inspector cannot
        // attach interactions to application views.
        guard Inspector.sharedInstance.state == .started else { return }
        if window == nil {
            Inspector.sharedInstance.contextMenuPresenter?.removeInteraction(from: self)
        }
        else {
            Inspector.sharedInstance.contextMenuPresenter?.addInteraction(to: self)
        }
    }

    @MainActor
    static func startSwizzling() {
        _ = performSwizzling
    }
}

/// Inspector-local method exchange. The Inspector target is a standalone SPM
/// product and intentionally does not depend on PTools' legacy global
/// `Swizzle` builder or its `<->` operator.
private enum PTInspectorMethodSwizzler {
    static func exchange(_ type: AnyClass, original: Selector, swizzled: Selector) {
        guard
            let originalMethod = class_getInstanceMethod(type, original),
            let swizzledMethod = class_getInstanceMethod(type, swizzled)
        else {
            return
        }

        method_exchangeImplementations(originalMethod, swizzledMethod)
    }
}

extension UIView: @MainActor ViewHierarchyElementRepresentable {
    var depth: Int {
        allParents.count
    }

    var parent: UIView? {
        superview
    }

    var isContainer: Bool { !children.isEmpty }

    var allParents: [UIView] {
        allSuperviews
            .filter { $0 is InternalViewProtocol == false }
    }

    var allSuperviews: [UIView] {
        var superviews = [UIView]()
        if let superview = superview {
            superviews.append(superview)
            superviews.append(contentsOf: superview.allSuperviews)
        }
        return superviews
    }

    var children: [UIView] {
        subviews.filter { $0 is InternalViewProtocol == false }
    }

    var allChildren: [UIView] {
        children.reversed().flatMap { [$0] + $0.allChildren }
    }

    var overrideViewHierarchyInterfaceStyle: ViewHierarchyInterfaceStyle {
        .init(rawValue: overrideUserInterfaceStyle) ?? .unspecified
    }

    var isInternalView: Bool {
        _isInternalView
    }

    var isSystemContainer: Bool {
        _isSystemContainer
    }

    var className: String {
        _className
    }

    var classNameWithoutQualifiers: String {
        _classNameWithoutQualifiers
    }

    var objectIdentifier: ObjectIdentifier {
        ObjectIdentifier(self)
    }

    var isAssociatedToWindow: Bool {
        window != nil || self is UIWindow
    }

    var issues: [ViewHierarchyIssue] { ViewHierarchyIssue.issues(for: self) }

    var constraintElements: [LayoutConstraintElement] {
        constraints
            .compactMap { LayoutConstraintElement(with: $0, in: self) }
            .uniqueValues()
    }

    var canPresentOnTop: Bool {
        switch self {
        case is UITextView:
            return true

        case is UIScrollView:
            return false

        default:
            return true
        }
    }

    var canHostContextMenuInteraction: Bool {
        canHostInspectorView &&
            self is UIWindow == false &&
            _className != "UITransitionView" &&
            _className != "UIDropShadowView" &&
            _className != "_UIModernBarButton"
    }

    var canHostInspectorView: Bool {
        let className = _className
        let superViewClassName = superview?._className ?? ""

        guard
            className != "UIRemoteKeyboardWindow",
            className != "UITextEffectsWindow",
            className != "UIEditingOverlayGestureView",
            className != "UIInputSetContainerView",

            // Avoid breaking UINavigationController large title.
            superViewClassName != "UIViewControllerWrapperView",

            // Adding subviews directly to a UIVisualEffectView throws runtime exception.
            self is UIVisualEffectView == false,

            // Adding subviews to UIPageViewController containers throws runtime exception.
            className != "_UIPageViewControllerContentView",
            subviews.map(\._className).contains("_UIPageViewControllerContentView") == false,
            className != "_UIQueuingScrollView",
            superViewClassName != "_UIQueuingScrollView",

            // Avoid breaking UIButton layout.
            superview is UIButton == false,

            // Avoid breaking UITableView self sizing cells.
            className != "UITableViewCellContentView",

            // Skip non inspectable views
            self is NonInspectableView == false,
            superview is NonInspectableView == false,

            // Skip custom classes
            Inspector.sharedInstance.configuration.nonInspectableClassNames.contains(className) == false,
            Inspector.sharedInstance.configuration.nonInspectableClassNames.contains(superViewClassName) == false
        else {
            return false
        }
        return true
    }

    var elementName: String {
        accessibilityIdentifier?.trimmed ?? _classNameWithoutQualifiers
    }

    var displayName: String {
        let prettyName = accessibilityIdentifier?.trimmed ?? _prettyClassNameWithoutQualifiers

        guard
            let textElement = self as? TextElement,
            let textContent = textElement.content?.replacingOccurrences(of: "\n", with: "\\n")
        else {
            return prettyName
        }

        let limit = 20

        let formattedText: String = {
            guard textContent.count > limit else { return textContent }
            return textContent
                .prefix(limit)
                .appending("…")
        }()

        return "\(prettyName) - \"\(formattedText)\""
    }

    var shortElementDescription: String { [
        _className,
        subviewsDescription,
        frameDescription
    ]
    .compactMap { $0 }
    .joined(separator: .newLine)
    }

    var elementDescription: String {
        let fullDescription = [
            accessibilityIdentifier?.string(prepending: "Accessibility ID: \"", appending: "\""),
            shortElementDescription,
            constraintsDescription,
            issuesDescription?.string(prepending: .newLine)
        ]
        .compactMap { $0 }
        .joined(separator: .newLine)

        guard let accessibilityDescription = accessibilityLabel?.trimmed else {
            return fullDescription
        }
        return "\"\(accessibilityDescription)\"\n\n\(fullDescription)"
    }
}

private extension UIView {
    var subviewsDescription: String? {
        let childrenCount = children.count
        let allChildrenCount = allChildren.count

        let description = childrenCount == 1 ? children.first?._className.string(prepending: "Subview:") : "Subviews: \(childrenCount)"

        guard let description = description else { return .none }

        guard allChildrenCount > childrenCount else {
            return description
        }

        return "\(description) (\(allChildrenCount) Total)"
    }

    private static let frameFormatter = NumberFormatter().then {
        $0.numberStyle = .decimal
        $0.maximumFractionDigits = 1
    }

    var frameDescription: String? {
        ["Origin: (\(Self.frameFormatter.string(from: frame.origin.x)!), \(Self.frameFormatter.string(from: frame.origin.y)!))",
         "Size: \(Self.frameFormatter.string(from: frame.size.width)!) x \(Self.frameFormatter.string(from: frame.size.height)!)"]
            .joined(separator: "  –  ")
    }

    var issuesDescription: String? {
        guard !issues.isEmpty else { return nil }

        if issues.count == 1, let issue = issues.first {
            return "⚠️ \(issue.description)"
        }

        return issues.reduce(into: "") { multipleIssuesDescription, issue in
            if multipleIssuesDescription?.isEmpty == true {
                multipleIssuesDescription = "⚠️ \(issues.count) Issues"
            }
            else {
                multipleIssuesDescription?.append(.newLine)
                multipleIssuesDescription?.append("• \(issue.description)")
            }
        }
    }

    var constraintsDescription: String? {
        guard constraintElements.count > .zero else { return .none }
        return "Constraints: \(constraintElements.count)"
    }
}

extension NSObject {
    var _isInternalView: Bool {
        _className.starts(with: "_")
    }

    @MainActor var _isSystemContainer: Bool {
        let className = _classNameWithoutQualifiers

        for systemContainer in Inspector.sharedInstance.configuration.knownSystemContainers {
            if className == systemContainer || className.starts(with: "_UI") {
                return true
            }
        }

        return false
    }

    var _className: String {
        String(describing: classForCoder)
    }

    var _prettyClassNameWithoutQualifiers: String {
        _classNameWithoutQualifiers
            .replacingOccurrences(of: "_", with: "")
            .camelCaseToWords()
            .replacingOccurrences(of: " Kit ", with: "Kit ")
            .removingRegexMatches(pattern: "[A-Z]{2} ", options: .anchored)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var _superclassName: String? {
        guard let superclass = superclass else { return nil }
        return String(describing: superclass)
    }

    var _classNameWithoutQualifiers: String {
        guard let nameWithoutQualifiers = _className.split(separator: "<").first else {
            return _className
        }

        return String(nameWithoutQualifiers)
    }
}

private func ptInspectorFinitePoint(_ value: CGPoint, fallback: CGPoint) -> CGPoint {
    guard value.x.isFinite, value.y.isFinite else { return fallback }
    return CGPoint(x: min(1_000_000, max(-1_000_000, value.x)),
                   y: min(1_000_000, max(-1_000_000, value.y)))
}

private func ptInspectorFiniteRect(_ value: CGRect, fallback: CGRect) -> CGRect {
    guard value.origin.x.isFinite,
          value.origin.y.isFinite,
          value.size.width.isFinite,
          value.size.height.isFinite
    else {
        return fallback
    }

    return CGRect(
        x: min(1_000_000, max(-1_000_000, value.origin.x)),
        y: min(1_000_000, max(-1_000_000, value.origin.y)),
        width: min(1_000_000, max(0, value.size.width)),
        height: min(1_000_000, max(0, value.size.height))
    )
}

private func ptInspectorFiniteInsets(_ value: NSDirectionalEdgeInsets,
                                     fallback: NSDirectionalEdgeInsets) -> NSDirectionalEdgeInsets {
    guard value.top.isFinite,
          value.leading.isFinite,
          value.bottom.isFinite,
          value.trailing.isFinite
    else {
        return fallback
    }

    return NSDirectionalEdgeInsets(
        top: min(1_000_000, max(0, value.top)),
        leading: min(1_000_000, max(0, value.leading)),
        bottom: min(1_000_000, max(0, value.bottom)),
        trailing: min(1_000_000, max(0, value.trailing))
    )
}
