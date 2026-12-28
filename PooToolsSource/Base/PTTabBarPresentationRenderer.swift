//
//  PTTabBarPresentationRenderer.swift
//  PooTools
//
//  English: UIKit owner for the first four V7 TabBar presentation modes.
//  Español: Propietario UIKit de los primeros cuatro modos de presentación V7.
//  中文：V7 前四种 TabBar 展示模式的 UIKit 唯一 owner。
//

import UIKit

public struct PTTabBarNotchGeometry: Equatable, Sendable {
    public let base: CGRect
    public let island: CGRect
    public let centerX: CGFloat
    public let depth: CGFloat

    public init(base: CGRect, island: CGRect, centerX: CGFloat, depth: CGFloat) {
        self.base = base
        self.island = island
        self.centerX = centerX
        self.depth = depth
    }

    public static func make(base: CGRect,
                            selected: CGRect,
                            depth: CGFloat,
                            lift: CGFloat) -> PTTabBarNotchGeometry {
        let safeBase = finite(base)
        let safeSelected = finite(selected)
        let radius = min(safeSelected.width, safeSelected.height) / 2
        let diameter = min(max(0, safeSelected.height), max(0, safeBase.height))
        let islandWidth = max(0, diameter)
        let islandHeight = max(0, diameter)
        let center = min(safeBase.maxX - islandWidth / 2,
                         max(safeBase.minX + islandWidth / 2, safeSelected.midX))
        let resolvedLift = clamp(lift, lower: 0, upper: 96, fallback: 0)
        let island = finite(CGRect(x: center - islandWidth / 2,
                                   y: safeBase.minY - resolvedLift - radius / 2,
                                   width: islandWidth,
                                   height: islandHeight))
        return PTTabBarNotchGeometry(base: safeBase,
                                     island: island,
                                     centerX: center,
                                     depth: clamp(depth, lower: 0, upper: safeBase.height, fallback: 0))
    }

    private static func clamp(_ value: CGFloat, lower: CGFloat, upper: CGFloat, fallback: CGFloat) -> CGFloat {
        guard value.isFinite else { return fallback }
        return min(upper, max(lower, value))
    }

    private static func finite(_ rect: CGRect) -> CGRect {
        CGRect(x: rect.origin.x.isFinite ? rect.origin.x : 0,
               y: rect.origin.y.isFinite ? rect.origin.y : 0,
               width: rect.width.isFinite ? max(0, rect.width) : 0,
               height: rect.height.isFinite ? max(0, rect.height) : 0)
    }
}

public struct PTTabBarElasticLineGeometry: Equatable, Sendable {
    public let start: CGPoint
    public let end: CGPoint
    public let control1: CGPoint
    public let control2: CGPoint
    public let dotCenter: CGPoint

    public init(start: CGPoint,
                end: CGPoint,
                control1: CGPoint,
                control2: CGPoint,
                dotCenter: CGPoint) {
        self.start = start
        self.end = end
        self.control1 = control1
        self.control2 = control2
        self.dotCenter = dotCenter
    }

    public static func make(bounds: CGRect,
                            selected: CGRect,
                            progress: CGFloat = 1,
                            velocity: CGFloat = 0) -> PTTabBarElasticLineGeometry {
        let safe = CGRect(x: bounds.origin.x.isFinite ? bounds.origin.x : 0,
                          y: bounds.origin.y.isFinite ? bounds.origin.y : 0,
                          width: bounds.width.isFinite ? max(0, bounds.width) : 0,
                          height: bounds.height.isFinite ? max(0, bounds.height) : 0)
        let start = CGPoint(x: safe.minX + min(12, safe.width / 2), y: safe.maxY - min(10, safe.height))
        let end = CGPoint(x: safe.maxX - min(12, safe.width / 2), y: start.y)
        let clampedProgress = progress.isFinite ? min(1, max(0, progress)) : 0
        let normalizedVelocity = velocity.isFinite ? min(1, max(-1, velocity / 1_200)) : 0
        let distance = max(0, end.x - start.x)
        let dotX = min(end.x, max(start.x, selected.midX))
        let normalizedPosition = distance > 0 ? (dotX - start.x) / distance : 0.5
        let displacement = 5 * sin(clampedProgress * .pi) + normalizedVelocity * 3
        let direction = normalizedPosition < 0.5 ? 1 : -1
        let peak = start.y - displacement * CGFloat(direction)
        let control1 = CGPoint(x: start.x + distance * 0.33, y: peak)
        let control2 = CGPoint(x: start.x + distance * 0.66, y: peak)
        return PTTabBarElasticLineGeometry(start: start,
                                           end: end,
                                           control1: control1,
                                           control2: control2,
                                           dotCenter: CGPoint(x: dotX, y: peak))
    }
}

public enum PTTabBarPresentationGeometry {
    public static func lensFrame(for slot: CGRect,
                                 maximumDiameter: CGFloat,
                                 progress: CGFloat = 1) -> CGRect {
        let safe = CGRect(x: slot.origin.x.isFinite ? slot.origin.x : 0,
                          y: slot.origin.y.isFinite ? slot.origin.y : 0,
                          width: slot.width.isFinite ? max(0, slot.width) : 0,
                          height: slot.height.isFinite ? max(0, slot.height) : 0)
        let diameter = min(max(0, maximumDiameter.isFinite ? maximumDiameter : 0),
                           max(0, min(safe.width, safe.height)))
        let progress = progress.isFinite ? min(1, max(0, progress)) : 0
        let stretch = 1 + 0.12 * sin(progress * .pi)
        let width = min(max(0, safe.width), diameter * stretch)
        let height = min(max(0, safe.height), diameter * (2 - stretch))
        return CGRect(x: safe.midX - width / 2,
                      y: safe.midY - height / 2,
                      width: width,
                      height: height)
    }
}

