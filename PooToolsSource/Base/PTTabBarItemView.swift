//
//  PTTabBarItemView.swift
//  PooTools
//
//  English: Isolate one tab item from the tab-bar container.
//  Español: Aísla un elemento de pestaña del contenedor de la barra.
//  中文：将单个标签栏项目从标签栏容器中独立出来。
//

import UIKit
import Lottie
import SnapKit
#if canImport(PToolsCore)
import PToolsCore
#endif
#if canImport(PToolsSymbols)
import PToolsSymbols
#endif

@MainActor
final public class PTTabBarItemView: UIControl {
    
    private let titleLabel = UILabel()
    private let contentContainerView = UIView()
    private let dragPreviewSurface = UIView()
    private var isSelectionDragPreview = false
    private var selectionPreview: Bool?
    private let contentStackView = UIStackView()
    private var content: PTTabBarItemContent
    private var appearance: PTTabBarAppearance
    private var selectionAnimationConfiguration: PTTabBarSelectionAnimationConfiguration
    private let itemAnimationOverride: PTTabBarItemAnimationStyle?
    private let contentInsetsOverride: UIEdgeInsets?
    private let contentOffsetOverride: UIOffset?
    private var lastContentLayoutBounds: CGSize = .zero
    private var lastResolvedContentInsets: UIEdgeInsets = .zero
    private var lastResolvedContentOffset: UIOffset = .zero
    private var lastResolvedContentSize: CGSize = .zero
    private var installedGroupConstraints = false
    private var mediaSizeConstraints: [NSLayoutConstraint] = []
    private var titleWidthConstraint: NSLayoutConstraint?
    private var titleHeightConstraint: NSLayoutConstraint?
    private var groupCenterX: NSLayoutConstraint?
    private var groupCenterY: NSLayoutConstraint?
    private var groupTop: NSLayoutConstraint?
    private var groupBottom: NSLayoutConstraint?
    private var currentAdaptiveAxis: PTAdaptiveBarAxis = .horizontalClassic
    private var presentationIconTitlePolicy: PTTabBarIconTitlePolicy = .normalVertical
    private var presentationPolicyActive = false
    private var presentationProgress: CGFloat = 1
    private var presentationSelectionOverride: Bool?
        
    public class func itemImageSize() -> CGFloat {
        let appearance = PTTabBarAppearance.legacyDefault
        // Preserve the legacy public estimate; live instances use their measured slot.
        let gap = appearance.layout.tab26Mode && deviceInfo.isFaceIDCapable
            ? appearance.layout.tab26BottomSpacing : 0
        let barHeight = appearance.layout.tab26Mode ? CGFloat.kTabbarHeight_Total : CGFloat.kTabbarHeight
        return PTTabBarLayoutEngine.itemImageSize(barHeight: barHeight,
                                                  safeAreaHeight: gap,
                                                  titleHeight: appearance.selectedFont.pointSize + 2,
                                                  appearance: appearance.layout)
    }

    // English: New instances calculate their icon size from the captured appearance snapshot.
    // Español: Las nuevas instancias calculan el tamaño del icono desde la instantánea capturada.
    // 中文：新实例使用捕获的外观快照计算图标尺寸。
    func itemImageSize() -> CGFloat {
        let layout = appearance.layout
        // Keep the configured preferred size in roomy slots; only fit it downward
        // after signed insets have been applied. This also preserves standalone item callers.
        var host = superview
        var surfaceHeight: CGFloat = 49
        while let view = host {
            if let bar = view as? PTTabBarView {
                if layout.tab26Mode, bar.adaptiveAxis == .horizontalClassic {
                    surfaceHeight = bar.horizontalMetrics.surfaceHeight
                }
                break
            }
            host = view.superview
        }
        return PTTabBarLayoutEngine.itemImageSize(barHeight: surfaceHeight,
                                                  safeAreaHeight: 0,
                                                  titleHeight: appearance.selectedFont.pointSize + 2,
                                                  appearance: layout)
    }

    // English: Expose the real title label to the TabBar without exposing its storage publicly.
    // Español: Expone la etiqueta real al TabBar sin hacer pública su propiedad interna.
    // 中文：向 TabBar 暴露真实标题 Label，但不公开内部存储。
    var titleLabelForLayout: UILabel? {
        titleLabel.superview == contentStackView ? titleLabel : nil
    }

    // English: Vertical rails keep the title available to accessibility while showing the icon as the compact visual.
    // Español: Las rails verticales conservan el título para accesibilidad y muestran el icono como visual compacto.
    // 中文：垂直 Rail 保留标题供无障碍使用，视觉上只突出图标。
    func setAdaptiveAxis(_ axis: PTAdaptiveBarAxis) {
        guard currentAdaptiveAxis != axis else { return }
        currentAdaptiveAxis = axis
        updateAdaptiveTitleAndSpacing()
        accessibilityLabel = titleLabel.text
        setNeedsLayout()
    }

    // English: Apply visibility/orientation policy to existing views only.
    // Español: Aplica la política a las vistas existentes sin reconstruirlas.
    // 中文：只对现有视图应用可见性/方向策略，不重建媒体和标题。
    func applyPresentationPolicy(_ policy: PTTabBarIconTitlePolicy,
                                 progress: CGFloat,
                                 isActive: Bool,
                                 visualSelected: Bool? = nil) {
        let resolvedProgress = progress.isFinite ? min(1, max(0, progress)) : 0
        if presentationIconTitlePolicy == policy,
           presentationProgress == resolvedProgress,
           presentationPolicyActive == isActive,
           presentationSelectionOverride == visualSelected {
            return
        }
        presentationIconTitlePolicy = policy
        presentationProgress = resolvedProgress
        presentationPolicyActive = isActive
        presentationSelectionOverride = visualSelected
        updateAdaptiveTitleAndSpacing()
        setNeedsLayout()
    }

