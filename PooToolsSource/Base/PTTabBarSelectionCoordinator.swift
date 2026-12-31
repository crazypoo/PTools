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

public enum PTTabBarSelectionAnimationStyle: String, Sendable, Equatable, Codable, CaseIterable {
    case automatic, none, slide, spring, liquid

    public init(from decoder: Decoder) throws {
        let value = try decoder.singleValueContainer().decode(String.self)
        self = Self(rawValue: value) ?? .automatic
    }
}

/// Material used during interaction, independently of the persistent selected background.
public enum PTTabBarInteractionSurfaceStyle: String, Sendable, Equatable, Codable, CaseIterable {
    case automatic, none, classic, material, glass

    public init(from decoder: Decoder) throws {
        let value = try decoder.singleValueContainer().decode(String.self)
        self = Self(rawValue: value) ?? .automatic
    }
}

/// Physics used by the interactive drag preview. This is deliberately independent
/// from the material renderer and the committed selection transaction.
public enum PTTabBarDragPhysicsStyle: String, Sendable, Equatable, Codable, CaseIterable {
    case automatic, direct, elastic, magnetic, liquid, waterDroplet, viscous

    public init(from decoder: Decoder) throws {
        let value = try decoder.singleValueContainer().decode(String.self)
        self = Self(rawValue: value) ?? .automatic
    }
}

/// Visual transition used by an item content when its preview state changes.
public enum PTTabBarItemAnimationStyle: String, Sendable, Equatable, Codable, CaseIterable {
    case none, crossFade, scale, spring, bounce, symbolTransition, liquid

    public init(from decoder: Decoder) throws {
        let value = try decoder.singleValueContainer().decode(String.self)
        self = Self(rawValue: value) ?? .crossFade
    }
}

/// Debug-only-friendly counters that describe the local interaction pipeline.
/// They intentionally contain no user content, identifiers, or coordinates.
public struct PTTabBarSelectionDebugMetrics: Sendable, Equatable {
    public private(set) var displayLinkFrameSamples = 0
    public private(set) var previewCandidateChanges = 0
    public private(set) var activeDisplayLinkCount = 0
    public private(set) var lastFrameInterval: TimeInterval = 0

    public init() {}

    mutating func recordFrame(interval: TimeInterval) {
        displayLinkFrameSamples &+= 1
        lastFrameInterval = interval.isFinite ? max(0, interval) : 0
    }

    mutating func setDisplayLinkActive(_ active: Bool) {
        activeDisplayLinkCount = active ? 1 : 0
    }

    mutating func recordPreviewCandidateChange() {
        previewCandidateChanges &+= 1
    }
}

/// Lightweight UI approximation of a water droplet. It is bounded and does not
/// attempt a full fluid simulation.
public struct PTTabBarFluidConfiguration: Sendable, Equatable, Codable {
    public var isEnabled = true
    public var surfaceTension: CGFloat = 0.75
    public var viscosity: CGFloat = 0.28
    public var adhesion: CGFloat = 0.65
    public var bridgeDistanceRatio: CGFloat = 0.45
    public var maximumDeformation: CGFloat = 1.20
    public var recoilStrength: CGFloat = 0.65
    public var preservesVolume = true
    public var allowsResidualDroplet = true
    public var allowsFusion = true

    public init() {}

    var resolved: Self {
        var value = self
        value.surfaceTension = Self.clamped(value.surfaceTension, fallback: 0.75)
        value.viscosity = Self.clamped(value.viscosity, fallback: 0.28)
        value.adhesion = Self.clamped(value.adhesion, fallback: 0.65)
        value.bridgeDistanceRatio = Self.clamped(value.bridgeDistanceRatio, lower: 0.05, upper: 1, fallback: 0.45)
        value.maximumDeformation = Self.clamped(value.maximumDeformation, lower: 1, upper: 1.35, fallback: 1.20)
        value.recoilStrength = Self.clamped(value.recoilStrength, fallback: 0.65)
        return value
    }

    private static func clamped(_ value: CGFloat, lower: CGFloat = 0, upper: CGFloat = 1,
                                fallback: CGFloat) -> CGFloat {
        guard value.isFinite else { return fallback }
        return min(upper, max(lower, value))
    }
}

/// Motion and temporary interaction surface policy. The persistent selected
/// background still uses the existing layout appearance and its overrides.
public struct PTTabBarSelectionAnimationConfiguration: Sendable, Equatable, Codable {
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

    public var dragPhysicsStyle: PTTabBarDragPhysicsStyle = .automatic
    public var itemAnimationStyle: PTTabBarItemAnimationStyle = .crossFade
    public var allowsMagneticSnap = true
    public var magneticSnapStrength: CGFloat = 0.65
    public var magneticCaptureRatio: CGFloat = 0.35
    public var magneticReleaseResistance: CGFloat = 0.18
    public var magneticVelocityThreshold: CGFloat = 850
    public var magneticHysteresisRatio: CGFloat = 0.08
    public var allowsMagneticHapticFeedback = true
    public var magneticHapticMinimumInterval: TimeInterval = 0.08
    public var fluidConfiguration = PTTabBarFluidConfiguration()
    public var itemAnimationDuration: TimeInterval = 0.15
    public var allowsItemAnimationDuringDrag = true

    public init() {}

    public static var systemLike: Self {
        var value = Self()
        value.style = .automatic
        value.dragPhysicsStyle = .automatic
        value.itemAnimationStyle = .crossFade
        return value
    }

    public static var minimal: Self {
        var value = Self()
        value.style = .slide
        value.dragPhysicsStyle = .direct
        value.itemAnimationStyle = .crossFade
        value.allowsMorphing = false
        value.allowsMagneticSnap = false
        value.fluidConfiguration.isEnabled = false
        return value
    }

    public static var elastic: Self {
        var value = Self()
        value.style = .spring
        value.dragPhysicsStyle = .elastic
        value.itemAnimationStyle = .spring
        return value
    }

    public static var magnetic: Self {
        var value = Self()
        value.style = .spring
        value.dragPhysicsStyle = .magnetic
        value.itemAnimationStyle = .crossFade
        return value
    }

    private static var baseWater: Self {
        var value = Self()
        value.style = .liquid
        value.dragPhysicsStyle = .waterDroplet
        value.itemAnimationStyle = .liquid
        value.duration = 0.32
        value.damping = 0.78
        value.dragPredictionDuration = 0.018
        return value
    }

    public static var water: Self {
        var value = Self.baseWater
        value.fluidConfiguration.maximumDeformation = 1.35
        value.fluidConfiguration.adhesion = 0.82
        value.fluidConfiguration.bridgeDistanceRatio = 0.32
        value.fluidConfiguration.recoilStrength = 0.82
        value.velocityForMaximumStretch = 480
        value.dragLiftScale = 1.065
        value.dragTrackingResponse = 0.095
        value.dragVelocitySmoothingDuration = 0.040
        value.damping = 0.70
        return value
    }

    public static var viscous: Self {
        var value = Self.baseWater
        value.dragPhysicsStyle = .viscous
        value.fluidConfiguration.viscosity = 0.72
        value.fluidConfiguration.surfaceTension = 0.86
        value.fluidConfiguration.maximumDeformation = 1.35
        value.fluidConfiguration.adhesion = 0.88
        value.fluidConfiguration.recoilStrength = 0.48
        value.velocityForMaximumStretch = 560
        value.itemAnimationDuration = 0.20
        value.duration = 0.52
        value.damping = 0.96
        value.dragTrackingResponse = 0.15
        value.dragVelocitySmoothingDuration = 0.085
        value.dragPredictionDuration = 0.008
        return value
    }

    public static var playful: Self {
        var value = Self.baseWater
        value.dragPhysicsStyle = .magnetic
        value.itemAnimationStyle = .bounce
        value.allowsBounce = true
        return value
    }

    public static var performance: Self {
        var value = Self.minimal
        value.itemAnimationStyle = .none
        value.allowsItemAnimationDuringDrag = false
        value.allowsTransientSelectionSurface = false
        value.allowsGlassFusion = false
        value.fluidConfiguration.allowsResidualDroplet = false
        return value
    }