public struct PTTabBarFlipGeometry: Equatable, Sendable {
    public let angle: CGFloat
    public let perspective: CGFloat
    public let frontVisible: Bool
    public let backVisible: Bool

    public init(angle: CGFloat, perspective: CGFloat, frontVisible: Bool, backVisible: Bool) {
        self.angle = angle
        self.perspective = perspective
        self.frontVisible = frontVisible
        self.backVisible = backVisible
    }

    public static func make(progress: CGFloat, selected: Bool) -> PTTabBarFlipGeometry {
        let value = progress.isFinite ? min(1, max(0, progress)) : 0
        let angle = selected ? (1 - value) * .pi : value * .pi
        let normalized = angle.truncatingRemainder(dividingBy: 2 * .pi)
        let front = abs(cos(normalized)) >= 0.02
        return PTTabBarFlipGeometry(angle: angle,
                                    perspective: -1 / 700,
                                    frontVisible: front,
                                    backVisible: !front)
    }
}

public struct PTTabBarOrbitProjection: Equatable, Sendable {
    public let visualOrder: [String]
    public let selectedID: String?
    public let selectedVisualIndex: Int?
    public let isFallback: Bool

    public init(visualOrder: [String],
                selectedID: String?,
                selectedVisualIndex: Int?,
                isFallback: Bool) {
        self.visualOrder = visualOrder
        self.selectedID = selectedID
        self.selectedVisualIndex = selectedVisualIndex
        self.isFallback = isFallback
    }

    public static func make(ids: [String], selectedID: String?, visibleCount: Int = 5) -> PTTabBarOrbitProjection {
        var seen = Set<String>()
        let stableIDs = ids.filter { !$0.isEmpty && seen.insert($0).inserted }
        guard !stableIDs.isEmpty else { return .init(visualOrder: [], selectedID: nil, selectedVisualIndex: nil, isFallback: false) }
        guard let selectedID, let selectedIndex = stableIDs.firstIndex(of: selectedID) else {
            return .init(visualOrder: stableIDs, selectedID: nil, selectedVisualIndex: nil, isFallback: true)
        }
        let center = stableIDs.count / 2
        let order = (0..<stableIDs.count).map { offset in
            let raw = selectedIndex + offset - center
            return stableIDs[((raw % stableIDs.count) + stableIDs.count) % stableIDs.count]
        }
        let fallback = stableIDs.count > max(1, visibleCount) * 2 + 1
        return .init(visualOrder: order,
                     selectedID: selectedID,
                     selectedVisualIndex: order.firstIndex(of: selectedID),
                     isFallback: fallback)
    }
}

public struct PTTabBarDrawerCardLayout: Equatable, Sendable {
    public let id: String
    public let frame: CGRect
    public let selectedFrame: CGRect
    public let isSelected: Bool

    public init(id: String, frame: CGRect, selectedFrame: CGRect, isSelected: Bool) {
        self.id = id
        self.frame = frame
        self.selectedFrame = selectedFrame
        self.isSelected = isSelected
    }

    public static func make(ids: [String],
                            bounds: CGRect,
                            selectedID: String?,
                            lift: CGFloat) -> [PTTabBarDrawerCardLayout] {
        let safeWidth = bounds.width.isFinite ? max(0, bounds.width) : 0
        let safeHeight = bounds.height.isFinite ? max(0, bounds.height) : 0
        let width = ids.isEmpty ? 0 : safeWidth / CGFloat(ids.count)
        let cardHeight = min(max(0, safeHeight), 30)
        let resolvedLift = lift.isFinite ? min(96, max(0, lift)) : 0
        return ids.enumerated().map { index, id in
            let frame = CGRect(x: CGFloat(index) * width,
                               y: max(0, safeHeight - cardHeight),
                               width: width,
                               height: cardHeight)
            let selected = id == selectedID
            let selectedFrame = selected ? frame.offsetBy(dx: 0, dy: -resolvedLift) : frame
            return PTTabBarDrawerCardLayout(id: id,
                                            frame: frame,
                                            selectedFrame: selectedFrame,
                                            isSelected: selected)
        }
    }
}

public struct PTTabBarSpotlightGeometry: Equatable, Sendable {
    public let source: CGPoint
    public let target: CGPoint
    public let beamWidth: CGFloat
    public let intensity: CGFloat

    public init(source: CGPoint, target: CGPoint, beamWidth: CGFloat, intensity: CGFloat) {
        self.source = source
        self.target = target
        self.beamWidth = beamWidth
        self.intensity = intensity
    }

    public static func make(bounds: CGRect,
                            selected: CGRect,
                            progress: CGFloat = 1,
                            intensity: CGFloat = 1) -> PTTabBarSpotlightGeometry {
        let safeWidth = bounds.width.isFinite ? max(0, bounds.width) : 0
        let safeHeight = bounds.height.isFinite ? max(0, bounds.height) : 0
        let x = min(safeWidth, max(0, selected.midX))
        let progress = progress.isFinite ? min(1, max(0, progress)) : 0
        let intensity = intensity.isFinite ? min(1, max(0, intensity)) : 0
        let source = CGPoint(x: x, y: min(4, safeHeight / 2))
        let target = CGPoint(x: x, y: safeHeight)
        let beamWidth = max(4, min(safeWidth, selected.width * (1 + 0.14 * sin(progress * .pi))))
        return PTTabBarSpotlightGeometry(source: source,
                                         target: target,
                                         beamWidth: beamWidth,
                                         intensity: intensity)
    }
}