    private func updateAdaptiveTitleAndSpacing() {
        let policy = appearance.layout.adaptiveConfiguration
        let narrow = bounds.width > 0 && bounds.width < max(54, policy.touchTarget)
        let short = bounds.height > 0 && bounds.height < 42
        let visualSelected = presentationSelectionOverride ?? selectionPreview ?? isSelectedItem
        let presentationHidden: Bool
        if presentationPolicyActive {
            switch presentationIconTitlePolicy {
            case .iconOnly:
                presentationHidden = true
            case .selectedHorizontal, .selectedVertical:
                presentationHidden = !visualSelected || presentationProgress <= 0
            case .normalVertical:
                presentationHidden = false
            }
        } else {
            presentationHidden = false
        }
        let hidden = presentationHidden || currentAdaptiveAxis == .verticalEdge || (policy.canHideTitle && (narrow || short))
        let wantsHorizontalTitle = presentationPolicyActive &&
            presentationIconTitlePolicy == .selectedHorizontal &&
            visualSelected && !hidden && currentAdaptiveAxis == .horizontalClassic
        let desiredAxis: NSLayoutConstraint.Axis = wantsHorizontalTitle ? .horizontal : .vertical
        if contentStackView.axis != desiredAxis { contentStackView.axis = desiredAxis }
        if titleLabel.isHidden != hidden { titleLabel.isHidden = hidden }
        let configured = PTTabBarLayoutEngine.validSpacing(appearance.layout.tabContentSpacing)
        var gap = hidden ? 0 : (policy.compact && policy.allowsSpacingCompression ? min(2, configured) : configured)
        if !hidden, policy.adapts, policy.allowsSpacingCompression, bounds.height > 0 {
            let available = max(0, bounds.height - measuredTitleHeight - min(18, preferredContentSize.height))
            gap = min(gap, available)
        }
        if contentStackView.spacing != gap { contentStackView.spacing = gap }
        if let constraint = titleWidthConstraint {
            let value = max(0, bounds.width)
            let active = policy.adapts && value > 0 && !hidden
            if constraint.constant != value { constraint.constant = value }
            if constraint.isActive != active { constraint.isActive = active }
        }
        if let constraint = titleHeightConstraint {
            // Preserve the actual font line before breaking the soft group
            // alignment, even if the custom media has required dimensions.
            let value = min(max(0, bounds.height), ceil(titleLabel.font.lineHeight))
            let active = policy.adapts && value > 0 && !hidden
            if constraint.constant != value { constraint.constant = value }
            if constraint.isActive != active { constraint.isActive = active }
        }
        let canScale = policy.adapts && policy.allowsFontScaling &&
            !traitCollection.preferredContentSizeCategory.isAccessibilityCategory
        if titleLabel.adjustsFontSizeToFitWidth != canScale { titleLabel.adjustsFontSizeToFitWidth = canScale }
        let scale = canScale ? min(1, 10 / max(1, titleLabel.font.pointSize)) : 1
        if titleLabel.minimumScaleFactor != scale { titleLabel.minimumScaleFactor = scale }
    }

    // English: Resolve only the media/custom-content size insets; the title remains independently sized.
    // Español: Resuelve solo los insets del contenido multimedia/personalizado; el título conserva su tamaño independiente.
    // 中文：只解析媒体/自定义内容的尺寸内边距，标题仍由自身字体独立决定尺寸。
    private var resolvedContentInsets: UIEdgeInsets {
        PTTabBarLayoutEngine.safeContentInsets(
            contentInsetsOverride ?? appearance.layout.tabItemContentInsets
        )
    }

    // English: Resolve the complete content-group translation separately from its size.
    // Español: Resuelve por separado la traslación del grupo completo y su tamaño.
    // 中文：将整体内容组偏移与内容尺寸分开解析。
    private var resolvedContentOffset: UIOffset {
        PTTabBarLayoutEngine.safeContentOffset(
            contentOffsetOverride ?? appearance.layout.tabItemContentOffset
        )
    }

    // English: Resolve the actual content size once for constraints, badges and minimized mode.
    // Español: Resuelve una sola vez el tamaño real para las restricciones, los badges y el modo minimizado.
    // 中文：统一计算真实内容尺寸，供约束、角标和最小化模式共同使用。
    private var measuredTitleHeight: CGFloat {
        guard titleLabel.superview === contentStackView, !titleLabel.isHidden else { return 0 }
        let height = ceil(max(titleLabel.font.lineHeight,
                        UIFontMetrics.default.scaledFont(for: appearance.normalFont, compatibleWith: traitCollection).lineHeight,
                        UIFontMetrics.default.scaledFont(for: appearance.selectedFont, compatibleWith: traitCollection).lineHeight))
        return appearance.layout.adaptiveConfiguration.adapts && bounds.height > 0
            ? min(height, bounds.height) : height
    }

    var preferredContentSize: CGSize {
        PTTabBarLayoutEngine.contentSize(baseSize: itemImageSize(), insets: resolvedContentInsets)
    }

    var resolvedContentSize: CGSize {
        let preferred = preferredContentSize
        let policy = appearance.layout.adaptiveConfiguration
        guard policy.adapts && policy.allowsIconScaling else { return preferred }
        return PTTabBarLayoutEngine.fittedItemContent(preferred: preferred, slot: bounds.size,
            titleHeight: measuredTitleHeight,
            spacing: measuredTitleHeight > 0 ? contentStackView.spacing : 0,
            offset: policy.allowsContentOffsetClamping ? resolvedContentOffset : .zero)
    }
    
