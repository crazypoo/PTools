import UIKit
#if canImport(PToolsCore)
import PToolsCore
#endif

// G3: policies consume host-local geometry and existing adaptive renderer decisions.
// No UIKit containment change; the adapter must only be installed by a verified host.
enum PTTabBarDynamicRendererDecision: Equatable {
    case legacy(PTAdaptiveBarRenderer)
    case customHorizontal
    case customRail
    case compactFallback

    static func resolve(policy: PTTabBarOverflowPolicy, geometry: PTAdaptiveBarGeometry,
                        projection: PTTabBarSlotProjection) -> Self {
        guard policy != .disabled else { return .legacy(geometry.renderer) }
        if projection.requiresCompactFallback { return .compactFallback }
        if geometry.axis == .verticalEdge {
            return geometry.customRailRect.isEmpty ? .compactFallback : .customRail
        }
        return .customHorizontal
    }
}

struct PTTabBarDynamicMenuGeometry {
    // Shrink upward space against each obstruction without moving the bottom anchor.
    static func maximumHeight(safeRect: CGRect, rowFrame: CGRect, obstructions: [CGRect],
                              spacing: CGFloat = 8) -> CGFloat {
        guard !safeRect.isEmpty, !rowFrame.isEmpty,
              safeRect.minY.isFinite, safeRect.maxY.isFinite,
              rowFrame.minY.isFinite, rowFrame.maxY.isFinite,
              rowFrame.minX.isFinite, rowFrame.maxX.isFinite,
              rowFrame.minY >= safeRect.minY, rowFrame.maxY <= safeRect.maxY,
              rowFrame.minX >= safeRect.minX, rowFrame.maxX <= safeRect.maxX else { return 0 }
        let gap = spacing.isFinite ? max(0, spacing) : 0
        var top = safeRect.minY
        for rect in obstructions where !rect.isEmpty && rect.intersects(safeRect) {
            guard rect.maxX > rowFrame.minX, rect.minX < rowFrame.maxX else { continue }
            if rect.intersects(rowFrame) { return 0 }
            if rect.minY < rowFrame.minY { top = max(top, rect.maxY + gap) }
        }
        return max(0, rowFrame.minY - top)
    }
}

// Explicitly reserve an overflow slot for a short custom rail. The 5/4 horizontal
// rule does not apply here; a configured action consumes one physical target.
extension PTAdaptiveBarLayoutResolver {
    static func resolveDynamicRailProjection(geometry: PTAdaptiveBarGeometry,
                                             ids: [String], selectedID: String?,
                                             rememberedID: String?, input: PTTabBarProjectionInput) throws -> PTTabBarSlotProjection? {
        guard geometry.axis == .verticalEdge, input.configuration.overflowPolicy != .disabled else { return nil }
        var railInput = input
        // An upper bound larger than the real list lets the available length decide capacity.
        railInput.configuration.overflowPolicy = .custom(maxVisibleCount: max(1, ids.count))
        railInput.availableWidth = Double(geometry.tabItemsRect.width >= 44 ? geometry.tabItemsRect.height : 0)
        railInput.sideSpacing = 0
        return try PTTabBarSlotProjection.resolve(ids: ids, selectedID: selectedID,
                                                    rememberedID: rememberedID, input: railInput)
    }
}

// One instance per host. Weak references avoid retaining a controller or accessory.
// The existing controller still owns accessory mounting, scroll observation and VC routing.
@MainActor
final class PTTabBarDynamicLifecycle {
    private weak var surface: PTTabBarDynamicSurface?
    private weak var host: UIView?
    private weak var accessory: PTAccessoryContainerView?
    private weak var overflowControl: UIControl?
    let selection: PTTabBarDynamicSelectionTransaction
    private let shield = UIControl()
    private var menuLimit: CGFloat = 0
    private var lastBounds: CGRect?
    private var lastDirection: UIUserInterfaceLayoutDirection?
    private var lastSafeArea: UIEdgeInsets?
    private var lastKeyboard: CGRect?
    private var latestMinimize = false
    private var accessorySuppressed = false
    private var attached = false
    // The host applies the actual minimized view and re-resolves the current accessory.
    var onMinimize: ((Bool) -> Void)?
    var restoreAccessory: (() -> Void)?
    var onLayoutInvalidated: (() -> Void)?
    private var localizeRows: (() -> [PTTabBarDynamicMenuRow])?