    public init(from decoder: Decoder) throws {
        self.init()
        let container = try decoder.container(keyedBy: CodingKeys.self)
        style = try container.decodeIfPresent(PTTabBarSelectionAnimationStyle.self, forKey: .style) ?? style
        duration = try container.decodeIfPresent(TimeInterval.self, forKey: .duration) ?? duration
        damping = try container.decodeIfPresent(CGFloat.self, forKey: .damping) ?? damping
        allowsInteractiveDragging = try container.decodeIfPresent(Bool.self, forKey: .allowsInteractiveDragging) ?? allowsInteractiveDragging
        interactionSurfaceStyle = try container.decodeIfPresent(PTTabBarInteractionSurfaceStyle.self, forKey: .interactionSurfaceStyle) ?? interactionSurfaceStyle
        allowsTransientSelectionSurface = try container.decodeIfPresent(Bool.self, forKey: .allowsTransientSelectionSurface) ?? allowsTransientSelectionSurface
        interactionSurfaceFadeDuration = try container.decodeIfPresent(TimeInterval.self, forKey: .interactionSurfaceFadeDuration) ?? interactionSurfaceFadeDuration
        allowsMorphing = try container.decodeIfPresent(Bool.self, forKey: .allowsMorphing) ?? allowsMorphing
        maximumStretchScale = try container.decodeIfPresent(CGFloat.self, forKey: .maximumStretchScale) ?? maximumStretchScale
        allowsHapticFeedback = try container.decodeIfPresent(Bool.self, forKey: .allowsHapticFeedback) ?? allowsHapticFeedback
        allowsBounce = try container.decodeIfPresent(Bool.self, forKey: .allowsBounce) ?? allowsBounce
        allowsPressFeedback = try container.decodeIfPresent(Bool.self, forKey: .allowsPressFeedback) ?? allowsPressFeedback
        allowsGlassFusion = try container.decodeIfPresent(Bool.self, forKey: .allowsGlassFusion) ?? allowsGlassFusion
        glassFusionSpacing = try container.decodeIfPresent(CGFloat.self, forKey: .glassFusionSpacing) ?? glassFusionSpacing
        pressedScale = try container.decodeIfPresent(CGFloat.self, forKey: .pressedScale) ?? pressedScale
        pressElevation = try container.decodeIfPresent(CGFloat.self, forKey: .pressElevation) ?? pressElevation
        velocityForMaximumStretch = try container.decodeIfPresent(CGFloat.self, forKey: .velocityForMaximumStretch) ?? velocityForMaximumStretch
        allowsElasticDragTracking = try container.decodeIfPresent(Bool.self, forKey: .allowsElasticDragTracking) ?? allowsElasticDragTracking
        dragTrackingResponse = try container.decodeIfPresent(TimeInterval.self, forKey: .dragTrackingResponse) ?? dragTrackingResponse
        dragVelocitySmoothingDuration = try container.decodeIfPresent(TimeInterval.self, forKey: .dragVelocitySmoothingDuration) ?? dragVelocitySmoothingDuration
        dragPredictionDuration = try container.decodeIfPresent(TimeInterval.self, forKey: .dragPredictionDuration) ?? dragPredictionDuration
        dragLiftScale = try container.decodeIfPresent(CGFloat.self, forKey: .dragLiftScale) ?? dragLiftScale
        dragPhysicsStyle = try container.decodeIfPresent(PTTabBarDragPhysicsStyle.self, forKey: .dragPhysicsStyle) ?? dragPhysicsStyle
        itemAnimationStyle = try container.decodeIfPresent(PTTabBarItemAnimationStyle.self, forKey: .itemAnimationStyle) ?? itemAnimationStyle
        allowsMagneticSnap = try container.decodeIfPresent(Bool.self, forKey: .allowsMagneticSnap) ?? allowsMagneticSnap
        magneticSnapStrength = try container.decodeIfPresent(CGFloat.self, forKey: .magneticSnapStrength) ?? magneticSnapStrength
        magneticCaptureRatio = try container.decodeIfPresent(CGFloat.self, forKey: .magneticCaptureRatio) ?? magneticCaptureRatio
        magneticReleaseResistance = try container.decodeIfPresent(CGFloat.self, forKey: .magneticReleaseResistance) ?? magneticReleaseResistance
        magneticVelocityThreshold = try container.decodeIfPresent(CGFloat.self, forKey: .magneticVelocityThreshold) ?? magneticVelocityThreshold
        magneticHysteresisRatio = try container.decodeIfPresent(CGFloat.self, forKey: .magneticHysteresisRatio) ?? magneticHysteresisRatio
        allowsMagneticHapticFeedback = try container.decodeIfPresent(Bool.self, forKey: .allowsMagneticHapticFeedback) ?? allowsMagneticHapticFeedback
        magneticHapticMinimumInterval = try container.decodeIfPresent(TimeInterval.self, forKey: .magneticHapticMinimumInterval) ?? magneticHapticMinimumInterval
        fluidConfiguration = try container.decodeIfPresent(PTTabBarFluidConfiguration.self, forKey: .fluidConfiguration) ?? fluidConfiguration
        itemAnimationDuration = try container.decodeIfPresent(TimeInterval.self, forKey: .itemAnimationDuration) ?? itemAnimationDuration
        allowsItemAnimationDuringDrag = try container.decodeIfPresent(Bool.self, forKey: .allowsItemAnimationDuringDrag) ?? allowsItemAnimationDuringDrag
    }

    private enum CodingKeys: String, CodingKey {
        case style, duration, damping, allowsInteractiveDragging, interactionSurfaceStyle
        case allowsTransientSelectionSurface, interactionSurfaceFadeDuration, allowsMorphing
        case maximumStretchScale, allowsHapticFeedback, allowsBounce, allowsPressFeedback
        case allowsGlassFusion, glassFusionSpacing, pressedScale, pressElevation
        case velocityForMaximumStretch, allowsElasticDragTracking, dragTrackingResponse
        case dragVelocitySmoothingDuration, dragPredictionDuration, dragLiftScale
        case dragPhysicsStyle, itemAnimationStyle, allowsMagneticSnap, magneticSnapStrength
        case magneticCaptureRatio, magneticReleaseResistance, magneticVelocityThreshold
        case magneticHysteresisRatio, allowsMagneticHapticFeedback, magneticHapticMinimumInterval
        case fluidConfiguration, itemAnimationDuration, allowsItemAnimationDuringDrag
    }

    var resolved: Self {
        var value = self
        value.duration = Self.finite(value.duration, fallback: 0.35, lower: 0, upper: 2)
        value.damping = Self.finite(value.damping, fallback: 0.75, lower: 0.1, upper: 1)
        value.interactionSurfaceFadeDuration = Self.finite(value.interactionSurfaceFadeDuration, fallback: 0.2, lower: 0, upper: 1)
        value.maximumStretchScale = Self.finite(value.maximumStretchScale, fallback: 1.12, lower: 1, upper: 1.25)
        value.glassFusionSpacing = Self.finite(value.glassFusionSpacing, fallback: 8, lower: 0, upper: 32)
        value.pressedScale = Self.finite(value.pressedScale, fallback: 0.96, lower: 0.85, upper: 1.15)
        value.pressElevation = Self.finite(value.pressElevation, fallback: 2, lower: 0, upper: 6)
        value.velocityForMaximumStretch = Self.finite(value.velocityForMaximumStretch, fallback: 900, lower: 1, upper: 3000)
        value.dragTrackingResponse = Self.finite(value.dragTrackingResponse, fallback: 0.105, lower: 0.055, upper: 0.30)
        value.dragVelocitySmoothingDuration = Self.finite(value.dragVelocitySmoothingDuration, fallback: 0.055, lower: 0.012, upper: 0.20)
        value.dragPredictionDuration = Self.finite(value.dragPredictionDuration, fallback: 0.025, lower: 0, upper: 0.06)
        value.dragLiftScale = Self.finite(value.dragLiftScale, fallback: 1.045, lower: 1, upper: 1.12)
        value.magneticSnapStrength = Self.finite(value.magneticSnapStrength, fallback: 0.65)
        value.magneticCaptureRatio = Self.finite(value.magneticCaptureRatio, fallback: 0.35, lower: 0.05, upper: 0.49)
        value.magneticReleaseResistance = Self.finite(value.magneticReleaseResistance, fallback: 0.18)
        value.magneticVelocityThreshold = Self.finite(value.magneticVelocityThreshold, fallback: 850, lower: 100, upper: 3000)
        value.magneticHysteresisRatio = Self.finite(value.magneticHysteresisRatio, fallback: 0.08, lower: 0, upper: 0.25)
        value.magneticHapticMinimumInterval = Self.finite(value.magneticHapticMinimumInterval, fallback: 0.08, lower: 0.05, upper: 0.5)
        value.itemAnimationDuration = Self.finite(value.itemAnimationDuration, fallback: 0.15, lower: 0, upper: 0.5)
        value.fluidConfiguration = value.fluidConfiguration.resolved
        return value
    }