    public var imageContent: UIView {
        get {
            return content.view
        }
    }
    
    /// Temporary visual feedback only. Never invoke the custom content's
    /// committed-selection callback or change accessibility selection during a drag.
    /// A false value intentionally suppresses the committed visual state while
    /// another item is being previewed; nil clears the override.
    func setSelectionDragPreview(_ preview: Bool?, showFallbackSurface: Bool) {
        let fallbackAlreadyMatches = preview != true || dragPreviewSurface.isHidden == !showFallbackSurface
        guard selectionPreview != preview || !fallbackAlreadyMatches else { return }
        selectionPreview = preview
        isSelectionDragPreview = preview != nil
        let visualSelected = preview ?? isSelectedItem
        titleLabel.textColor = visualSelected ? appearance.selectedColor : appearance.normalColor
        let configuration = selectionAnimationConfiguration.resolved
        let animated = configuration.allowsItemAnimationDuringDrag &&
            configuration.itemAnimationStyle != .none && !UIAccessibility.isReduceMotionEnabled
        content.setSelectionPreview(preview, animated: animated)
        refreshTitleFont(animated: animated)
        if preview == true && showFallbackSurface {
            if dragPreviewSurface.superview == nil {
                dragPreviewSurface.isUserInteractionEnabled = false
                dragPreviewSurface.isAccessibilityElement = false
                insertSubview(dragPreviewSurface, at: 0)
            }
            dragPreviewSurface.backgroundColor = appearance.selectedColor.withAlphaComponent(0.14)
            dragPreviewSurface.isHidden = false
            updateDragPreviewSurface()
        } else {
            dragPreviewSurface.isHidden = true
        }
    }

    func applySelectionAnimationConfiguration(_ configuration: PTTabBarSelectionAnimationConfiguration) {
        selectionAnimationConfiguration = configuration
        var resolved = configuration.resolved
        if let itemAnimationOverride { resolved.itemAnimationStyle = itemAnimationOverride }
        content.setSelectionAnimationConfiguration(resolved)
        content.setSelectionAnimationStyle(resolved.itemAnimationStyle)
    }

    private func updateDragPreviewSurface() {
        guard dragPreviewSurface.superview != nil, !dragPreviewSurface.isHidden else { return }
        let inset = min(3, min(bounds.width, bounds.height) / 2)
        dragPreviewSurface.frame = bounds.insetBy(dx: inset, dy: inset)
        dragPreviewSurface.layer.cornerRadius = min(dragPreviewSurface.bounds.width, dragPreviewSurface.bounds.height) / 2
        dragPreviewSurface.layer.cornerCurve = .continuous
    }

    private var appliedSelection: Bool?
    public var isSelectedItem = false {
        didSet { applySelectionAppearance(force: false) }
    }

    func applySelectionAppearance(force: Bool) {
        guard force || appliedSelection != isSelectedItem else { return }
        appliedSelection = isSelectedItem
        content.setSelected(isSelectedItem, animated: true)
        if let selectionPreview {
            let configuration = selectionAnimationConfiguration.resolved
            content.setSelectionPreview(selectionPreview,
                                        animated: configuration.allowsItemAnimationDuringDrag &&
                                            configuration.itemAnimationStyle != .none &&
                                            !UIAccessibility.isReduceMotionEnabled)
        }
        let visualSelected = selectionPreview ?? isSelectedItem
        titleLabel.textColor = visualSelected ? appearance.selectedColor : appearance.normalColor
        refreshTitleFont(animated: false)
        accessibilityTraits = isSelectedItem ? [.button, .selected] : [.button]
        accessibilityLabel = titleLabel.text
        setNeedsLayout()
    }
    
    func applyAppearance(_ appearance: PTTabBarAppearance, adoptMediaAppearance: Bool) {
        self.appearance = appearance
        if adoptMediaAppearance { content.applyTabBarAppearance(appearance) }
        titleLabel.textColor = (selectionPreview ?? isSelectedItem) ? appearance.selectedColor : appearance.normalColor
        refreshTitleFont()
        updateAdaptiveTitleAndSpacing()
        if content.view.superview === contentStackView {
            applyContentLayout(force: true)
            updateAdaptiveBadgeLayout()
        }
        setNeedsLayout()
    }

    private func refreshTitleFont(animated: Bool = false) {
        let changes = {
            let font = (self.selectionPreview ?? self.isSelectedItem) ? self.appearance.selectedFont : self.appearance.normalFont
            self.titleLabel.font = UIFontMetrics.default.scaledFont(for: font, compatibleWith: self.traitCollection)
            self.titleLabel.adjustsFontForContentSizeCategory = true
        }
        guard animated, !UIAccessibility.isReduceMotionEnabled else {
            changes()
            return
        }
        let duration = selectionAnimationConfiguration.resolved.itemAnimationDuration
        guard duration > 0 else {
            changes()
            return
        }
        UIView.transition(with: titleLabel, duration: duration,
                          options: [.transitionCrossDissolve, .beginFromCurrentState, .allowAnimatedContent],
                          animations: changes)
    }

    public init(content: PTTabBarItemContent, title: String) {
        let legacyAppearance = PTTabBarAppearance.legacyDefault
        self.appearance = legacyAppearance
        self.content = content
        self.selectionAnimationConfiguration = legacyAppearance.layout.selectionAnimationConfiguration
        self.itemAnimationOverride = nil
        self.contentInsetsOverride = nil
        self.contentOffsetOverride = nil
        super.init(frame: .zero)
        setupUI(title: title)
    }