public struct PTTabBarSplitIslandProjection: Equatable, Sendable {
    public let leftIDs: [String]
    public let rightIDs: [String]
    public let selectedID: String?
    public let selectedIsland: CGRect

    public init(leftIDs: [String], rightIDs: [String], selectedID: String?, selectedIsland: CGRect) {
        self.leftIDs = leftIDs
        self.rightIDs = rightIDs
        self.selectedID = selectedID
        self.selectedIsland = selectedIsland
    }

    public static func make(ids: [String], bounds: CGRect, selectedID: String?) -> PTTabBarSplitIslandProjection {
        guard let selectedID, let selectedIndex = ids.firstIndex(of: selectedID) else {
            return .init(leftIDs: ids, rightIDs: [], selectedID: nil, selectedIsland: .zero)
        }
        let left = Array(ids[..<selectedIndex])
        let right = Array(ids.dropFirst(selectedIndex + 1))
        let width = bounds.width.isFinite ? max(0, bounds.width) : 0
        let height = bounds.height.isFinite ? max(0, bounds.height) : 0
        let islandSize = min(height, max(0, width / CGFloat(max(1, ids.count))))
        let centerX = min(width - islandSize / 2, max(islandSize / 2, width / 2))
        return .init(leftIDs: left,
                     rightIDs: right,
                     selectedID: selectedID,
                     selectedIsland: CGRect(x: centerX - islandSize / 2,
                                            y: max(0, (height - islandSize) / 2),
                                            width: islandSize,
                                            height: islandSize))
    }
}

public struct PTTabBarInkDropGeometry: Equatable, Sendable {
    public let sourceCenter: CGPoint
    public let targetCenter: CGPoint
    public let sourceRadius: CGFloat
    public let targetRadius: CGFloat
    public let neckWidth: CGFloat
    public let progress: CGFloat
    public let isMerged: Bool

    public init(sourceCenter: CGPoint,
                targetCenter: CGPoint,
                sourceRadius: CGFloat,
                targetRadius: CGFloat,
                neckWidth: CGFloat,
                progress: CGFloat,
                isMerged: Bool) {
        self.sourceCenter = sourceCenter
        self.targetCenter = targetCenter
        self.sourceRadius = sourceRadius
        self.targetRadius = targetRadius
        self.neckWidth = neckWidth
        self.progress = progress
        self.isMerged = isMerged
    }

    public static func make(source: CGRect,
                            target: CGRect,
                            progress: CGFloat,
                            minimumNeck: CGFloat = 1.5) -> PTTabBarInkDropGeometry {
        let source = finite(source)
        let target = finite(target)
        let p = progress.isFinite ? min(1, max(0, progress)) : 0
        let sourceRadius = max(0.5, min(source.width, source.height) / 2)
        let targetRadius = max(0.5, min(target.width, target.height) / 2)
        let sourceCenter = CGPoint(x: source.midX + (target.midX - source.midX) * p * 0.3,
                                   y: source.midY + (target.midY - source.midY) * p * 0.3)
        let targetCenter = CGPoint(x: target.midX + (source.midX - target.midX) * p * 0.3,
                                   y: target.midY + (source.midY - target.midY) * p * 0.3)
        let distance = hypot(targetCenter.x - sourceCenter.x, targetCenter.y - sourceCenter.y)
        let neck = max(0.5, min(minimumNeck.isFinite ? max(0.5, minimumNeck) : 1.5,
                                min(sourceRadius, targetRadius) * max(0.05, 1 - p)))
        return PTTabBarInkDropGeometry(sourceCenter: sourceCenter,
                                       targetCenter: targetCenter,
                                       sourceRadius: sourceRadius,
                                       targetRadius: targetRadius,
                                       neckWidth: neck,
                                       progress: p,
                                       isMerged: distance <= min(sourceRadius, targetRadius) * 0.75 || p >= 0.98)
    }

    private static func finite(_ rect: CGRect) -> CGRect {
        CGRect(x: rect.origin.x.isFinite ? rect.origin.x : 0,
               y: rect.origin.y.isFinite ? rect.origin.y : 0,
               width: rect.width.isFinite ? max(0, rect.width) : 0,
               height: rect.height.isFinite ? max(0, rect.height) : 0)
    }
}

@MainActor
private final class PTTabBarPresentationDisplayProxy: NSObject {
    weak var renderer: PTTabBarPresentationRenderer?

    init(renderer: PTTabBarPresentationRenderer) {
        self.renderer = renderer
    }

    @objc func tick(_ link: CADisplayLink) {
        guard let renderer else {
            link.invalidate()
            return
        }
        renderer.advanceTransition(link)
    }
}