    private static func finite<T: BinaryFloatingPoint>(_ value: T, fallback: T,
                                                       lower: T? = nil, upper: T? = nil) -> T {
        guard value.isFinite else { return fallback }
        var result = value
        if let lower { result = max(lower, result) }
        if let upper { result = min(upper, result) }
        return result
    }

    var resolvedDragPhysicsStyle: PTTabBarDragPhysicsStyle {
        switch dragPhysicsStyle {
        case .automatic:
            if style == .liquid { return .waterDroplet }
            if style == .none || !allowsElasticDragTracking { return .direct }
            return .magnetic
        case .liquid:
            return .liquid
        default:
            return dragPhysicsStyle
        }
    }
}

enum PTTabBarFluidPhase: String, Sendable, Equatable {
    case attached, stretching, detached, attracting, merging, settling
}

struct PTTabBarFluidState: Sendable, Equatable {
    var phase: PTTabBarFluidPhase
    var bridgeProgress: CGFloat
    var recoilProgress: CGFloat
    var residualProgress: CGFloat
    var velocity: CGFloat
    var lastDistance: CGFloat
    var dragStrain: CGFloat = 0
    /// Signed leading-edge extension, in points, independent of trailing strain.
    var leadingPull: CGFloat = 0
    var viscousHead: CGFloat = 0
    var viscousTail: CGFloat = 0

    init(phase: PTTabBarFluidPhase = .attached, bridgeProgress: CGFloat = 1,
         recoilProgress: CGFloat = 0, residualProgress: CGFloat = 0, velocity: CGFloat = 0,
         lastDistance: CGFloat = 0) {
        self.phase = phase
        self.bridgeProgress = bridgeProgress
        self.recoilProgress = recoilProgress
        self.residualProgress = residualProgress
        self.velocity = velocity
        self.lastDistance = lastDistance
    }
}

struct PTTabBarFluidMotion {
    static func smoothStep(_ value: CGFloat) -> CGFloat {
        let value = min(1, max(0, value.isFinite ? value : 0))
        return value * value * (3 - 2 * value)
    }

    /// Signed, display-time-based strain. The reference length is the current
    /// capsule, not the distance to the farthest tab. Viscosity slows both
    /// stretching and recovery; reversal passes continuously through zero.
    static func dragStrain(previous: CGFloat, speed: CGFloat, lag: CGFloat,
                           length: CGFloat, referenceSpeed: CGFloat, dt rawDelta: TimeInterval,
                           configuration rawConfiguration: PTTabBarFluidConfiguration) -> CGFloat {
        let config = rawConfiguration.resolved
        guard config.isEnabled, rawDelta.isFinite, rawDelta > 0 else {
            return previous.isFinite ? min(1, max(-1, previous)) : 0
        }
        let old = previous.isFinite ? min(1, max(-1, previous)) : 0
        let reference = referenceSpeed.isFinite ? max(1, referenceSpeed) : 900
        let extent = length.isFinite ? max(1, length) : 1
        let v = speed.isFinite ? min(1, max(-1, speed / reference)) : 0
        let reach = max(1, extent * config.bridgeDistanceRatio)
        let offset = lag.isFinite ? min(1, max(-1, lag / reach)) : 0
        let target = min(1, max(-1, v * 0.58 + offset * config.adhesion * 0.42))
        let recovering = abs(target) < abs(old) || target * old < 0
        let tension = 0.065 / (0.65 + config.surfaceTension * 0.7)
        let tau = tension * (1 + config.viscosity * 2.2) /
            (recovering ? 0.75 + config.recoilStrength * 0.65 : 1)
        let blend = 1 - exp(-CGFloat(min(rawDelta, 0.1)) / max(0.015, tau))
        let next = old + (target - old) * blend
        return abs(target) < 0.001 && abs(next) < 0.002 ? 0 : next
    }

    /// A bounded optical response for water. Unlike a square-root curve this
    /// has a finite slope at rest, so tiny numerical changes cannot flicker.
    /// Viscous/legacy liquid retain their original linear deformation.
    static func visualStrain(_ rawStrain: CGFloat, style: PTTabBarDragPhysicsStyle) -> CGFloat {
        let strain = rawStrain.isFinite ? min(1, max(-1, rawStrain)) : 0
        guard style == .waterDroplet else { return strain }
        let magnitude = abs(strain)
        let amplified = magnitude * (2.4 - magnitude * (1.8 - 0.4 * magnitude))
        return (strain < 0 ? -1 : 1) * min(1, amplified)
    }

    /// Destination-aware attraction between the two physical neighboring slots.
    /// It starts before magnetic capture, peaks during crossing, and vanishes
    /// at the destination center. Never anchor a second full-size capsule.
    static func waterLeadingTarget(frame: CGRect, candidates: [CGRect], speed: CGFloat,
                                   vertical: Bool, adhesion: CGFloat) -> CGFloat {
        guard frame.ptIsFinite, !frame.isEmpty, speed.isFinite, abs(speed) > 0.01 else { return 0 }
        let axis: (CGRect) -> CGFloat = { vertical ? $0.midY : $0.midX }
        let extent: (CGRect) -> CGFloat = { vertical ? $0.height : $0.width }
        let center = axis(frame)
        var lower: CGRect?
        var upper: CGRect?
        for candidate in candidates where candidate.ptIsFinite && !candidate.isEmpty {
            let value = axis(candidate)
            if value <= center, lower.map({ value > axis($0) }) ?? true { lower = candidate }
            if value >= center, upper.map({ value < axis($0) }) ?? true { upper = candidate }
        }
        guard let lower, let upper else { return 0 }
        let spacing = axis(upper) - axis(lower)
        let length = extent(frame)
        // Do not bridge an unusually large gap (e.g. a nonselectable action).
        guard spacing > 0.001, length > 0,
              spacing <= max(length, max(extent(lower), extent(upper))) * 2.1 else { return 0 }
        let direction: CGFloat = speed > 0 ? 1 : -1
        let target = speed > 0 ? upper : lower
        let distance = abs(axis(target) - center)
        let progress = min(1, max(0, 1 - distance / spacing))
        let approach = smoothStep((progress - 0.08) / 0.38)
        let merge = smoothStep((1 - progress) / 0.32)
        let intent = smoothStep(abs(speed) / 24)
        let grip = adhesion.isFinite ? min(1, max(0, adhesion)) : 0
        let reach = min(length * 0.27, extent(target) * 0.27, distance * 0.90)
        return direction * reach * approach * merge * intent * grip
    }

    static func advanceWaterLeadingPull(previous: CGFloat, target: CGFloat,
                                        dt rawDelta: TimeInterval) -> CGFloat {
        let old = previous.isFinite ? previous : 0
        guard rawDelta.isFinite, rawDelta > 0 else { return old }
        let desired = target.isFinite ? target : 0
        let tau: CGFloat = abs(desired) > abs(old) && old * desired >= 0 ? 0.030 : 0.045
        let next = old + (desired - old) * (1 - exp(-CGFloat(min(rawDelta, 0.1)) / tau))
        return abs(desired) < 0.01 && abs(next) < 0.02 ? 0 : next
    }

    /// The front receives the full additional extension. Grow within the
    /// configured deformation limit first, then redistribute existing stretch
    /// towards the destination instead of enlarging a second background.
    static func waterLeadingGeometry(length: CGFloat, expansion: CGFloat, stretch: CGFloat,
                                     maximumDeformation: CGFloat, trailingShift: CGFloat,
                                     leadingPull: CGFloat) -> (stretch: CGFloat, shift: CGFloat) {
        guard length.isFinite, length > 0, expansion.isFinite, expansion > 0,
              stretch.isFinite, maximumDeformation.isFinite, trailingShift.isFinite,
              leadingPull.isFinite else { return (1, 0) }
        let available = max(0, length * expansion * (maximumDeformation - stretch))
        let extensionLength = min(abs(leadingPull), available)
        let direction: CGFloat = leadingPull < 0 ? -1 : 1
        return (stretch + extensionLength / (length * expansion),
                trailingShift + direction * (abs(leadingPull) - extensionLength / 2))
    }