    // English: Capture the appearance snapshot before building the item hierarchy.
    // Español: Captura la instantánea de apariencia antes de construir la jerarquía del elemento.
    // 中文：在构建 TabBar 项目层级前固定外观快照。
    public init(content: PTTabBarItemContent,
                title: String,
                appearance: PTTabBarAppearance,
                contentInsets: UIEdgeInsets? = nil,
                contentOffset: UIOffset? = nil,
                itemAnimationOverride: PTTabBarItemAnimationStyle? = nil) {
        self.appearance = appearance
        self.content = content
        self.selectionAnimationConfiguration = appearance.layout.selectionAnimationConfiguration
        self.itemAnimationOverride = itemAnimationOverride
        self.contentInsetsOverride = contentInsets
        self.contentOffsetOverride = contentOffset
        super.init(frame: .zero)
        setupUI(title: title)
    }
    
    public required init?(coder: NSCoder) { fatalError() }
    
    private func setupUI(title: String) {
        applySelectionAnimationConfiguration(selectionAnimationConfiguration)
        contentContainerView.backgroundColor = .clear
        contentStackView.axis = .vertical
        contentStackView.alignment = .center
        contentStackView.distribution = .fill
        contentStackView.spacing = PTTabBarLayoutEngine.validSpacing(appearance.layout.tabContentSpacing)
        contentContainerView.addSubview(contentStackView)
        addSubview(contentContainerView)
        contentContainerView.snp.makeConstraints { $0.edges.equalToSuperview() }
        registerForTraitChanges([UITraitPreferredContentSizeCategory.self, UITraitLayoutDirection.self]) {
            (item: PTTabBarItemView, _: UITraitCollection) in
            item.refreshTitleFont()
            item.setNeedsLayout()
        }

        if !title.stringIsEmpty() {
            titleLabel.numberOfLines = 1
            titleLabel.text = title
            refreshTitleFont()
            titleLabel.textAlignment = .center
            titleLabel.lineBreakMode = .byTruncatingTail
            titleLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
            titleLabel.setContentCompressionResistancePriority(.defaultLow, for: .vertical)
            titleLabel.textColor = appearance.normalColor
            contentStackView.addArrangedSubview(titleLabel)
            let constraint = titleLabel.widthAnchor.constraint(lessThanOrEqualToConstant: 0)
            constraint.priority = .init(999)
            titleWidthConstraint = constraint
            let height = titleLabel.heightAnchor.constraint(equalToConstant: 0)
            height.priority = .init(999)
            titleHeightConstraint = height
            titleLabel.clipsToBounds = true
        }
        contentStackView.insertArrangedSubview(content.view, at: 0)

        accessibilityTraits = [.button]
        accessibilityLabel = title

        applyContentLayout(force: true)
    }
    
    // 🌟 新增方法：用于恢复 Icon 的初始布局
    public func restoreIconLayout() {
        if content.view.superview !== contentStackView {
            contentStackView.insertArrangedSubview(content.view, at: 0)
        }
        applyContentLayout(force: true)
        setNeedsLayout()
    }

    // English: Detach only the content view when the selected tab enters minimized mode.
    // Español: Desvincula solo la vista de contenido cuando la pestaña seleccionada entra en modo minimizado.
    // 中文：选中 Tab 进入最小化模式时，只移出内容 View。
    func detachContentForMinimize() {
        NSLayoutConstraint.deactivate(mediaSizeConstraints)
        mediaSizeConstraints.removeAll()
        contentStackView.removeArrangedSubview(content.view)
    }

    func releaseContentForReuse() {
        detachContentForMinimize()
        if content.view.superview === contentStackView { content.view.removeFromSuperview() }
    }

    public override func layoutSubviews() {
        super.layoutSubviews()
        updateDragPreviewSurface()
        // The minimized host owns media constraints until restoration.
        guard content.view.superview === contentStackView else { return }
        updateAdaptiveTitleAndSpacing()
        applyContentLayout()
        updateAdaptiveBadgeLayout()
    }

    func updateAdaptiveBadgeLayout() {
        guard content.view.superview === contentStackView, let badge = imageContent.badge else { return }
        let policy = appearance.layout.adaptiveConfiguration
        let adapts = policy.adapts && policy.allowsBadgeRepositioning
        let titleRect = titleLabel.superview === contentStackView && !titleLabel.isHidden
            ? titleLabel.convert(titleLabel.bounds, to: self) : nil
        let region: CGRect? = adapts && bounds.width > 4 && bounds.height > 4
            ? convert(PTTabBarLayoutEngine.badgeRegion(slot: bounds, title: titleRect,
                badgeSize: imageContent.tabBarOriginalBadgeSize,
                allowsCompression: policy.allowsBadgeCompression), to: imageContent) : nil
        imageContent.layoutTabBarBadge(in: region,
                                      allowsCompression: adapts && policy.allowsBadgeCompression,
                                      direction: effectiveUserInterfaceLayoutDirection)
        accessibilityValue = badge.isHidden ? nil : badge.accessibilityLabel
    }

