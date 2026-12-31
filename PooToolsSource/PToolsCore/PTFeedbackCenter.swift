// English: Core-owned semantic feedback hook; concrete haptic and audio adapters stay optional.
// Español: El núcleo posee el hook semántico; los adaptadores concretos de háptica y audio siguen siendo opcionales.
// 中文：Core 只提供语义反馈钩子，具体触觉和音频适配器保持可选。

import Foundation

public enum PTFeedbackSignal: String, Codable, Hashable, Sendable {
    case selectionChanged
    case actionConfirmed
    case actionRejected
    case navigation
    case toggle
    case submit
    case validationFailure
    case warning
    case success
    case error
    case destructive
}

// English: UI and feature modules can emit one signal without depending on PToolsFeedback.
// Español: Los módulos de UI y funciones pueden emitir una señal sin depender de PToolsFeedback.
// 中文：UI 和功能模块可以发出语义信号，而不依赖 PToolsFeedback。
@MainActor
public final class PTFeedbackCenter {
    public static let shared = PTFeedbackCenter()

    public var handler: (@MainActor @Sendable (PTFeedbackSignal) -> Void)?
    public var systemVibrationHandler: (@MainActor @Sendable () -> Void)?
    private var lastThrottledEmission: [PTFeedbackSignal: UInt64] = [:]

    public init() {}

    public func emit(_ signal: PTFeedbackSignal) {
        handler?(signal)
    }

    // English: High-frequency controls can opt into a short semantic cooldown
    // without changing ordinary alert/error feedback.
    // Español: Los controles de alta frecuencia pueden optar por un cooldown
    // corto sin cambiar el feedback normal de alertas/errores.
    // 中文：高频控件可显式启用短暂语义冷却，普通提示和错误保持原有 emit 语义。
    @discardableResult
    public func emitThrottled(_ signal: PTFeedbackSignal,
                              minimumInterval: TimeInterval = 0.05) -> Bool {
        let safeInterval = minimumInterval.isFinite ? max(0, minimumInterval) : 0
        let now = DispatchTime.now().uptimeNanoseconds
        if let previous = lastThrottledEmission[signal],
           now >= previous,
           Double(now - previous) / 1_000_000_000 < safeInterval {
            return false
        }
        lastThrottledEmission[signal] = now
        handler?(signal)
        return true
    }

    public func resetThrottle() {
        lastThrottledEmission.removeAll(keepingCapacity: true)
    }

    // English: Keep legacy system-vibration calls behind the same optional feedback adapter.
    // Español: Mantiene las llamadas antiguas de vibración del sistema detrás del mismo adaptador opcional.
    // 中文：将旧的系统震动调用统一收敛到同一个可选反馈适配器之后。
    public func emitSystemVibration() {
        systemVibrationHandler?()
    }
}
