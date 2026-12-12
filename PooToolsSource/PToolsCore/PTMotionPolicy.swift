//
//  PTMotionPolicy.swift
//  PToolsCore
//
// English: Describe motion decisions as immutable values so UI adapters can apply them on their own actor.
// Español: Describe las decisiones de movimiento como valores inmutables para que los adaptadores UI las apliquen en su actor.
// 中文：将动效决策表达为不可变值，让 UI 适配器在自己的 actor 上应用。
//

import Foundation

public enum PTThermalState: Int, Sendable, Comparable {
    case nominal = 0
    case fair = 1
    case serious = 2
    case critical = 3

    public static func < (lhs: PTThermalState, rhs: PTThermalState) -> Bool {
        lhs.rawValue < rhs.rawValue
    }
}

public enum PTMotionOverride: Sendable, Equatable {
    case automatic
    case enabled
    case disabled
}

public struct PTMotionEnvironment: Sendable, Equatable {
    public let reduceMotion: Bool
    public let lowPowerMode: Bool
    public let thermalState: PTThermalState
    public let isVisible: Bool
    public let isAppActive: Bool
    public let override: PTMotionOverride

    public init(reduceMotion: Bool = false,
                lowPowerMode: Bool = false,
                thermalState: PTThermalState = .nominal,
                isVisible: Bool = true,
                isAppActive: Bool = true,
                override: PTMotionOverride = .automatic) {
        self.reduceMotion = reduceMotion
        self.lowPowerMode = lowPowerMode
        self.thermalState = thermalState
        self.isVisible = isVisible
        self.isAppActive = isAppActive
        self.override = `override`
    }
}

public enum PTMotionDecision: Sendable, Equatable {
    case disabled
    case staticOnly
    case animated(duration: TimeInterval)
}

// English: Centralize Reduce Motion, power, thermal, and visibility policy before an animation starts.
// Español: Centraliza Reduce Motion, energía, temperatura y visibilidad antes de iniciar una animación.
// 中文：在启动动画前统一处理减弱动态效果、低电量、温度和可见性策略。
public struct PTMotionPolicy: Sendable, Equatable {
    public let baseDuration: TimeInterval
    public let environment: PTMotionEnvironment

    public init(baseDuration: TimeInterval = 0.25,
                environment: PTMotionEnvironment = .init()) {
        self.baseDuration = max(0, baseDuration)
        self.environment = environment
    }

    public func decision(animationEnabled: Bool = true) -> PTMotionDecision {
        guard animationEnabled, environment.isVisible, environment.isAppActive else { return .disabled }
        switch environment.override {
        case .disabled:
            return .disabled
        case .enabled:
            return .animated(duration: baseDuration)
        case .automatic:
            if environment.reduceMotion { return .staticOnly }
            if environment.lowPowerMode || environment.thermalState >= .serious {
                return .animated(duration: baseDuration * 1.5)
            }
            return .animated(duration: baseDuration)
        }
    }
}
