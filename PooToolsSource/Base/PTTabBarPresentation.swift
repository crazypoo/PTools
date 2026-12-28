//
//  PTTabBarPresentation.swift
//  PooTools
//
//  English: Shared, value-oriented contracts for the V7 TabBar renderer.
//  Español: Contratos de valor compartidos para el renderer TabBar de V7.
//  中文：V7 TabBar renderer 共用的值类型契约。
//

import Foundation
import UIKit

/// Public presentation modes used by the V7 TabBar renderer.
///
/// The value is deliberately independent from UIKit.  Colors, fonts and
/// materials stay in the MainActor appearance snapshot instead of becoming
/// part of a Sendable/Codable configuration.
public enum PTTabBarPresentationMode: String, CaseIterable, Codable, Sendable {
    case standard
    case expandingLabel
    case floatingIsland
    case elasticLine
    case frostedLens
    case flippingCard
    case orbitCentered
    case drawerBookmark
    case spotlight
    case splitIslands
    case inkDrop

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let rawValue = try? container.decode(String.self)
        self = rawValue.flatMap { Self(rawValue: $0) } ?? .standard
    }
}

/// Shared title/media visibility policy.  The existing item instance is
/// retained; changing this value must never rebuild its content view.
public enum PTTabBarIconTitlePolicy: String, CaseIterable, Codable, Sendable {
    case iconOnly
    case selectedHorizontal
    case selectedVertical
    case normalVertical

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let rawValue = try? container.decode(String.self)
        self = rawValue.flatMap { Self(rawValue: $0) } ?? .normalVertical
    }
}

/// Codable/Sendable presentation input.  It contains no UIKit objects.
public struct PTTabBarPresentationConfiguration: Codable, Equatable, Sendable {
    public var mode: PTTabBarPresentationMode
    public var isEnabled: Bool
    public var iconTitlePolicy: PTTabBarIconTitlePolicy
    public var animationDuration: CGFloat
    public var springStiffness: CGFloat
    public var springDamping: CGFloat
    public var minimumHitTarget: CGFloat
    public var maximumLift: CGFloat
    public var notchDepth: CGFloat
    public var selectedScale: CGFloat
    public var allowsInteractivePreview: Bool
    public var allowsReducedMotionFallback: Bool
    public var preservesLegacySelectionSurface: Bool

    public static let standard = PTTabBarPresentationConfiguration()

    public init(mode: PTTabBarPresentationMode = .standard,
                isEnabled: Bool = false,
                iconTitlePolicy: PTTabBarIconTitlePolicy = .normalVertical,
                animationDuration: CGFloat = 0.32,
                springStiffness: CGFloat = 260,
                springDamping: CGFloat = 0.82,
                minimumHitTarget: CGFloat = 44,
                maximumLift: CGFloat = 12,
                notchDepth: CGFloat = 12,
                selectedScale: CGFloat = 1,
                allowsInteractivePreview: Bool = true,
                allowsReducedMotionFallback: Bool = true,
                preservesLegacySelectionSurface: Bool = true) {
        self.mode = mode
        self.isEnabled = isEnabled
        self.iconTitlePolicy = iconTitlePolicy
        self.animationDuration = animationDuration
        self.springStiffness = springStiffness
        self.springDamping = springDamping
        self.minimumHitTarget = minimumHitTarget
        self.maximumLift = maximumLift
        self.notchDepth = notchDepth
        self.selectedScale = selectedScale
        self.allowsInteractivePreview = allowsInteractivePreview
        self.allowsReducedMotionFallback = allowsReducedMotionFallback
        self.preservesLegacySelectionSurface = preservesLegacySelectionSurface
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        mode = try container.decodeIfPresent(PTTabBarPresentationMode.self, forKey: .mode) ?? .standard
        isEnabled = try container.decodeIfPresent(Bool.self, forKey: .isEnabled) ?? false
        iconTitlePolicy = try container.decodeIfPresent(PTTabBarIconTitlePolicy.self, forKey: .iconTitlePolicy) ?? .normalVertical
        animationDuration = try container.decodeIfPresent(CGFloat.self, forKey: .animationDuration) ?? 0.32
        springStiffness = try container.decodeIfPresent(CGFloat.self, forKey: .springStiffness) ?? 260
        springDamping = try container.decodeIfPresent(CGFloat.self, forKey: .springDamping) ?? 0.82
        minimumHitTarget = try container.decodeIfPresent(CGFloat.self, forKey: .minimumHitTarget) ?? 44
        maximumLift = try container.decodeIfPresent(CGFloat.self, forKey: .maximumLift) ?? 12
        notchDepth = try container.decodeIfPresent(CGFloat.self, forKey: .notchDepth) ?? 12
        selectedScale = try container.decodeIfPresent(CGFloat.self, forKey: .selectedScale) ?? 1
        allowsInteractivePreview = try container.decodeIfPresent(Bool.self, forKey: .allowsInteractivePreview) ?? true
        allowsReducedMotionFallback = try container.decodeIfPresent(Bool.self, forKey: .allowsReducedMotionFallback) ?? true
        preservesLegacySelectionSurface = try container.decodeIfPresent(Bool.self, forKey: .preservesLegacySelectionSurface) ?? true
        self = resolved
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        let value = resolved
        try container.encode(value.mode, forKey: .mode)
        try container.encode(value.isEnabled, forKey: .isEnabled)
        try container.encode(value.iconTitlePolicy, forKey: .iconTitlePolicy)
        try container.encode(value.animationDuration, forKey: .animationDuration)
        try container.encode(value.springStiffness, forKey: .springStiffness)
        try container.encode(value.springDamping, forKey: .springDamping)
        try container.encode(value.minimumHitTarget, forKey: .minimumHitTarget)
        try container.encode(value.maximumLift, forKey: .maximumLift)
        try container.encode(value.notchDepth, forKey: .notchDepth)
        try container.encode(value.selectedScale, forKey: .selectedScale)
        try container.encode(value.allowsInteractivePreview, forKey: .allowsInteractivePreview)
        try container.encode(value.allowsReducedMotionFallback, forKey: .allowsReducedMotionFallback)
        try container.encode(value.preservesLegacySelectionSurface, forKey: .preservesLegacySelectionSurface)
    }

