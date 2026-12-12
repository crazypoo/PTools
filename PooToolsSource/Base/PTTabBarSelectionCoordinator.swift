// English: Selection synchronization and animated selection-surface geometry for PTTabBarView.
// Español: Sincronización de selección y geometría animada de la superficie seleccionada.
// 中文：集中处理 PTTabBarView 的选择同步和选中表面动画几何。

import UIKit

// English: Import the split Core target explicitly for feedback events in standalone SwiftPM builds.
// Español: Importa explícitamente el target Core dividido para los eventos de feedback en SwiftPM independiente.
// 中文：独立 SwiftPM 编译时，显式导入拆分后的 Core target 以发送反馈事件。
#if SWIFT_PACKAGE
import PToolsCore
#endif

public enum PTTabBarSelectionAnimationStyle: Sendable, Equatable {
    case automatic, none, slide, spring, liquid
}

/// Animation policy only: explicit classic/material appearance always remains authoritative.
public struct PTTabBarSelectionAnimationConfiguration: Sendable, Equatable {
    public var style: PTTabBarSelectionAnimationStyle = .automatic
    public var duration: TimeInterval = 0.35
    public var damping: CGFloat = 0.75
    public var allowsInteractiveDragging = false
    public var allowsMorphing = true
    public var maximumStretchScale: CGFloat = 1.12
    public init() {}
}

@MainActor
extension PTTabBarView {

    var resolvedSelectionAnimationStyle: PTTabBarSelectionAnimationStyle {
        if selectionAnimationConfiguration.style != .automatic { return selectionAnimationConfiguration.style }
        #if compiler(>=6.2)
        if #available(iOS 26.0, *),
           selectedSurfaceVisualStyle == .automatic || selectedSurfaceVisualStyle == .glass {
            return .liquid
        }
        #endif
        return .spring
    }