    /// Independent signed head and tail strain. The tail retains the previous
    /// direction for longer on reversal and relaxes after the head has arrived.
    static func advanceViscousEdge(previous: CGFloat, target: CGFloat, dt rawDelta: TimeInterval,
                                   tail: Bool, configuration rawConfiguration: PTTabBarFluidConfiguration) -> CGFloat {
        let old = previous.isFinite ? min(1, max(-1, previous)) : 0
        guard rawDelta.isFinite, rawDelta > 0 else { return old }
        let config = rawConfiguration.resolved
        let desired = config.isEnabled && target.isFinite ? min(1, max(-1, target)) : 0
        let relaxing = old * desired < 0 || abs(desired) < abs(old)
        let viscosity = 0.5 + config.viscosity
        let recovery = 1.15 - config.recoilStrength * 0.4
        let tau: CGFloat = relaxing
            ? (tail ? 0.23 : 0.095) * viscosity * recovery
            : (tail ? 0.115 : 0.065) * viscosity
        let next = old + (desired - old) * (1 - exp(-CGFloat(min(rawDelta, 0.1)) / max(0.015, tau)))
        return abs(desired) < 0.001 && abs(next) < 0.002 ? 0 : next
    }

    static func viscousTargets(speed: CGFloat, lag: CGFloat, length: CGFloat,
                               referenceSpeed: CGFloat, destinationPull: CGFloat,
                               configuration rawConfiguration: PTTabBarFluidConfiguration) -> (head: CGFloat, tail: CGFloat) {
        let config = rawConfiguration.resolved
        let extent = length.isFinite ? max(1, length) : 1
        let reference = referenceSpeed.isFinite ? max(1, referenceSpeed) : 560
        let v = speed.isFinite ? min(1, max(-1, speed / reference)) : 0
        let offset = lag.isFinite ? min(1, max(-1, lag / max(1, extent * config.bridgeDistanceRatio))) : 0
        let pull = destinationPull.isFinite ? min(1, max(-1, destinationPull / max(1, extent * 0.27))) : 0
        return (min(1, max(-1, v * 0.55 + offset * 0.30 + pull * 0.55)),
                min(1, max(-1, (v * 0.75 + offset * 0.55) * config.adhesion)))
    }

    static func resolvePhase(distance: CGFloat, maximumDistance: CGFloat, minimumRadius: CGFloat) -> PTTabBarFluidPhase {
        let distance = max(0, distance.isFinite ? distance : 0)
        let limit = max(0.001, maximumDistance.isFinite ? maximumDistance : 1)
        let radius = max(0, minimumRadius.isFinite ? minimumRadius : 0)
        if distance <= radius * 0.45 { return .merging }
        if distance <= limit * 0.35 { return .attached }
        if distance < limit * 0.85 { return .stretching }
        return .detached
    }

    static func advance(_ state: PTTabBarFluidState, dt rawDelta: TimeInterval,
                        distance: CGFloat, maximumDistance: CGFloat,
                        configuration: PTTabBarFluidConfiguration) -> PTTabBarFluidState {
        var next = state
        guard rawDelta.isFinite, rawDelta > 0 else { return next }
        let dt = CGFloat(min(0.1, rawDelta))
        let config = configuration.resolved
        let limit = max(0.001, maximumDistance.isFinite ? maximumDistance : 1)
        let normalized = min(1, max(0, (distance.isFinite ? distance : 0) / limit))
        let targetBridge = 1 - normalized
        let response = 4 + config.surfaceTension * 10
        let blend = 1 - exp(-response * dt / (1 + config.viscosity * 2.5))
        next.bridgeProgress += (targetBridge - next.bridgeProgress) * blend
        next.recoilProgress = min(1, next.recoilProgress + dt * (1.8 + config.recoilStrength * 3))
        next.residualProgress = config.allowsResidualDroplet
            ? min(1, next.residualProgress + dt * 2.5)
            : 1
        next.velocity = (targetBridge - state.bridgeProgress) / max(dt, 0.001)
        let previousDistance = state.lastDistance.isFinite ? max(0, state.lastDistance) : 0
        let isAttracting = previousDistance > 1 && distance < previousDistance - 0.5
        let isSettling = state.phase == .detached && !isAttracting &&
            next.recoilProgress > 0.55 && abs(next.velocity) < 0.12
        if distance <= 0.45 {
            next.phase = .merging
        } else if isAttracting && normalized > 0.35 {
            next.phase = .attracting
        } else if isSettling {
            next.phase = .settling
        } else {
            next.phase = resolvePhase(distance: distance, maximumDistance: limit, minimumRadius: 1)
        }
        next.lastDistance = distance.isFinite ? max(0, distance) : previousDistance
        return next
    }
}

struct PTTabBarMagneticTarget: Equatable {
    let index: Int
    let frame: CGRect
}

struct PTTabBarMagneticResolution: Equatable {
    let index: Int
    let coordinate: CGFloat
    let weight: CGFloat
    let isCaptured: Bool
}

/// Pure, layout-aware magnetic math. It consumes real item frames and never
/// changes the business selection index by itself.
struct PTTabBarMagneticMotion {
    static func smoothStep(_ value: CGFloat) -> CGFloat {
        PTTabBarFluidMotion.smoothStep(value)
    }

    static func resolve(coordinate rawCoordinate: CGFloat,
                        velocity rawVelocity: CGFloat,
                        candidates: [PTTabBarMagneticTarget],
                        currentIndex: Int?,
                        vertical: Bool,
                        configuration rawConfiguration: PTTabBarSelectionAnimationConfiguration) -> PTTabBarMagneticResolution? {
        guard !candidates.isEmpty else { return nil }
        let configuration = rawConfiguration.resolved
        let axis: (CGRect) -> CGFloat = { vertical ? $0.midY : $0.midX }
        let coordinate = rawCoordinate.isFinite ? rawCoordinate : 0
        let velocity = rawVelocity.isFinite ? rawVelocity : 0
        let nearest = candidates.min { abs(axis($0.frame) - coordinate) < abs(axis($1.frame) - coordinate) } ?? candidates[0]
        let selected: PTTabBarMagneticTarget
        if let currentIndex,
           let current = candidates.first(where: { $0.index == currentIndex }),
           current.index != nearest.index {
            let distance = abs(axis(current.frame) - coordinate)
            let centerDistance = abs(axis(nearest.frame) - axis(current.frame))
            let hysteresis = centerDistance * configuration.magneticHysteresisRatio
            if distance <= centerDistance * 0.5 + hysteresis,
               distance <= abs(axis(nearest.frame) - coordinate) + hysteresis {
                selected = current
            } else {
                selected = nearest
            }
        } else {
            selected = nearest
        }

        let center = axis(selected.frame)
        let neighborDistance = candidates
            .filter { $0.index != selected.index }
            .map { abs(axis($0.frame) - center) }
            .filter { $0.isFinite && $0 > 0.001 }
            .min() ?? max(axis(selected.frame), 1)
        let radius = max(1, neighborDistance * configuration.magneticCaptureRatio)
        let normalizedDistance = min(1, max(0, abs(coordinate - center) / radius))
        let distanceWeight = smoothStep(1 - normalizedDistance)
        let speedWeight = 1 - smoothStep(min(1, max(0, abs(velocity) / configuration.magneticVelocityThreshold)))
        var weight = configuration.allowsMagneticSnap
            ? configuration.magneticSnapStrength * distanceWeight * speedWeight
            : 0
        if currentIndex == selected.index, weight > 0 {
            weight = min(1, weight + configuration.magneticReleaseResistance * 0.25)
        }
        let isCaptured = weight > 0.001
        let magneticCoordinate = coordinate + (center - coordinate) * min(1, max(0, weight))
        return PTTabBarMagneticResolution(index: selected.index,
                                          coordinate: magneticCoordinate,
                                          weight: weight,
                                          isCaptured: isCaptured)
    }
}