    /// Sanitizes direct initializers and decoded values at one boundary.
    public var resolved: PTTabBarPresentationConfiguration {
        var value = self
        value.animationDuration = Self.clamp(animationDuration, lower: 0, upper: 1.2, fallback: 0.32)
        value.springStiffness = Self.clamp(springStiffness, lower: 1, upper: 2_000, fallback: 260)
        value.springDamping = Self.clamp(springDamping, lower: 0.05, upper: 1.5, fallback: 0.82)
        value.minimumHitTarget = Self.clamp(minimumHitTarget, lower: 44, upper: 128, fallback: 44)
        value.maximumLift = Self.clamp(maximumLift, lower: 0, upper: 96, fallback: 12)
        value.notchDepth = Self.clamp(notchDepth, lower: 0, upper: 96, fallback: 12)
        value.selectedScale = Self.clamp(selectedScale, lower: 0.75, upper: 1.35, fallback: 1)
        return value
    }

    public var isCustomMode: Bool { isEnabled && mode != .standard }

    private enum CodingKeys: String, CodingKey {
        case mode, isEnabled, iconTitlePolicy, animationDuration, springStiffness
        case springDamping, minimumHitTarget, maximumLift, notchDepth, selectedScale
        case allowsInteractivePreview, allowsReducedMotionFallback, preservesLegacySelectionSurface
    }

    private static func clamp(_ value: CGFloat,
                              lower: CGFloat,
                              upper: CGFloat,
                              fallback: CGFloat) -> CGFloat {
        guard value.isFinite else { return fallback }
        return min(upper, max(lower, value))
    }
}

/// UIKit-owned visual values.  Keeping this separate prevents UIColor/UIFont
/// from crossing a Sendable/Codable configuration boundary.
@MainActor
public struct PTTabBarPresentationPalette {
    public var normalColor: UIColor
    public var selectedColor: UIColor
    public var selectedSurfaceColor: UIColor

    public init(normalColor: UIColor = .secondaryLabel,
                selectedColor: UIColor = .tintColor,
                selectedSurfaceColor: UIColor = .systemBlue) {
        self.normalColor = normalColor
        self.selectedColor = selectedColor
        self.selectedSurfaceColor = selectedSurfaceColor
    }
}

public enum PTTabBarPresentationFallbackReason: String, Codable, Sendable {
    case requested
    case standardDefault
    case disabled
    case verticalRail
    case minimized
    case nativeRenderer
    case overflowProjection
    case insufficientWidth
    case unsupportedHost
}

