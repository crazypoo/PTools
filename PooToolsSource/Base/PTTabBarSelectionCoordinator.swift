// English: Selection synchronization and animated selection-surface geometry for PTTabBarView.
// Español: Sincronización de selección y geometría animada de la superficie seleccionada.
// 中文：集中处理 PTTabBarView 的选择同步和选中表面动画几何。

import UIKit
import QuartzCore

// English: Import the split Core target explicitly for feedback events in standalone SwiftPM builds.
// Español: Importa explícitamente el target Core dividido para los eventos de feedback en SwiftPM independiente.
// 中文：独立 SwiftPM 编译时，显式导入拆分后的 Core target 以发送反馈事件。
#if SWIFT_PACKAGE
import PToolsCore
#endif

public enum PTTabBarSelectionAnimationStyle: Sendable, Equatable {
    case automatic, none, slide, spring, liquid
}

/// Material used during interaction, independently of the persistent selected background.
public enum PTTabBarInteractionSurfaceStyle: Sendable, Equatable {
    case automatic, none, classic, material, glass
}

/// Motion and temporary interaction surface policy. The persistent selected
/// background still uses the existing layout appearance and its overrides.
public struct PTTabBarSelectionAnimationConfiguration: Sendable, Equatable {
    public var style: PTTabBarSelectionAnimationStyle = .automatic
    public var duration: TimeInterval = 0.35
    public var damping: CGFloat = 0.75
    /// Match the system's drag-to-select interaction on iOS 26 and later.
    /// Assign false explicitly to keep tap-only behavior, or true to opt in on older systems.
    public var allowsInteractiveDragging: Bool = {
        if #available(iOS 26.0, *) { return true }
        return false
    }()
    public var interactionSurfaceStyle: PTTabBarInteractionSurfaceStyle = .automatic
    public var allowsTransientSelectionSurface = true
    public var interactionSurfaceFadeDuration: TimeInterval = 0.2
    public var allowsMorphing = true
    public var maximumStretchScale: CGFloat = 1.12
    public var allowsHapticFeedback = true
    public var allowsBounce = true
    public var allowsPressFeedback = true
    public var allowsGlassFusion = true
    public var glassFusionSpacing: CGFloat = 8
    public var pressedScale: CGFloat = 0.96
    /// Small optical lift on press; does not change any item or selection layout frame.
    public var pressElevation: CGFloat = 2
    public var velocityForMaximumStretch: CGFloat = 900
    /// Display-synchronized elastic tracking, independent of the material.
    public var allowsElasticDragTracking = true
    public var dragTrackingResponse: TimeInterval = 0.105
    public var dragVelocitySmoothingDuration: TimeInterval = 0.055
    public var dragPredictionDuration: TimeInterval = 0.025
    public var dragLiftScale: CGFloat = 1.045
    public init() {}
}

/// Refresh-rate-independent critical spring, with a separate optical velocity.
struct PTTabBarDragMotion {
    var frame: CGRect
    var target: CGRect
    var velocity = CGPoint.zero
    var sizeVelocity = CGSize.zero
    var filteredSpeed: CGFloat = 0
    var inputSpeed: CGFloat = 0
    var lift: CGFloat = 0
    var initialTransform = CGAffineTransform.identity
    var rawAxisPosition: CGFloat = 0
    var axisLimits: ClosedRange<CGFloat>?
    var vertical = false

    init(frame: CGRect) {
        self.frame = frame
        target = frame
    }

    static func finite(_ value: CGFloat) -> CGFloat { value.isFinite ? value : 0 }

    static func spring(value: CGFloat, velocity: CGFloat, target: CGFloat,
                       frequency: CGFloat, dt: CGFloat) -> (CGFloat, CGFloat) {
        let displacement = value - target
        let coefficient = velocity + frequency * displacement
        let decay = exp(-frequency * dt)
        return (target + (displacement + coefficient * dt) * decay,
                (velocity - frequency * coefficient * dt) * decay)
    }

    mutating func step(dt rawDelta: TimeInterval, configuration: PTTabBarSelectionAnimationConfiguration) {
        guard rawDelta.isFinite, rawDelta > 0 else { return }
        let dt = CGFloat(min(rawDelta, 0.1))
        let response = configuration.dragTrackingResponse
        let frequency = 4 / CGFloat(response.isFinite ? min(0.30, max(0.055, response)) : 0.105)
        let smoothing = configuration.dragVelocitySmoothingDuration
        let tau = CGFloat(smoothing.isFinite ? min(0.20, max(0.012, smoothing)) : 0.055)
        filteredSpeed += (min(2500, max(-2500, Self.finite(inputSpeed))) - filteredSpeed) * (1 - exp(-dt / tau))
        lift += (1 - lift) * (1 - exp(-dt / 0.055))
        var predicted = target
        if let limits = axisLimits {
            let value = configuration.dragPredictionDuration
            let prediction = CGFloat(value.isFinite ? min(0.06, max(0, value)) : 0.025)
            let lead = min(16, max(-16, filteredSpeed * prediction))
            let position = Self.resisted(rawAxisPosition + lead, lower: limits.lowerBound, upper: limits.upperBound)
            if vertical { predicted.origin.y = position } else { predicted.origin.x = position }
        }
        let (x, vx) = Self.spring(value: frame.midX, velocity: velocity.x, target: predicted.midX, frequency: frequency, dt: dt)
        let (y, vy) = Self.spring(value: frame.midY, velocity: velocity.y, target: predicted.midY, frequency: frequency, dt: dt)
        let (w, vw) = Self.spring(value: frame.width, velocity: sizeVelocity.width, target: target.width, frequency: frequency, dt: dt)
        let (h, vh) = Self.spring(value: frame.height, velocity: sizeVelocity.height, target: target.height, frequency: frequency, dt: dt)
        let width = max(0, w), height = max(0, h)
        frame = CGRect(x: x - width / 2, y: y - height / 2, width: width, height: height)
        velocity = CGPoint(x: vx, y: vy)
        sizeVelocity = CGSize(width: vw, height: vh)
    }