/// The only UIKit owner for V7 decoration layers.  It never owns selection or
/// controllers; it consumes the stable-ID snapshot and can be discarded at a
/// generation boundary without touching item/media identity.
@MainActor
final class PTTabBarPresentationRenderer {
    private weak var host: UIView?
    private let decorationView = UIView()
    private let baseLayer = CAShapeLayer()
    private let accentLayer = CAShapeLayer()
    private let lensBorderLayer = CAShapeLayer()
    private let lineLayer = CAShapeLayer()
    private let lineDotLayer = CAShapeLayer()
    private let islandLayer = CAShapeLayer()
    private let spotlightLayer = CAShapeLayer()
    private let spotlightGradient = CAGradientLayer()
    private let lensView = UIVisualEffectView(effect: UIBlurEffect(style: .systemMaterial))
    private var installed = false
    private var currentStyle: PTTabBarPresentationMode = .standard
    private var transformedItems: [PTTabBarItemView] = []
    private var lastSnapshot = PTTabBarLayoutSnapshot()
    private var transitionFrame: PTTabBarPresentationTransitionFrame?
    private var transitionSnapshot: PTTabBarLayoutSnapshot?
    private var transitionConfiguration = PTTabBarPresentationConfiguration.standard
    private var transitionPalette = PTTabBarPresentationPalette()
    private var transitionReduceMotion = false
    private var transitionItems: [PTTabBarItemView] = []
    private var transitionItemIDs: [String] = []
    private var transitionStartTime: CFTimeInterval = 0
    private var transitionDuration: TimeInterval = 0
    private var transitionDisplayLink: CADisplayLink?
    private var transitionDisplayProxy: PTTabBarPresentationDisplayProxy?

    init() {
        decorationView.isUserInteractionEnabled = false
        decorationView.backgroundColor = .clear
        for layer in [baseLayer, accentLayer, lensBorderLayer, lineLayer, lineDotLayer, islandLayer, spotlightLayer] {
            layer.isOpaque = false
            layer.contentsScale = 1
            decorationView.layer.addSublayer(layer)
        }
        spotlightGradient.colors = [UIColor.white.withAlphaComponent(0.42).cgColor,
                                    UIColor.white.withAlphaComponent(0.02).cgColor]
        spotlightGradient.startPoint = CGPoint(x: 0.5, y: 0)
        spotlightGradient.endPoint = CGPoint(x: 0.5, y: 1)
        spotlightGradient.mask = spotlightLayer
        decorationView.layer.addSublayer(spotlightGradient)
        lensView.isUserInteractionEnabled = false
        lensView.clipsToBounds = true
        lensView.isHidden = true
    }

    func install(on host: UIView) {
        if self.host !== host {
            uninstall()
            self.host = host
            let insertionIndex = min(1, host.subviews.count)
            host.insertSubview(decorationView, at: insertionIndex)
        } else if decorationView.superview !== host {
            host.insertSubview(decorationView, at: min(1, host.subviews.count))
        }
        installed = true
        decorationView.isHidden = false
        applyScale(for: host)
        if lensView.superview !== decorationView {
            decorationView.addSubview(lensView)
        }
    }

    func update(style: PTTabBarPresentationMode,
                snapshot: PTTabBarLayoutSnapshot,
                configuration: PTTabBarPresentationConfiguration,
                palette: PTTabBarPresentationPalette,
                reduceMotion: Bool,
                items: [PTTabBarItemView] = [],
                itemIDs: [String] = [],
                transition: PTTabBarPresentationTransitionFrame? = nil) {
        guard let host else { return }
        install(on: host)
        decorationView.frame = host.bounds
        applyScale(for: host)
        currentStyle = style
        let resolved = configuration.resolved
        let inferred = transition ?? makeTransition(from: lastSnapshot, to: snapshot)
        transitionSnapshot = snapshot
        transitionConfiguration = resolved
        transitionPalette = palette
        transitionReduceMotion = reduceMotion
        transitionItems = items
        transitionItemIDs = itemIDs

        if let inferred,
           inferred.sourceID != inferred.targetID,
           !reduceMotion,
           resolved.animationDuration > 0,
           !inferred.isInteractive {
            transitionFrame = inferred
            transitionStartTime = CACurrentMediaTime()
            transitionDuration = TimeInterval(resolved.animationDuration)
            startTransitionDisplayLink()
            render(snapshot: snapshot, style: style, configuration: resolved,
                   palette: palette, reduceMotion: reduceMotion, items: items,
                   itemIDs: itemIDs, transition: inferred)
        } else {
            stopTransitionDisplayLink()
            transitionFrame = inferred
            render(snapshot: snapshot, style: style, configuration: resolved,
                   palette: palette, reduceMotion: reduceMotion, items: items,
                   itemIDs: itemIDs, transition: inferred)
            transitionFrame = nil
        }
        lastSnapshot = snapshot
    }