    // English: Keep content padding and translation in one resolver used by setup and restoration.
    // Español: Mantiene el relleno y la traslación en un único resolvedor usado por setup y restauración.
    // 中文：让初始化和恢复布局共用同一个内容布局解析器。
    private func applyContentLayout(force: Bool = false) {
        let resolvedInsets = resolvedContentInsets
        let requestedOffset = resolvedContentOffset
        let resolvedSize = resolvedContentSize
        let titleHeight = measuredTitleHeight
        let titleWidth = titleHeight > 0 ? max(0, min(bounds.width, titleLabel.intrinsicContentSize.width)) : 0
        let policy = appearance.layout.adaptiveConfiguration
        let resolvedOffset = policy.adapts && policy.allowsContentOffsetClamping
            ? PTTabBarLayoutEngine.fittedContentOffset(requestedOffset, slot: bounds.size,
                group: CGSize(width: max(resolvedSize.width, titleWidth),
                              height: resolvedSize.height + titleHeight + (titleHeight > 0 ? max(0, contentStackView.spacing) : 0)))
            : requestedOffset
        // Required custom media sizes can exceed the slot. In that case prefer
        // retaining the title at the bottom of the slot over centering the
        // overflowing group. Never remove or rewrite the caller's constraints.
        let fitGroup = policy.adapts && policy.allowsContentOffsetClamping
        let centerPriority = UILayoutPriority(rawValue: fitGroup ? 997 : 999)
        let topPriority = UILayoutPriority(rawValue: fitGroup ? 998 : 999)
        for constraint in [groupCenterX, groupCenterY] {
            if let constraint, constraint.priority != centerPriority { constraint.priority = centerPriority }
        }
        if let groupTop, groupTop.priority != topPriority { groupTop.priority = topPriority }
        let needsUpdate = force || lastContentLayoutBounds != bounds.size
                || lastResolvedContentInsets != resolvedInsets
                || lastResolvedContentOffset != resolvedOffset
                || lastResolvedContentSize != resolvedSize
        clipsToBounds = policy.adapts && (policy.allowsIconScaling || policy.allowsContentOffsetClamping)
        guard needsUpdate || mediaSizeConstraints.isEmpty || !installedGroupConstraints else { return }

        let sizeChanged = force || lastResolvedContentSize != resolvedSize
        let offsetChanged = force || lastResolvedContentOffset != resolvedOffset
        lastContentLayoutBounds = bounds.size
        lastResolvedContentInsets = resolvedInsets
        lastResolvedContentOffset = resolvedOffset
        lastResolvedContentSize = resolvedSize

        if mediaSizeConstraints.isEmpty {
            let media = content.view
            media.translatesAutoresizingMaskIntoConstraints = false
            mediaSizeConstraints = [media.widthAnchor.constraint(equalToConstant: resolvedSize.width),
                                    media.heightAnchor.constraint(equalToConstant: resolvedSize.height)]
            // Own only our two size constraints. A custom view's own required
            // intrinsic constraints remain authoritative, without solver conflicts.
            mediaSizeConstraints.forEach { $0.priority = .init(998) }
            NSLayoutConstraint.activate(mediaSizeConstraints)
        } else if sizeChanged {
            mediaSizeConstraints[0].constant = resolvedSize.width
            mediaSizeConstraints[1].constant = resolvedSize.height
        }
        if !installedGroupConstraints {
            let stack = contentStackView
            let host = contentContainerView
            stack.translatesAutoresizingMaskIntoConstraints = false
            let x = stack.centerXAnchor.constraint(equalTo: host.centerXAnchor, constant: resolvedOffset.horizontal)
            let y = stack.centerYAnchor.constraint(equalTo: host.centerYAnchor, constant: resolvedOffset.vertical)
            let left = stack.leadingAnchor.constraint(greaterThanOrEqualTo: host.leadingAnchor)
            let right = stack.trailingAnchor.constraint(lessThanOrEqualTo: host.trailingAnchor)
            let top = stack.topAnchor.constraint(greaterThanOrEqualTo: host.topAnchor)
            let bottom = stack.bottomAnchor.constraint(lessThanOrEqualTo: host.bottomAnchor)
            x.priority = centerPriority
            y.priority = centerPriority
            top.priority = topPriority
            [left, right, bottom].forEach { $0.priority = .init(999) }
            NSLayoutConstraint.activate([x, y, left, right, top, bottom])
            groupCenterX = x
            groupCenterY = y
            groupTop = top
            groupBottom = bottom
            installedGroupConstraints = true
        } else if offsetChanged {
            groupCenterX?.constant = resolvedOffset.horizontal
            groupCenterY?.constant = resolvedOffset.vertical
        }
        if needsUpdate { contentContainerView.layoutIfNeeded() }
    }
    
    public override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        if bounds.contains(point), !isHidden, alpha > 0.01, isUserInteractionEnabled,
           let badge = imageContent.badge, !badge.isHidden, badge.isUserInteractionEnabled,
           imageContent.badgeConfig.canDragToDelete,
           badge.bounds.contains(convert(point, to: badge)) {
            return badge.hitTest(convert(point, to: badge), with: event)
        }
        guard let hitView = super.hitTest(point, with: event) else {
            return nil
        }

        // English: Preserve explicit badge interaction such as drag-to-remove.
        // Español: Conserva la interacción explícita del badge, como arrastrar para eliminar.
        // 中文：Badge 属于独立交互区域，例如支持拖拽删除，因此保留其命中结果。
        if let badge = imageContent.badge,
           hitView === badge || hitView.isDescendant(of: badge) {
            return hitView
        }

        // English: All decorative item content routes interaction back to the UIControl.
        // Español: Todo el contenido decorativo devuelve la interacción al UIControl.
        // 中文：Icon、Lottie、标题、Stack、Container 等都只是 Item 的视觉内容，
        // 点击应该统一交回 PTTabBarItemView，保证整个 Item 都可以触发 touchUpInside。
        return self
    }    
}

// G2 staging: menu rows are lightweight, independently owned representations.
// Never move a live tab's imageContent/Lottie view into a reused table cell.
@MainActor
struct PTTabBarDynamicMenuRow {
    let id: String
    let title: String
    let image: UIImage?
    let selected: Bool
    let badge: PTBadgeContent?