public struct PTTabBarPresentationEnvironment: Codable, Equatable, Sendable {
    public var itemCount: Int
    public var availableWidth: CGFloat
    public var requiredWidth: CGFloat
    public var isVerticalRail: Bool
    public var isMinimized: Bool
    public var isNativeRenderer: Bool
    public var hasOverflowProjection: Bool
    public var hasCenterAction: Bool
    public var allowsCustomRenderer: Bool

    public init(itemCount: Int = 0,
                availableWidth: CGFloat = 0,
                requiredWidth: CGFloat = 0,
                isVerticalRail: Bool = false,
                isMinimized: Bool = false,
                isNativeRenderer: Bool = false,
                hasOverflowProjection: Bool = false,
                hasCenterAction: Bool = false,
                allowsCustomRenderer: Bool = true) {
        self.itemCount = max(0, itemCount)
        self.availableWidth = availableWidth.isFinite ? max(0, availableWidth) : 0
        self.requiredWidth = requiredWidth.isFinite ? max(0, requiredWidth) : 0
        self.isVerticalRail = isVerticalRail
        self.isMinimized = isMinimized
        self.isNativeRenderer = isNativeRenderer
        self.hasOverflowProjection = hasOverflowProjection
        self.hasCenterAction = hasCenterAction
        self.allowsCustomRenderer = allowsCustomRenderer
    }
}

public struct PTTabBarEffectivePresentationStyle: Codable, Equatable, Sendable {
    public let requested: PTTabBarPresentationMode
    public let effective: PTTabBarPresentationMode
    public let reason: PTTabBarPresentationFallbackReason

    public init(requested: PTTabBarPresentationMode = .standard,
                effective: PTTabBarPresentationMode = .standard,
                reason: PTTabBarPresentationFallbackReason = .standardDefault) {
        self.requested = requested
        self.effective = effective
        self.reason = reason
    }

    public var isFallback: Bool { requested != effective }

    public static func resolve(configuration: PTTabBarPresentationConfiguration,
                               environment: PTTabBarPresentationEnvironment) -> PTTabBarEffectivePresentationStyle {
        let config = configuration.resolved
        let requested = config.mode
        guard config.isCustomMode else {
            return .init(requested: requested, effective: .standard, reason: requested == .standard ? .standardDefault : .disabled)
        }
        if !environment.allowsCustomRenderer { return .init(requested: requested, reason: .unsupportedHost) }
        if environment.isNativeRenderer { return .init(requested: requested, reason: .nativeRenderer) }
        if environment.isVerticalRail { return .init(requested: requested, reason: .verticalRail) }
        if environment.isMinimized { return .init(requested: requested, reason: .minimized) }
        if environment.hasOverflowProjection && environment.itemCount > 6 {
            return .init(requested: requested, reason: .overflowProjection)
        }
        if environment.requiredWidth > environment.availableWidth && environment.availableWidth > 0 {
            return .init(requested: requested, reason: .insufficientWidth)
        }
        return .init(requested: requested, effective: requested, reason: .requested)
    }
}

/// A single transition contract shared by tap, interactive drag preview and
/// committed selection.  The IDs are the logical identity; the rectangles are
/// the current, host-coordinate frames captured after UIKit layout.
public struct PTTabBarPresentationTransitionFrame: Equatable, Sendable {
    public let sourceID: String?
    public let targetID: String?
    public let sourceFrame: CGRect
    public let targetFrame: CGRect
    public let progress: CGFloat
    public let velocity: CGFloat
    public let isInteractive: Bool

    public init(sourceID: String?,
                targetID: String?,
                sourceFrame: CGRect,
                targetFrame: CGRect,
                progress: CGFloat = 0,
                velocity: CGFloat = 0,
                isInteractive: Bool = false) {
        self.sourceID = sourceID
        self.targetID = targetID
        self.sourceFrame = PTTabBarPresentationTransitionFrame.finite(sourceFrame)
        self.targetFrame = PTTabBarPresentationTransitionFrame.finite(targetFrame)
        self.progress = Self.clamp(progress, lower: 0, upper: 1, fallback: 0)
        self.velocity = velocity.isFinite ? velocity : 0
        self.isInteractive = isInteractive
    }

    public func frame(at value: CGFloat) -> CGRect {
        let t = Self.clamp(value, lower: 0, upper: 1, fallback: progress)
        return CGRect(x: sourceFrame.minX + (targetFrame.minX - sourceFrame.minX) * t,
                      y: sourceFrame.minY + (targetFrame.minY - sourceFrame.minY) * t,
                      width: sourceFrame.width + (targetFrame.width - sourceFrame.width) * t,
                      height: sourceFrame.height + (targetFrame.height - sourceFrame.height) * t)
    }