    private func render(snapshot: PTTabBarLayoutSnapshot,
                        style: PTTabBarPresentationMode,
                        configuration: PTTabBarPresentationConfiguration,
                        palette: PTTabBarPresentationPalette,
                        reduceMotion: Bool,
                        items: [PTTabBarItemView],
                        itemIDs: [String],
                        transition: PTTabBarPresentationTransitionFrame?) {
        resetItemTransforms()
        clearLayers(keepInstalled: true)
        guard style != .standard, let host else { return }

        let selectedID = transition?.targetID ?? snapshot.selectedID
        guard let selectedID,
              let slot = snapshot.slot(for: selectedID) else { return }

        let progress = transition?.progress ?? 1
        let slotFrame = transition?.frame(at: progress) ?? slot.presentationFrame
        let velocity = transition?.velocity ?? 0
        let resolved = configuration.resolved
        applyItemTransitionProgress(items: items, itemIDs: itemIDs,
                                    configuration: resolved, style: style,
                                    selectedID: selectedID, transition: transition,
                                    progress: progress)
        baseLayer.fillColor = palette.selectedSurfaceColor.withAlphaComponent(style == .frostedLens ? 0.16 : 0.22).cgColor
        baseLayer.strokeColor = palette.selectedColor.withAlphaComponent(0.28).cgColor
        baseLayer.lineWidth = style == .frostedLens ? 0.75 : 0
        accentLayer.fillColor = palette.selectedColor.withAlphaComponent(0.10).cgColor
        accentLayer.strokeColor = nil

        switch style {
        case .expandingLabel:
            baseLayer.path = roundedPath(slotFrame.insetBy(dx: 1, dy: min(3, slotFrame.height / 4)), radius: slotFrame.height / 2)
        case .floatingIsland:
            let notch = PTTabBarNotchGeometry.make(base: host.bounds.insetBy(dx: 0, dy: min(4, host.bounds.height / 4)),
                                                   selected: slotFrame,
                                                   depth: resolved.notchDepth * max(0.15, progress),
                                                   lift: resolved.maximumLift * max(0.15, progress))
            baseLayer.path = notchPath(notch)
            islandLayer.path = UIBezierPath(roundedRect: notch.island,
                                            cornerRadius: min(notch.island.width, notch.island.height) / 2).cgPath
            islandLayer.fillColor = palette.selectedColor.cgColor
            islandLayer.shadowColor = UIColor.black.cgColor
            islandLayer.shadowOpacity = reduceMotion ? 0 : 0.18
            islandLayer.shadowRadius = 5
            islandLayer.shadowOffset = CGSize(width: 0, height: 2)
        case .elasticLine:
            let geometry = PTTabBarElasticLineGeometry.make(bounds: host.bounds,
                                                             selected: slotFrame,
                                                             progress: progress,
                                                             velocity: velocity)
            let path = UIBezierPath()
            path.move(to: geometry.start)
            path.addCurve(to: geometry.end,
                          controlPoint1: geometry.control1,
                          controlPoint2: geometry.control2)
            lineLayer.path = path.cgPath
            lineLayer.strokeColor = palette.selectedColor.cgColor
            lineLayer.fillColor = nil
            lineLayer.lineWidth = 2
            lineLayer.lineCap = .round
            lineDotLayer.path = UIBezierPath(ovalIn: CGRect(x: geometry.dotCenter.x - 4,
                                                            y: geometry.dotCenter.y - 4,
                                                            width: 8,
                                                            height: 8)).cgPath
            lineDotLayer.fillColor = palette.selectedColor.cgColor
        case .frostedLens:
            let frame = PTTabBarPresentationGeometry.lensFrame(for: slotFrame,
                                                                maximumDiameter: min(slotFrame.width, slotFrame.height),
                                                                progress: progress)
            lensView.frame = frame
            lensView.layer.cornerRadius = min(frame.width, frame.height) / 2
            if UIAccessibility.isReduceTransparencyEnabled {
                lensView.effect = nil
                lensView.backgroundColor = palette.selectedSurfaceColor.withAlphaComponent(0.82)
            } else {
                lensView.backgroundColor = .clear
                lensView.effect = reduceMotion ? UIBlurEffect(style: .systemMaterial) : UIBlurEffect(style: .systemThinMaterial)
            }
            lensView.isHidden = false
            lensBorderLayer.path = UIBezierPath(ovalIn: frame).cgPath
            lensBorderLayer.strokeColor = palette.selectedColor.withAlphaComponent(0.65).cgColor
            lensBorderLayer.fillColor = nil
            lensBorderLayer.lineWidth = 0.75
            baseLayer.path = roundedPath(host.bounds.insetBy(dx: 0, dy: min(4, host.bounds.height / 4)),
                                         radius: min(host.bounds.width, host.bounds.height) / 2)
        case .flippingCard:
            applyFlipTransforms(items: items, itemIDs: itemIDs, transition: transition, progress: progress)
            baseLayer.path = roundedPath(slotFrame, radius: min(slotFrame.width, slotFrame.height) / 5)
        case .orbitCentered:
            let projection = PTTabBarOrbitProjection.make(ids: snapshot.slots.map(\.id), selectedID: selectedID)
            let radius = min(slotFrame.width, slotFrame.height) / 2
            baseLayer.path = UIBezierPath(roundedRect: slotFrame.insetBy(dx: 1, dy: 1), cornerRadius: radius).cgPath
            accentLayer.opacity = projection.isFallback ? 0.75 : 1
            applyOrbitTransforms(items: items, itemIDs: itemIDs, snapshot: snapshot, selectedID: selectedID,
                                 progress: progress)
        case .drawerBookmark:
            let cards = PTTabBarDrawerCardLayout.make(ids: snapshot.slots.map(\.id),
                                                      bounds: host.bounds,
                                                      selectedID: selectedID,
                                                      lift: resolved.maximumLift)
            let lipRect = host.bounds.insetBy(dx: 0, dy: max(0, host.bounds.height - 14))
            baseLayer.path = roundedPath(lipRect, radius: min(8, lipRect.height / 2))
            if let card = cards.first(where: { $0.isSelected }) {
                accentLayer.path = roundedPath(card.selectedFrame, radius: min(10, card.selectedFrame.height / 2))
            }
            applyDrawerTransforms(items: items, itemIDs: itemIDs, cards: cards, host: host, progress: progress)
        case .spotlight:
            let spotlight = PTTabBarSpotlightGeometry.make(bounds: host.bounds,
                                                            selected: slotFrame,
                                                            progress: progress,
                                                            intensity: max(0.15, progress))
            let half = spotlight.beamWidth / 2
            let path = UIBezierPath()
            path.move(to: CGPoint(x: spotlight.source.x - half / 2, y: spotlight.source.y))
            path.addLine(to: CGPoint(x: spotlight.source.x + half / 2, y: spotlight.source.y))
            path.addLine(to: CGPoint(x: spotlight.target.x + half, y: spotlight.target.y))
            path.addLine(to: CGPoint(x: spotlight.target.x - half, y: spotlight.target.y))
            path.close()
            spotlightLayer.path = path.cgPath
            spotlightLayer.fillColor = UIColor.white.withAlphaComponent(spotlight.intensity).cgColor
            spotlightGradient.frame = host.bounds
            spotlightGradient.isHidden = false
        case .splitIslands:
            let split = PTTabBarSplitIslandProjection.make(ids: snapshot.slots.map(\.id),
                                                            bounds: host.bounds,
                                                            selectedID: selectedID)
            let path = UIBezierPath()
            let island = split.selectedIsland
            let leftWidth = max(0, island.minX - 4)
            let rightX = min(host.bounds.maxX, island.maxX + 4)
            if leftWidth > 0 {
                path.append(UIBezierPath(roundedRect: CGRect(x: host.bounds.minX,
                                                              y: host.bounds.minY,
                                                              width: leftWidth,
                                                              height: host.bounds.height),
                                         cornerRadius: min(host.bounds.height / 2, 16)))
            }
            if rightX < host.bounds.maxX {
                path.append(UIBezierPath(roundedRect: CGRect(x: rightX,
                                                              y: host.bounds.minY,
                                                              width: host.bounds.maxX - rightX,
                                                              height: host.bounds.height),
                                         cornerRadius: min(host.bounds.height / 2, 16)))
            }
            baseLayer.path = path.cgPath
            accentLayer.path = UIBezierPath(ovalIn: island).cgPath
            accentLayer.fillColor = palette.selectedColor.cgColor
            applySplitTransforms(items: items, itemIDs: itemIDs, snapshot: snapshot,
                                 selectedID: selectedID, island: island, progress: progress)
        case .inkDrop:
            let source = transition?.sourceFrame ?? slotFrame.offsetBy(dx: -min(12, slotFrame.width / 3), dy: 0)
            let target = transition?.targetFrame ?? slotFrame
            let geometry = PTTabBarInkDropGeometry.make(source: source,
                                                         target: target,
                                                         progress: progress)
            accentLayer.path = inkDropPath(geometry)
            accentLayer.fillColor = palette.selectedColor.cgColor
        default:
            break
        }
    }

