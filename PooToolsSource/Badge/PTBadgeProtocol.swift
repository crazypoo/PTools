//
//  PTBadgeProtocol.swift
//  PooTools_Example
//
//  Created by 邓杰豪 on 2024/4/28.
//  Copyright © 2024 crazypoo. All rights reserved.
//

import Foundation
import UIKit

// MARK: - 类型

/// 角标样式。
public enum PTBadgeStyle: Int, Sendable {
    case redDot
    case number
    case new
}

/// 角标动画类型。
public enum PTBadgeAnimType: Sendable {
    case none
    case scale
    case shake
    case bounce
    case breathe

    var animationKey: String {
        switch self {
        case .none: return ""
        case .scale: return "PTBadgeScaleAnimation"
        case .shake: return "PTBadgeShakeAnimation"
        case .bounce: return "PTBadgeBounceAnimation"
        case .breathe: return "PTBadgeBreatheAnimation"
        }
    }
}

/// 角标要展示的内容。
public enum PTBadgeContent: Sendable, Equatable {
    case redDot
    case number(Int)
    case text(String)
}

// English: Describes a host-local badge anchor without changing the legacy absolute-center default.
// Español: Describe un anclaje local del badge sin cambiar el valor heredado de centro absoluto.
// 中文：描述宿主局部角标锚点，同时保持旧版绝对中心点默认行为。
public enum PTBadgeAnchor: Sendable, Equatable {
    case absolute
    case topLeading
    case topTrailing
    case bottomLeading
    case bottomTrailing
}

// MARK: - 配置

/// 角标的统一配置。
@MainActor
public struct PTBadgeConfiguration {
    public var font: UIFont = PTAppBaseConfig.share.tabBadgeFont
    public var bgColor: UIColor = .red
    public var textColor: UIColor = .white
    public var frame: CGRect = .zero
    /// 兼容历史行为：这是宿主坐标系中的绝对中心点，而不是相对位移。
    public var centerOffset: CGPoint = .zero
    /// 新布局使用宿主可视区锚点；absolute 保持旧版 centerOffset 语义。
    public var anchor: PTBadgeAnchor = .absolute
    // English: Offset an opt-in anchor without changing the legacy absolute center point.
    // Español: Desplaza un anclaje optativo sin cambiar el centro absoluto heredado.
    // 中文：在不改变旧版绝对中心点的前提下，微调可选锚点位置。
    public var offset: CGPoint = .zero
    public var maximumNumber: Int = 99
    /// 红点的默认半径；对数字和文本角标，只有显式赋值后才作为圆角覆盖值。
    public var radius: CGFloat {
        get { radiusOverride ?? 4.0 }
        set { radiusOverride = newValue }
    }
    public var borderColor: UIColor = PTAppBaseConfig.share.tabBadgeBorderColor
    public var borderWidth: CGFloat = PTAppBaseConfig.share.tabBadgeBorderHeight
    public var animType: PTBadgeAnimType = .none
    public var canDragToDelete: Bool = false
    public var longPressTime: TimeInterval = 0.5

    private var radiusOverride: CGFloat?

    public init() {
        radiusOverride = nil
    }

    /// 清除自定义圆角，恢复为根据角标实际高度自动计算。
    public mutating func useAutomaticCornerRadius() {
        radiusOverride = nil
    }

    var explicitRadius: CGFloat? {
        radiusOverride
    }
}

// MARK: - 内部状态

@MainActor
internal enum PTBadgeAssociatedKeys {
    static var viewState: UInt8 = 0
    static var itemState: UInt8 = 0
}

@MainActor
internal final class PTBadgeState {
    var configuration = PTBadgeConfiguration()
    var content: PTBadgeContent = .redDot
    var hasContent = false
    var isVisible = false
    var label: UILabel?
    var removeCallback: (() -> Void)?
    // English: Reuses the shared drag controller for overlay and inline badge renderers.
    // Español: Reutiliza el controlador de arrastre compartido para renderizadores superpuestos e integrados.
    // 中文：为覆盖层和内嵌角标渲染器复用统一的拖拽控制器。
    var interactionController: PTBadgeInteractionController?
    weak var hostView: UIView?
    var operationID: Int = 0
    // Presentation-only slot override; original content/configuration and drag ownership stay intact.
    var tabBarBadgeRegion: CGRect?
    var tabBarBadgeAllowsCompression = false
    var tabBarBadgeDirection: UIUserInterfaceLayoutDirection = .leftToRight
}