    static func rows(configs: [PTTabBarItemConfig], state: PTTabBarDynamicState,
                     badges: PTTabBarDynamicBadgeStore) -> [Self] {
        var byID: [String: PTTabBarItemConfig] = [:]
        for config in configs { byID[config.dynamicIdentity] = config }
        return state.projection.overflowIDs.compactMap { id in
            guard let config = byID[id] else { return nil }
            let selected = state.selectedID == id
            let image = selected ? (config.content.systemSelectedImage ?? config.content.systemImage) : config.content.systemImage
            return Self(id: id, title: config.title, image: image, selected: selected, badge: badges.values[id])
        }
    }
}

@MainActor
private final class PTTabBarDynamicMenuCell: UITableViewCell {
    private let symbol = UIImageView()
    private let name = UILabel()
    private let badgeLabel = UILabel()
    private let check = UIImageView(image: PTSymbolResolver.image(.checkmark))
    private let selectionBackground = UIView()

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        backgroundColor = .clear
        contentView.backgroundColor = .clear
        selectionStyle = .none
        selectionBackground.backgroundColor = UIColor.label.withAlphaComponent(0.09)
        selectionBackground.layer.cornerRadius = 17
        selectionBackground.layer.cornerCurve = .continuous
        selectionBackground.isUserInteractionEnabled = false
        symbol.contentMode = .scaleAspectFit
        name.numberOfLines = 0
        name.font = .preferredFont(forTextStyle: .body)
        name.adjustsFontForContentSizeCategory = true
        name.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        badgeLabel.font = .preferredFont(forTextStyle: .caption1)
        badgeLabel.adjustsFontForContentSizeCategory = true
        badgeLabel.textColor = .systemRed
        badgeLabel.textAlignment = .right
        badgeLabel.setContentHuggingPriority(.required, for: .horizontal)
        badgeLabel.setContentCompressionResistancePriority(.required, for: .horizontal)
        check.contentMode = .scaleAspectFit
        check.tintColor = .label
        let stack = UIStackView(arrangedSubviews: [symbol, name, badgeLabel, check])
        stack.axis = .horizontal
        stack.alignment = .center
        stack.spacing = 10
        contentView.addSubview(selectionBackground)
        contentView.addSubview(stack)
        selectionBackground.translatesAutoresizingMaskIntoConstraints = false
        stack.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            selectionBackground.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 2),
            selectionBackground.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -2),
            selectionBackground.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 2),
            selectionBackground.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -2),
            stack.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 12),
            stack.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -12),
            stack.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            symbol.widthAnchor.constraint(equalToConstant: 24),
            symbol.heightAnchor.constraint(equalToConstant: 24),
            check.widthAnchor.constraint(equalToConstant: 16),
            check.heightAnchor.constraint(equalToConstant: 16)
        ])
        isAccessibilityElement = true
    }

    required init?(coder: NSCoder) { nil }

    func apply(_ row: PTTabBarDynamicMenuRow) {
        name.text = row.title.isEmpty ? "Tab".localized() : row.title
        name.textColor = .label
        symbol.image = row.image ?? PTSymbolResolver.image(.circle)
        symbol.tintColor = .label
        badgeLabel.text = Self.badgeText(row.badge)
        badgeLabel.isHidden = badgeLabel.text == nil
        // Reserve a stable trailing checkmark column even for unselected rows.
        check.alpha = row.selected ? 1 : 0
        selectionBackground.isHidden = !row.selected
        accessibilityLabel = name.text
        accessibilityValue = badgeLabel.text
        accessibilityTraits = row.selected ? [.button, .selected] : [.button]
    }

    static func badgeText(_ badge: PTBadgeContent?) -> String? {
        guard let badge else { return nil }
        return PTBadgeLayoutMetrics.displayText(for: badge, configuration: .init())
            ?? "•"
    }
}

@MainActor
final class PTTabBarDynamicMenuView: UIView, UITableViewDataSource, UITableViewDelegate {
    let tableView = UITableView(frame: .zero, style: .plain)
    private(set) var rows: [PTTabBarDynamicMenuRow] = []
    var onSelect: ((String) -> Void)?
    private let horizontalPadding: CGFloat = 8
    private let verticalPadding: CGFloat = 8
    private let rowGap: CGFloat = 2
    private var measuredWidth: CGFloat = 0

    override init(frame: CGRect) {
        super.init(frame: frame)
        clipsToBounds = true
        tableView.backgroundColor = .clear
        tableView.separatorStyle = .none
        tableView.contentInsetAdjustmentBehavior = .never
        tableView.automaticallyAdjustsScrollIndicatorInsets = false
        tableView.contentInset = .zero
        tableView.scrollIndicatorInsets = .zero
        tableView.rowHeight = 48
        tableView.estimatedRowHeight = 0
        tableView.sectionHeaderTopPadding = 0
        tableView.dataSource = self
        tableView.delegate = self
        tableView.register(PTTabBarDynamicMenuCell.self, forCellReuseIdentifier: "overflow")
        addSubview(tableView)
        accessibilityViewIsModal = false
    }

    required init?(coder: NSCoder) { nil }

    override func layoutSubviews() {
        super.layoutSubviews()
        // Closing to zero height must never create negative table geometry.
        let x = min(horizontalPadding, max(0, bounds.width / 2))
        let y = min(verticalPadding, max(0, bounds.height / 2))
        tableView.frame = CGRect(x: x, y: y, width: max(0, bounds.width - x * 2),
                                 height: max(0, bounds.height - y * 2))
    }