    private static func finite(_ rect: CGRect) -> CGRect {
        CGRect(x: rect.origin.x.isFinite ? rect.origin.x : 0,
               y: rect.origin.y.isFinite ? rect.origin.y : 0,
               width: rect.width.isFinite ? max(0, rect.width) : 0,
               height: rect.height.isFinite ? max(0, rect.height) : 0)
    }

    private static func clamp(_ value: CGFloat,
                              lower: CGFloat,
                              upper: CGFloat,
                              fallback: CGFloat) -> CGFloat {
        guard value.isFinite else { return fallback }
        return min(upper, max(lower, value))
    }
}

public struct PTTabBarSlotLayout: Equatable, Sendable {
    public let id: String
    public let modelFrame: CGRect
    public let presentationFrame: CGRect
    public let hitFrame: CGRect
    public let order: Int

    public init(id: String,
                modelFrame: CGRect,
                presentationFrame: CGRect,
                hitFrame: CGRect,
                order: Int) {
        self.id = id
        self.modelFrame = modelFrame
        self.presentationFrame = presentationFrame
        self.hitFrame = hitFrame
        self.order = order
    }
}

/// A deterministic geometry snapshot.  It is intentionally independent from
/// UIView frames so every renderer and test can consume the same rectangles.
public struct PTTabBarLayoutSnapshot: Equatable, Sendable {
    public let slots: [PTTabBarSlotLayout]
    public let selectedID: String?
    public let contentWidth: CGFloat
    public let requiresScroll: Bool
    public let revision: UInt64

    public init(slots: [PTTabBarSlotLayout] = [],
                selectedID: String? = nil,
                contentWidth: CGFloat = 0,
                requiresScroll: Bool = false,
                revision: UInt64 = 0) {
        self.slots = slots
        self.selectedID = selectedID
        self.contentWidth = contentWidth.isFinite ? max(0, contentWidth) : 0
        self.requiresScroll = requiresScroll
        self.revision = revision
    }

    public static func make(ids: [String],
                            viewport: CGRect,
                            selectedID: String?,
                            intrinsicWidths: [CGFloat] = [],
                            minimumHitTarget: CGFloat = 44,
                            centeredSelection: Bool = false,
                            revision: UInt64 = 0) -> PTTabBarLayoutSnapshot {
        let safeViewport = Self.finiteRect(viewport)
        let minimum = minimumHitTarget.isFinite ? max(44, minimumHitTarget) : 44
        let stableIDs = Self.uniqueIDs(ids)
        guard !stableIDs.isEmpty else {
            return .init(selectedID: nil, contentWidth: safeViewport.width, revision: revision)
        }

        let widths = stableIDs.indices.map { index in
            let requested = intrinsicWidths.indices.contains(index) ? intrinsicWidths[index] : minimum
            return requested.isFinite ? max(minimum, requested) : minimum
        }
        let totalWidth = widths.reduce(0, +)
        let contentWidth = max(safeViewport.width, totalWidth)
        let selectedIndex = selectedID.flatMap { stableIDs.firstIndex(of: $0) }
        let order = centeredSelection && selectedIndex != nil
            ? Self.centeredOrder(count: stableIDs.count, selectedIndex: selectedIndex!)
            : Array(stableIDs.indices)
        let leading = centeredSelection ? max(0, (contentWidth - totalWidth) / 2) : 0
        let presentationHeight = max(0, safeViewport.height)
        let hitHeight = max(minimum, presentationHeight)
        let hitY = safeViewport.midY - hitHeight / 2

        var frames: [String: (CGRect, Int)] = [:]
        var cursor = leading
        for (visualOrder, logicalIndex) in order.enumerated() {
            let width = widths[logicalIndex]
            let frame = Self.finiteRect(CGRect(x: cursor,
                                               y: safeViewport.minY,
                                               width: width,
                                               height: presentationHeight))
            let hit = Self.finiteRect(CGRect(x: cursor,
                                             y: hitY,
                                             width: width,
                                             height: hitHeight))
            frames[stableIDs[logicalIndex]] = (frame, visualOrder)
            cursor += width
        }

        let slots = stableIDs.enumerated().compactMap { logicalIndex, id -> PTTabBarSlotLayout? in
            guard let (frame, order) = frames[id] else { return nil }
            return PTTabBarSlotLayout(id: id,
                                      modelFrame: frame,
                                      presentationFrame: frame,
                                      hitFrame: frame.union(Self.finiteRect(CGRect(x: frame.minX,
                                                                                   y: hitY,
                                                                                   width: frame.width,
                                                                                   height: hitHeight))),
                                      order: order)
        }
        return .init(slots: slots,
                     selectedID: selectedID.flatMap { stableIDs.contains($0) ? $0 : nil },
                     contentWidth: contentWidth,
                     requiresScroll: totalWidth > safeViewport.width,
                     revision: revision)
    }