// MARK: - 统一内容和尺寸

@MainActor
public enum PTBadgeContentResolver {
    public static func content(style: PTBadgeStyle, value: Any) -> PTBadgeContent {
        switch style {
        case .redDot:
            return .redDot
        case .number:
            if let number = value as? Int {
                return .number(number)
            }
            if let number = value as? NSNumber {
                return .number(number.intValue)
            }
            if let string = value as? String {
                let trimmed = string.trimmingCharacters(in: .whitespacesAndNewlines)
                return .number(Int(trimmed) ?? 0)
            }
            return .number(0)
        case .new:
            return .text((value as? String) ?? "new")
        }
    }
}

@MainActor
internal enum PTBadgeMetrics {
    private static let defaultRedDotRadius: CGFloat = 4.0

    static func safeMaximum(_ value: Int) -> Int {
        max(1, value)
    }

    static func displayText(for content: PTBadgeContent, configuration: PTBadgeConfiguration) -> String? {
        switch content {
        case .redDot:
            return nil
        case .number(let value):
            guard value > 0 else { return nil }
            let maximum = safeMaximum(configuration.maximumNumber)
            return value > maximum ? "\(maximum)+" : "\(value)"
        case .text(let value):
            let text = value.trimmingCharacters(in: .whitespacesAndNewlines)
            return text.isEmpty ? nil : text
        }
    }

    static func accessibilityText(for content: PTBadgeContent, configuration: PTBadgeConfiguration) -> String? {
        switch content {
        case .number(let number): return number > 0 ? String(number) : nil
        default: return displayText(for: content, configuration: configuration)
        }
    }

    static func size(for content: PTBadgeContent, configuration: PTBadgeConfiguration) -> CGSize {
        switch content {
        case .redDot:
            let radius = redDotRadius(for: configuration)
            let diameter = radius * 2
            return CGSize(width: diameter, height: diameter)
        case .number, .text:
            guard let text = displayText(for: content, configuration: configuration) else {
                return .zero
            }
            let fontHeight = max(1, ceil(configuration.font.lineHeight) + 6)
            let textSize = (text as NSString).size(withAttributes: [.font: configuration.font])
            let width = max(ceil(textSize.width) + 8, fontHeight)
            return CGSize(width: width, height: fontHeight)
        }
    }

    struct SlotPresentation: Equatable {
        let frame: CGRect
        let content: PTBadgeContent
    }

    /// The slot is in media-host coordinates, and may extend outside the icon.
    /// Never overwrite the original content when falling back to a red dot.
    static func slotPresentation(content: PTBadgeContent, configuration: PTBadgeConfiguration,
                                 region: CGRect, preferredCenter: CGPoint,
                                 allowsCompression: Bool) -> SlotPresentation? {
        guard region.minX.isFinite, region.minY.isFinite,
              region.width.isFinite, region.height.isFinite,
              region.width > 0, region.height > 0 else { return nil }
        let originalSize = size(for: content, configuration: configuration)
        guard originalSize.width > 0, originalSize.height > 0 else { return nil }
        var effectiveContent = content
        var effectiveSize = originalSize
        if allowsCompression && (originalSize.width > region.width || originalSize.height > region.height) {
            effectiveContent = .redDot
            let diameter = min(size(for: .redDot, configuration: configuration).width,
                               region.width, region.height)
            effectiveSize = CGSize(width: diameter, height: diameter)
        }
        guard effectiveSize.width > 0, effectiveSize.height > 0 else { return nil }
        let centerX = effectiveSize.width <= region.width
            ? min(region.maxX - effectiveSize.width / 2, max(region.minX + effectiveSize.width / 2, preferredCenter.x))
            : region.midX
        let centerY = effectiveSize.height <= region.height
            ? min(region.maxY - effectiveSize.height / 2, max(region.minY + effectiveSize.height / 2, preferredCenter.y))
            : region.midY
        return SlotPresentation(frame: CGRect(x: centerX - effectiveSize.width / 2,
                                               y: centerY - effectiveSize.height / 2,
                                               width: effectiveSize.width, height: effectiveSize.height),
                                content: effectiveContent)
    }