    private func rowHeight(_ row: PTTabBarDynamicMenuRow, width: CGFloat) -> CGFloat {
        let font = UIFont.preferredFont(forTextStyle: .body)
        let badgeFont = UIFont.preferredFont(forTextStyle: .caption1)
        let badgeWidth = PTTabBarDynamicMenuCell.badgeText(row.badge).map {
            ceil(($0 as NSString).size(withAttributes: [.font: badgeFont]).width) + 10
        } ?? 0
        let titleWidth = max(24, width - horizontalPadding * 2 - 24 - 24 - 16 - 20 - badgeWidth)
        let title = row.title.isEmpty ? "Tab".localized() : row.title
        let textHeight = ceil((title as NSString).boundingRect(
            with: CGSize(width: titleWidth, height: .greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            attributes: [.font: font], context: nil).height)
        return max(48, textHeight + 16, badgeFont.lineHeight + 16) + rowGap
    }

    // The same metric drives the list and the expanded surface; all short lists
    // fit, and long lists scroll without relying on an estimated contentSize.
    func preferredHeight(for width: CGFloat) -> CGFloat {
        measuredWidth = max(0, width)
        return rows.reduce(verticalPadding * 2) { $0 + rowHeight($1, width: measuredWidth) }
    }

    func updateScrollability(availableHeight: CGFloat, width: CGFloat) {
        let requiredHeight = preferredHeight(for: width)
        let scrollable = requiredHeight > availableHeight + 1
        tableView.isScrollEnabled = scrollable
        tableView.showsVerticalScrollIndicator = scrollable
        if !scrollable { tableView.setContentOffset(.zero, animated: false) }
        tableView.reloadData()
    }

    func apply(rows: [PTTabBarDynamicMenuRow], revealSelection: Bool = false) {
        self.rows = rows
        tableView.reloadData()
        if revealSelection, let index = rows.firstIndex(where: { $0.selected }) {
            tableView.layoutIfNeeded()
            tableView.scrollToRow(at: IndexPath(row: index, section: 0), at: .none, animated: false)
        }
    }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { rows.count }

    func tableView(_ tableView: UITableView, heightForRowAt indexPath: IndexPath) -> CGFloat {
        rowHeight(rows[indexPath.row], width: measuredWidth > 0 ? measuredWidth : bounds.width)
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        guard let cell = tableView.dequeueReusableCell(withIdentifier: "overflow", for: indexPath)
                as? PTTabBarDynamicMenuCell else { return UITableViewCell() }
        cell.apply(rows[indexPath.row])
        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: false)
        guard rows.indices.contains(indexPath.row) else { return }
        onSelect?(rows[indexPath.row].id)
    }
}

// G2 staging surface: host supplies the existing bar row and selection mask.
// Used by the explicit opt-in horizontal renderer.
@MainActor
final class PTTabBarDynamicSurface: UIView {
    let fusionHost = UIVisualEffectView()
    let barSurface = UIVisualEffectView()
    let actionSurface = UIVisualEffectView()
    let menuView = PTTabBarDynamicMenuView(frame: .zero)
    let rowHost = UIView()
    let actionButton = UIControl()
    private var actionContent: PTTabBarItemContent?
    private var actionContentConstraints: [NSLayoutConstraint] = []
    private var animator: UIViewPropertyAnimator?
    private var generation: UInt64 = 0
    private var expanded = false
    private var expandedHeight: CGFloat = 0
    private var placement: PTTabBarActionPlacement = .trailing
    private var visualStyle: PTVisualStyle = .automatic
    var rowHeight: CGFloat = 56
    var onAction: (() -> Void)?
    var onEscape: (() -> Bool)?

    override func accessibilityPerformEscape() -> Bool { onEscape?() ?? false }

    // Host calls this on a trait/accessibility change; reuse the existing resolver.
    func refreshMaterial() {
        applyMaterial(style: visualStyle)
        // The lifecycle owner settles any active transition before refreshing
        // material, so the state machine's completion is never discarded.
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        addSubview(fusionHost)
        fusionHost.contentView.addSubview(barSurface)
        fusionHost.contentView.addSubview(actionSurface)
        barSurface.contentView.addSubview(menuView)
        barSurface.contentView.addSubview(rowHost)
        // A plain interactive foreground sibling avoids native glass content
        // compositing/zero-size layout during reparenting animated custom views.
        addSubview(actionButton)
        actionSurface.isUserInteractionEnabled = false
        actionButton.backgroundColor = .clear
        actionButton.isHidden = true
        actionButton.isAccessibilityElement = true
        actionButton.accessibilityTraits = .button
        actionButton.addAction(UIAction { [weak self] _ in self?.onAction?() }, for: .touchUpInside)
        menuView.alpha = 0
        menuView.isHidden = true
        actionSurface.isHidden = true
        applyMaterial(style: .automatic)
    }

    required init?(coder: NSCoder) { nil }

    func applyMaterial(style: PTVisualStyle) {
        visualStyle = style
        fusionHost.effect = nil
        #if compiler(>=6.2)
        if #available(iOS 26.0, *), !UIAccessibility.isReduceTransparencyEnabled,
           style == .automatic || style == .glass {
            let effect = UIGlassContainerEffect()
            effect.spacing = 8
            fusionHost.effect = effect
        }
        #endif
        for surface in [barSurface, actionSurface] {
            PTVisualStyleResolver.apply(to: surface, style: style,
                                        blurStyle: .systemUltraThinMaterial,
                                        fallbackColor: .secondarySystemBackground,
                                        interactive: true)
            surface.layer.cornerCurve = .continuous
            // Native glass is allowed to extend its optical boundary.
            surface.clipsToBounds = fusionHost.effect == nil
        }
    }