@MainActor
struct PTTabBarFluidGeometry {
    /// One closed cubic contour, not overlapping ovals. The command topology
    /// is identical at rest and at full strain so Core Animation can morph it.
    static func viscousPath(frame: CGRect, head rawHead: CGFloat, tail rawTail: CGFloat,
                            lift rawLift: CGFloat, vertical: Bool,
                            configuration rawConfiguration: PTTabBarSelectionAnimationConfiguration) -> UIBezierPath? {
        guard frame.ptIsFinite, !frame.isEmpty else { return nil }
        let config = rawConfiguration.resolved
        let fluid = config.fluidConfiguration
        let head = rawHead.isFinite ? min(1, max(-1, rawHead)) : 0
        let tail = rawTail.isFinite ? min(1, max(-1, rawTail)) : 0
        let lift = rawLift.isFinite ? min(1, max(0, rawLift)) : 0
        let length = vertical ? frame.height : frame.width
        let cross = vertical ? frame.width : frame.height
        let expansion = 1 + (config.dragLiftScale - 1) * lift
        let extent = length * expansion
        let extra = extent * (fluid.maximumDeformation - 1)
        let left = max(0, -head) * extra * 0.36 + max(0, tail) * extra * 0.64
        let right = max(0, head) * extra * 0.36 + max(0, -tail) * extra * 0.64
        let stretch = 1 + (left + right) / max(1, extent)
        let strength = max(abs(head), abs(tail))
        let half = cross * expansion / 2
        // Approximate area compensation; retain a rounded leading lobe while
        // the thinner neck trails it. Never let the contour self-intersect.
        let shoulder = half * (fluid.preservesVolume ? min(1.08, (1 + strength * 0.22) / sqrt(stretch)) : 1)
        let start = -extent / 2 - left
        let end = extent / 2 + right
        let cap = min(shoulder, (end - start) * 0.5)
        let a = start + cap
        let b = end - cap
        let neckX = (a + b) / 2 - (b - a) * 0.22 * tail
        let neck = shoulder * (1 - 0.48 * strength * fluid.adhesion)
        let leftHeight = shoulder * (1 - max(0, tail) * 0.23)
        let rightHeight = shoulder * (1 - max(0, -tail) * 0.23)
        let elevation = config.pressElevation * lift
        let center = CGPoint(x: frame.midX - (vertical ? elevation : 0),
                             y: frame.midY - (vertical ? 0 : elevation))
        func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            vertical ? CGPoint(x: center.x + y, y: center.y + x)
                     : CGPoint(x: center.x + x, y: center.y + y)
        }
        let path = UIBezierPath()
        let k: CGFloat = 0.5522847498
        path.move(to: point(start, 0))
        path.addCurve(to: point(a, -leftHeight), controlPoint1: point(start, -leftHeight * k),
                      controlPoint2: point(a - cap * k, -leftHeight))
        path.addCurve(to: point(neckX, -neck), controlPoint1: point(a + (neckX - a) * 0.45, -leftHeight),
                      controlPoint2: point(neckX - (neckX - a) * 0.45, -neck))
        path.addCurve(to: point(b, -rightHeight), controlPoint1: point(neckX + (b - neckX) * 0.45, -neck),
                      controlPoint2: point(b - (b - neckX) * 0.45, -rightHeight))
        path.addCurve(to: point(end, 0), controlPoint1: point(b + cap * k, -rightHeight),
                      controlPoint2: point(end, -rightHeight * k))
        path.addCurve(to: point(b, rightHeight), controlPoint1: point(end, rightHeight * k),
                      controlPoint2: point(b + cap * k, rightHeight))
        path.addCurve(to: point(neckX, neck), controlPoint1: point(b - (b - neckX) * 0.45, rightHeight),
                      controlPoint2: point(neckX + (b - neckX) * 0.45, neck))
        path.addCurve(to: point(a, leftHeight), controlPoint1: point(neckX - (neckX - a) * 0.45, neck),
                      controlPoint2: point(a + (neckX - a) * 0.45, leftHeight))
        path.addCurve(to: point(start, 0), controlPoint1: point(a - cap * k, leftHeight),
                      controlPoint2: point(start, leftHeight * k))
        path.close()
        return path
    }

    static func bridgePath(source rawSource: CGRect, target rawTarget: CGRect,
                           maximumDistance rawMaximumDistance: CGFloat,
                           configuration rawConfiguration: PTTabBarFluidConfiguration,
                           vertical: Bool) -> UIBezierPath? {
        let source = rawSource.ptIsFinite ? rawSource : .zero
        let target = rawTarget.ptIsFinite ? rawTarget : .zero
        guard !source.isEmpty, !target.isEmpty else { return nil }
        let sourceCenter = CGPoint(x: source.midX, y: source.midY)
        let targetCenter = CGPoint(x: target.midX, y: target.midY)
        let dx = targetCenter.x - sourceCenter.x
        let dy = targetCenter.y - sourceCenter.y
        let distance = sqrt(dx * dx + dy * dy)
        guard distance > 0.5 else { return nil }
        let maximumDistance = max(distance, rawMaximumDistance.isFinite ? rawMaximumDistance : distance)
        let configuration = rawConfiguration.resolved
        let normalizedDistance = min(1, max(0, distance / maximumDistance))
        // bridgeDistanceRatio controls how much of the available travel still
        // behaves as one connected droplet, while the lower bound keeps the
        // default usable for adjacent compact tab slots.
        let connectionReach = max(0.55, configuration.bridgeDistanceRatio)
        let connection = smoothStep(1 - normalizedDistance) *
            (0.55 + 0.45 * min(1, connectionReach))
        guard connection > 0.001, configuration.isEnabled, configuration.allowsFusion else { return nil }

        let sourceRadius = min(source.width, source.height) * 0.5
        let targetRadius = min(target.width, target.height) * 0.5
        let normal = CGPoint(x: -dy / distance, y: dx / distance)
        let deformation = 1 + (configuration.maximumDeformation - 1) * connection
        let volumeCompensation = configuration.preservesVolume ? 1 + (1 - connection) * 0.12 : 1
        let neck = max(0.8, min(sourceRadius, targetRadius) * 0.85 *
            min(1, max(0.05, configuration.adhesion * (0.25 + connection * 0.75) *
                deformation * volumeCompensation)))
        let sourceTop = sourceCenter.offset(by: normal, scale: neck)
        let sourceBottom = sourceCenter.offset(by: normal, scale: -neck)
        let targetTop = targetCenter.offset(by: normal, scale: neck)
        let targetBottom = targetCenter.offset(by: normal, scale: -neck)
        let controlScale = min(0.45, max(0.12, configuration.surfaceTension * 0.45))
        let firstControl = sourceTop.offset(by: CGPoint(x: dx, y: dy), scale: controlScale)
        let secondControl = targetTop.offset(by: CGPoint(x: -dx, y: -dy), scale: controlScale)
        let thirdControl = targetBottom.offset(by: CGPoint(x: -dx, y: -dy), scale: controlScale)
        let fourthControl = sourceBottom.offset(by: CGPoint(x: dx, y: dy), scale: controlScale)

        let path = UIBezierPath()
        path.append(UIBezierPath(ovalIn: source))
        path.append(UIBezierPath(ovalIn: target))
        path.move(to: sourceTop)
        path.addCurve(to: targetTop, controlPoint1: firstControl, controlPoint2: secondControl)
        path.addCurve(to: targetBottom, controlPoint1: targetTop, controlPoint2: targetBottom)
        path.addCurve(to: sourceBottom, controlPoint1: thirdControl, controlPoint2: fourthControl)
        path.addCurve(to: sourceTop, controlPoint1: sourceBottom, controlPoint2: sourceTop)
        path.close()
        if vertical {
            // The normal is already expressed in host coordinates. Keeping a
            // physical-axis branch here makes the intended coordinate contract
            // explicit and prevents future horizontal-only geometry changes.
            path.usesEvenOddFillRule = false
        }
        return path
    }

    private static func smoothStep(_ value: CGFloat) -> CGFloat {
        PTTabBarFluidMotion.smoothStep(value)
    }
}

private extension CGPoint {
    func offset(by direction: CGPoint, scale: CGFloat) -> CGPoint {
        CGPoint(x: x + direction.x * scale, y: y + direction.y * scale)
    }
}