    static func cornerRadius(for size: CGSize, configuration: PTBadgeConfiguration) -> CGFloat {
        let width = size.width.isFinite ? max(0, size.width) : 0
        let height = size.height.isFinite ? max(0, size.height) : 0
        let maximum = min(width, height) / 2

        guard let explicitRadius = configuration.explicitRadius,
              explicitRadius.isFinite else {
            return maximum
        }
        return min(max(0, explicitRadius), maximum)
    }

    private static func redDotRadius(for configuration: PTBadgeConfiguration) -> CGFloat {
        guard let explicitRadius = configuration.explicitRadius else {
            return defaultRedDotRadius
        }
        guard explicitRadius.isFinite else {
            return defaultRedDotRadius
        }
        return max(0, explicitRadius)
    }
}

// MARK: - 系统 Item 宿主解析

@MainActor
internal enum PTBadgeHostResolver {
    static func hostView(for item: UIBarButtonItem) -> UIView? {
        if let customView = item.customView {
            return customView
        }
        return privateView(for: item)
    }

    static func hostView(for item: UITabBarItem) -> UIView? {
        guard let bottomView = privateView(for: item) else {
            return nil
        }

        if let imageClass = NSClassFromString("UITabBarSwappableImageView") {
            return firstView(in: bottomView, matching: imageClass) ?? bottomView
        }
        return bottomView
    }

    private static func privateView(for object: NSObject) -> UIView? {
        let selector = NSSelectorFromString("_view")
        guard object.responds(to: selector) else {
            return nil
        }

        // 中文：私有宿主只作为兼容路径，并先确认 selector；Español: el host privado es solo compatibilidad y se valida antes.
        return object.perform(selector)?.takeUnretainedValue() as? UIView
    }

    private static func firstView(in root: UIView, matching targetClass: AnyClass) -> UIView? {
        var pending = root.subviews
        var nextIndex = 0
        while nextIndex < pending.count {
            let view = pending[nextIndex]
            nextIndex += 1
            if view.isKind(of: targetClass) {
                return view
            }
            pending.append(contentsOf: view.subviews)
        }
        return nil
    }
}

@MainActor
internal enum PTBadgeItemBridge {
    static func state(for item: NSObject) -> PTBadgeState {
        if let state = objc_getAssociatedObject(item, &PTBadgeAssociatedKeys.itemState) as? PTBadgeState {
            return state
        }

        let state = PTBadgeState()
        objc_setAssociatedObject(item, &PTBadgeAssociatedKeys.itemState, state, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        return state
    }

    static func apply(_ state: PTBadgeState, to host: UIView?) {
        if let previousHost = state.hostView, previousHost !== host {
            previousHost.badgeRemoveCallback = nil
            previousHost.clearBadge()
        }

        state.hostView = host
        guard let host else { return }

        host.badgeConfig = state.configuration
        updateRemoveCallback(state, on: host)

        if let label = state.label {
            host.badge = label
        }

        guard state.hasContent else { return }
        host.showBadge(state.content, animation: state.configuration.animType)
        if !state.isVisible {
            host.clearBadge()
        }
    }

    static func updateRemoveCallback(_ state: PTBadgeState, on host: UIView?) {
        host?.badgeRemoveCallback = { [weak state] in
            guard let state else { return }
            state.label = nil
            state.hasContent = false
            state.isVisible = false
            state.removeCallback?()
        }
    }

    static func nativeBadgeValue(for content: PTBadgeContent, configuration: PTBadgeConfiguration) -> String? {
        PTBadgeMetrics.displayText(for: content, configuration: configuration) ?? {
            if case .redDot = content {
                return "•"
            }
            return nil
        }()
    }
}

// MARK: - 协议

@MainActor
public protocol PTBadgeProtocol {
    var badge: UILabel? { get set }
    var badgeConfig: PTBadgeConfiguration { get set }

    func showBadge()
    func showBadge(style: PTBadgeStyle, value: Any, aniType: PTBadgeAnimType)
    func clearBadge()
}

@MainActor
public extension PTBadgeProtocol {
    /// 类型安全的角标入口；旧动态入口继续由具体类型兼容实现。
    func showBadge(_ content: PTBadgeContent, animation: PTBadgeAnimType = .none) {
        switch content {
        case .redDot:
            showBadge(style: .redDot, value: 0, aniType: animation)
        case .number(let value):
            showBadge(style: .number, value: value, aniType: animation)
        case .text(let value):
            showBadge(style: .new, value: value, aniType: animation)
        }
    }
}