    private func makeTransition(from old: PTTabBarLayoutSnapshot,
                                to new: PTTabBarLayoutSnapshot) -> PTTabBarPresentationTransitionFrame? {
        guard let sourceID = old.selectedID,
              let targetID = new.selectedID,
              sourceID != targetID,
              let source = old.slot(for: sourceID)?.presentationFrame,
              let target = new.slot(for: targetID)?.presentationFrame else { return nil }
        return PTTabBarPresentationTransitionFrame(sourceID: sourceID, targetID: targetID,
                                                   sourceFrame: source, targetFrame: target)
    }

    private func startTransitionDisplayLink() {
        if let transitionDisplayLink {
            transitionDisplayLink.isPaused = false
            return
        }
        let proxy = PTTabBarPresentationDisplayProxy(renderer: self)
        let link = CADisplayLink(target: proxy, selector: #selector(PTTabBarPresentationDisplayProxy.tick(_:)))
        let maximum = Float(max(1, host?.window?.screen.maximumFramesPerSecond ?? 60))
        link.preferredFrameRateRange = CAFrameRateRange(minimum: min(60, maximum),
                                                        maximum: maximum,
                                                        preferred: maximum)
        transitionDisplayProxy = proxy
        transitionDisplayLink = link
        link.add(to: .main, forMode: .common)
    }

    private func stopTransitionDisplayLink() {
        transitionDisplayLink?.invalidate()
        transitionDisplayLink = nil
        transitionDisplayProxy = nil
        transitionStartTime = 0
        transitionDuration = 0
    }

    func advanceTransition(_ link: CADisplayLink) {
        guard transitionDisplayLink === link else {
            link.invalidate()
            return
        }
        guard let frame = transitionFrame,
              let snapshot = transitionSnapshot,
              transitionDuration > 0 else {
            stopTransitionDisplayLink()
            return
        }
        let elapsed = max(0, CACurrentMediaTime() - transitionStartTime)
        let raw = min(1, elapsed / transitionDuration)
        // Smooth the decoration without changing the source/target identity.
        let eased = raw * raw * (3 - 2 * raw)
        let current = PTTabBarPresentationTransitionFrame(
            sourceID: frame.sourceID,
            targetID: frame.targetID,
            sourceFrame: frame.sourceFrame,
            targetFrame: frame.targetFrame,
            progress: CGFloat(eased),
            velocity: frame.velocity,
            isInteractive: false
        )
        transitionFrame = current
        render(snapshot: snapshot, style: currentStyle,
               configuration: transitionConfiguration,
               palette: transitionPalette,
               reduceMotion: transitionReduceMotion,
               items: transitionItems,
               itemIDs: transitionItemIDs,
               transition: current)
        if raw >= 1 {
            stopTransitionDisplayLink()
            render(snapshot: snapshot, style: currentStyle,
                   configuration: transitionConfiguration,
                   palette: transitionPalette,
                   reduceMotion: transitionReduceMotion,
                   items: transitionItems,
                   itemIDs: transitionItemIDs,
                   transition: nil)
            transitionFrame = nil
        }
    }

    private func applyScale(for host: UIView) {
        let scale = host.window?.screen.scale ?? 1
        for layer in [baseLayer, accentLayer, lensBorderLayer, lineLayer, lineDotLayer,
                      islandLayer, spotlightLayer, spotlightGradient] {
            layer.contentsScale = scale > 0 && scale.isFinite ? scale : 1
        }
    }

    private func applyItemTransitionProgress(items: [PTTabBarItemView],
                                             itemIDs: [String],
                                             configuration: PTTabBarPresentationConfiguration,
                                             style: PTTabBarPresentationMode,
                                             selectedID: String,
                                             transition: PTTabBarPresentationTransitionFrame?,
                                             progress: CGFloat) {
        let active = style != .standard
        for (index, item) in items.enumerated() {
            let id = itemIDs.indices.contains(index) ? itemIDs[index] : "index:\(index)"
            if let transition,
               let sourceID = transition.sourceID,
               let targetID = transition.targetID,
               id == sourceID || id == targetID {
                let value: CGFloat = id == targetID ? progress : 1 - progress
                item.applyPresentationPolicy(configuration.iconTitlePolicy,
                                             progress: value,
                                             isActive: active,
                                             visualSelected: true)
            } else {
                item.applyPresentationPolicy(configuration.iconTitlePolicy,
                                             progress: id == selectedID ? 1 : 0,
                                             isActive: active,
                                             visualSelected: nil)
            }
        }
    }

    private func applyFlipTransforms(items: [PTTabBarItemView],
                                     itemIDs: [String],
                                     transition: PTTabBarPresentationTransitionFrame?,
                                     progress: CGFloat) {
        let sourceID = transition?.sourceID
        let targetID = transition?.targetID
        for (index, item) in items.enumerated() {
            let id = itemIDs.indices.contains(index) ? itemIDs[index] : "index:\(index)"
            let angle: CGFloat
            if id == sourceID {
                angle = progress * (.pi / 2)
            } else if id == targetID {
                angle = (1 - progress) * (-.pi / 2)
            } else {
                continue
            }
            var transform = CATransform3DIdentity
            transform.m34 = -1 / 700
            transform = CATransform3DRotate(transform, angle, 0, 1, 0)
            item.layer.transform = transform
            transformedItems.append(item)
        }
    }

    private func applyOrbitTransforms(items: [PTTabBarItemView],
                                      itemIDs: [String],
                                      snapshot: PTTabBarLayoutSnapshot,
                                      selectedID: String,
                                      progress: CGFloat) {
        guard let selected = snapshot.slot(for: selectedID) else { return }
        for (index, item) in items.enumerated() {
            let id = itemIDs.indices.contains(index) ? itemIDs[index] : "index:\(index)"
            guard let slot = snapshot.slot(for: id), id != selectedID else { continue }
            let distance = slot.presentationFrame.midX - selected.presentationFrame.midX
            let shift = -distance * 0.12 * progress
            let scale = max(0.86, 1 - min(0.14, abs(distance) / max(1, snapshot.contentWidth) * 0.18) * progress)
            item.transform = CGAffineTransform(translationX: shift, y: 0).scaledBy(x: scale, y: scale)
            transformedItems.append(item)
        }
    }

    private func applyDrawerTransforms(items: [PTTabBarItemView],
                                      itemIDs: [String],
                                      cards: [PTTabBarDrawerCardLayout],
                                      host: UIView,
                                      progress: CGFloat) {
        for (index, item) in items.enumerated() {
            let id = itemIDs.indices.contains(index) ? itemIDs[index] : "index:\(index)"
            guard let card = cards.first(where: { $0.id == id }), card.isSelected else { continue }
            let delta = card.selectedFrame.minY - card.frame.minY
            item.transform = CGAffineTransform(translationX: 0, y: delta * progress)
            transformedItems.append(item)
        }
        _ = host
    }

    private func applySplitTransforms(items: [PTTabBarItemView],
                                      itemIDs: [String],
                                      snapshot: PTTabBarLayoutSnapshot,
                                      selectedID: String,
                                      island: CGRect,
                                      progress: CGFloat) {
        guard let selectedIndex = itemIDs.firstIndex(of: selectedID) else { return }
        for (index, item) in items.enumerated() where index != selectedIndex {
            let direction: CGFloat = index < selectedIndex ? -1 : 1
            let distance = min(20, max(4, island.width * 0.22)) * progress
            item.transform = CGAffineTransform(translationX: direction * distance, y: 0)
            transformedItems.append(item)
        }
        _ = snapshot
    }

    func cancel() {
        stopTransitionDisplayLink()
        transitionFrame = nil
        clearLayers(keepInstalled: true)
    }

    func uninstall() {
        stopTransitionDisplayLink()
        transitionFrame = nil
        transitionSnapshot = nil
        transitionItems.removeAll(keepingCapacity: true)
        transitionItemIDs.removeAll(keepingCapacity: true)
        lastSnapshot = PTTabBarLayoutSnapshot()
        resetItemTransforms()
        clearLayers(keepInstalled: false)
        decorationView.removeFromSuperview()
        host = nil
        installed = false
        currentStyle = .standard
    }

    private func clearLayers(keepInstalled: Bool) {
        for layer in [baseLayer, accentLayer, lensBorderLayer, lineLayer, lineDotLayer, islandLayer, spotlightLayer] {
            layer.removeAllAnimations()
            layer.path = nil
            layer.fillColor = nil
            layer.strokeColor = nil
            layer.shadowOpacity = 0
        }
        spotlightGradient.removeAllAnimations()
        spotlightGradient.isHidden = true
        spotlightGradient.mask = spotlightLayer
        lensView.layer.removeAllAnimations()
        lensView.isHidden = true
        decorationView.isHidden = !keepInstalled
    }

    private func resetItemTransforms() {
        for item in transformedItems {
            item.layer.transform = CATransform3DIdentity
        }
        transformedItems.removeAll(keepingCapacity: true)
    }

    private func roundedPath(_ rect: CGRect, radius: CGFloat) -> CGPath {
        UIBezierPath(roundedRect: rect,
                     cornerRadius: min(max(0, radius), min(rect.width, rect.height) / 2)).cgPath
    }

    private func notchPath(_ geometry: PTTabBarNotchGeometry) -> CGPath {
        let base = geometry.base
        let radius = min(16, min(base.width, base.height) / 2)
        let halfNotch = min(geometry.island.width / 2 + 8, max(4, base.width / 4))
        let path = UIBezierPath()
        path.move(to: CGPoint(x: base.minX + radius, y: base.minY))
        path.addLine(to: CGPoint(x: geometry.centerX - halfNotch, y: base.minY))
        path.addCurve(to: CGPoint(x: geometry.centerX + halfNotch, y: base.minY),
                      controlPoint1: CGPoint(x: geometry.centerX - halfNotch / 2, y: base.minY + geometry.depth),
                      controlPoint2: CGPoint(x: geometry.centerX + halfNotch / 2, y: base.minY + geometry.depth))
        path.addLine(to: CGPoint(x: base.maxX - radius, y: base.minY))
        path.addArc(withCenter: CGPoint(x: base.maxX - radius, y: base.minY + radius),
                    radius: radius, startAngle: -.pi / 2, endAngle: 0, clockwise: true)
        path.addLine(to: CGPoint(x: base.maxX, y: base.maxY - radius))
        path.addArc(withCenter: CGPoint(x: base.maxX - radius, y: base.maxY - radius),
                    radius: radius, startAngle: 0, endAngle: .pi / 2, clockwise: true)
        path.addLine(to: CGPoint(x: base.minX + radius, y: base.maxY))
        path.addArc(withCenter: CGPoint(x: base.minX + radius, y: base.maxY - radius),
                    radius: radius, startAngle: .pi / 2, endAngle: .pi, clockwise: true)
        path.addLine(to: CGPoint(x: base.minX, y: base.minY + radius))
        path.addArc(withCenter: CGPoint(x: base.minX + radius, y: base.minY + radius),
                    radius: radius, startAngle: .pi, endAngle: .pi * 1.5, clockwise: true)
        path.close()
        return path.cgPath
    }

    private func inkDropPath(_ geometry: PTTabBarInkDropGeometry) -> CGPath {
        if geometry.isMerged {
            let minX = min(geometry.sourceCenter.x - geometry.sourceRadius,
                           geometry.targetCenter.x - geometry.targetRadius)
            let maxX = max(geometry.sourceCenter.x + geometry.sourceRadius,
                           geometry.targetCenter.x + geometry.targetRadius)
            let minY = min(geometry.sourceCenter.y - geometry.sourceRadius,
                           geometry.targetCenter.y - geometry.targetRadius)
            let maxY = max(geometry.sourceCenter.y + geometry.sourceRadius,
                           geometry.targetCenter.y + geometry.targetRadius)
            return UIBezierPath(ovalIn: CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)).cgPath
        }
        let dx = geometry.targetCenter.x - geometry.sourceCenter.x
        let dy = geometry.targetCenter.y - geometry.sourceCenter.y
        let distance = max(0.001, hypot(dx, dy))
        let ux = dx / distance
        let uy = dy / distance
        let px = -uy
        let py = ux
        let sourceTop = CGPoint(x: geometry.sourceCenter.x + px * geometry.sourceRadius,
                                y: geometry.sourceCenter.y + py * geometry.sourceRadius)
        let sourceBottom = CGPoint(x: geometry.sourceCenter.x - px * geometry.sourceRadius,
                                   y: geometry.sourceCenter.y - py * geometry.sourceRadius)
        let targetTop = CGPoint(x: geometry.targetCenter.x + px * geometry.targetRadius,
                                y: geometry.targetCenter.y + py * geometry.targetRadius)
        let targetBottom = CGPoint(x: geometry.targetCenter.x - px * geometry.targetRadius,
                                   y: geometry.targetCenter.y - py * geometry.targetRadius)
        let path = UIBezierPath(ovalIn: CGRect(x: geometry.sourceCenter.x - geometry.sourceRadius,
                                               y: geometry.sourceCenter.y - geometry.sourceRadius,
                                               width: geometry.sourceRadius * 2,
                                               height: geometry.sourceRadius * 2))
        path.append(UIBezierPath(ovalIn: CGRect(x: geometry.targetCenter.x - geometry.targetRadius,
                                                y: geometry.targetCenter.y - geometry.targetRadius,
                                                width: geometry.targetRadius * 2,
                                                height: geometry.targetRadius * 2)))
        path.move(to: sourceTop)
        path.addCurve(to: targetTop,
                      controlPoint1: CGPoint(x: sourceTop.x + dx * 0.33 + px * geometry.neckWidth,
                                            y: sourceTop.y + dy * 0.33 + py * geometry.neckWidth),
                      controlPoint2: CGPoint(x: targetTop.x - dx * 0.33 + px * geometry.neckWidth,
                                            y: targetTop.y - dy * 0.33 + py * geometry.neckWidth))
        path.addCurve(to: sourceBottom,
                      controlPoint1: CGPoint(x: targetBottom.x - dx * 0.33 - px * geometry.neckWidth,
                                            y: targetBottom.y - dy * 0.33 - py * geometry.neckWidth),
                      controlPoint2: CGPoint(x: sourceBottom.x + dx * 0.33 - px * geometry.neckWidth,
                                            y: sourceBottom.y + dy * 0.33 - py * geometry.neckWidth))
        path.close()
        return path.cgPath
    }
}
