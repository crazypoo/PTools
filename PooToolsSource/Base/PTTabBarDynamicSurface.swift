import UIKit
#if canImport(PToolsCore)
import PToolsCore
#endif

// G2 staging surface: host supplies the existing bar row and selection mask.
// The production PTTabBarView never installs this until G0/G1 are approved.
@MainActor
final class PTTabBarDynamicSurface: UIView {
    let fusionHost = UIVisualEffectView()
    let barSurface = UIVisualEffectView()
    let actionSurface = UIVisualEffectView()
    let menuView = PTTabBarDynamicMenuView(frame: .zero)
    let rowHost = UIView()
    let actionButton = UIControl()
    private var actionContent: PTTabBarItemContent?
    private var animator: UIViewPropertyAnimator?
    private var generation: UInt64 = 0
    private var expanded = false
    private var expandedHeight: CGFloat = 0
    private var placement: PTTabBarActionPlacement = .trailing
    private var visualStyle: PTVisualStyle = .automatic
    private let rowHeight: CGFloat = 56
    var onAction: (() -> Void)?
    var onEscape: (() -> Bool)?

    override func accessibilityPerformEscape() -> Bool { onEscape?() ?? false }

    // Host calls this on a trait/accessibility change; reuse the existing resolver.
    func refreshMaterial() {
        applyMaterial(style: visualStyle)
        if UIAccessibility.isReduceMotionEnabled, animator != nil {
            transition(open: expanded, maxMenuHeight: expandedHeight, animated: false)
        }
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        addSubview(fusionHost)
        fusionHost.contentView.addSubview(barSurface)
        fusionHost.contentView.addSubview(actionSurface)
        barSurface.contentView.addSubview(menuView)
        barSurface.contentView.addSubview(rowHost)
        actionSurface.contentView.addSubview(actionButton)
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
        actionContent?.view.removeFromSuperview()
        actionContent = content
        self.placement = placement
        actionSurface.isHidden = content == nil
        actionButton.accessibilityLabel = title
        if let content {
            let child = content.view
            child.isUserInteractionEnabled = false
            actionButton.addSubview(child)
            content.setSelected(false, animated: false)
        }
        setNeedsLayout()
        return true
    }

    private func frames(menuHeight: CGFloat) -> (bar: CGRect, action: CGRect) {
        let width = max(0, bounds.width)
        let height = min(max(0, bounds.height), rowHeight)
        let actionSize = min(height, width)
        let hasAction = actionContent != nil
        let trailing = hasAction && placement == .trailing
        let barWidth = max(0, width - (trailing ? actionSize + 8 : 0))
        let rtl = effectiveUserInterfaceLayoutDirection == .rightToLeft
        let barX: CGFloat = trailing && rtl ? width - barWidth : 0
        let totalHeight = min(max(0, bounds.height), height + max(0, menuHeight))
        let bar = CGRect(x: barX, y: bounds.height - totalHeight, width: barWidth, height: totalHeight)
        let actionX = trailing ? (rtl ? 0 : width - actionSize) : (width - actionSize) / 2
        let actionY = trailing ? bounds.height - height : max(0, bounds.height - height - actionSize / 2)
        return (bar, CGRect(x: actionX, y: actionY, width: actionSize, height: actionSize))
    }

    private func applyFrames(menuHeight: CGFloat) {
        let geometry = frames(menuHeight: menuHeight)
        barSurface.frame = geometry.bar
        let row = min(rowHeight, geometry.bar.height)
        rowHost.frame = CGRect(x: 0, y: geometry.bar.height - row, width: geometry.bar.width, height: row)
        menuView.frame = CGRect(x: 0, y: 0, width: geometry.bar.width, height: max(0, geometry.bar.height - row))
        barSurface.layer.cornerRadius = min(28, min(geometry.bar.width, geometry.bar.height) / 2)
        actionSurface.frame = geometry.action
        actionSurface.layer.cornerRadius = min(geometry.action.width, geometry.action.height) / 2
        actionButton.frame = actionSurface.bounds
        actionContent?.view.frame = actionButton.bounds.insetBy(dx: 12, dy: 12).intersection(actionButton.bounds)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        fusionHost.frame = bounds
        if animator == nil { applyFrames(menuHeight: expanded ? expandedHeight : 0) }
    }

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        guard !isHidden, alpha > 0.01, isUserInteractionEnabled else { return nil }
        for surface in [actionSurface, barSurface] where !surface.isHidden {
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
        let rowEstimate = max(52, UIFontMetrics.default.scaledValue(for: 44))
        expandedHeight = min(limit, CGFloat(menuView.rows.count) * rowEstimate, max(0, bounds.height - rowHeight))
        expanded = open && expandedHeight > 0
        menuView.isHidden = false
        menuView.isUserInteractionEnabled = expanded
        let changes = { [weak self] in
            guard let self else { return }
            self.applyFrames(menuHeight: self.expanded ? self.expandedHeight : 0)
            self.menuView.alpha = self.expanded ? 1 : 0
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