private extension CGRect {
    var ptIsFinite: Bool {
        origin.x.isFinite && origin.y.isFinite && size.width.isFinite && size.height.isFinite
    }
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
    var trackingAxisPosition: CGFloat? = nil
    var axisLimits: ClosedRange<CGFloat>?
    var vertical = false
    /// Real, host-coordinate selectable frames used only by Water's front edge.
    var waterAttractionFrames: [CGRect] = []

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
        let configuration = configuration.resolved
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
            let baseAxisPosition = trackingAxisPosition ?? rawAxisPosition
            let position = Self.resisted(baseAxisPosition + lead, lower: limits.lowerBound, upper: limits.upperBound)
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
        let morphFluid = selectionInteractionActive && permitsFluidDeformation && selectionAnimationConfiguration.allowsMorphing
        // Preserve the historical persistent fallback composition; transient
        // feedback uses one tint layer and does not alter the stored appearance.
        sharedSelectionMaskView.backgroundColor = hasPersistentSelectionSurface && !morphSolid && !morphFluid ? color : .clear
        sharedSelectionMaskView.clipsToBounds = !(morphSolid || morphFluid || (!hasPersistentSelectionSurface && resolvedSelectionAnimationStyle == .liquid))
    }

    private var permitsLiquidMotion: Bool {
        resolvedSelectionAnimationStyle == .liquid && !UIAccessibility.isReduceMotionEnabled &&
            hasSelectionSurface
    }

    private var resolvedDragPhysicsStyle: PTTabBarDragPhysicsStyle {
        selectionAnimationConfiguration.resolved.resolvedDragPhysicsStyle
    }

    /// Drag tracking is opt-in through the resolved physics policy, but remains
    /// display-link driven so the gesture callback only supplies fresh input.
    private var usesSelectionDragTracker: Bool {
        let configuration = selectionAnimationConfiguration.resolved
        return configuration.allowsElasticDragTracking &&
            resolvedDragPhysicsStyle != .direct &&
            !UIAccessibility.isReduceMotionEnabled &&
            hasSelectionSurface && window != nil
    }

    private var permitsFluidDeformation: Bool {
        let configuration = selectionAnimationConfiguration.resolved
        switch resolvedDragPhysicsStyle {
        case .liquid, .waterDroplet, .viscous:
            return configuration.fluidConfiguration.isEnabled &&
                !UIAccessibility.isReduceMotionEnabled && hasSelectionSurface
        case .automatic, .direct, .elastic, .magnetic:
            return false
        }
    }

    private func clearViscousContour() {
        let wasVisible = !selectionFluidLayer.isHidden && selectionFluidLayer.path != nil
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        selectionFluidLayer.removeAllAnimations()
        selectionFluidLayer.path = nil
        selectionFluidLayer.isHidden = true
        CATransaction.commit()
        if wasVisible || selectionFusionView.isHidden {
            selectionFusionView.isHidden = false
            refreshSelectionMaterial()
        }
    }

    private func resetSelectionFluidPreview(preservingContour: Bool = false) {
        if !preservingContour { selectionFluidState = nil }
        selectionFluidSourceFrame = nil
        selectionFluidMaximumDistance = 0
        selectionMagneticCapturedIndex = nil
        if !preservingContour { clearViscousContour() }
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
        let wasInteracting = selectionInteractionActive
        selectionInteractionActive = true
        if previousStyle != renderedSelectionVisualStyle || selectionMaterialNeedsRefresh ||
            (!wasInteracting && permitsFluidDeformation) { refreshSelectionMaterial() }
        sharedSelectionMaskView.alpha = 1
        sharedSelectionMaskView.isHidden = false
    }

    func settleSelectionSurface(animated: Bool) {
        selectionFadeAnimator?.stopAnimation(true)
        selectionFadeAnimator = nil
        let previousStyle = renderedSelectionVisualStyle
        let wasInteracting = selectionInteractionActive
        selectionInteractionActive = false
        if previousStyle != renderedSelectionVisualStyle || (wasInteracting && permitsFluidDeformation) {
            refreshSelectionMaterial()
        }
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
            PTMainActorBridge.perform { [weak self, generation] in
                guard let self, self.selectionAnimationGeneration == generation else { return }
                self.selectionFeedbackActive = false
                self.settleSelectionSurface(animated: true)
            }
        })
    }

    func cancelSelectionPreview() {
        let hadPreview = selectionPreviewIndex != nil
        let hadInteraction = selectionPressActive || selectionFeedbackActive || selectionInteractionActive ||
            selectionFluidState != nil || selectionFluidLayer.path != nil
        selectionPreviewIndex = nil
        selectionReleaseVelocity = 0
        if hadPreview || hadInteraction {
            interruptSelectionAnimation()
            updateSelectionMaskFrame(to: currentIndex, animated: false, ensuringLayout: false)
        } else {
            resetSelectionFluidPreview()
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
        guard hasSelectionSurface, let host = sharedSelectionMaskView.superview else {
            selectionPreviewIndex = nearest.index
            return true
        }
        let frames = candidates.map { PTTabBarLayoutEngine.selectionFrame(frame: convert($0.frame, to: host),
            insets: appearanceSnapshot.layout.tabSelectedMetailInsets) }
        let range = convert(extent, to: host)
        let location = convert(point, to: host)
        let configuration = selectionAnimationConfiguration.resolved
        if starting {
            selectionDragGrabOffset = 0
            if usesSelectionDragTracker, let grabPoint,
               selectionDragIndex(at: grabPoint) == selectionDisplayIndex(for: currentIndex),
               !sharedSelectionMaskView.frame.isEmpty {
                let grab = convert(grabPoint, to: host)
                let frame = sharedSelectionMaskView.frame
                selectionDragGrabOffset = (vertical ? frame.midY - grab.y : frame.midX - grab.x)
            }
        }
        let coordinate = (vertical ? location.y : location.x) + selectionDragGrabOffset
        let magneticEnabled = configuration.allowsMagneticSnap &&
            [.magnetic, .liquid, .waterDroplet, .viscous].contains(resolvedDragPhysicsStyle)
        let magneticResolution = magneticEnabled
            ? PTTabBarMagneticMotion.resolve(coordinate: coordinate,
                                              velocity: velocity,
                                              candidates: candidates.enumerated().map { offset, candidate in
                                                  PTTabBarMagneticTarget(index: candidate.index, frame: frames[offset])
                                              },
                                              currentIndex: selectionPreviewIndex ?? selectionDisplayIndex(for: currentIndex),
                                              vertical: vertical,
                                              configuration: configuration)
            : nil
        let visualCoordinate = magneticResolution?.coordinate ?? coordinate
        guard let frame = PTTabBarDragMotion.interpolatedFrame(at: visualCoordinate, frames: frames, vertical: vertical) else {
            return false
        }
        let previewIndex = magneticResolution?.index ?? nearest.index
        selectionPreviewIndex = previewIndex
        if let magneticResolution, magneticResolution.isCaptured {
            let now = CACurrentMediaTime()
            let minimumInterval = configuration.magneticHapticMinimumInterval
            if selectionMagneticCapturedIndex != magneticResolution.index,
               configuration.allowsHapticFeedback,
               configuration.allowsMagneticHapticFeedback,
               now - selectionLastMagneticHapticTime >= minimumInterval {
                PTFeedbackCenter.shared.emitThrottled(.selectionChanged)
                selectionLastMagneticHapticTime = now
            }
            selectionMagneticCapturedIndex = magneticResolution.index
        } else {
            selectionMagneticCapturedIndex = nil
        }
        let lower = vertical ? range.minY : range.minX
        let upper = vertical ? range.maxY : range.maxX
        let length = vertical ? frame.height : frame.width
        let speed = PTTabBarDragMotion.finite(velocity)
        let raw = coordinate - length / 2
        let magneticRaw = visualCoordinate - length / 2
        let position = usesSelectionDragTracker ? PTTabBarDragMotion.resisted(magneticRaw, lower: lower, upper: upper - length)
            : min(max(raw, lower), max(lower, upper - length))
        let target = CGRect(x: vertical ? frame.minX : position, y: vertical ? position : frame.minY,
                            width: frame.width, height: frame.height)
        if usesSelectionDragTracker {
            if selectionDragMotion == nil {
                let source = sharedSelectionMaskView.frame
                selectionDragMotion = PTTabBarDragMotion(frame: source.isEmpty ? target : source)
                selectionDragMotion?.initialTransform = initialTransform
            }
            selectionDragMotion?.target = target
            selectionDragMotion?.rawAxisPosition = raw
            selectionDragMotion?.trackingAxisPosition = magneticResolution?.isCaptured == true ? position : nil
            selectionDragMotion?.axisLimits = lower...max(lower, upper - length)
            selectionDragMotion?.vertical = vertical
            selectionDragMotion?.inputSpeed = speed
            selectionDragMotion?.waterAttractionFrames = [.waterDroplet, .viscous].contains(resolvedDragPhysicsStyle) && magneticEnabled
                ? frames : []
            selectionDragLastInputTime = CACurrentMediaTime()
            startSelectionDragTracking()
        } else {
            renderSelectionDrag(frame: target, velocity: speed, lift: 0, delta: 1.0 / 60.0)
        }
        let sourceIndex = selectionDisplayIndex(for: currentIndex)
        let sourceCoordinate = sourceIndex.flatMap { index in
            candidates.first(where: { $0.index == index }).map {
                vertical ? $0.frame.midY : $0.frame.midX
            }
        } ?? coordinate
        let targetCoordinate = candidates.first(where: { $0.index == previewIndex }).map {
            vertical ? $0.frame.midY : $0.frame.midX
        } ?? coordinate
        let travel = abs(targetCoordinate - sourceCoordinate)
        let progress = travel > 0.5
            ? min(1, max(0, abs(visualCoordinate - sourceCoordinate) / travel))
            : 1
        refreshPresentationSnapshot(visualSelectedIndex: previewIndex,
                                    transitionVelocity: speed,
                                    interactive: true,
                                    transitionProgress: progress)
        return true
    }

    private func startSelectionDragTracking() {
        if let link = selectionDragDisplayLink {
            link.isPaused = false
            selectionDebugMetrics.setDisplayLinkActive(true)
            return
        }
        let proxy = PTTabBarDragDisplayProxy(bar: self)
        let link = CADisplayLink(target: proxy, selector: #selector(PTTabBarDragDisplayProxy.tick(_:)))
        let maximum = Float(max(1, window?.screen.maximumFramesPerSecond ?? 60))
        link.preferredFrameRateRange = CAFrameRateRange(minimum: min(60, maximum), maximum: maximum, preferred: maximum)
        selectionDragLastTimestamp = 0
        selectionDragDisplayLink = link
        selectionDebugMetrics.setDisplayLinkActive(true)
        link.add(to: .main, forMode: .common)
    }

    func stopSelectionDragTracking() {
        selectionDragDisplayLink?.invalidate()
        selectionDragDisplayLink = nil
        selectionDebugMetrics.setDisplayLinkActive(false)
        selectionDragMotion = nil
        selectionDragLastTimestamp = 0
        selectionDragLastInputTime = 0
        selectionDragGrabOffset = 0
    }

    func advanceSelectionDrag(_ link: CADisplayLink) {
        // A late callback from an invalidated link cannot stop its successor.
        guard selectionDragDisplayLink === link else { link.invalidate(); return }
        guard selectionPreviewIndex != nil, canTrackSelectionDrag, usesSelectionDragTracker,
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
                            initialTransform: motion.initialTransform, delta: dt)
        selectionDebugMetrics.recordFrame(interval: dt)
        let error = abs(motion.frame.midX - motion.target.midX) + abs(motion.frame.midY - motion.target.midY)
            + abs(motion.frame.width - motion.target.width) + abs(motion.frame.height - motion.target.height)
        if error < 0.05, abs(motion.velocity.x) + abs(motion.velocity.y) < 0.5,
           abs(motion.filteredSpeed) < 0.5, abs(motion.inputSpeed) < 0.5, motion.lift > 0.995,
           abs(selectionFluidState?.dragStrain ?? 0) < 0.002,
           abs(selectionFluidState?.leadingPull ?? 0) < 0.02,
           abs(selectionFluidState?.viscousHead ?? 0) < 0.002,
           abs(selectionFluidState?.viscousTail ?? 0) < 0.002 {
            // Release the run-loop registration while stationary; an incoming
            // touch event restarts it without losing the settled motion state.
            link.invalidate()
            selectionDragDisplayLink = nil
            selectionDebugMetrics.setDisplayLinkActive(false)
            selectionDragLastTimestamp = 0
        }
    }

    private func renderSelectionDrag(frame: CGRect, velocity: CGFloat, lift: CGFloat,
                                     initialTransform: CGAffineTransform? = nil,
                                     delta: TimeInterval = 1.0 / 60.0) {
        UIView.performWithoutAnimation {
            let sizeChanged = self.sharedSelectionMaskView.bounds.size != frame.size
            self.sharedSelectionMaskView.frame = frame
            if sizeChanged { self.sharedSelectionMaskView.layoutIfNeeded() }
            let radius = min(frame.width, frame.height) / 2
            self.sharedSelectionMaskView.layer.cornerRadius = radius
            self.sharedMaskGlassView.layer.cornerRadius = radius
            self.sharedMaskGlassView.layer.cornerCurve = .continuous
            if self.permitsFluidDeformation && self.usesSelectionDragTracker &&
                self.selectionAnimationConfiguration.allowsMorphing {
                self.applyFluidDragDeformation(frame: frame, velocity: velocity, lift: lift, delta: delta)
            } else {
                self.applyLiquidDeformation(velocity: velocity, lift: lift)
            }
            if let initialTransform, self.selectionAnimationConfiguration.allowsMorphing {
                self.sharedMaskGlassView.transform = PTTabBarDragMotion.blend(from: initialTransform,
                    to: self.sharedMaskGlassView.transform, progress: min(1, lift * 2))
            }
        }
    }

    /// Deform one existing material surface. The old fallback bridge painted
    /// two full-size ovals anchored to the committed tab, producing ghosts.
    /// Keep the physical lag local to the rendered capsule instead.
    private func applyFluidDragDeformation(frame: CGRect, velocity: CGFloat, lift: CGFloat,
                                           delta: TimeInterval) {
        let configuration = selectionAnimationConfiguration.resolved
        let fluid = configuration.fluidConfiguration
        let vertical = selectionUsesVerticalAxis
        let length = vertical ? frame.height : frame.width
        let motion = selectionDragMotion
        let lag = motion.map { vertical ? $0.target.midY - frame.midY : $0.target.midX - frame.midX } ?? 0
        let trackedSpeed = motion.map { vertical ? $0.velocity.y : $0.velocity.x } ?? velocity
        let water = resolvedDragPhysicsStyle == .waterDroplet
        if resolvedDragPhysicsStyle == .viscous, let host = selectionFluidLayer.superlayer {
            let destinationPull = configuration.allowsMagneticSnap
                ? PTTabBarFluidMotion.waterLeadingTarget(frame: frame,
                    candidates: motion?.waterAttractionFrames ?? [], speed: velocity,
                    vertical: vertical, adhesion: fluid.adhesion) : 0
            let targets = PTTabBarFluidMotion.viscousTargets(speed: trackedSpeed * 0.6 + velocity * 0.4,
                lag: lag, length: length, referenceSpeed: configuration.velocityForMaximumStretch,
                destinationPull: destinationPull, configuration: fluid)
            var state = selectionFluidState ?? PTTabBarFluidState()
            state.viscousHead = PTTabBarFluidMotion.advanceViscousEdge(previous: state.viscousHead,
                target: targets.head, dt: delta, tail: false, configuration: fluid)
            state.viscousTail = PTTabBarFluidMotion.advanceViscousEdge(previous: state.viscousTail,
                target: targets.tail, dt: delta, tail: true, configuration: fluid)
            if let path = PTTabBarFluidGeometry.viscousPath(
                frame: frame.offsetBy(dx: -host.bounds.minX, dy: -host.bounds.minY),
                head: state.viscousHead, tail: state.viscousTail, lift: lift,
                vertical: vertical, configuration: configuration) {
                selectionFluidState = state
                showViscousContour(path.cgPath)
                return
            }
        }
        // Use a little of the filtered finger velocity for water so adhesion
        // and prediction cannot entirely suppress the optical response.
        let speed = water ? trackedSpeed * 0.65 + velocity * 0.35 : trackedSpeed
        var state = selectionFluidState ?? PTTabBarFluidState()
        state.dragStrain = PTTabBarFluidMotion.dragStrain(previous: state.dragStrain,
            speed: speed, lag: lag, length: length, referenceSpeed: configuration.velocityForMaximumStretch,
            dt: delta, configuration: fluid)
        let leadingTarget = water && configuration.allowsMagneticSnap
            ? PTTabBarFluidMotion.waterLeadingTarget(frame: frame,
                candidates: motion?.waterAttractionFrames ?? [], speed: velocity,
                vertical: vertical, adhesion: fluid.adhesion)
            : 0
        state.leadingPull = PTTabBarFluidMotion.advanceWaterLeadingPull(previous: state.leadingPull,
            target: leadingTarget, dt: delta)
        selectionFluidState = state

        let strain = PTTabBarFluidMotion.visualStrain(state.dragStrain, style: resolvedDragPhysicsStyle)
        let strength = abs(strain)
        let expansion = 1 + (configuration.dragLiftScale - 1) * min(1, max(0, lift))
        let baseStretch = 1 + (fluid.maximumDeformation - 1) * strength
        let trailingShift = -strain * (water ? min(13, length * 0.12) : min(8, length * 0.065)) * fluid.adhesion
        let front = PTTabBarFluidMotion.waterLeadingGeometry(length: length, expansion: expansion,
            stretch: baseStretch, maximumDeformation: fluid.maximumDeformation,
            trailingShift: trailingShift, leadingPull: water ? state.leadingPull : 0)
        let axisScale = expansion * front.stretch
        let crossScale = expansion * (fluid.preservesVolume ? 1 / front.stretch : 1)
        let elevation = configuration.pressElevation * min(1, max(0, lift))
        sharedMaskGlassView.transform = CGAffineTransform(
            translationX: vertical ? -elevation : front.shift,
            y: vertical ? front.shift : -elevation)
            .scaledBy(x: vertical ? crossScale : axisScale, y: vertical ? axisScale : crossScale)

        // Only native glass can fuse a residual droplet with the same material.
        // Classic/material fallback deliberately remains a single silhouette.
        let diameter = min(frame.width, frame.height) * (water ? 0.58 : 0.38) * strength
        guard fluid.allowsResidualDroplet, fluid.allowsFusion, configuration.allowsGlassFusion,
              selectionTrailView.effect != nil, diameter > 0.5 else {
            selectionTrailView.isHidden = true
            selectionTrailView.bounds.size = .zero
            return
        }
        let direction: CGFloat = strain < 0 ? 1 : -1
        let rect = sharedSelectionMaskView.bounds
        let displacement = direction * max(0, length * axisScale / 2 - diameter * (water ? 0.18 : 0.38)) + front.shift
        selectionTrailView.bounds = CGRect(x: 0, y: 0, width: diameter, height: diameter)
        selectionTrailView.center = CGPoint(x: rect.midX + (vertical ? -elevation : displacement),
                                            y: rect.midY + (vertical ? displacement : -elevation))
        selectionTrailView.layer.cornerRadius = diameter / 2
        selectionTrailView.layer.cornerCurve = .continuous
        selectionTrailView.isHidden = false
    }

    /// A custom silhouette replaces (rather than overlaps) the material
    /// during Viscous tracking. UIKit's native effect returns after settling.
    private func showViscousContour(_ path: CGPath) {
        sharedSelectionMaskView.backgroundColor = .clear
        selectionFusionView.isHidden = true
        selectionTrailView.isHidden = true
        sharedMaskGlassView.transform = .identity
        let tint = appearanceSnapshot.layout.tabSelectedMetailColor.resolvedColor(with: traitCollection)
        let fill = tint.cgColor.alpha > 0.01 ? tint : UIColor.secondarySystemFill.resolvedColor(with: traitCollection)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        selectionFluidLayer.fillColor = fill.cgColor
        selectionFluidLayer.path = path
        selectionFluidLayer.isHidden = false
        CATransaction.commit()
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
        resetSelectionFluidPreview(preservingContour: resolvedDragPhysicsStyle == .viscous &&
            !selectionFluidLayer.isHidden)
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
        // A committed dynamic projection may change between drag and release.
        // Retain the contour only for that explicit same-host handoff.
        let preserveContour = preservingSurface && selectionReleaseFromDrag &&
            selectionTransitionPending && selectionPreviewIndex == nil &&
            resolvedDragPhysicsStyle == .viscous && !selectionFluidLayer.isHidden
        resetSelectionFluidPreview(preservingContour: preserveContour)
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
        let ids = configs.map(\.dynamicIdentity)
        guard ids.allSatisfy({ !$0.isEmpty }), Set(ids).count == ids.count else {
            throw PTTabBarProjectionError.duplicateIdentity
        }
        let transaction = tabBarState.dynamicSelection ?? PTTabBarDynamicSelectionTransaction()
        try transaction.reconcile(ids: ids, input: input)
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
        refreshPresentationSnapshot()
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
            refreshPresentationSnapshot()
            if userInitiated && selectionAnimationConfiguration.allowsHapticFeedback { PTFeedbackCenter.shared.emitThrottled(.selectionChanged) }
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
        refreshPresentationSnapshot()
        if userInitiated && selectionAnimationConfiguration.allowsHapticFeedback { PTFeedbackCenter.shared.emitThrottled(.selectionChanged) }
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
        let deformed = sharedMaskGlassView.transform != .identity || !selectionTrailView.isHidden ||
            !selectionFluidLayer.isHidden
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
        let contourStart: CGPath? = resolvedDragPhysicsStyle == .viscous && !selectionFluidLayer.isHidden
        ? ((selectionFluidLayer.presentation())?.path ?? selectionFluidLayer.path) : nil
        let contourState = selectionFluidState
        let contourSourceFrame = sharedSelectionMaskView.frame
        let contourEnd: CGPath? = contourStart.flatMap { _ in
            guard let host = selectionFluidLayer.superlayer else { return nil }
            return PTTabBarFluidGeometry.viscousPath(
                frame: finalFrame.offsetBy(dx: -host.bounds.minX, dy: -host.bounds.minY),
                head: 0, tail: 0, lift: 0, vertical: selectionUsesVerticalAxis,
                configuration: config)?.cgPath
        }
        interruptSelectionAnimation(preservingSurface: true)
        beginSelectionInteraction()
        let damping = config.allowsBounce ? (config.damping.isFinite ? min(1, max(0.1, config.damping)) : 0.75) : 1
        let animator: UIViewPropertyAnimator
        if style == .slide {
            animator = UIViewPropertyAnimator(duration: duration, curve: .easeInOut, animations: layoutUpdates)
        } else if releasingDrag, style == .liquid || permitsFluidDeformation {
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
        if config.allowsMorphing, style == .liquid || (releasingDrag && permitsFluidDeformation) {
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
        if let contourStart, let contourEnd {
            showViscousContour(contourEnd)
            let recovery = CAKeyframeAnimation(keyPath: "path")
            if let state = contourState, let host = selectionFluidLayer.superlayer {
                let vertical = selectionUsesVerticalAxis
                let intermediate = CGRect(
                    x: contourSourceFrame.minX + (finalFrame.minX - contourSourceFrame.minX) * 0.76,
                    y: contourSourceFrame.minY + (finalFrame.minY - contourSourceFrame.minY) * 0.76,
                    width: contourSourceFrame.width + (finalFrame.width - contourSourceFrame.width) * 0.76,
                    height: contourSourceFrame.height + (finalFrame.height - contourSourceFrame.height) * 0.76)
                if let mid = PTTabBarFluidGeometry.viscousPath(
                    frame: intermediate.offsetBy(dx: -host.bounds.minX, dy: -host.bounds.minY),
                    head: state.viscousHead * 0.13, tail: state.viscousTail * 0.58,
                    lift: 0.25, vertical: vertical, configuration: config) {
                    recovery.values = [contourStart, mid.cgPath, contourEnd]
                    recovery.keyTimes = [0, 0.5, 1]
                    recovery.timingFunctions = [
                        CAMediaTimingFunction(name: .easeOut), CAMediaTimingFunction(name: .easeInEaseOut)
                    ]
                }
            }
            if recovery.values == nil {
                recovery.values = [contourStart, contourEnd]
                recovery.keyTimes = [0, 1]
                recovery.timingFunctions = [CAMediaTimingFunction(name: .easeOut)]
            }
            recovery.duration = duration
            recovery.calculationMode = .linear
            selectionFluidLayer.add(recovery, forKey: "pt.viscous.recovery")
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
            self.clearViscousContour()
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