    func refreshSelectionMaterial() {
        selectionPanGesture.isEnabled = appearanceSnapshot.layout.tabSelectedMetail &&
            selectionAnimationConfiguration.allowsInteractiveDragging
        let color = appearanceSnapshot.layout.tabSelectedMetailColor
        PTVisualStyleResolver.apply(to: sharedMaskGlassView, style: selectedSurfaceVisualStyle,
            blurStyle: .systemUltraThinMaterialDark, fallbackColor: color,
            interactive: resolvedSelectionAnimationStyle == .liquid)
        #if compiler(>=6.2)
        if #available(iOS 26.0, *), let effect = sharedMaskGlassView.effect as? UIGlassEffect {
            effect.tintColor = color
            sharedMaskGlassView.effect = effect
            sharedSelectionMaskView.backgroundColor = .clear
            sharedSelectionMaskView.clipsToBounds = false
            return
        }
        #endif
        sharedSelectionMaskView.backgroundColor = color
        sharedSelectionMaskView.clipsToBounds = true
    }

    func cancelSelectionPreview() {
        guard selectionPreviewIndex != nil else { return }
        selectionPreviewIndex = nil
        updateSelectionMaskFrame(to: currentIndex, animated: false, ensuringLayout: false)
    }

    @objc func handleSelectionPan(_ gesture: UIPanGestureRecognizer) {
        guard appearanceSnapshot.layout.tabSelectedMetail, adaptiveAxis == .horizontalClassic,
              minimizedCenterView.superview == nil, !dynamicMenuOpen,
              dynamicVisibleRealIndices.isEmpty, !isHidden else {
            cancelSelectionPreview()
            return
        }
        guard let host = sharedSelectionMaskView.superview else { return }
        let point = gesture.location(in: host)
        let candidates = items.enumerated().compactMap { index, item -> (Int, CGRect)? in
            guard !item.isHidden, let parent = item.superview else { return nil }
            let rect = parent.convert(item.frame, to: host)
            return rect.isEmpty ? nil : (index, rect)
        }
        guard let nearest = candidates.min(by: { abs($0.1.midX - point.x) < abs($1.1.midX - point.x) }) else { return }
        switch gesture.state {
        case .began, .changed:
            if selectionPreviewIndex == nil {
                guard candidates.contains(where: { $0.1.insetBy(dx: 0, dy: -4).contains(point) }) else { return }
                interruptSelectionAnimation()
            }
            selectionPreviewIndex = nearest.0
            let frame = PTTabBarLayoutEngine.selectionFrame(frame: nearest.1,
                insets: appearanceSnapshot.layout.tabSelectedMetailInsets)
            let minX = candidates.map { $0.1.minX }.min() ?? frame.minX
            let maxX = candidates.map { $0.1.maxX }.max() ?? frame.maxX
            let x = min(max(point.x - frame.width / 2, minX), max(minX, maxX - frame.width))
            let target = CGRect(x: x, y: frame.minY, width: frame.width, height: frame.height)
            UIView.performWithoutAnimation {
                self.sharedSelectionMaskView.frame = target
                let radius = min(target.width, target.height) / 2
                self.sharedSelectionMaskView.layer.cornerRadius = radius
                self.sharedMaskGlassView.layer.cornerRadius = radius
            }
        case .ended:
            guard let target = selectionPreviewIndex else { return }
            selectionPreviewIndex = nil
            if target != currentIndex { select(target, userInitiated: true) }
            updateSelectionMaskFrame(to: currentIndex, animated: true)
        case .cancelled, .failed:
            cancelSelectionPreview()
        default: break
        }
    }

    func interruptSelectionAnimation() {
        guard let animator = selectionAnimator else { return }
        let presentationFrame = sharedSelectionMaskView.layer.presentation()?.frame
        selectionAnimationGeneration &+= 1
        animator.stopAnimation(true)
        selectionAnimator = nil
        if let presentationFrame { sharedSelectionMaskView.frame = presentationFrame }
        sharedMaskGlassView.transform = .identity
    }

    // G1 staging boundary: create/reconcile the transaction using stable real identities.
    // No callback or UIKit containment wiring until the G0 runtime gate is satisfied.
    func stageDynamicSelection(configs: [PTTabBarItemConfig], input: PTTabBarProjectionInput) throws {
        let transaction = tabBarState.dynamicSelection ?? PTTabBarDynamicSelectionTransaction()
        try transaction.reconcile(ids: configs.map(\.dynamicIdentity), input: input)
        tabBarState.dynamicSelection = transaction
    }

    /// Updates the visual selection without invoking selection callbacks.
    /// Used by PTBaseTabBarViewController when UIKit changes selectedIndex
    /// programmatically.
    @MainActor
    func synchronizeSelection(to index: Int) {
        guard index >= 0, index < items.count else { return }

        cancelSelectionPreview()
        let wasMinimized = minimizedCenterView.superview != nil
        if wasMinimized, currentIndex >= 0, currentIndex < items.count {
            items[currentIndex].restoreIconLayout()
        }

        if currentIndex != index { closeDynamicMenu(animated: false) }
        currentIndex = index
        for (itemIndex, item) in items.enumerated() {
            item.isSelectedItem = itemIndex == index
        }

        if wasMinimized {
            let selectedIcon = items[index].imageContent
            items[index].detachContentForMinimize()
            minimizedCenterView.addSubview(selectedIcon)
            selectedIcon.snp.remakeConstraints { make in
                make.center.equalToSuperview()
                let size = PTTabBarLayoutEngine.fittedSize(contentSize: items[index].resolvedContentSize,
                    inside: minimizedCenterView.bounds.size)
                make.size.equalTo(size)
            }
        }
        refreshDynamicProjection()
        updateSelectionMaskFrame(to: index, animated: false)
    }
    

    public func select(_ index: Int) {
        select(index, userInitiated: false)
    }

    public func select(_ index: Int, userInitiated: Bool = false) {
        guard index >= 0, index < items.count else { return }

        // 如果是重复点击
        if index == currentIndex {
            closeDynamicMenu(animated: true)
            for i in items.indices {
                items[i].isSelectedItem = i == index
            }
            didSelectIndex?(index)
            didSelectInsideIndex?(index)
            if userInitiated { PTFeedbackCenter.shared.emit(.selectionChanged) }
            return
        }

        // 1️⃣ 是否允许选中
        if let should = shouldSelectIndex, should(index) == false {
            return
        }

        // 2️⃣ 即将选中
        willSelectIndex?(index)

        // 3️⃣ 更新UI
        for (i, item) in items.enumerated() {
            item.isSelectedItem = (i == index)
        }

        closeDynamicMenu(animated: true)
        currentIndex = index
        refreshDynamicProjection()
        // 🌟 触发底色游标的丝滑平移过渡
        updateSelectionMaskFrame(to: index, animated: true)
        // 4️⃣ 已选中
        didSelectIndex?(index)
        didSelectInsideIndex?(index)
        if userInitiated { PTFeedbackCenter.shared.emit(.selectionChanged) }
    }
    
    // TAB-006: resolve the existing shared mask against a rendered slot, not the hidden item.
    // Staged only: the actual slot host must be installed before invoking this path.
    func dynamicSelectionFrame(id: String, projection: PTTabBarSlotProjection,
                               anchors: [UIView], container: UIView) -> CGRect? {
        guard let slot = projection.slot(for: id), anchors.indices.contains(slot),
              anchors[slot].isDescendant(of: container) else { return nil }
        let anchor = anchors[slot]
        let frame = anchor.convert(anchor.bounds, to: container)
        return PTTabBarLayoutEngine.selectionFrame(frame: frame,
                         insets: appearanceSnapshot.layout.tabSelectedMetailInsets)
    }

    // 🌟 新增核心算法：追踪目标 Item 并执行 Frame 平移动画
    func updateSelectionMaskFrame(to index: Int,
                                  animated: Bool,
                                  ensuringLayout: Bool = true) {
        guard appearanceSnapshot.layout.tabSelectedMetail,
              index >= 0,
              index < items.count else { return }
        
        guard selectionPreviewIndex == nil else { return }

        // 确保布局刷新完毕，拿到最真实的子视图 Frame
        if ensuringLayout {
            self.layoutIfNeeded()
        }
        
        let targetItem = items[index]
        guard let stackView = targetItem.superview else { return }
        
        // 决定计算坐标系的参考层
        let targetContainer = sharedSelectionMaskView.superview ?? self
        
        // 坐标系转换：把目标 Item 在 StackView 里的 frame 转换到当前参照层中
        let convertedFrame = stackView.convert(targetItem.frame, to: targetContainer)
        
        // English: Apply selection-only insets; item content geometry remains untouched.
        // Español: Aplica insets exclusivos de selección; la geometría del contenido no cambia.
        // 中文：只应用选中背景内缩，不影响项目内容几何尺寸。
        let finalFrame = PTTabBarLayoutEngine.selectionFrame(
            frame: convertedFrame,
            insets: appearanceSnapshot.layout.tabSelectedMetailInsets
        )
        
        let cornerRadius = min(finalFrame.width, finalFrame.height) / 2

        let frameChanged = sharedSelectionMaskView.frame != finalFrame
        let cornerRadiusChanged = sharedSelectionMaskView.layer.cornerRadius != cornerRadius
            || sharedMaskGlassView.layer.cornerRadius != cornerRadius
        guard frameChanged || cornerRadiusChanged else { return }
        
        let layoutUpdates = {
            self.sharedSelectionMaskView.frame = finalFrame
            self.sharedSelectionMaskView.layer.cornerRadius = cornerRadius
            self.sharedMaskGlassView.layer.cornerRadius = cornerRadius
            self.sharedMaskGlassView.layer.cornerCurve = .continuous
        }
        
        let style = resolvedSelectionAnimationStyle
        let config = selectionAnimationConfiguration
        let duration = config.duration.isFinite ? max(0, min(2, config.duration)) : 0.35
        if !animated || style == .none || UIAccessibility.isReduceMotionEnabled ||
            sharedSelectionMaskView.frame.isEmpty || duration == 0 {
            interruptSelectionAnimation()
            layoutUpdates()
            return
        }
        interruptSelectionAnimation()
        let damping = config.damping.isFinite ? min(1, max(0.1, config.damping)) : 0.75
        let animator: UIViewPropertyAnimator
        if style == .slide {
            animator = UIViewPropertyAnimator(duration: duration, curve: .easeInOut, animations: layoutUpdates)
        } else {
            animator = UIViewPropertyAnimator(duration: duration, dampingRatio: damping, animations: layoutUpdates)
        }
        if style == .liquid, config.allowsMorphing {
            let scale = config.maximumStretchScale.isFinite ? max(1, min(1.25, config.maximumStretchScale)) : 1.12
            let axis = adaptiveAxis == .verticalEdge
            sharedMaskGlassView.transform = CGAffineTransform(scaleX: axis ? 1 / scale : scale,
                                                              y: axis ? scale : 1 / scale)
            animator.addAnimations { self.sharedMaskGlassView.transform = .identity }
        }
        selectionAnimationGeneration &+= 1
        let generation = selectionAnimationGeneration
        selectionAnimator = animator
        animator.addCompletion { [weak self] _ in
            guard let self, self.selectionAnimationGeneration == generation else { return }
            self.selectionAnimator = nil
            self.sharedMaskGlassView.transform = .identity
        }
        animator.startAnimation()
    }

}