    // Returns false instead of stealing a content view owned by another live item.
    @discardableResult
    func configureAction(content: PTTabBarItemContent?, placement: PTTabBarActionPlacement,
                         title: String) -> Bool {
        if let content, let parent = content.view.superview, parent !== actionButton { return false }
        NSLayoutConstraint.deactivate(actionContentConstraints)
        actionContentConstraints.removeAll()
        actionContent?.view.removeFromSuperview()
        actionContent = content
        self.placement = placement
        actionSurface.isHidden = content == nil
        actionButton.isHidden = content == nil
        actionButton.accessibilityLabel = title
        if let content {
            let child = content.view
            child.isUserInteractionEnabled = false
            actionButton.addSubview(child)
            child.translatesAutoresizingMaskIntoConstraints = false
            // Center and fit the caller's actual content, preserving its view
            // identity and original selected visual. Do not cancel a pending
            // Lottie request just because the view was moved.
            let width = child.widthAnchor.constraint(equalTo: actionButton.widthAnchor, multiplier: 0.78)
            let height = child.heightAnchor.constraint(equalTo: actionButton.heightAnchor, multiplier: 0.78)
            actionContentConstraints = [
                child.centerXAnchor.constraint(equalTo: actionButton.centerXAnchor),
                child.centerYAnchor.constraint(equalTo: actionButton.centerYAnchor),
                width, height
            ]
            width.priority = .init(998)
            height.priority = .init(998)
            actionButton.clipsToBounds = true
            NSLayoutConstraint.activate(actionContentConstraints)
            if let media = content as? PTTabBarImageContent {
                media.resumeDynamicActionPresentation()
            } else {
                content.setSelected(true, animated: false)
            }
        }
        setNeedsLayout()
        return true
    }

    private func frames(menuHeight: CGFloat) -> PTTabBarLayoutEngine.DynamicFrames {
        PTTabBarLayoutEngine.dynamicFrames(size: bounds.size, rowHeight: rowHeight, menuHeight: menuHeight,
            hasAction: actionContent != nil, trailing: placement == .trailing,
            rtl: effectiveUserInterfaceLayoutDirection == .rightToLeft)
    }

    private func applyFrames(menuHeight: CGFloat) {
        let geometry = frames(menuHeight: menuHeight)
        barSurface.frame = geometry.bar
        rowHost.frame = geometry.row
        menuView.frame = geometry.menu
        let radius = min(rowHeight / 2, min(geometry.bar.width, geometry.bar.height) / 2)
        barSurface.layer.cornerRadius = radius
        barSurface.contentView.layer.cornerRadius = radius
        barSurface.contentView.layer.cornerCurve = .continuous
        barSurface.contentView.clipsToBounds = true
        actionSurface.frame = geometry.action
        actionSurface.layer.cornerRadius = min(geometry.action.width, geometry.action.height) / 2
        actionButton.frame = geometry.action
        // Resolve content after nonzero geometry, not while the effect has
        // a zero-sized contentView during initialization.
        actionButton.setNeedsLayout()
        actionButton.layoutIfNeeded()
        actionContent?.view.layoutIfNeeded()
        menuView.setNeedsLayout()
        menuView.layoutIfNeeded()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        fusionHost.frame = bounds
        if animator == nil { applyFrames(menuHeight: expanded ? expandedHeight : 0) }
    }

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        guard !isHidden, alpha > 0.01, isUserInteractionEnabled else { return nil }
        if !actionButton.isHidden {
            let local = actionButton.convert(point, from: self)
            if actionButton.bounds.contains(local) { return actionButton.hitTest(local, with: event) }
        }
        for surface in [barSurface] where !surface.isHidden {
            let local = surface.convert(point, from: self)
            if surface.bounds.contains(local), let hit = surface.hitTest(local, with: event) { return hit }
        }
        return nil
    }

    // Caller supplies a measured maximum from its own safe area; no global window lookup.
    // Invalidation owns one generation; stale animation completions cannot mutate the new state.
    func transition(open: Bool, maxMenuHeight: CGFloat, animated: Bool = true,
                    completion: (() -> Void)? = nil) {
        generation &+= 1
        let token = generation
        let currentHeight = barSurface.layer.presentation()?.frame.height ?? barSurface.frame.height
        let currentAlpha = CGFloat(menuView.layer.presentation()?.opacity ?? Float(menuView.alpha))
        animator?.stopAnimation(true)
        animator = nil
        applyFrames(menuHeight: max(0, currentHeight - rowHeight))
        menuView.alpha = currentAlpha
        let limit = maxMenuHeight.isFinite ? max(0, maxMenuHeight) : 0
        let barWidth = frames(menuHeight: 0).bar.width
        let requiredHeight = menuView.preferredHeight(for: barWidth)
        expandedHeight = min(limit, requiredHeight, max(0, bounds.height - rowHeight))
        menuView.updateScrollability(availableHeight: expandedHeight, width: barWidth)
        expanded = open && expandedHeight > 0
        menuView.isHidden = false
        menuView.isUserInteractionEnabled = expanded
        let changes = { [weak self] in
            guard let self else { return }
            self.applyFrames(menuHeight: self.expanded ? self.expandedHeight : 0)
            self.menuView.alpha = self.expanded ? 1 : 0
            self.menuView.layoutIfNeeded()
        }
        let finish = { [weak self] in
            guard let self, self.generation == token else { return }
            self.animator = nil
            self.menuView.isHidden = !self.expanded
            completion?()
        }
        guard animated, !UIAccessibility.isReduceMotionEnabled else {
            changes()
            finish()
            return
        }
        let animation = UIViewPropertyAnimator(duration: 0.35, dampingRatio: 0.8, animations: changes)
        animator = animation
        animation.addCompletion { _ in finish() }
        animation.startAnimation()
    }

    func reset() {
        transition(open: false, maxMenuHeight: 0, animated: false)
    }
}