    init(selection: PTTabBarDynamicSelectionTransaction) {
        self.selection = selection
        shield.backgroundColor = .clear
        shield.isAccessibilityElement = false
        shield.accessibilityElementsHidden = true
        shield.addAction(UIAction { [weak self] _ in self?.close(animated: true) }, for: .touchUpInside)
    }

    @discardableResult
    func attach(host: UIView, surface: PTTabBarDynamicSurface,
                accessory: PTAccessoryContainerView?, overflowControl: UIControl,
                rows: @escaping () -> [PTTabBarDynamicMenuRow]) -> Bool {
        guard surface.superview === host, overflowControl.isDescendant(of: surface) else { return false }
        detach()
        self.host = host
        self.surface = surface
        self.accessory = accessory
        self.overflowControl = overflowControl
        localizeRows = rows
        attached = true
        selection.feedback = { PTFeedbackCenter.shared.emit(.selectionChanged) }
        surface.menuView.onSelect = { [weak self] id in self?.select(id: id) }
        surface.onEscape = { [weak self] in
            guard let self, self.selection.state.menu != .closed else { return false }
            self.close(animated: false)
            return true
        }
        overflowControl.isAccessibilityElement = true
        overflowControl.accessibilityTraits = .button
        updateAccessibility(open: false)
        return true
    }

    // The owner forwards accessibility/trait changes here; settle the logical
    // and visual states together before updating the effect.
    func refreshAccessibilityEnvironment() {
        guard attached else { return }
        if UIAccessibility.isReduceMotionEnabled || UIAccessibility.isReduceTransparencyEnabled {
            close(animated: false, restoreFocus: false)
        }
        surface?.refreshMaterial()
        refreshRows()
    }

    func refreshRows(revealSelection: Bool = false) {
        guard attached, let rows = localizeRows?() else { return }
        surface?.menuView.apply(rows: rows, revealSelection: revealSelection)
    }

    // Call from the owning controller's layout pass; keyboardLayoutGuide is scene local.
    func updateLayout(reserved: [CGRect] = []) {
        guard let host, let surface, attached else { return }
        let keyboard = host.keyboardLayoutGuide.layoutFrame
        let safe = host.safeAreaLayoutGuide.layoutFrame
        let row = surface.rowHost.convert(surface.rowHost.bounds, to: host)
        var obstructions = reserved
        // A guide at the bottom safe area when the keyboard is absent is not an occlusion.
        if keyboard.height > host.safeAreaInsets.bottom + 1 { obstructions.append(keyboard) }
        let limit = PTTabBarDynamicMenuGeometry.maximumHeight(safeRect: safe, rowFrame: row, obstructions: obstructions)
        let changed = lastBounds != host.bounds || lastDirection != host.effectiveUserInterfaceLayoutDirection
            || lastSafeArea != host.safeAreaInsets || lastKeyboard != keyboard || limit != menuLimit
        lastBounds = host.bounds
        lastDirection = host.effectiveUserInterfaceLayoutDirection
        lastSafeArea = host.safeAreaInsets
        lastKeyboard = keyboard
        menuLimit = limit
        if changed {
            close(animated: false, restoreFocus: false)
            onLayoutInvalidated?()
        }
    }