    static func interpolatedFrame(at coordinate: CGFloat, frames: [CGRect], vertical: Bool) -> CGRect? {
        let axis: (CGRect) -> CGFloat = { vertical ? $0.midY : $0.midX }
        let ordered = frames.sorted { axis($0) < axis($1) }
        guard let first = ordered.first, let last = ordered.last else { return nil }
        if coordinate <= axis(first) { return first }
        if coordinate >= axis(last) { return last }
        for (a, b) in zip(ordered, ordered.dropFirst()) where coordinate <= axis(b) {
            let t = min(1, max(0, (coordinate - axis(a)) / max(0.001, axis(b) - axis(a))))
            let u = t * t * (3 - 2 * t)
            return CGRect(x: a.minX + (b.minX - a.minX) * u,
                          y: a.minY + (b.minY - a.minY) * u,
                          width: a.width + (b.width - a.width) * u,
                          height: a.height + (b.height - a.height) * u)
        }
        return last
    }

    static func resisted(_ value: CGFloat, lower: CGFloat, upper: CGFloat) -> CGFloat {
        let high = max(lower, upper)
        if value < lower {
            let d = lower - value
            return lower - 10 * d / (d + 30)
        }
        if value > high {
            let d = value - high
            return high + 10 * d / (d + 30)
        }
        return value
    }

    static func blend(from a: CGAffineTransform, to b: CGAffineTransform, progress: CGFloat) -> CGAffineTransform {
        let t = min(1, max(0, progress))
        return CGAffineTransform(a: a.a + (b.a - a.a) * t, b: a.b + (b.b - a.b) * t,
            c: a.c + (b.c - a.c) * t, d: a.d + (b.d - a.d) * t,
            tx: a.tx + (b.tx - a.tx) * t, ty: a.ty + (b.ty - a.ty) * t)
    }

    static func normalizedReleaseVelocity(_ velocity: CGFloat, distance: CGFloat) -> CGFloat {
        guard velocity.isFinite, distance.isFinite, abs(distance) >= 2 else { return 0 }
        return min(6, max(-6, velocity / distance))
    }
}

/// DisplayLink retains its target, so use a weak owner proxy.
@MainActor
final class PTTabBarDragDisplayProxy: NSObject {
    weak var bar: PTTabBarView?
    init(bar: PTTabBarView) { self.bar = bar }
    @objc func tick(_ link: CADisplayLink) {
        guard let bar else { link.invalidate(); return }
        bar.advanceSelectionDrag(link)
    }
}

@MainActor
extension PTTabBarView {

    var hasPersistentSelectionSurface: Bool { appearanceSnapshot.layout.tabSelectedMetail }

    var allowsTransientSelectionSurface: Bool {
        selectionAnimationConfiguration.allowsTransientSelectionSurface &&
        selectionAnimationConfiguration.interactionSurfaceStyle != .none
    }

    var hasSelectionSurface: Bool { hasPersistentSelectionSurface || allowsTransientSelectionSurface }

    var interactionSelectionVisualStyle: PTVisualStyle {
        guard allowsTransientSelectionSurface else { return selectedSurfaceVisualStyle }
        switch selectionAnimationConfiguration.interactionSurfaceStyle {
        case .none: return selectedSurfaceVisualStyle
        case .classic: return .classic
        case .material: return .material
        case .glass: return .glass
        case .automatic:
            if let explicit = appearanceSnapshot.layout.tabSelectedMetailStyle { return explicit }
            if !hasPersistentSelectionSurface {
                if #available(iOS 26.0, *) { return .glass }
            }
            return selectedSurfaceVisualStyle
        }
    }

    private var renderedSelectionVisualStyle: PTVisualStyle {
        if hasPersistentSelectionSurface && !selectionInteractionActive { return selectedSurfaceVisualStyle }
        return interactionSelectionVisualStyle
    }

    var resolvedSelectionAnimationStyle: PTTabBarSelectionAnimationStyle {
        if selectionAnimationConfiguration.style != .automatic { return selectionAnimationConfiguration.style }
        #if compiler(>=6.2)
        if #available(iOS 26.0, *),
           interactionSelectionVisualStyle == .automatic || interactionSelectionVisualStyle == .glass {
            return .liquid
        }
        #endif
        return .spring
    }