    public func slot(for id: String) -> PTTabBarSlotLayout? {
        slots.first { $0.id == id }
    }

    private static func centeredOrder(count: Int, selectedIndex: Int) -> [Int] {
        guard count > 0 else { return [] }
        let center = count / 2
        return (0..<count).map { offset in
            let raw = selectedIndex + offset - center
            return ((raw % count) + count) % count
        }
    }

    private static func uniqueIDs(_ ids: [String]) -> [String] {
        var counts: [String: Int] = [:]
        return ids.enumerated().map { index, rawID in
            let base = rawID.isEmpty ? "index:\(index)" : rawID
            let occurrence = counts[base, default: 0]
            counts[base] = occurrence + 1
            return occurrence == 0 ? base : "\(base)#\(occurrence)"
        }
    }

    private static func finiteRect(_ rect: CGRect) -> CGRect {
        let x = rect.origin.x.isFinite ? rect.origin.x : 0
        let y = rect.origin.y.isFinite ? rect.origin.y : 0
        let width = rect.width.isFinite ? max(0, rect.width) : 0
        let height = rect.height.isFinite ? max(0, rect.height) : 0
        return CGRect(x: x, y: y, width: width, height: height)
    }
}

public struct PTTabBarInteractionFrame: Equatable, Sendable {
    public let deltaTime: TimeInterval
    public let progress: CGFloat
    public let velocity: CGFloat
    public let isReducedMotion: Bool

    public init(deltaTime: TimeInterval,
                progress: CGFloat,
                velocity: CGFloat,
                isReducedMotion: Bool = false) {
        self.deltaTime = deltaTime.isFinite ? min(0.1, max(0, deltaTime)) : 0
        self.progress = progress.isFinite ? min(1, max(0, progress)) : 0
        self.velocity = velocity.isFinite ? velocity : 0
        self.isReducedMotion = isReducedMotion
    }
}

/// Deterministic test clock.  Production callers feed CADisplayLink's
/// timestamp; tests feed fixed timestamps.  It never sleeps or owns a timer.
public struct PTTabBarInteractionClock: Sendable {
    private var lastTimestamp: TimeInterval?

    public init() {}

    public mutating func frame(at timestamp: TimeInterval,
                               progress: CGFloat,
                               velocity: CGFloat = 0,
                               isReducedMotion: Bool = false) -> PTTabBarInteractionFrame {
        let safeTimestamp = timestamp.isFinite ? timestamp : (lastTimestamp ?? 0)
        let delta = lastTimestamp.map { safeTimestamp - $0 } ?? 0
        lastTimestamp = safeTimestamp
        return PTTabBarInteractionFrame(deltaTime: delta,
                                        progress: progress,
                                        velocity: velocity,
                                        isReducedMotion: isReducedMotion)
    }

    public mutating func reset() {
        lastTimestamp = nil
    }
}

/// One lifecycle owner for all V7 renderer resources.  Concrete UIKit layers
/// remain owned by PTTabBarView; this object only makes generation transitions
/// explicit and rejects stale interaction updates.
@MainActor
public final class PTTabBarPresentationLifecycle {
    public private(set) var generation: UInt64 = 0
    public private(set) var isInstalled = false
    public private(set) var isInteractionActive = false

    public init() {}

    @discardableResult
    public func install() -> UInt64 {
        generation &+= 1
        isInstalled = true
        isInteractionActive = false
        return generation
    }

    @discardableResult
    public func update() -> UInt64 {
        if !isInstalled { return install() }
        generation &+= 1
        return generation
    }

    @discardableResult
    public func beginInteraction() -> UInt64 {
        if !isInstalled { _ = install() }
        generation &+= 1
        isInteractionActive = true
        return generation
    }

    public func accepts(_ token: UInt64) -> Bool {
        isInstalled && token == generation
    }

    public func cancelInteraction() {
        generation &+= 1
        isInteractionActive = false
    }

    public func uninstall() {
        generation &+= 1
        isInstalled = false
        isInteractionActive = false
    }
}