    func toggle() {
        guard attached, let surface, menuLimit >= 44 else { return }
        if selection.state.menu == .open || selection.state.menu == .opening {
            close(animated: true)
            return
        }
        refreshRows()
        guard !surface.menuView.rows.isEmpty, let token = selection.toggleMenu() else { return }
        suppressAccessory()
        if let host {
            shield.frame = host.bounds
            shield.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            host.insertSubview(shield, belowSubview: surface)
        }
        updateAccessibility(open: true)
        surface.transition(open: true, maxMenuHeight: menuLimit) { [weak self] in
            guard let self, self.selection.state.generation == token else { return }
            self.selection.completeMenu(generation: token)
            self.refreshRows(revealSelection: true)
            UIAccessibility.post(notification: .screenChanged, argument: self.surface?.menuView.tableView)
        }
    }

    func select(id: String) {
        guard attached, selection.state.ids.contains(id) else { return }
        selection.select(id: id, userInitiated: true)
        // A veto retains the menu and must not consume focus or the accessory.
        if selection.state.menu == .closed { close(animated: true) }
    }

    func independentAction(_ action: () -> Void) {
        close(animated: false)
        selection.independentAction(action)
    }

    func scrollMinimize(_ value: Bool) {
        latestMinimize = value
        guard selection.state.menu == .closed else { return }
        selection.setMinimized(value)
        onMinimize?(selection.state.minimized)
    }

    func setHidden(_ hidden: Bool) {
        selection.setHidden(hidden)
        if hidden { latestMinimize = false }
        close(animated: false, restoreFocus: false)
        surface?.isHidden = hidden
        if !hidden { restoreAccessory?() }
    }

    // Push/pop (including cancellation), background, renderer swap, keyboard or resize.
    // No stale menu is restored from a previous page.
    func invalidatePresentation() {
        latestMinimize = false
        close(animated: false, restoreFocus: false)
        onLayoutInvalidated?()
    }

    func close(animated: Bool, restoreFocus: Bool = true) {
        guard attached else { return }
        let wasActive = selection.state.menu != .closed || shield.superview != nil
        // Logical close immediately invalidates any in-flight opening completion.
        selection.independentAction {}
        shield.removeFromSuperview()
        surface?.menuView.accessibilityViewIsModal = false
        surface?.transition(open: false, maxMenuHeight: 0, animated: animated) { [weak self] in
            guard let self, self.selection.state.menu == .closed else { return }
            if self.selection.state.hidden {
                self.accessorySuppressed = false
            } else {
                self.restoreSuppressedAccessory()
            }
            self.selection.setMinimized(self.latestMinimize)
            self.onMinimize?(self.selection.state.minimized)
            if wasActive && restoreFocus {
                UIAccessibility.post(notification: .layoutChanged, argument: self.overflowControl)
            }
        }
        updateAccessibility(open: false)
    }

    private func updateAccessibility(open: Bool) {
        overflowControl?.accessibilityLabel = NSLocalizedString("More tabs", comment: "Overflow tab control")
        overflowControl?.accessibilityValue = open
            ? NSLocalizedString("Expanded", comment: "Overflow state")
            : NSLocalizedString("Collapsed", comment: "Overflow state")
        overflowControl?.accessibilityHint = open
            ? NSLocalizedString("Closes the list of tabs", comment: "Overflow hint")
            : NSLocalizedString("Opens the list of tabs", comment: "Overflow hint")
        surface?.menuView.accessibilityViewIsModal = open
    }

    private func suppressAccessory() {
        guard let accessory, !accessorySuppressed else { return }
        accessorySuppressed = true
        accessory.isHidden = true
        accessory.isUserInteractionEnabled = false
    }

    private func restoreSuppressedAccessory() {
        guard accessorySuppressed else { return }
        accessorySuppressed = false
        // Never unhide an old VC's accessory: the actual owner resolves the current one.
        restoreAccessory?()
    }

    func detach() {
        if attached { close(animated: false, restoreFocus: false) }
        shield.removeFromSuperview()
        surface?.menuView.onSelect = nil
        surface?.onEscape = nil
        selection.feedback = nil
        host = nil
        surface = nil
        accessory = nil
        overflowControl = nil
        localizeRows = nil
        lastBounds = nil
        lastDirection = nil
        lastSafeArea = nil
        lastKeyboard = nil
        menuLimit = 0
        attached = false
    }
}