    func refreshSelectionMaterial() {
        selectionPanGesture.isEnabled = selectionAnimationConfiguration.allowsInteractiveDragging
        guard hasSelectionSurface, selectionFusionView.superview === sharedSelectionMaskView else { return }
        selectionMaterialNeedsRefresh = false
        let visualStyle = renderedSelectionVisualStyle
        let color = appearanceSnapshot.layout.tabSelectedMetailColor
        PTVisualStyleResolver.apply(to: sharedMaskGlassView, style: visualStyle,
            blurStyle: .systemUltraThinMaterialDark, fallbackColor: color,
            interactive: resolvedSelectionAnimationStyle == .liquid)
        #if compiler(>=6.2)
        if #available(iOS 26.0, *), let effect = sharedMaskGlassView.effect as? UIGlassEffect {
            effect.tintColor = color
            sharedMaskGlassView.effect = effect
            sharedSelectionMaskView.backgroundColor = .clear
            sharedSelectionMaskView.clipsToBounds = false
            if resolvedSelectionAnimationStyle == .liquid && selectionAnimationConfiguration.allowsGlassFusion {
                let fusion = UIGlassContainerEffect()
                let spacing = selectionAnimationConfiguration.glassFusionSpacing
                fusion.spacing = spacing.isFinite ? min(32, max(0, spacing)) : 8
                selectionFusionView.effect = fusion
                let trail = UIGlassEffect(style: .regular)
                trail.tintColor = color
                selectionTrailView.effect = trail
            } else {
                selectionFusionView.effect = nil
                selectionTrailView.effect = nil
            }
            return
        }
        #endif
        selectionFusionView.effect = nil
        selectionTrailView.effect = nil
        let morphSolid = visualStyle == .classic && resolvedSelectionAnimationStyle == .liquid
        // Preserve the historical persistent fallback composition; transient
        // feedback uses one tint layer and does not alter the stored appearance.
        sharedSelectionMaskView.backgroundColor = hasPersistentSelectionSurface && !morphSolid ? color : .clear
        sharedSelectionMaskView.clipsToBounds = !(morphSolid || (!hasPersistentSelectionSurface && resolvedSelectionAnimationStyle == .liquid))
    }

    private var permitsLiquidMotion: Bool {
        resolvedSelectionAnimationStyle == .liquid && !UIAccessibility.isReduceMotionEnabled &&
            hasSelectionSurface
    }

    private var canPresentSelectionSurface: Bool {
        hasSelectionSurface && sharedSelectionMaskView.superview != nil &&
        minimizedCenterView.superview == nil && !isHidden && !dynamicMenuOpen &&
        !items.isEmpty
    }

    /// A single surface is reused across all phases. Only its active material
    /// and idle visibility change. No per-frame effect allocation.
    func beginSelectionInteraction() {
        guard canPresentSelectionSurface else { return }
        selectionFadeAnimator?.stopAnimation(true)
        selectionFadeAnimator = nil
        sharedSelectionMaskView.layer.removeAllAnimations()
        let previousStyle = renderedSelectionVisualStyle
        selectionInteractionActive = true
        if previousStyle != renderedSelectionVisualStyle || selectionMaterialNeedsRefresh { refreshSelectionMaterial() }
        sharedSelectionMaskView.alpha = 1
        sharedSelectionMaskView.isHidden = false
    }

    func settleSelectionSurface(animated: Bool) {
        selectionFadeAnimator?.stopAnimation(true)
        selectionFadeAnimator = nil
        let previousStyle = renderedSelectionVisualStyle
        selectionInteractionActive = false
        if previousStyle != renderedSelectionVisualStyle { refreshSelectionMaterial() }
        if hasPersistentSelectionSurface && sharedSelectionMaskView.superview != nil &&
            minimizedCenterView.superview == nil && !items.isEmpty {
            sharedSelectionMaskView.alpha = 1
            sharedSelectionMaskView.isHidden = false
            return
        }
        let value = selectionAnimationConfiguration.interactionSurfaceFadeDuration
        let duration = value.isFinite ? min(1, max(0, value)) : 0.2
        guard animated, duration > 0, resolvedSelectionAnimationStyle != .none,
              !UIAccessibility.isReduceMotionEnabled,
              canPresentSelectionSurface, !sharedSelectionMaskView.isHidden else {
            sharedSelectionMaskView.isHidden = true
            sharedSelectionMaskView.alpha = minimizedCenterView.superview == nil ? 1 : 0
            return
        }
        let generation = selectionAnimationGeneration
        // UIKit visual effects should not have their parent alpha animated below
        // one. Remove the effect through UIKit's effect transition instead;
        // restore the configured effect on the next interaction.
        let hasEffect = sharedMaskGlassView.effect != nil
        if hasEffect { selectionMaterialNeedsRefresh = true }
        let animator = UIViewPropertyAnimator(duration: duration, curve: .easeOut) {
            if hasEffect {
                self.sharedMaskGlassView.effect = nil
                self.sharedMaskGlassView.backgroundColor = .clear
            } else {
                self.sharedSelectionMaskView.alpha = 0
            }
        }
        selectionFadeAnimator = animator
        animator.addCompletion { [weak self, weak animator] _ in
            guard let self, self.selectionAnimationGeneration == generation,
                  self.selectionFadeAnimator === animator else { return }
            self.selectionFadeAnimator = nil
            self.sharedSelectionMaskView.isHidden = true
            self.sharedSelectionMaskView.alpha = 1
        }
        animator.startAnimation()
    }

    static func selectionStretch(velocity: CGFloat, configuration: PTTabBarSelectionAnimationConfiguration) -> CGFloat {
        let maximum = configuration.maximumStretchScale.isFinite ? min(1.25, max(1, configuration.maximumStretchScale)) : 1.12
        let reference = configuration.velocityForMaximumStretch.isFinite ? max(1, configuration.velocityForMaximumStretch) : 900
        let speed = velocity.isFinite ? abs(velocity) : 0
        return 1 + (maximum - 1) * min(1, speed / reference)
    }

    private func applyLiquidDeformation(velocity: CGFloat, lift: CGFloat = 0) {
        guard permitsLiquidMotion, selectionAnimationConfiguration.allowsMorphing else { return }
        let config = selectionAnimationConfiguration
        let scale = Self.selectionStretch(velocity: velocity, configuration: config)
        let vertical = selectionUsesVerticalAxis
        let liftScale = config.dragLiftScale.isFinite ? min(1.12, max(1, config.dragLiftScale)) : 1.045
        let expansion = 1 + (liftScale - 1) * min(1, max(0, lift))
        let elevation = config.pressElevation.isFinite ? min(6, max(0, config.pressElevation)) : 2
        let crossScale = expansion / sqrt(scale)
        let axisScale = expansion * scale
        sharedMaskGlassView.transform = CGAffineTransform(translationX: vertical ? -elevation * lift : 0,
            y: vertical ? 0 : -elevation * lift)
            .scaledBy(x: vertical ? crossScale : axisScale, y: vertical ? axisScale : crossScale)
        let rect = sharedSelectionMaskView.bounds
        let reference = config.velocityForMaximumStretch.isFinite ? max(1, config.velocityForMaximumStretch) : 900
        let signed = min(1, max(-1, PTTabBarDragMotion.finite(velocity) / reference))
        let strength = abs(signed)
        let amount = strength * strength * (3 - 2 * strength)
        let diameter = min(rect.width, rect.height) * 0.72 * amount
        guard selectionTrailView.effect != nil, diameter > 0.5 else {
            selectionTrailView.isHidden = true
            selectionTrailView.bounds.size = .zero
            return
        }
        let displacement = -(vertical ? rect.height : rect.width) * 0.48 * signed
        selectionTrailView.bounds = CGRect(x: 0, y: 0, width: diameter, height: diameter)
        selectionTrailView.center = CGPoint(x: rect.midX + (vertical ? 0 : displacement),
                                            y: rect.midY + (vertical ? displacement : 0))
        selectionTrailView.layer.cornerRadius = diameter / 2
        selectionTrailView.layer.cornerCurve = .continuous
        selectionTrailView.isHidden = false
    }

    private var pressedSelectionTransform: CGAffineTransform {
        let value = selectionAnimationConfiguration.pressedScale
        let scale = value.isFinite ? min(1.15, max(0.85, value)) : 0.96
        let elevation = selectionAnimationConfiguration.pressElevation
        let lift = elevation.isFinite ? min(6, max(0, elevation)) : 2
        return CGAffineTransform(translationX: 0, y: -lift).scaledBy(x: scale, y: scale)
    }

    func beginSelectionPress(at index: Int) {
        guard permitsLiquidMotion, canPresentSelectionSurface,
              selectionAnimationConfiguration.allowsPressFeedback,
              selectionDisplayIndex(for: currentIndex) == index,
              (usesScrollableFallback || selectionDragIndices.contains(index)),
              selectionPreviewIndex == nil, selectionAnimator == nil else { return }
        interruptSelectionAnimation()
        updateSelectionMaskFrame(to: currentIndex, animated: false)
        beginSelectionInteraction()
        selectionPressActive = true
        let transform = pressedSelectionTransform
        UIView.animate(withDuration: 0.12, delay: 0, options: [.beginFromCurrentState, .allowUserInteraction]) {
            self.sharedMaskGlassView.transform = transform
        }
    }

    func endSelectionPress() {
        guard selectionPressActive else { return }
        selectionPressActive = false
        guard selectionPreviewIndex == nil, selectionAnimator == nil else { return }
        if UIAccessibility.isReduceMotionEnabled {
            sharedMaskGlassView.transform = .identity
            settleSelectionSurface(animated: false)
            return
        }
        selectionFeedbackActive = true
        let generation = selectionAnimationGeneration
        UIView.animate(withDuration: 0.16, delay: 0, options: [.beginFromCurrentState, .allowUserInteraction], animations: {
            self.sharedMaskGlassView.transform = .identity
        }, completion: { [weak self] _ in
            guard let self, self.selectionAnimationGeneration == generation else { return }
            self.selectionFeedbackActive = false
            self.settleSelectionSurface(animated: true)
        })
    }

    func repeatSelectionFeedback() {
        guard permitsLiquidMotion, canPresentSelectionSurface,
              selectionAnimationConfiguration.allowsPressFeedback,
              selectionAnimator == nil else { return }
        interruptSelectionAnimation()
        updateSelectionMaskFrame(to: currentIndex, animated: false)
        beginSelectionInteraction()
        let transform = pressedSelectionTransform
        selectionFeedbackActive = true
        let generation = selectionAnimationGeneration
        UIView.animateKeyframes(withDuration: 0.24, delay: 0,
                                options: [.beginFromCurrentState, .allowUserInteraction], animations: {
            UIView.addKeyframe(withRelativeStartTime: 0, relativeDuration: 0.4) {
                self.sharedMaskGlassView.transform = transform
            }
            UIView.addKeyframe(withRelativeStartTime: 0.4, relativeDuration: 0.6) {
                self.sharedMaskGlassView.transform = .identity
            }
        }, completion: { [weak self] _ in
            guard let self, self.selectionAnimationGeneration == generation else { return }
            self.selectionFeedbackActive = false
            self.settleSelectionSurface(animated: true)
        })
    }

    func cancelSelectionPreview() {
        let hadPreview = selectionPreviewIndex != nil
        let hadInteraction = selectionPressActive || selectionFeedbackActive || selectionInteractionActive
        selectionPreviewIndex = nil
        selectionReleaseVelocity = 0
        if hadPreview || hadInteraction {
            interruptSelectionAnimation()
            updateSelectionMaskFrame(to: currentIndex, animated: false, ensuringLayout: false)
        }
    }

    /// Gesture eligibility is independent of the persistent selection decoration.
    var canTrackSelectionDrag: Bool {
        selectionAnimationConfiguration.allowsInteractiveDragging &&
        !isHidden && alpha > 0.01 && isUserInteractionEnabled &&
        minimizedCenterView.superview == nil && !dynamicMenuOpen &&
        selectionDragIndices.count > 1
    }

    private var selectionDragTargets: [(index: Int, frame: CGRect)] {
        selectionDragIndices.compactMap { index in
            guard items.indices.contains(index) else { return nil }
            let item = items[index]
            guard !item.isHidden, item.alpha > 0.01, item.isUserInteractionEnabled,
                  item.isEnabled, item.isDescendant(of: self) else { return nil }
            let rect = item.convert(item.bounds, to: self)
            return rect.isEmpty ? nil : (index, rect)
        }
    }

    /// A release must hit an actual selectable slot. The independent action,
    /// overflow representative, and space outside the bar never commit a tab.
    func selectionDragIndex(at point: CGPoint) -> Int? {
        selectionDragTargets.first { $0.frame.contains(point) }?.index
    }

    /// Preview only; no selected controller, Lottie selection, or business callback changes.
    @discardableResult
    func updateSelectionDragPreview(at point: CGPoint, velocity: CGFloat, grabPoint: CGPoint? = nil) -> Bool {
        guard canTrackSelectionDrag else { return false }
        let candidates = selectionDragTargets
        guard candidates.count > 1 else { return false }
        let vertical = selectionUsesVerticalAxis
        let extent = candidates.reduce(CGRect.null) { $0.union($1.frame) }
        // Allow a finger to drift slightly off-axis, but cancel a gesture that
        // leaves the row entirely instead of navigating unexpectedly.
        let cross: CGFloat = vertical ? point.x : point.y
        let crossMin = vertical ? extent.minX : extent.minY
        let crossMax = vertical ? extent.maxX : extent.maxY
        guard cross >= crossMin - 28, cross <= crossMax + 28 else { return false }
        guard let nearest = candidates.min(by: {
            abs((vertical ? $0.frame.midY : $0.frame.midX) - (vertical ? point.y : point.x)) <
            abs((vertical ? $1.frame.midY : $1.frame.midX) - (vertical ? point.y : point.x))
        }) else { return false }
        let starting = selectionPreviewIndex == nil
        let initialTransform = starting
            ? (sharedMaskGlassView.layer.presentation()?.affineTransform() ?? sharedMaskGlassView.transform)
            : .identity
        if starting {
            interruptSelectionAnimation(preservingSurface: true)
            beginSelectionInteraction()
        }
        selectionPreviewIndex = nearest.index
        guard hasSelectionSurface, let host = sharedSelectionMaskView.superview else { return true }
        let frames = candidates.map { PTTabBarLayoutEngine.selectionFrame(frame: convert($0.frame, to: host),
            insets: appearanceSnapshot.layout.tabSelectedMetailInsets) }
        let range = convert(extent, to: host)
        let location = convert(point, to: host)
        let elastic = permitsLiquidMotion && selectionAnimationConfiguration.allowsElasticDragTracking && window != nil
        if starting {
            selectionDragGrabOffset = 0
            if elastic, let grabPoint,
               selectionDragIndex(at: grabPoint) == selectionDisplayIndex(for: currentIndex),
               !sharedSelectionMaskView.frame.isEmpty {
                let grab = convert(grabPoint, to: host)
                let frame = sharedSelectionMaskView.frame
                selectionDragGrabOffset = (vertical ? frame.midY - grab.y : frame.midX - grab.x)
            }
        }
        let coordinate = (vertical ? location.y : location.x) + selectionDragGrabOffset
        guard let frame = PTTabBarDragMotion.interpolatedFrame(at: coordinate, frames: frames, vertical: vertical) else { return false }
        let lower = vertical ? range.minY : range.minX
        let upper = vertical ? range.maxY : range.maxX
        let length = vertical ? frame.height : frame.width
        let speed = PTTabBarDragMotion.finite(velocity)
        let raw = coordinate - length / 2
        let position = elastic ? PTTabBarDragMotion.resisted(raw, lower: lower, upper: upper - length)
            : min(max(raw, lower), max(lower, upper - length))
        let target = CGRect(x: vertical ? frame.minX : position, y: vertical ? position : frame.minY,
                            width: frame.width, height: frame.height)
        if elastic {
            if selectionDragMotion == nil {
                let source = sharedSelectionMaskView.frame
                selectionDragMotion = PTTabBarDragMotion(frame: source.isEmpty ? target : source)
                selectionDragMotion?.initialTransform = initialTransform
            }
            selectionDragMotion?.target = target
            selectionDragMotion?.rawAxisPosition = raw
            selectionDragMotion?.axisLimits = lower...max(lower, upper - length)
            selectionDragMotion?.vertical = vertical
            selectionDragMotion?.inputSpeed = speed
            selectionDragLastInputTime = CACurrentMediaTime()
            startSelectionDragTracking()
        } else {
            renderSelectionDrag(frame: target, velocity: speed, lift: 0)
        }
        return true
    }

    private func startSelectionDragTracking() {
        if let link = selectionDragDisplayLink {
            link.isPaused = false
            return
        }
        let proxy = PTTabBarDragDisplayProxy(bar: self)
        let link = CADisplayLink(target: proxy, selector: #selector(PTTabBarDragDisplayProxy.tick(_:)))
        let maximum = Float(max(1, window?.screen.maximumFramesPerSecond ?? 60))
        link.preferredFrameRateRange = CAFrameRateRange(minimum: min(60, maximum), maximum: maximum, preferred: maximum)
        selectionDragLastTimestamp = 0
        selectionDragDisplayLink = link
        link.add(to: .main, forMode: .common)
    }

    func stopSelectionDragTracking() {
        selectionDragDisplayLink?.invalidate()
        selectionDragDisplayLink = nil
        selectionDragMotion = nil
        selectionDragLastTimestamp = 0
        selectionDragLastInputTime = 0
        selectionDragGrabOffset = 0
    }

    func advanceSelectionDrag(_ link: CADisplayLink) {
        // A late callback from an invalidated link cannot stop its successor.
        guard selectionDragDisplayLink === link else { link.invalidate(); return }
        guard selectionPreviewIndex != nil, canTrackSelectionDrag, permitsLiquidMotion,
              window != nil, var motion = selectionDragMotion else {
            cancelSelectionPreview()
            stopSelectionDragTracking()
            return
        }
        let dt = selectionDragLastTimestamp > 0 ? link.targetTimestamp - selectionDragLastTimestamp :
            link.targetTimestamp - link.timestamp
        selectionDragLastTimestamp = link.targetTimestamp
        if CACurrentMediaTime() - selectionDragLastInputTime > 0.055 { motion.inputSpeed = 0 }
        motion.step(dt: dt, configuration: selectionAnimationConfiguration)
        selectionDragMotion = motion
        renderSelectionDrag(frame: motion.frame, velocity: motion.filteredSpeed, lift: motion.lift,
                            initialTransform: motion.initialTransform)
        let error = abs(motion.frame.midX - motion.target.midX) + abs(motion.frame.midY - motion.target.midY)
            + abs(motion.frame.width - motion.target.width) + abs(motion.frame.height - motion.target.height)
        if error < 0.05, abs(motion.velocity.x) + abs(motion.velocity.y) < 0.5,
           abs(motion.filteredSpeed) < 0.5, abs(motion.inputSpeed) < 0.5, motion.lift > 0.995 {
            // Release the run-loop registration while stationary; an incoming
            // touch event restarts it without losing the settled motion state.
            link.invalidate()
            selectionDragDisplayLink = nil
            selectionDragLastTimestamp = 0
        }
    }

    private func renderSelectionDrag(frame: CGRect, velocity: CGFloat, lift: CGFloat,
                                     initialTransform: CGAffineTransform? = nil) {
        UIView.performWithoutAnimation {
            let sizeChanged = self.sharedSelectionMaskView.bounds.size != frame.size
            self.sharedSelectionMaskView.frame = frame
            if sizeChanged { self.sharedSelectionMaskView.layoutIfNeeded() }
            let radius = min(frame.width, frame.height) / 2
            self.sharedSelectionMaskView.layer.cornerRadius = radius
            self.sharedMaskGlassView.layer.cornerRadius = radius
            self.sharedMaskGlassView.layer.cornerCurve = .continuous
            self.applyLiquidDeformation(velocity: velocity, lift: lift)
            if let initialTransform, self.selectionAnimationConfiguration.allowsMorphing {
                self.sharedMaskGlassView.transform = PTTabBarDragMotion.blend(from: initialTransform,
                    to: self.sharedMaskGlassView.transform, progress: min(1, lift * 2))
            }
        }
    }

    @objc func handleSelectionPan(_ gesture: UIPanGestureRecognizer) {
        if gesture.state == .cancelled || gesture.state == .failed {
            cancelSelectionPreview()
            return
        }
        guard gesture.state == .began || selectionPreviewIndex != nil else { return }
        guard canTrackSelectionDrag else { cancelSelectionPreview(); return }
        let point = gesture.location(in: self)
        let velocity = gesture.velocity(in: self)
        let speed = selectionUsesVerticalAxis ? velocity.y : velocity.x
        switch gesture.state {
        case .began:
            let translation = gesture.translation(in: self)
            let grab = CGPoint(x: point.x - translation.x, y: point.y - translation.y)
            if !updateSelectionDragPreview(at: point, velocity: speed, grabPoint: grab) { cancelSelectionPreview() }
        case .changed:
            if !updateSelectionDragPreview(at: point, velocity: speed) { cancelSelectionPreview() }
        case .ended:
            finishSelectionPreview(at: selectionDragIndex(at: point), velocity: speed)
        default: break
        }
    }

    /// Shared release transaction, also exercisable without synthesizing private UIKit touch events.
    func finishSelectionPreview(at index: Int?, velocity: CGFloat) {
        guard selectionPreviewIndex != nil else { return }
        // Protect the finger-tracked position from a passive layout pass between
        // clearing preview state and committing the normal selection transaction.
        let previousPending = selectionTransitionPending
        selectionTransitionPending = true
        defer { selectionTransitionPending = previousPending; selectionReleaseVelocity = 0 }
        let tracked = selectionDragMotion
        let renderedSpeed = tracked.map { selectionUsesVerticalAxis ? $0.velocity.y : $0.velocity.x }
        let fingerSpeed = PTTabBarDragMotion.finite(velocity)
        // Blend in a little final finger velocity when the tracker is active;
        // retain its dominant actual momentum instead of jumping to raw input.
        selectionReleaseVelocity = renderedSpeed.map { $0 * 0.85 + fingerSpeed * 0.15 } ?? fingerSpeed
        selectionReleaseFromDrag = true
        defer { selectionReleaseFromDrag = false }
        stopSelectionDragTracking()
        selectionPreviewIndex = nil
        guard canTrackSelectionDrag, let index, selectionDragIndices.contains(index),
              items.indices.contains(index), items[index].isEnabled else {
            updateSelectionMaskFrame(to: currentIndex, animated: true)
            return
        }
        if index != currentIndex { select(index, userInitiated: true) }
        if selectionAnimator == nil { updateSelectionMaskFrame(to: currentIndex, animated: true) }
    }

    func interruptSelectionAnimation(preservingSurface: Bool = false) {
        stopSelectionDragTracking()
        selectionAnimationGeneration &+= 1
        selectionFadeAnimator?.stopAnimation(true)
        selectionFadeAnimator = nil
        if let animator = selectionAnimator {
            let presentationFrame = sharedSelectionMaskView.layer.presentation()?.frame
            animator.stopAnimation(true)
            selectionAnimator = nil
            if let presentationFrame { sharedSelectionMaskView.frame = presentationFrame }
        }
        selectionTargetFrame = nil
        selectionPressActive = false
        selectionFeedbackActive = false
        sharedMaskGlassView.layer.removeAllAnimations()
        sharedMaskGlassView.transform = .identity
        selectionTrailView.isHidden = true
        if !preservingSurface { settleSelectionSurface(animated: false) }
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

        // UIKit may echo the just-committed index from didSelectIndex (or
        // selectedViewController) while the shared mask is still moving.
        // This is an acknowledgement, not a new selection transaction.
        if index == currentIndex, selectionPreviewIndex == nil,
           selectionTransitionPending || selectionAnimator != nil || selectionFeedbackActive {
            return
        }

        selectionRequestGeneration &+= 1
        let request = selectionRequestGeneration
        let targetItem = items[index]
        func isCurrentRequest() -> Bool {
            selectionRequestGeneration == request && items.indices.contains(index) && items[index] === targetItem
        }
        cancelSelectionPreview()
        interruptSelectionAnimation()
        let wasMinimized = minimizedCenterView.superview != nil

        if currentIndex != index { closeDynamicMenu(animated: false) }
        guard isCurrentRequest() else { return }
        currentIndex = index
        for (itemIndex, item) in items.enumerated() {
            item.isSelectedItem = itemIndex == index
            guard isCurrentRequest() else { return }
        }

        if wasMinimized { moveMinimizedContent(to: index) }
        guard isCurrentRequest() else { return }
        refreshDynamicProjection()
        guard isCurrentRequest() else { return }
        revealSelectedScrollableTab(animated: false)
        // A genuinely different UIKit selection can supersede a callback
        // synchronously. Only passive layout is blocked by the pending gate.
        updateSelectionMaskFrame(to: index, animated: false, allowsPendingTransition: true)
    }
    

    public func select(_ index: Int) {
        select(index, userInitiated: false)
    }

    public func select(_ index: Int, userInitiated: Bool = false) {
        guard index >= 0, index < items.count else { return }
        // Explicit selection supersedes an in-flight drag. Its eventual release
        // must not switch back to the stale preview index.
        if selectionPreviewIndex != nil { cancelSelectionPreview() }
        selectionRequestGeneration &+= 1
        let request = selectionRequestGeneration
        let targetItem = items[index]
        func isCurrentRequest() -> Bool {
            selectionRequestGeneration == request && items.indices.contains(index) && items[index] === targetItem
        }

        // 如果是重复点击
        if index == currentIndex {
            closeDynamicMenu(animated: true)
            guard isCurrentRequest() else { return }
            if userInitiated { repeatSelectionFeedback() }
            for i in items.indices {
                items[i].isSelectedItem = i == index
                guard isCurrentRequest() else { return }
            }
            didSelectIndex?(index)
            guard isCurrentRequest() else { return }
            didSelectInsideIndex?(index)
            if userInitiated && selectionAnimationConfiguration.allowsHapticFeedback { PTFeedbackCenter.shared.emit(.selectionChanged) }
            return
        }

        // 1️⃣ 是否允许选中
        if let should = shouldSelectIndex, should(index) == false {
            return
        }
        guard isCurrentRequest() else { return }

        // Resolve any pending old geometry before committing the new selection.
        layoutIfNeeded()
        guard isCurrentRequest() else { return }
        let previousPending = selectionTransitionPending
        selectionTransitionPending = true
        defer { selectionTransitionPending = previousPending }

        // 2️⃣ 即将选中
        willSelectIndex?(index)
        guard isCurrentRequest() else { return }

        // 3️⃣ 更新UI
        closeDynamicMenu(animated: true)
        guard isCurrentRequest() else { return }
        currentIndex = index
        for (i, item) in items.enumerated() {
            item.isSelectedItem = (i == index)
            guard isCurrentRequest() else { return }
        }
        if minimizedCenterView.superview != nil { moveMinimizedContent(to: index) }
        guard isCurrentRequest() else { return }
        refreshDynamicProjection()
        guard isCurrentRequest() else { return }
        revealSelectedScrollableTab(animated: true)
        // 🌟 触发底色游标的丝滑平移过渡
        updateSelectionMaskFrame(to: index, animated: true)
        // 4️⃣ 已选中
        didSelectIndex?(index)
        guard isCurrentRequest() else { return }
        didSelectInsideIndex?(index)
        if userInitiated && selectionAnimationConfiguration.allowsHapticFeedback { PTFeedbackCenter.shared.emit(.selectionChanged) }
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
                                  ensuringLayout: Bool = true,
                                  allowsPendingTransition: Bool = false) {
        guard hasSelectionSurface,
              index >= 0, index < items.count else { return }
        
        guard selectionPreviewIndex == nil, minimizedCenterView.superview == nil,
              sharedSelectionMaskView.superview != nil else { return }
        if selectionTransitionPending && !animated && !allowsPendingTransition { return }

        // 确保布局刷新完毕，拿到最真实的子视图 Frame
        if ensuringLayout {
            self.layoutIfNeeded()
        }
        
        guard let displayIndex = selectionDisplayIndex(for: index),
              items.indices.contains(displayIndex) else { return }
        let targetItem = items[displayIndex]
        guard targetItem.isDescendant(of: self), let stackView = targetItem.superview else { return }
        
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
        if !animated, selectionAnimator != nil, selectionTargetFrame == finalFrame { return }
        if !animated, (selectionPressActive || selectionFeedbackActive || selectionFadeAnimator != nil),
           !frameChanged && !cornerRadiusChanged { return }
        let deformed = sharedMaskGlassView.transform != .identity || !selectionTrailView.isHidden
        guard frameChanged || cornerRadiusChanged || deformed else {
            if animated && selectionInteractionActive {
                settleSelectionSurface(animated: true)
            } else if !animated && !selectionInteractionActive && selectionFadeAnimator == nil {
                settleSelectionSurface(animated: false)
            }
            return
        }
        
        let layoutUpdates = {
            self.sharedSelectionMaskView.frame = finalFrame
            self.sharedSelectionMaskView.layer.cornerRadius = cornerRadius
            self.sharedMaskGlassView.layer.cornerRadius = cornerRadius
            self.sharedMaskGlassView.layer.cornerCurve = .continuous
        }
        
        let style = resolvedSelectionAnimationStyle
        let config = selectionAnimationConfiguration
        let releasingDrag = animated && selectionReleaseFromDrag
        let releaseVelocity = releasingDrag ? selectionReleaseVelocity : 0
        if releasingDrag {
            // Consume once, before callbacks can start a nested selection.
            selectionReleaseFromDrag = false
            selectionReleaseVelocity = 0
        }
        let duration = config.duration.isFinite ? max(0, min(2, config.duration)) : 0.35
        if !animated || !canPresentSelectionSurface || style == .none || UIAccessibility.isReduceMotionEnabled ||
            sharedSelectionMaskView.frame.isEmpty || duration == 0 {
            interruptSelectionAnimation()
            layoutUpdates()
            sharedMaskGlassView.transform = .identity
            selectionTrailView.isHidden = true
            settleSelectionSurface(animated: false)
            return
        }
        // Preserve the exact on-screen deformation when the drag hands off
        // to the release spring. Starting from an identity transform would
        // produce a visible snap before the spring even moves.
        let handoffTransform = sharedMaskGlassView.layer.presentation()?.affineTransform() ?? sharedMaskGlassView.transform
        let handoffTrailBounds = selectionTrailView.bounds
        let handoffTrailCenter = selectionTrailView.center
        let handoffTrailVisible = !selectionTrailView.isHidden
        interruptSelectionAnimation(preservingSurface: true)
        beginSelectionInteraction()
        let damping = config.allowsBounce ? (config.damping.isFinite ? min(1, max(0.1, config.damping)) : 0.75) : 1
        let animator: UIViewPropertyAnimator
        if style == .slide {
            animator = UIViewPropertyAnimator(duration: duration, curve: .easeInOut, animations: layoutUpdates)
        } else if releasingDrag, style == .liquid {
            let dx = finalFrame.midX - sharedSelectionMaskView.frame.midX
            let dy = finalFrame.midY - sharedSelectionMaskView.frame.midY
            let vertical = selectionUsesVerticalAxis
            let normalized = PTTabBarDragMotion.normalizedReleaseVelocity(releaseVelocity,
                distance: vertical ? dy : dx)
            let velocity = CGVector(dx: vertical ? 0 : normalized, dy: vertical ? normalized : 0)
            let timing = UISpringTimingParameters(dampingRatio: damping, initialVelocity: velocity)
            animator = UIViewPropertyAnimator(duration: duration, timingParameters: timing)
            animator.addAnimations(layoutUpdates)
        } else {
            animator = UIViewPropertyAnimator(duration: duration, dampingRatio: damping, animations: layoutUpdates)
        }
        if style == .liquid, config.allowsMorphing {
            if releasingDrag {
                sharedMaskGlassView.transform = handoffTransform
                if handoffTrailVisible, selectionTrailView.effect != nil {
                    selectionTrailView.bounds = handoffTrailBounds
                    selectionTrailView.center = handoffTrailCenter
                    selectionTrailView.isHidden = false
                }
            } else {
                let delta = selectionUsesVerticalAxis ? finalFrame.midY - sharedSelectionMaskView.frame.midY :
                    finalFrame.midX - sharedSelectionMaskView.frame.midX
                applyLiquidDeformation(velocity: delta / max(0.01, duration))
            }
            animator.addAnimations {
                self.sharedMaskGlassView.transform = .identity
                self.selectionTrailView.bounds.size = .zero
                self.selectionTrailView.layer.cornerRadius = 0
                self.selectionTrailView.center = CGPoint(x: self.sharedSelectionMaskView.bounds.midX,
                                                         y: self.sharedSelectionMaskView.bounds.midY)
            }
        }
        selectionTargetFrame = finalFrame
        selectionAnimationGeneration &+= 1
        let generation = selectionAnimationGeneration
        selectionAnimator = animator
        animator.addCompletion { [weak self] _ in
            guard let self, self.selectionAnimationGeneration == generation else { return }
            self.selectionAnimator = nil
            self.selectionTargetFrame = nil
            self.sharedMaskGlassView.transform = .identity
            self.selectionTrailView.isHidden = true
            self.settleSelectionSurface(animated: true)
        }
        animator.startAnimation()
    }

}

@MainActor
extension PTTabBarView: UIGestureRecognizerDelegate {

    public func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        guard gestureRecognizer === selectionPanGesture else { return true }
        guard canTrackSelectionDrag, let touched = touch.view,
              selectionDragIndex(at: touch.location(in: self)) != nil else { return false }
        return !items.contains { item in
            guard let badge = item.imageContent.badge,
                  item.imageContent.badgeConfig.canDragToDelete else { return false }
            return touched === badge || touched.isDescendant(of: badge)
        }
    }
}