@MainActor
extension PTTabBarView: UIGestureRecognizerDelegate {
    public func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        guard gestureRecognizer === selectionPanGesture else { return true }
        guard selectionAnimationConfiguration.allowsInteractiveDragging,
              appearanceSnapshot.layout.tabSelectedMetail, adaptiveAxis == .horizontalClassic,
              minimizedCenterView.superview == nil, dynamicVisibleRealIndices.isEmpty,
              !dynamicMenuOpen, !isHidden,
              let pan = gestureRecognizer as? UIPanGestureRecognizer else { return false }
        let velocity = pan.velocity(in: self)
        guard abs(velocity.x) > abs(velocity.y) else { return false }
        let point = pan.location(in: self)
        let start = CGPoint(x: point.x - pan.translation(in: self).x,
                            y: point.y - pan.translation(in: self).y)
        return items.contains { item in
            !item.isHidden && item.alpha > 0.01 &&
            item.bounds.contains(convert(start, to: item))
        }
    }

    public func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        guard gestureRecognizer === selectionPanGesture else { return true }
        guard let touched = touch.view else { return false }
        return !items.contains { item in
            guard let badge = item.imageContent.badge,
                  item.imageContent.badgeConfig.canDragToDelete else { return false }
            return touched === badge || touched.isDescendant(of: badge)
        }
    }
}
