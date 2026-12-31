//
//  UIView+PTEX.swift
//  Diou
//
//  Created by ken lam on 2021/10/20.
//  Copyright © 2021 DO. All rights reserved.
//

#if canImport(UIKit) && (os(iOS) || os(tvOS))
import UIKit
import SnapKit
import WebKit
import Photos
import AVFoundation

@objc public enum Imagegradien:Int {
    case LeftToRight
    case TopToBottom
    case RightToLeft
    case BottomToTop
}

@MainActor public var GLOBAL_BORDER_TRACKERS: [BorderManager] = []
extension UIView: PTProtocolCompatible {}
public typealias LayoutSubviewsCallback = (_ view:UIView) -> Void

// English: Choose a rendering path based on whether UIKit draws content in the backing layer.
// Español: Elige la ruta de renderizado según si UIKit dibuja el contenido en la capa de respaldo.
// 中文：根据 UIKit 内容是否绘制在宿主 backing layer 上选择渲染路径。
private enum PTGradientBackgroundRenderingMode {
    case sublayer
    case backingBackground

    @MainActor
    static func forView(_ view: UIView) -> Self {
        // English: Buttons also own title and image content, so their gradient must stay in the backing background.
        // Español: Los botones también contienen título e imagen; su degradado debe permanecer en el fondo de respaldo.
        // 中文：按钮同样包含标题和图片内容，因此渐变必须绘制到 backing background 中。
        view is UILabel || view is UIImageView || view is UIButton ? .backingBackground : .sublayer
    }
}

// English: Rasterize only content-backed backgrounds so text and images stay above the gradient.
// Español: Rasteriza solo los fondos de vistas con contenido respaldado para mantener texto e imágenes encima.
// 中文：只将内容型 View 的背景栅格化，确保文字和图片始终绘制在渐变之上。
@MainActor
private enum PTGradientBackgroundRenderer {
    static func image(bounds: CGRect,
                      type: Imagegradien,
                      colors: [UIColor],
                      path: UIBezierPath,
                      traitCollection: UITraitCollection,
                      scale: CGFloat) -> UIImage? {
        guard bounds.width.isFinite,
              bounds.height.isFinite,
              bounds.width > 0,
              bounds.height > 0,
              !colors.isEmpty else { return nil }

        let size = bounds.size
        let format = UIGraphicsImageRendererFormat()
        format.scale = scale.isFinite && scale > 0 ? scale : 1
        format.opaque = false
        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        let resolvedColors = colors.map { $0.resolvedColor(with: traitCollection).cgColor }

        return renderer.image { rendererContext in
            let context = rendererContext.cgContext
            context.saveGState()
            context.addPath(path.cgPath)
            context.clip()

            if resolvedColors.count == 1 {
                context.setFillColor(resolvedColors[0])
                context.fill(CGRect(origin: .zero, size: size))
            } else if let gradient = CGGradient(colorsSpace: nil,
                                                 colors: resolvedColors as CFArray,
                                                 locations: nil) {
                let startPoint: CGPoint
                let endPoint: CGPoint
                switch type {
                case .LeftToRight:
                    startPoint = CGPoint(x: 0, y: size.height / 2)
                    endPoint = CGPoint(x: size.width, y: size.height / 2)
                case .TopToBottom:
                    startPoint = CGPoint(x: size.width / 2, y: 0)
                    endPoint = CGPoint(x: size.width / 2, y: size.height)
                case .RightToLeft:
                    startPoint = CGPoint(x: size.width, y: size.height / 2)
                    endPoint = CGPoint(x: 0, y: size.height / 2)
                case .BottomToTop:
                    startPoint = CGPoint(x: size.width / 2, y: size.height)
                    endPoint = CGPoint(x: size.width / 2, y: 0)
                }
                context.drawLinearGradient(gradient,
                                           start: startPoint,
                                           end: endPoint,
                                           options: [])
            }

            context.restoreGState()
        }
    }
}

// English: Keep one immutable gradient description for each UIButton control state.
// Español: Conserva una descripción inmutable del degradado para cada estado del UIButton.
// 中文：为 UIButton 的每个控件状态保存一份不可变的渐变描述。
@MainActor
struct PTButtonGradientStyle {
    let type: Imagegradien
    let colors: [UIColor]
    let radius: CGFloat
    let topLeft: CGFloat
    let topRight: CGFloat
    let bottomLeft: CGFloat
    let bottomRight: CGFloat
    let borderWidth: CGFloat
    let borderColor: UIColor
    let corner: UIRectCorner
    let capsule: Bool
}

// English: Associated state keeps UIButton rendering isolated from the public UIView API.
// Español: El estado asociado mantiene el renderizado de UIButton separado de la API pública de UIView.
// 中文：关联状态将 UIButton 渲染与 UIView 公共 API 隔离开来。
@MainActor
private final class PTButtonGradientStateStore: NSObject {
    var styles: [UInt: PTButtonGradientStyle] = [:]
    var renderedStates: Set<UInt> = []
    var originalBackgroundImages: [UInt: UIImage] = [:]
    var statesWithoutOriginalBackgroundImage: Set<UInt> = []
    var configurationHandlerInstalled = false
}

@MainActor
private final class PTCornerTrackerView: UIView {
    var cornerAction: ((CGRect) -> Void)?
    var gradientAction: ((CGRect) -> Void)?
    var buttonGradientAction: ((CGRect) -> Void)?
    var progressAction: ((CGRect) -> Void)?

    private var lastRenderedBounds: CGRect = .null
    private var traitChangeRegistration: (any UITraitChangeRegistration)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        backgroundColor = .clear
        isAccessibilityElement = false
        accessibilityElementsHidden = true

        // 中文：动态颜色变化时重新应用 Layer；Español: reaplica las capas cuando cambian los colores dinámicos.
        traitChangeRegistration = registerForTraitChanges([UITraitUserInterfaceStyle.self]) { [weak self] (_: PTCornerTrackerView, _: UITraitCollection) in
            self?.invalidateLayout()
        }
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
    }

    func invalidateLayout() {
        lastRenderedBounds = .null
        setNeedsLayout()
    }

    func applyCurrentLayout() {
        let currentBounds = CGRect(origin: .zero, size: bounds.size)
        guard currentBounds.width > 0, currentBounds.height > 0 else { return }
        guard currentBounds != lastRenderedBounds else { return }

        lastRenderedBounds = currentBounds
        gradientAction?(currentBounds)
        buttonGradientAction?(currentBounds)
        cornerAction?(currentBounds)
        progressAction?(currentBounds)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        applyCurrentLayout()
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        invalidateLayout()
    }
}

private struct PTCornerStyle {
    let radius: CGFloat
    let topLeft: CGFloat
    let topRight: CGFloat
    let bottomLeft: CGFloat
    let bottomRight: CGFloat
    let corner: UIRectCorner
    let capsule: Bool

    private func safeValue(_ value: CGFloat) -> CGFloat {
        value.isFinite ? max(0, value) : 0
    }

    private var baseRadius: CGFloat {
        safeValue(radius)
    }

    private func selectedRadius(_ value: CGFloat) -> CGFloat {
        let explicitRadius = safeValue(value)
        return explicitRadius > 0 ? explicitRadius : baseRadius
    }

    var unclampedRadii: (topLeft: CGFloat, topRight: CGFloat, bottomLeft: CGFloat, bottomRight: CGFloat) {
        if capsule {
            return (0, 0, 0, 0)
        }

        guard corner != .allCorners else {
            return (baseRadius, baseRadius, baseRadius, baseRadius)
        }

        return (
            corner.contains(.topLeft) ? selectedRadius(topLeft) : 0,
            corner.contains(.topRight) ? selectedRadius(topRight) : 0,
            corner.contains(.bottomLeft) ? selectedRadius(bottomLeft) : 0,
            corner.contains(.bottomRight) ? selectedRadius(bottomRight) : 0
        )
    }

    func radii(in bounds: CGRect) -> (topLeft: CGFloat, topRight: CGFloat, bottomLeft: CGFloat, bottomRight: CGFloat) {
        let width = max(0, bounds.width)
        let height = max(0, bounds.height)
        let maximumRadius = min(width, height) / 2

        if capsule {
            return (maximumRadius, maximumRadius, maximumRadius, maximumRadius)
        }

        let values = unclampedRadii
        return (
            min(values.topLeft, maximumRadius),
            min(values.topRight, maximumRadius),
            min(values.bottomLeft, maximumRadius),
            min(values.bottomRight, maximumRadius)
        )
    }

    func path(in bounds: CGRect) -> UIBezierPath {
        let values = radii(in: bounds)
        let minX = bounds.minX
        let minY = bounds.minY
        let maxX = bounds.maxX
        let maxY = bounds.maxY
        let path = UIBezierPath()

        path.move(to: CGPoint(x: minX + values.topLeft, y: minY))
        path.addLine(to: CGPoint(x: maxX - values.topRight, y: minY))
        if values.topRight > 0 {
            path.addArc(withCenter: CGPoint(x: maxX - values.topRight, y: minY + values.topRight),
                        radius: values.topRight,
                        startAngle: -.pi / 2,
                        endAngle: 0,
                        clockwise: true)
        }

        path.addLine(to: CGPoint(x: maxX, y: maxY - values.bottomRight))
        if values.bottomRight > 0 {
            path.addArc(withCenter: CGPoint(x: maxX - values.bottomRight, y: maxY - values.bottomRight),
                        radius: values.bottomRight,
                        startAngle: 0,
                        endAngle: .pi / 2,
                        clockwise: true)
        }

        path.addLine(to: CGPoint(x: minX + values.bottomLeft, y: maxY))
        if values.bottomLeft > 0 {
            path.addArc(withCenter: CGPoint(x: minX + values.bottomLeft, y: maxY - values.bottomLeft),
                        radius: values.bottomLeft,
                        startAngle: .pi / 2,
                        endAngle: .pi,
                        clockwise: true)
        }

        path.addLine(to: CGPoint(x: minX, y: minY + values.topLeft))
        if values.topLeft > 0 {
            path.addArc(withCenter: CGPoint(x: minX + values.topLeft, y: minY + values.topLeft),
                        radius: values.topLeft,
                        startAngle: .pi,
                        endAngle: -.pi / 2,
                        clockwise: true)
        }

        path.close()
        return path
    }

    var maskedCorners: CACornerMask {
        if capsule {
            return [.layerMinXMinYCorner, .layerMaxXMinYCorner, .layerMinXMaxYCorner, .layerMaxXMaxYCorner]
        }

        var result: CACornerMask = []
        if corner.contains(.topLeft) || corner == .allCorners { result.insert(.layerMinXMinYCorner) }
        if corner.contains(.topRight) || corner == .allCorners { result.insert(.layerMaxXMinYCorner) }
        if corner.contains(.bottomLeft) || corner == .allCorners { result.insert(.layerMinXMaxYCorner) }
        if corner.contains(.bottomRight) || corner == .allCorners { result.insert(.layerMaxXMaxYCorner) }
        return result
    }

    // English: Return a native radius only when every selected corner can share one value.
    // Español: Devuelve un radio nativo solo cuando todas las esquinas seleccionadas comparten el mismo valor.
    // 中文：只有所有选中圆角可以共用同一个半径时，才返回原生 Layer 半径。
    var nativeLayerRadius: CGFloat? {
        guard !capsule else { return nil }
        let values = unclampedRadii
        let selectedValues = [
            corner.contains(.topLeft) ? values.topLeft : nil,
            corner.contains(.topRight) ? values.topRight : nil,
            corner.contains(.bottomLeft) ? values.bottomLeft : nil,
            corner.contains(.bottomRight) ? values.bottomRight : nil
        ].compactMap { $0 }
        guard let firstValue = selectedValues.first,
              selectedValues.allSatisfy({ $0 == firstValue }) else {
            return nil
        }
        return firstValue
    }
}

// English: Keep the latest corner request so trait changes can re-render dynamic borders.
// Español: Conserva la última solicitud de esquinas para redibujar bordes dinámicos al cambiar el trait.
// 中文：保存最近一次圆角请求，trait 变化时重新渲染动态边框。
@MainActor
private final class PTCornerRenderState: NSObject {
    var style: PTCornerStyle
    var borderWidth: CGFloat
    var borderColor: UIColor
    var traitChangeRegistration: (any UITraitChangeRegistration)?

    init(style: PTCornerStyle, borderWidth: CGFloat, borderColor: UIColor) {
        self.style = style
        self.borderWidth = borderWidth
        self.borderColor = borderColor
    }
}

extension CALayer {
    func bringSublayerToFront(_ layer: CALayer) {
        layer.removeFromSuperlayer()
        self.addSublayer(layer)
    }
}

public extension PTPOP where Base:UIView {
    /// 快捷获取/设置 x 坐标
    @MainActor var jx_x: CGFloat{
        get {
            base.frame.origin.x
        } set {
            base.frame.origin.x = newValue
        }
    }
    
    /// 快捷获取/设置 y 坐标
    @MainActor var jx_y: CGFloat{
        get {
            base.frame.origin.y
        } set {
            base.frame.origin.y = newValue
        }
    }
    
    /// 快捷获取/设置 宽度
    @MainActor var jx_width: CGFloat{
        get {
            base.frame.size.width
        } set {
            base.frame.size.width = newValue
        }
    }
    
    /// 快捷获取/设置 高度
    @MainActor var jx_height: CGFloat{
        get {
            base.frame.size.height
        } set {
            base.frame.size.height = newValue
        }
    }
    
    /// 获取视图自身的中心点 (相对于自身 bounds)
    @MainActor var jx_viewCenter: CGPoint{
        get {
            CGPoint(x: jx_width * 0.5, y: jx_height * 0.5)
        }
    }
    
    /// 快捷获取/设置 centerX
    @MainActor var jx_centerX: CGFloat{
        get {
            jx_width * 0.5
        } set{
            base.center.x = newValue
        }
    }
    
    /// 快捷获取/设置 centerY
    @MainActor var jx_centerY: CGFloat{
        get {
            jx_height * 0.5
        } set{
            base.center.y = newValue
        }
    }
    
    /// 在父视图中的 Y 轴中心坐标
    @MainActor var inSuperViewCenterY: CGFloat{
        jx_y + jx_centerY
    }
    
    /// 快捷获取/设置 最大 X 值 (MaxX)
    @MainActor var maxX: CGFloat{
        get {
            jx_x + jx_width
        } set{
            jx_x = newValue - jx_width
        }
    }
    
    /// 快捷获取/设置 最大 Y 值 (MaxY)
    @MainActor var maxY: CGFloat{
        get{
            jx_y + jx_height
        }
        set{
            jx_y = newValue - jx_height
        }
    }
}

// MARK: - 核心路径生成器 (复用逻辑)
public extension UIView {
    /// English: Adds views in order while keeping existing array-based call sites compatible.
    /// Español: Añade vistas en orden y mantiene compatibles las llamadas heredadas basadas en arrays.
    /// 中文：按顺序添加子 View，同时兼容现有数组调用方式。
    @MainActor
    func addSubviews(_ views: UIView...) {
        views.forEach(addSubview)
    }

    /// English: Array/sequence adapter retained during the migration.
    /// Español: Adaptador de arrays/secuencias conservado durante la migración.
    /// 中文：迁移期间保留数组/序列适配器，避免现有调用点破坏。
    @MainActor
    func addSubviews<S: Sequence>(_ views: S) where S.Element: UIView {
        views.forEach(addSubview)
    }

    /// English: Adds gesture recognizers in order without a collection helper dependency.
    /// Español: Añade reconocedores de gestos en orden sin depender de un helper de colecciones.
    /// 中文：按顺序添加手势识别器，不依赖集合辅助库。
    @MainActor
    func addGestureRecognizers(_ gestures: [UIGestureRecognizer]) {
        gestures.forEach(addGestureRecognizer)
    }

    /// English: Removes every direct subview exactly once.
    /// Español: Elimina cada subvista directa exactamente una vez.
    /// 中文：一次性移除所有直接子 View。
    @MainActor
    func removeAllSubviews() {
        subviews.forEach { $0.removeFromSuperview() }
    }

    /// English: Removes all gesture recognizers currently attached to the view.
    /// Español: Elimina todos los reconocedores de gestos asociados actualmente a la vista.
    /// 中文：移除当前附加到 View 上的全部手势识别器。
    @MainActor
    func removeAllGestureRecognizers() {
        gestureRecognizers?.forEach(removeGestureRecognizer)
    }

    /// English: Finds the nearest view controller through the responder chain.
    /// Español: Busca el controlador más cercano mediante la cadena de responders.
    /// 中文：通过响应链查找最近的 UIViewController。
    @MainActor
    var parentViewController: UIViewController? {
        var responder: UIResponder? = self
        while let next = responder?.next {
            if let viewController = next as? UIViewController { return viewController }
            responder = next
        }
        return nil
    }

    /// English: Finds the first responder in this view hierarchy.
    /// Español: Busca el primer responder dentro de esta jerarquía de vistas.
    /// 中文：查找当前 View 层级中的第一响应者。
    @MainActor
    func firstResponder() -> UIResponder? {
        if isFirstResponder { return self }
        for subview in subviews {
            if let responder = subview.firstResponder() { return responder }
        }
        return nil
    }

    /// English: Reports the effective right-to-left layout direction.
    /// Español: Indica la dirección de diseño efectiva de derecha a izquierda.
    /// 中文：返回当前生效的从右到左布局方向。
    @MainActor
    var isRightToLeft: Bool {
        effectiveUserInterfaceLayoutDirection == .rightToLeft
    }

    
    // MARK: - 辅助获取/创建 Tracker 的私有方法
    private func getOrCreateTracker() -> PTCornerTrackerView {
        if let tracker = self.subviews.first(where: { $0 is PTCornerTrackerView }) as? PTCornerTrackerView {
            tracker.frame = CGRect(origin: .zero, size: bounds.size)
            return tracker
        }
        let newTracker = PTCornerTrackerView()
        newTracker.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        newTracker.frame = CGRect(origin: .zero, size: bounds.size)
        // 中文：监听器只负责布局，不参与交互；Español: el rastreador solo observa el diseño y no participa en la interacción.
        self.insertSubview(newTracker, at: 0)
        return newTracker
    }

    private func removeTrackerIfUnused() {
        guard let tracker = self.subviews.first(where: { $0 is PTCornerTrackerView }) as? PTCornerTrackerView else { return }
        guard tracker.cornerAction == nil,
              tracker.gradientAction == nil,
              tracker.buttonGradientAction == nil,
              tracker.progressAction == nil else { return }
        tracker.removeFromSuperview()
    }

    /// 私有辅助方法：生成支持独立圆角和胶囊形态的 UIBezierPath
    /// - Parameters:
    ///   - bounds: 视图的边界
    ///   - radius: 统一基础圆角
    ///   - topLeft: 独立的左上圆角
    ///   - topRight: 独立的右上圆角
    ///   - bottomLeft: 独立的左下圆角
    ///   - bottomRight: 独立的右下圆角
    ///   - corner: 需要应用圆角的位置
    ///   - capsule: 是否为胶囊形态
    /// - Returns: 计算好的贝塞尔路径
    private func pt_customCornerPath(bounds: CGRect,
                                     radius: CGFloat,
                                     topLeft: CGFloat,
                                     topRight: CGFloat,
                                     bottomLeft: CGFloat,
                                     bottomRight: CGFloat,
                                     corner: UIRectCorner,
                                     capsule: Bool) -> UIBezierPath {
        PTCornerStyle(radius: radius,
                      topLeft: topLeft,
                      topRight: topRight,
                      bottomLeft: bottomLeft,
                      bottomRight: bottomRight,
                      corner: corner,
                      capsule: capsule).path(in: bounds)
    }
    
    /// Applies rounded corners without requiring a prior Auto Layout pass.
    /// English: Fixed radii can be applied after view creation and before constraints; capsules and mixed radii update after the first valid layout.
    /// Español: el radio fijo puede aplicarse después de crear la vista y antes de añadir restricciones; las cápsulas y radios distintos se actualizan tras el primer diseño válido.
    /// 中文：固定半径可在创建 View 后、添加约束前调用；胶囊和不同半径会在首次有效布局后自动更新。
    @objc func viewCorner(radius:CGFloat = 0,
                          borderWidth:CGFloat = 0,
                          borderColor:UIColor = UIColor.clear,
                          capsule:Bool = false) {
        self.viewCornerRectCorner(radius: radius,borderWidth: borderWidth,borderColor: borderColor,corner: .allCorners,capsule: capsule)
    }

    /// Applies uniform or per-corner rounding and remains safe for reusable cells.
    /// English: Call during cell initialization or configuration; data-dependent styles must be overwritten for every configuration, and `removeViewCorner()` should be used when needed.
    /// Español: puede llamarse durante la inicialización o configuración de la celda; los estilos dependientes de datos deben sobrescribirse en cada configuración y limpiarse cuando sea necesario.
    /// 中文：可在 Cell 初始化或配置阶段调用；数据相关样式必须每次配置都覆盖，必要时调用 `removeViewCorner()`。
    @objc func viewCornerRectCorner(radius: CGFloat = 5, topLeft: CGFloat = 0, topRight: CGFloat = 0, bottomLeft: CGFloat = 0, bottomRight: CGFloat = 0, borderWidth: CGFloat = 0, borderColor: UIColor = UIColor.clear, corner: UIRectCorner = .allCorners, capsule: Bool = false) {
        let style = PTCornerStyle(radius: radius,
                                  topLeft: topLeft,
                                  topRight: topRight,
                                  bottomLeft: bottomLeft,
                                  bottomRight: bottomRight,
                                  corner: corner,
                                  capsule: capsule)
        let safeBorderWidth = borderWidth.isFinite ? max(0, borderWidth) : 0
        unregisterCornerTraitChanges()
        let state = PTCornerRenderState(style: style,
                                        borderWidth: safeBorderWidth,
                                        borderColor: borderColor)
        ptCornerRenderState = state

        if safeBorderWidth > 0 {
            state.traitChangeRegistration = registerForTraitChanges([UITraitUserInterfaceStyle.self]) { [weak self] (_: UIView, _: UITraitCollection) in
                guard let self, let state = self.ptCornerRenderState else { return }
                if #available(iOS 26.0, *) {
                    self.applyViewCorner(style: state.style,
                                         borderWidth: state.borderWidth,
                                         borderColor: state.borderColor,
                                         bounds: self.bounds,
                                         disablesActions: true)
                } else if state.style.nativeLayerRadius != nil {
                    self.applyViewCorner(style: state.style,
                                         borderWidth: state.borderWidth,
                                         borderColor: state.borderColor,
                                         bounds: self.bounds,
                                         disablesActions: true)
                } else if let tracker = self.cornerTracker() {
                    tracker.invalidateLayout()
                    tracker.applyCurrentLayout()
                }
            }
        }

        let canApplyWithoutBounds: Bool
        if #available(iOS 26.0, *) {
            canApplyWithoutBounds = true
        } else {
            canApplyWithoutBounds = style.nativeLayerRadius != nil
        }

        if canApplyWithoutBounds {
            if let tracker = cornerTracker() {
                tracker.cornerAction = nil
                tracker.invalidateLayout()
            }
            applyViewCorner(style: style,
                            borderWidth: safeBorderWidth,
                            borderColor: borderColor,
                            bounds: bounds)
            removeTrackerIfUnused()
            return
        }

        let tracker = getOrCreateTracker()
        tracker.cornerAction = { [weak self] currentBounds in
            guard let self else { return }
            self.applyViewCorner(style: style,
                                 borderWidth: safeBorderWidth,
                                 borderColor: borderColor,
                                 bounds: currentBounds,
                                 disablesActions: true)
        }
        tracker.invalidateLayout()
        tracker.applyCurrentLayout()
    }

    private func applyViewCorner(style: PTCornerStyle,
                                 borderWidth: CGFloat,
                                 borderColor: UIColor,
                                 bounds: CGRect,
                                 disablesActions: Bool = false) {
        if disablesActions {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
        }
        defer {
            if disablesActions {
                CATransaction.commit()
            }
        }

        let renderBounds = CGRect(origin: .zero, size: bounds.size)
        let resolvedBorderColor = borderColor.resolvedColor(with: traitCollection).cgColor
        let safeBorderWidth = borderWidth.isFinite ? max(0, borderWidth) : 0

        if #available(iOS 26.0, *) {
            if style.capsule {
                corner26(capsule: true)
            } else {
                let values = style.unclampedRadii
                let topLeft = style.corner.contains(.topLeft) || style.corner == .allCorners ? UICornerRadius(floatLiteral: values.topLeft) : nil
                let topRight = style.corner.contains(.topRight) || style.corner == .allCorners ? UICornerRadius(floatLiteral: values.topRight) : nil
                let bottomLeft = style.corner.contains(.bottomLeft) || style.corner == .allCorners ? UICornerRadius(floatLiteral: values.bottomLeft) : nil
                let bottomRight = style.corner.contains(.bottomRight) || style.corner == .allCorners ? UICornerRadius(floatLiteral: values.bottomRight) : nil
                corner26(tL: topLeft, tR: topRight, bL: bottomLeft, bR: bottomRight)
            }
            layer.mask = nil
            removeCustomCornerBorderLayer()
            layer.masksToBounds = true
            layer.borderWidth = safeBorderWidth
            layer.borderColor = resolvedBorderColor
            return
        }

        if let nativeRadius = style.nativeLayerRadius {
            layer.mask = nil
            removeCustomCornerBorderLayer()
            layer.masksToBounds = true
            layer.cornerRadius = nativeRadius
            layer.maskedCorners = style.maskedCorners
            layer.borderWidth = safeBorderWidth
            layer.borderColor = resolvedBorderColor
            return
        }

        guard renderBounds.width > 0, renderBounds.height > 0 else { return }

        layer.masksToBounds = true
        layer.borderColor = resolvedBorderColor
        layer.cornerRadius = 0
        layer.maskedCorners = []
        layer.borderWidth = 0

        let maskLayer: CAShapeLayer
        if let existing = layer.mask as? CAShapeLayer, existing.name == "PTCornerMaskLayer" {
            maskLayer = existing
        } else {
            maskLayer = CAShapeLayer()
            maskLayer.name = "PTCornerMaskLayer"
            layer.mask = maskLayer
        }
        maskLayer.frame = renderBounds
        maskLayer.path = style.path(in: renderBounds).cgPath

        guard safeBorderWidth > 0 else {
            removeCustomCornerBorderLayer()
            return
        }

        let halfBorder = min(safeBorderWidth / 2, min(renderBounds.width, renderBounds.height) / 2)
        let borderBounds = renderBounds.insetBy(dx: halfBorder, dy: halfBorder)
        let borderStyle = PTCornerStyle(radius: style.radius - halfBorder,
                                         topLeft: style.topLeft - halfBorder,
                                         topRight: style.topRight - halfBorder,
                                         bottomLeft: style.bottomLeft - halfBorder,
                                         bottomRight: style.bottomRight - halfBorder,
                                         corner: style.corner,
                                         capsule: style.capsule)
        let borderLayer = customCornerBorderLayer()
        borderLayer.frame = renderBounds
        borderLayer.path = borderStyle.path(in: borderBounds).cgPath
        borderLayer.fillColor = UIColor.clear.cgColor
        borderLayer.strokeColor = resolvedBorderColor
        borderLayer.lineWidth = safeBorderWidth
    }

    // English: Find the shared tracker without creating one during cleanup or fast-path rendering.
    // Español: Busca el rastreador compartido sin crearlo durante la limpieza o la ruta rápida.
    // 中文：查找共享 Tracker，清理或快速渲染时不额外创建 Tracker。
    private func cornerTracker() -> PTCornerTrackerView? {
        subviews.first { $0 is PTCornerTrackerView } as? PTCornerTrackerView
    }

    // English: Unregister the previous trait callback before a reusable view receives a new style.
    // Español: Anula la devolución anterior del trait antes de aplicar un nuevo estilo a una vista reutilizable.
    // 中文：复用 View 接收新样式前，注销上一次注册的 trait 回调。
    private func unregisterCornerTraitChanges() {
        guard let registration = ptCornerRenderState?.traitChangeRegistration else { return }
        unregisterForTraitChanges(registration)
    }

    private func customCornerBorderLayer() -> CAShapeLayer {
        if let layer = layer.sublayers?.first(where: { $0.name == "PTCustomBorderLayer" }) as? CAShapeLayer {
            return layer
        }
        let layer = CAShapeLayer()
        layer.name = "PTCustomBorderLayer"
        self.layer.addSublayer(layer)
        return layer
    }

    private func removeCustomCornerBorderLayer() {
        layer.sublayers?.filter { $0.name == "PTCustomBorderLayer" }.forEach { $0.removeFromSuperlayer() }
    }

    /// Removes the rounded-corner and border state without touching unrelated layers.
    /// English: Call this in reusable-cell configuration when the new model has no corner style.
    /// Español: Llámalo al configurar una celda reutilizable cuando el nuevo modelo no tenga estilo de esquinas.
    /// 中文：复用 Cell 配置为无圆角样式时调用此方法，清理圆角和边框状态，不影响其他 Layer。
    @objc func removeViewCorner() {
        unregisterCornerTraitChanges()
        ptCornerRenderState = nil
        if let tracker = cornerTracker() {
            tracker.cornerAction = nil
            tracker.invalidateLayout()
        }
        layer.mask = nil
        layer.cornerRadius = 0
        layer.maskedCorners = [.layerMaxXMaxYCorner, .layerMaxXMinYCorner, .layerMinXMaxYCorner, .layerMinXMinYCorner]
        layer.masksToBounds = false
        layer.borderWidth = 0
        layer.borderColor = UIColor.clear.cgColor
        removeCustomCornerBorderLayer()
        if #available(iOS 26.0, *) {
            cornerConfiguration = .corners(topLeftRadius: nil, topRightRadius: nil, bottomLeftRadius: nil, bottomRightRadius: nil)
        }
        removeTrackerIfUnused()
    }

    @available(iOS 26.0, *)
    func corner26(tL:UICornerRadius? = nil,
                  tR:UICornerRadius? = nil,
                  bL:UICornerRadius? = nil,
                  bR:UICornerRadius? = nil,
                  capsule:Bool = false) {
        if capsule {
            self.cornerConfiguration = .capsule()
        } else {
            let values = [tL, tR, bL, bR]
            if let first = values.first ?? nil,
               values.dropFirst().allSatisfy({ $0 == first }) {
                self.cornerConfiguration = .uniformCorners(radius: first)
            } else {
                self.cornerConfiguration = .corners(topLeftRadius: tL, topRightRadius: tR, bottomLeftRadius: bL, bottomRightRadius: bR)
            }
        }
    }

    //MARK: View的背景渐变
    //MARK: View的背景渐变 (优化版)
    func backgroundGradient(type: Imagegradien,
                            colors: [UIColor],
                            radius: CGFloat = 0,
                            topLeft: CGFloat = 0,
                            topRight: CGFloat = 0,
                            bottomLeft: CGFloat = 0,
                            bottomRight: CGFloat = 0,
                            borderWidth: CGFloat = 0,
                            borderColor: UIColor = UIColor.clear,
                            corner: UIRectCorner = .allCorners,
                            capsule: Bool = false) {
        self.superGradient(bgType: type,
                           bgColors: colors,
                           borderType: .LeftToRight, // 纯色边框什么方向都一样
                           borderColors: [borderColor, borderColor],
                           borderWidth: borderWidth,
                           radius: radius,
                           topLeft: topLeft,
                           topRight: topRight,
                           bottomLeft: bottomLeft,
                           bottomRight: bottomRight,
                           corner: corner,
                           capsule: capsule)
    }
    
    //MARK: border的背景渐变
    ///border的背景渐变
    func borderGradient(type: Imagegradien,
                        colors: [UIColor],
                        radius: CGFloat = 0,
                        topLeft: CGFloat = 0,
                        topRight: CGFloat = 0,
                        bottomLeft: CGFloat = 0,
                        bottomRight: CGFloat = 0,
                        borderWidth: CGFloat = 1,
                        corner: UIRectCorner = .allCorners,
                        capsule: Bool = false) {
        self.superGradient(bgType: nil,
                           bgColors: nil,
                           borderType: type,
                           borderColors: colors,
                           borderWidth: borderWidth,
                           radius: radius,
                           topLeft: topLeft,
                           topRight: topRight,
                           bottomLeft: bottomLeft,
                           bottomRight: bottomRight,
                           corner: corner,
                           capsule: capsule)
    }
    
    // MARK: - 全能混合渐变 (同时支持背景渐变 + 边框渐变)
    /// - Parameters:
    ///   - bgType: 背景渐变方向 (传 nil 表示不需要背景渐变)
    ///   - bgColors: 背景渐变颜色数组
    ///   - borderType: 边框渐变方向 (传 nil 表示不需要边框渐变)
    ///   - borderColors: 边框渐变颜色数组
    // MARK: - 全能混合渐变 (终极合并版)
    func superGradient(bgType: Imagegradien? = nil,
                       bgColors: [UIColor]? = nil,
                       borderType: Imagegradien? = nil,
                       borderColors: [UIColor]? = nil,
                       borderWidth: CGFloat = 1,
                       radius: CGFloat = 0,
                       topLeft: CGFloat = 0,
                       topRight: CGFloat = 0,
                       bottomLeft: CGFloat = 0,
                       bottomRight: CGFloat = 0,
                       corner: UIRectCorner = .allCorners,
                       capsule: Bool = false) {
        let hasBackgroundGradient = bgType != nil && !(bgColors?.isEmpty ?? true)
        let hasBorderGradient = borderType != nil
            && !(borderColors?.isEmpty ?? true)
            && borderWidth.isFinite
            && borderWidth > 0

        if (hasBackgroundGradient || hasBorderGradient) && !ptGradientBackgroundColorCaptured {
            ptGradientOriginalBackgroundColor = backgroundColor
            ptGradientBackgroundColorCaptured = true
        }

        let tracker = getOrCreateTracker()
        guard hasBackgroundGradient || hasBorderGradient else {
            layer.sublayers?
                .filter { $0.name == "PTSuperBg" || $0.name == "PTSuperBorder" }
                .forEach { $0.removeFromSuperlayer() }
            if ptGradientBackgroundColorCaptured {
                backgroundColor = ptGradientOriginalBackgroundColor
            }
            ptGradientOriginalBackgroundColor = nil
            ptGradientBackgroundColorCaptured = false
            tracker.gradientAction = nil
            tracker.invalidateLayout()
            removeTrackerIfUnused()
            return
        }

        tracker.gradientAction = { [weak self] currentBounds in
            guard let self, currentBounds.width > 0, currentBounds.height > 0 else { return }

            let renderingMode = PTGradientBackgroundRenderingMode.forView(self)

            let bgPath = self.pt_customCornerPath(bounds: currentBounds,
                                                  radius: radius,
                                                  topLeft: topLeft,
                                                  topRight: topRight,
                                                  bottomLeft: bottomLeft,
                                                  bottomRight: bottomRight,
                                                  corner: corner,
                                                  capsule: capsule)

            if hasBackgroundGradient, let bgType, let bgColors {
                switch renderingMode {
                case .sublayer:
                    let bgLayer = self.gradientLayer(named: "PTSuperBg", insertAt: 0)
                    bgLayer.frame = currentBounds
                    bgLayer.colors = bgColors.map(\.cgColor)
                    self.applyGradientType(bgLayer, type: bgType)
                    let mask = self.gradientMaskLayer(for: bgLayer, named: "PTSuperBgMask")
                    mask.frame = currentBounds
                    mask.path = bgPath.cgPath
                    mask.fillColor = UIColor.white.cgColor
                    bgLayer.mask = mask
                    self.backgroundColor = .clear
                case .backingBackground:
                    // English: Remove legacy sublayers before applying the true backing background.
                    // Español: Elimina las subcapas heredadas antes de aplicar el fondo de respaldo real.
                    // 中文：设置真正的 backing background 前先清理旧的背景子 Layer。
                    self.removeGradientBackgroundLayer()
                    let patternImage = PTGradientBackgroundRenderer.image(
                        bounds: currentBounds,
                        type: bgType,
                        colors: bgColors,
                        path: bgPath,
                        traitCollection: self.traitCollection,
                        scale: self.window?.screen.scale ?? PTSceneContext.activeWindow()?.screen.scale ?? 1
                    )
                    if let patternImage {
                        self.backgroundColor = UIColor(patternImage: patternImage)
                    } else {
                        self.backgroundColor = self.ptGradientOriginalBackgroundColor
                    }
                }
            } else {
                self.removeGradientBackgroundLayer()
                self.backgroundColor = self.ptGradientOriginalBackgroundColor
            }

            let borderLayer = self.gradientLayer(
                named: "PTSuperBorder",
                insertAt: renderingMode == .sublayer && hasBackgroundGradient ? 1 : 0
            )
            if hasBorderGradient, let borderType, let borderColors {
                let safeBorderWidth = max(0, borderWidth)
                let halfBorder = min(safeBorderWidth / 2, min(currentBounds.width, currentBounds.height) / 2)
                let insetBounds = currentBounds.insetBy(dx: halfBorder, dy: halfBorder)
                let borderPath = self.pt_customCornerPath(bounds: insetBounds,
                                                          radius: radius - halfBorder,
                                                          topLeft: topLeft - halfBorder,
                                                          topRight: topRight - halfBorder,
                                                          bottomLeft: bottomLeft - halfBorder,
                                                          bottomRight: bottomRight - halfBorder,
                                                          corner: corner,
                                                          capsule: capsule)

                borderLayer.frame = currentBounds
                borderLayer.colors = borderColors.map(\.cgColor)
                self.applyGradientType(borderLayer, type: borderType)
                let mask = self.gradientMaskLayer(for: borderLayer, named: "PTSuperBorderMask")
                mask.frame = currentBounds
                mask.path = borderPath.cgPath
                mask.fillColor = UIColor.clear.cgColor
                mask.strokeColor = UIColor.black.cgColor
                mask.lineWidth = safeBorderWidth
                borderLayer.mask = mask
            } else {
                borderLayer.removeFromSuperlayer()
            }

            if !hasBackgroundGradient && self.ptGradientBackgroundColorCaptured {
                self.backgroundColor = self.ptGradientOriginalBackgroundColor
            }
        }
        tracker.invalidateLayout()
        tracker.applyCurrentLayout()
    }

    // English: Remove only the background gradient layer and keep border layers untouched.
    // Español: Elimina solo la capa de fondo y conserva intactas las capas de borde.
    // 中文：只移除背景渐变 Layer，保留边框渐变 Layer。
    private func removeGradientBackgroundLayer() {
        layer.sublayers?
            .filter { $0.name == "PTSuperBg" }
            .forEach { $0.removeFromSuperlayer() }
    }

    private func gradientLayer(named name: String, insertAt index: Int) -> CAGradientLayer {
        if let existing = layer.sublayers?.first(where: { $0.name == name }) as? CAGradientLayer {
            return existing
        }
        let newLayer = CAGradientLayer()
        newLayer.name = name
        layer.insertSublayer(newLayer, at: UInt32(max(0, index)))
        return newLayer
    }

    private func gradientMaskLayer(for gradientLayer: CAGradientLayer, named name: String) -> CAShapeLayer {
        if let existing = gradientLayer.mask as? CAShapeLayer, existing.name == name {
            return existing
        }
        let newMask = CAShapeLayer()
        newMask.name = name
        gradientLayer.mask = newMask
        return newMask
    }

    private func applyGradientType(_ layer: CAGradientLayer, type: Imagegradien) {
        switch type {
        case .LeftToRight: layer.startPoint = CGPoint(x: 0, y: 0); layer.endPoint = CGPoint(x: 1, y: 0)
        case .TopToBottom: layer.startPoint = CGPoint(x: 0, y: 0); layer.endPoint = CGPoint(x: 0, y: 1)
        case .RightToLeft: layer.startPoint = CGPoint(x: 1, y: 0); layer.endPoint = CGPoint(x: 0, y: 0)
        case .BottomToTop: layer.startPoint = CGPoint(x: 0, y: 1); layer.endPoint = CGPoint(x: 0, y: 0)
        }
    }

    private var viewShapeLayer:CAShapeLayer? {
        set{
            objc_setAssociatedObject(self, &AssociatedKeys.layoutShapeLayerCallback, newValue, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        } get {
            let obj =  objc_getAssociatedObject(self, &AssociatedKeys.layoutShapeLayerCallback)
            guard let haveShape = obj as? CAShapeLayer else {
                return nil
            }
            return haveShape
        }
    }
    
    private var viewShapeLayerProgressLabel:UILabel? {
        set{
            objc_setAssociatedObject(self, &AssociatedKeys.layoutShapeLayerProgressLabelCallback, newValue, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        } get {
            let obj =  objc_getAssociatedObject(self, &AssociatedKeys.layoutShapeLayerProgressLabelCallback)
            guard let progressLabel = obj as? UILabel else {
                return nil
            }
            return progressLabel
        }
    }
    
    /// 为视图添加并更新进度条遮罩
    /// - Parameters:
    ///   - value: 进度值 (0.0 到 1.0)
    ///   - borderWidth: 边框宽度
    ///   - borderColor: 边框颜色
    ///   - showValueLabel: 是否显示百分比文字
    ///   - uniCount: 小数点保留位数
    func layerProgress(value: CGFloat,
                       radius: CGFloat = 0,
                       topLeft: CGFloat = 0,
                       topRight: CGFloat = 0,
                       bottomLeft: CGFloat = 0,
                       bottomRight: CGFloat = 0,
                       corner: UIRectCorner = .allCorners,
                       capsule: Bool = false,
                       borderWidth: CGFloat = 1,
                       borderColor: UIColor = .systemRed,
                       showValueLabel: Bool = true,
                       valueLabelFont: UIFont = .systemFont(ofSize: 16, weight: .bold),
                       valueLabelColor: UIColor = .white,
                       uniCount: Int = 0) {
        let safeValue = value.isFinite ? min(max(value, 0), 1) : 0
        let safeBorderWidth = borderWidth.isFinite ? max(0, borderWidth) : 0
        ptProgressCleanupTask?.cancel()
        ptProgressCleanupTask = nil
        let progressGeneration = UUID()
        ptProgressGeneration = progressGeneration

        let shape: CAShapeLayer
        if let existing = viewShapeLayer {
            shape = existing
        } else {
            shape = CAShapeLayer()
            shape.name = "PTProgressLayer"
            shape.fillColor = UIColor.clear.cgColor
            shape.lineCap = .round
            layer.addSublayer(shape)
            viewShapeLayer = shape
        }
        shape.strokeColor = borderColor.cgColor
        shape.lineWidth = safeBorderWidth
        shape.opacity = 1
        shape.removeAllAnimations()

        if showValueLabel {
            let label: UILabel
            if let existing = viewShapeLayerProgressLabel {
                label = existing
            } else {
                label = UILabel()
                addSubview(label)
                label.snp.makeConstraints { $0.center.equalToSuperview() }
                viewShapeLayerProgressLabel = label
            }
            label.font = valueLabelFont
            label.textColor = valueLabelColor
            label.textAlignment = .center
            label.alpha = 1
            label.text = String(format: "%.\(uniCount)f%%", 100 * safeValue)
        } else {
            viewShapeLayerProgressLabel?.removeFromSuperview()
            viewShapeLayerProgressLabel = nil
        }

        let tracker = getOrCreateTracker()
        tracker.progressAction = { [weak self] currentBounds in
            guard let self, let shape = self.viewShapeLayer,
                  currentBounds.width > 0, currentBounds.height > 0 else { return }

            let halfBorder = min(safeBorderWidth / 2, min(currentBounds.width, currentBounds.height) / 2)
            let insetBounds = currentBounds.insetBy(dx: halfBorder, dy: halfBorder)
            let path = self.pt_customCornerPath(bounds: insetBounds,
                                                radius: radius - halfBorder,
                                                topLeft: topLeft - halfBorder,
                                                topRight: topRight - halfBorder,
                                                bottomLeft: bottomLeft - halfBorder,
                                                bottomRight: bottomRight - halfBorder,
                                                corner: corner,
                                                capsule: capsule)
            shape.path = path.cgPath
            self.layer.bringSublayerToFront(shape)
        }
        tracker.invalidateLayout()
        tracker.applyCurrentLayout()
        shape.strokeEnd = safeValue

        if safeValue >= 0.999 {
            ptProgressCleanupTask = Task { @MainActor [weak self] in
                do {
                    try await Task.sleep(nanoseconds: 200_000_000)
                } catch {
                    return
                }
                guard let self,
                      self.ptProgressGeneration == progressGeneration,
                      let shape = self.viewShapeLayer else { return }
                UIView.animate(withDuration: 0.3, animations: {
                    shape.opacity = 0
                    self.viewShapeLayerProgressLabel?.alpha = 0
                }) { [weak self] _ in
                    guard let self, self.ptProgressGeneration == progressGeneration else { return }
                    self.clearProgressLayer()
                }
            }
        }
    }
    
    func clearProgressLayer() {
        ptProgressCleanupTask?.cancel()
        ptProgressCleanupTask = nil
        ptProgressGeneration = nil
        viewShapeLayer?.removeFromSuperlayer()
        viewShapeLayer = nil

        viewShapeLayerProgressLabel?.removeFromSuperview()
        viewShapeLayerProgressLabel = nil
        
        // 中文：移除进度条监听，避免清理后尺寸变化再次访问已释放的 Layer。
        if let tracker = self.subviews.first(where: { $0 is PTCornerTrackerView }) as? PTCornerTrackerView {
            tracker.progressAction = nil
            tracker.invalidateLayout()
        }
        removeTrackerIfUnused()
    }
    
    var screenshot: UIImage? {
        let size = layer.frame.size
        guard size != .zero else { return nil }
        return UIGraphicsImageRenderer(size: layer.frame.size).image { context in
            layer.render(in: context.cgContext)
        }
    }
}

public extension UIView {
              
    /// 判断当前系统语言布局是否为从右到左 (RTL, 例如阿拉伯语)
    static func isRTL() -> Bool {
        UIView.userInterfaceLayoutDirection(for: UIView.appearance().semanticContentAttribute) == .rightToLeft
    }
    
    @MainActor
    private struct AssociatedKeys {
        static var layoutSubviewsCallback: UInt8 = 0
        static var layoutShapeLayerCallback: UInt8 = 0
        static var layoutShapeLayerProgressLabelCallback: UInt8 = 0
        static var gradientOriginalBackgroundColor: UInt8 = 0
        static var gradientBackgroundColorCaptured: UInt8 = 0
        static var progressCleanupTask: UInt8 = 0
        static var progressGeneration: UInt8 = 0
        static var viewCapturing: UInt8 = 0
        static var borderTracker: UInt8 = 0 // 新增用于绑定 Tracker
        static var cornerRenderState: UInt8 = 0
        static var buttonGradientStateStore: UInt8 = 0
    }

    @MainActor
    private struct PTImageLoadKeys {
        static var ptLoadTask: UInt8 = 0
        static var ptLoadUUID: UInt8 = 0
    }

    @MainActor
    private var ptButtonGradientStateStore: PTButtonGradientStateStore? {
        get {
            objc_getAssociatedObject(self, &AssociatedKeys.buttonGradientStateStore) as? PTButtonGradientStateStore
        }
        set {
            objc_setAssociatedObject(self,
                                     &AssociatedKeys.buttonGradientStateStore,
                                     newValue,
                                     .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        }
    }

    // English: Configure a state-specific gradient without exposing the internal renderer.
    // Español: Configura un degradado por estado sin exponer el renderizador interno.
    // 中文：配置指定状态的渐变，同时不暴露内部渲染器。
    @MainActor
    internal func pt_setButtonGradientStyle(_ style: PTButtonGradientStyle?, for state: UIControl.State) {
        guard let button = self as? UIButton else { return }

        let store = ptButtonGradientStateStore ?? {
            let newStore = PTButtonGradientStateStore()
            ptButtonGradientStateStore = newStore
            return newStore
        }()
        let rawState = state.rawValue

        if let style, !style.colors.isEmpty {
            if !store.styles.keys.contains(rawState) {
                if let image = button.backgroundImage(for: state) {
                    store.originalBackgroundImages[rawState] = image
                } else {
                    store.statesWithoutOriginalBackgroundImage.insert(rawState)
                }
            }
            store.styles[rawState] = style
        } else {
            store.styles.removeValue(forKey: rawState)
            store.renderedStates.remove(rawState)
            if let originalImage = store.originalBackgroundImages.removeValue(forKey: rawState) {
                button.setBackgroundImage(originalImage, for: state)
            } else if store.statesWithoutOriginalBackgroundImage.remove(rawState) != nil {
                button.setBackgroundImage(nil, for: state)
            }
        }

        let tracker = getOrCreateTracker()
        if store.styles.isEmpty {
            tracker.buttonGradientAction = nil
            tracker.invalidateLayout()
            removeTrackerIfUnused()
        } else {
            tracker.buttonGradientAction = { [weak self] currentBounds in
                self?.pt_renderButtonGradientStates(in: currentBounds)
            }
            tracker.invalidateLayout()
            tracker.applyCurrentLayout()
        }

        if button.configuration != nil {
            pt_installButtonGradientConfigurationHandlerIfNeeded(for: button, store: store)
            button.setNeedsUpdateConfiguration()
            button.pt_applyButtonGradientConfiguration()
        }
    }

    // English: Re-render every configured state when bounds or traits change.
    // Español: Vuelve a renderizar cada estado configurado cuando cambian los límites o los traits.
    // 中文：当 bounds 或 trait 变化时重新渲染所有已配置状态。
    @MainActor
    private func pt_renderButtonGradientStates(in bounds: CGRect) {
        guard let button = self as? UIButton,
              bounds.width > 0,
              bounds.height > 0,
              let store = ptButtonGradientStateStore else { return }

        for rawState in store.renderedStates.subtracting(store.styles.keys) {
            button.setBackgroundImage(nil, for: UIControl.State(rawValue: rawState))
        }

        for (rawState, style) in store.styles {
            let image = pt_makeButtonGradientImage(style: style, bounds: bounds)
            button.setBackgroundImage(image, for: UIControl.State(rawValue: rawState))
        }
        store.renderedStates = Set(store.styles.keys)

        if button.configuration != nil {
            pt_installButtonGradientConfigurationHandlerIfNeeded(for: button, store: store)
            button.pt_applyButtonGradientConfiguration()
        }
    }

    // English: Render through the existing UIView gradient path so corner and border behavior stays identical.
    // Español: Renderiza mediante la ruta existente de UIView para mantener idénticos los bordes y las esquinas.
    // 中文：复用现有 UIView 渐变路径，确保圆角和边框行为保持一致。
    @MainActor
    private func pt_makeButtonGradientImage(style: PTButtonGradientStyle, bounds: CGRect) -> UIImage? {
        let rendererView = UIView(frame: CGRect(origin: .zero, size: bounds.size))
        rendererView.overrideUserInterfaceStyle = traitCollection.userInterfaceStyle
        rendererView.backgroundGradient(type: style.type,
                                         colors: style.colors,
                                         radius: style.radius,
                                         topLeft: style.topLeft,
                                         topRight: style.topRight,
                                         bottomLeft: style.bottomLeft,
                                         bottomRight: style.bottomRight,
                                         borderWidth: style.borderWidth,
                                         borderColor: style.borderColor,
                                         corner: style.corner,
                                         capsule: style.capsule)
        rendererView.layoutIfNeeded()
        return rendererView.screenshot
    }

    // English: Preserve an existing configuration update handler and append the gradient state update.
    // Español: Conserva el handler de configuración existente y añade la actualización del degradado por estado.
    // 中文：保留已有 configuration 更新回调，再追加状态渐变更新。
    @MainActor
    private func pt_installButtonGradientConfigurationHandlerIfNeeded(for button: UIButton,
                                                                       store: PTButtonGradientStateStore) {
        guard !store.configurationHandlerInstalled else { return }
        let previousHandler = button.configurationUpdateHandler
        store.configurationHandlerInstalled = true
        button.configurationUpdateHandler = { currentButton in
            previousHandler?(currentButton)
            currentButton.pt_applyButtonGradientConfiguration()
        }
    }

    @MainActor
    private func pt_buttonGradientStyleEntry(for state: UIControl.State,
                                             store: PTButtonGradientStateStore) -> (UInt, PTButtonGradientStyle)? {
        let rawState = state.rawValue
        if let exactStyle = store.styles[rawState] {
            return (rawState, exactStyle)
        }

        let matchingStates = store.styles.keys.filter { rawValue in
            rawValue != UIControl.State.normal.rawValue && (rawState & rawValue) == rawValue
        }
        guard let matchingState = matchingStates.max(by: { lhs, rhs in
            if lhs.nonzeroBitCount == rhs.nonzeroBitCount {
                return lhs < rhs
            }
            return lhs.nonzeroBitCount < rhs.nonzeroBitCount
        }), let style = store.styles[matchingState] else {
            return store.styles[UIControl.State.normal.rawValue].map {
                (UIControl.State.normal.rawValue, $0)
            }
        }
        return (matchingState, style)
    }

    // English: Apply the rendered image to configuration-based buttons for the current control state.
    // Español: Aplica la imagen renderizada a botones basados en configuración para el estado actual.
    // 中文：为使用 UIButton.Configuration 的按钮应用当前状态对应的渐变图片。
    @MainActor
    fileprivate func pt_applyButtonGradientConfiguration() {
        guard let button = self as? UIButton,
              let store = ptButtonGradientStateStore,
              !store.styles.isEmpty,
              var configuration = button.configuration,
              let (_, style) = pt_buttonGradientStyleEntry(for: button.state, store: store),
              let image = pt_makeButtonGradientImage(style: style,
                                                     bounds: CGRect(origin: .zero, size: button.bounds.size)) else {
            return
        }
        configuration.background.image = image
        configuration.background.imageContentMode = .scaleToFill
        button.configuration = configuration
    }

    // English: Store corner state without changing UIView's public API.
    // Español: Guarda el estado de esquinas sin cambiar la API pública de UIView.
    // 中文：保存圆角状态，不改变 UIView 的公开 API。
    private var ptCornerRenderState: PTCornerRenderState? {
        get {
            objc_getAssociatedObject(self, &AssociatedKeys.cornerRenderState) as? PTCornerRenderState
        }
        set {
            objc_setAssociatedObject(self,
                                     &AssociatedKeys.cornerRenderState,
                                     newValue,
                                     .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        }
    }

    // 1. 统一的异步任务管理
    var ptLoadTask: Task<Void, Never>? {
        get { objc_getAssociatedObject(self, &PTImageLoadKeys.ptLoadTask) as? Task<Void, Never> }
        set { objc_setAssociatedObject(self, &PTImageLoadKeys.ptLoadTask, newValue, .OBJC_ASSOCIATION_RETAIN_NONATOMIC) }
    }

    var ptLoadUUID: UUID? {
        get { objc_getAssociatedObject(self, &PTImageLoadKeys.ptLoadUUID) as? UUID }
        set { objc_setAssociatedObject(self, &PTImageLoadKeys.ptLoadUUID, newValue, .OBJC_ASSOCIATION_RETAIN_NONATOMIC) }
    }

    private var ptGradientOriginalBackgroundColor: UIColor? {
        get {
            objc_getAssociatedObject(self, &AssociatedKeys.gradientOriginalBackgroundColor) as? UIColor
        }
        set {
            objc_setAssociatedObject(self,
                                     &AssociatedKeys.gradientOriginalBackgroundColor,
                                     newValue,
                                     .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        }
    }

    private var ptGradientBackgroundColorCaptured: Bool {
        get {
            (objc_getAssociatedObject(self, &AssociatedKeys.gradientBackgroundColorCaptured) as? Bool) ?? false
        }
        set {
            objc_setAssociatedObject(self,
                                     &AssociatedKeys.gradientBackgroundColorCaptured,
                                     newValue,
                                     .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        }
    }

    private var ptProgressCleanupTask: Task<Void, Never>? {
        get {
            objc_getAssociatedObject(self, &AssociatedKeys.progressCleanupTask) as? Task<Void, Never>
        }
        set {
            objc_setAssociatedObject(self,
                                     &AssociatedKeys.progressCleanupTask,
                                     newValue,
                                     .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        }
    }

    private var ptProgressGeneration: UUID? {
        get {
            objc_getAssociatedObject(self, &AssociatedKeys.progressGeneration) as? UUID
        }
        set {
            objc_setAssociatedObject(self,
                                     &AssociatedKeys.progressGeneration,
                                     newValue,
                                     .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        }
    }
    
    @MainActor @objc func swizzled_layoutSubviews() {
        swizzled_layoutSubviews()
        
        var tracker = objc_getAssociatedObject(self, &AssociatedKeys.borderTracker) as? BorderManager
        if tracker == nil {
            tracker = BorderManager(view: self)
            objc_setAssociatedObject(self, &AssociatedKeys.borderTracker, tracker, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        }
        if PTUIKitRuntimeHooks.shouldTrackViewBorders?() == true {
            tracker?.activate()
        } else {
            tracker?.deactivate()
        }
    }
        
    func isRolling() -> Bool {
        if let scrollView = self as? UIScrollView {
            if scrollView.isDragging || scrollView.isDecelerating {
                return true
            }
        }
        
        for subView in subviews {
            if subView.isRolling() { return true }
        }
        return false
    }
    
    func roundOriginToPixel() {
        let displayScale = max(window?.screen.scale ?? PTSceneContext.activeWindow()?.screen.scale ?? 1, 1)
        frame.origin.x = (round(frame.origin.x * displayScale)) / displayScale
        frame.origin.y = (round(frame.origin.y * displayScale)) / displayScale
    }
    
    @objc class func sizeFor(string:String,
                             font:UIFont,
                             lineSpacing:CGFloat = 2.5,
                             lineBreakMode: NSLineBreakMode = .byWordWrapping,
                             height:CGFloat = CGFloat.greatestFiniteMagnitude,
                             width:CGFloat = CGFloat.greatestFiniteMagnitude) -> CGSize {
        guard !string.isEmpty else { return .zero }
        return string.boundingSize(font: font,lineSpacing: lineSpacing,lineBreakMode: lineBreakMode,width: width,height: height)
    }
    
    var viewController: UIViewController? {
        weak var parentResponder: UIResponder? = self
        while let responder = parentResponder?.next {
            parentResponder = responder
            if let viewController = responder as? UIViewController {
                return viewController
            }
        }
        return nil
    }
    
    var hasSuperview: Bool { superview != nil }

    func allSubViewsOf<T : UIView>(type : T.Type) -> [T] {
        var all = [T]()
        func getSubview(view: UIView) {
            if let aView = view as? T{
                all.append(aView)
            }
            guard view.subviews.count > 0 else { return }
            view.subviews.forEach{ getSubview(view: $0) }
        }
        getSubview(view: self)
        return all
    }

    func addShadow(ofColor color: UIColor, radius: CGFloat, offset: CGSize, opacity: Float) {
        layer.shadowColor = color.cgColor
        layer.shadowOffset = offset
        layer.shadowRadius = radius
        layer.shadowOpacity = opacity
        layer.masksToBounds = false
    }
    
    func addParalax(amount: CGFloat) {
        motionEffects.removeAll()
        let horizontal = UIInterpolatingMotionEffect(keyPath: "center.x", type: .tiltAlongHorizontalAxis)
        horizontal.minimumRelativeValue = -amount
        horizontal.maximumRelativeValue = amount
        
        let vertical = UIInterpolatingMotionEffect(keyPath: "center.y", type: .tiltAlongVerticalAxis)
        vertical.minimumRelativeValue = -amount
        vertical.maximumRelativeValue = amount
        
        let group = UIMotionEffectGroup()
        group.motionEffects = [horizontal, vertical]
        self.addMotionEffect(group)
    }
    
    func removeParalax() {
        motionEffects.removeAll()
    }
    
    /**
        If view has LTR interface.
     */
    var ltr: Bool { effectiveUserInterfaceLayoutDirection == .leftToRight }
    
    /**
        If view has TRL interface.
     */
    var rtl: Bool { effectiveUserInterfaceLayoutDirection == .rightToLeft }
    
    /**
         Wrapper for layer property `masksToBounds`.
     */
    var masksToBounds: Bool {
        get { layer.masksToBounds }
        set { layer.masksToBounds = newValue }
    }
    
    /**
        Round corners .
     
     - parameter corners: Case of `CACornerMask`. Which corners need to round.
     - parameter curve: Case of `CornerCurve`. Style of rounded corners.
     - parameter radius: Amount of radius.
     */
    func roundCorners(_ corners: CACornerMask = [.layerMaxXMaxYCorner, .layerMaxXMinYCorner, .layerMinXMaxYCorner, .layerMinXMinYCorner], curve: CornerCurve = .continuous, radius: CGFloat) {
        removeViewCorner()
        layer.cornerRadius = radius
        layer.maskedCorners = corners
        layer.cornerCurve = curve.layerCornerCurve
    }
    
    /**
        Round side by minimum `height` or `width`.
     */
    func roundMinimumSide() {
        // 中文：交给动态圆角路径等待 Auto Layout 完成，避免 SnapKit 尚未布局时读取到零尺寸。
        viewCorner(capsule: true)
    }
    
    /**
        Wrapper for layer property `customBorderColor`.
     */
    var customBorderColor: UIColor? {
        get {
            guard let color = layer.borderColor else { return nil }
            return UIColor(cgColor: color)
        }
        set {
            guard let color = newValue else {
                layer.borderColor = nil
                return
            }
            // Fix React-Native conflict issue
            guard String(describing: type(of: color)) != "__NSCFType" else { return }
            layer.borderColor = color.cgColor
        }
    }
    
    /**
        Wrapper for layer property `customBorderWidth`.
     */
    var customBorderWidth: CGFloat {
        get {
            layer.borderWidth
        }
        set {
            layer.borderWidth = newValue
        }
    }
    
    /**
        Appear view with fade in animation.
     
     - parameter duration: Duration of animation.
     - parameter completion: Completion when animation ended.
     */
    func fadeIn(duration: TimeInterval = 0.3, completion: PTBoolTask? = nil) {
        UIView.animate(withDuration: duration, delay: .zero, options: [.beginFromCurrentState, .allowUserInteraction], animations: {
            self.alpha = 1
        }, completion: completion)
    }
    
    /**
        Hide view with fade out animation.
     - parameter duration: Duration of animation.
     - parameter completion: Completion when animation ended.
     */
    func fadeOut(duration: TimeInterval = 0.3, completion: PTBoolTask? = nil) {
        UIView.animate(withDuration: duration, delay: .zero, options: [.beginFromCurrentState, .allowUserInteraction], animations: {
            self.alpha = 0
        }, completion: completion)
    }
        
    enum CornerCurve {
        
        case circle
        case continuous
        
        var layerCornerCurve: CALayerCornerCurve {
            switch self {
            case .circle: return .circular
            case .continuous: return .continuous
            }
        }
    }
    
    ///查找当前View的XViewController
    func findController<T:UIViewController>(with class :T.Type) -> T? {
        var responder = next
        while let currentResponder = responder {
            if currentResponder.isKind(of: `class`) {
                return currentResponder as? T
            }
            responder = currentResponder.next
        }
        return nil
    }
    
    var ctrl: UIViewController? {
        return self.findController(with: UIViewController.self)
    }
    
    var naviCtrl: UINavigationController? {
        return self.findController(with: UINavigationController.self)
    }
    
    var tabBarCtrl: UITabBarController? {
        return self.findController(with: UITabBarController.self)
    }
}

public extension UIView {

    /// 类型化图片加载入口，旧的 Any 入口继续作为兼容层保留。
    @MainActor
    func pt_loadCoreImage(source: PTImageSource,
                          configuration: PTImageLoadConfiguration,
                          progressHandle: (@MainActor @Sendable (_ receivedSize: Int64, _ totalSize: Int64) -> Void)? = nil,
                          setImageBlock: @escaping @MainActor @Sendable (UIImage?) -> Void,
                          preserveCurrentImage: Bool = false,
                          loadFinish: (@MainActor @Sendable (PTLoadImageResult) -> Void)? = nil) {
        switch source {
        case .image(let image):
            pt_loadCoreImage(contentData: image,
                             configuration: configuration,
                             progressHandle: progressHandle,
                             setImageBlock: setImageBlock,
                             preserveCurrentImage: preserveCurrentImage,
                             loadFinish: loadFinish)
        case .data(let data):
            pt_loadCoreImage(contentData: data,
                             configuration: configuration,
                             progressHandle: progressHandle,
                             setImageBlock: setImageBlock,
                             preserveCurrentImage: preserveCurrentImage,
                             loadFinish: loadFinish)
        case .asset(let asset):
            pt_loadCoreImage(contentData: asset,
                             configuration: configuration,
                             progressHandle: progressHandle,
                             setImageBlock: setImageBlock,
                             preserveCurrentImage: preserveCurrentImage,
                             loadFinish: loadFinish)
        case .color(let color):
            pt_loadCoreImage(contentData: color,
                             configuration: configuration,
                             progressHandle: progressHandle,
                             setImageBlock: setImageBlock,
                             preserveCurrentImage: preserveCurrentImage,
                             loadFinish: loadFinish)
        case .url(let url):
            pt_loadCoreImage(contentData: url,
                             configuration: configuration,
                             progressHandle: progressHandle,
                             setImageBlock: setImageBlock,
                             preserveCurrentImage: preserveCurrentImage,
                             loadFinish: loadFinish)
        case .named(let name):
            pt_loadCoreImage(contentData: name,
                             configuration: configuration,
                             progressHandle: progressHandle,
                             setImageBlock: setImageBlock,
                             preserveCurrentImage: preserveCurrentImage,
                             loadFinish: loadFinish)
        case .videoURL(let url, let frameNumber, let maximumSize):
            pt_loadCoreImage(contentData: PTImageSource.videoURL(url,
                                                                  frameNumber: frameNumber,
                                                                  maximumSize: maximumSize),
                             configuration: configuration,
                             progressHandle: progressHandle,
                             setImageBlock: setImageBlock,
                             preserveCurrentImage: preserveCurrentImage,
                             loadFinish: loadFinish)
        case .avAsset(let asset, let frameNumber, let maximumSize):
            pt_loadCoreImage(contentData: PTImageSource.avAsset(asset,
                                                                 frameNumber: frameNumber,
                                                                 maximumSize: maximumSize),
                             configuration: configuration,
                             progressHandle: progressHandle,
                             setImageBlock: setImageBlock,
                             preserveCurrentImage: preserveCurrentImage,
                             loadFinish: loadFinish)
        }
    }

    @MainActor
    func pt_loadCoreImage(contentData: Any,
                          configuration: PTImageLoadConfiguration,
                          progressHandle: (@MainActor @Sendable (_ receivedSize: Int64, _ totalSize: Int64) -> Void)? = nil,
                          setImageBlock: @escaping @MainActor @Sendable (UIImage?) -> Void,
                          preserveCurrentImage: Bool = false,
                          loadFinish: (@MainActor @Sendable (PTLoadImageResult) -> Void)? = nil) {
        pt_loadCoreImage(contentData: contentData,
                         iCloudDocumentName: configuration.iCloudDocumentName,
                         radius: configuration.radius,
                         topLeft: configuration.topLeft,
                         topRight: configuration.topRight,
                         bottomLeft: configuration.bottomLeft,
                         bottomRight: configuration.bottomRight,
                         corner: configuration.corner,
                         capsule: configuration.capsule,
                         borderWidth: configuration.borderWidth,
                         borderColor: configuration.borderColor,
                         showValueLabel: configuration.showValueLabel,
                         valueLabelFont: configuration.valueLabelFont,
                         valueLabelColor: configuration.valueLabelColor,
                         uniCount: configuration.uniCount,
                         emptyImage: configuration.emptyImage,
                         targetSize: configuration.targetSize,
                         displayScale: configuration.displayScale,
                         progressHandle: progressHandle,
                         setImageBlock: setImageBlock,
                         preserveCurrentImage: preserveCurrentImage,
                         loadFinish: loadFinish)
    }
    
    // 2. 手动取消
    // 🌟 标记 @MainActor 确保在主线程操作 Task 引用
    @MainActor
    func cancelImageLoad() {
        ptLoadTask?.cancel()
        ptLoadTask = nil
        ptLoadUUID = nil
    }
    
    // 3. 核心大一统方法
    @MainActor // 🌟 整个方法基于 UI，直接标记为 MainActor
    func pt_loadCoreImage(contentData: Any,
                          iCloudDocumentName: String = "",
                          radius: CGFloat = 0,
                          topLeft: CGFloat = 0,
                          topRight: CGFloat = 0,
                          bottomLeft: CGFloat = 0,
                          bottomRight: CGFloat = 0,
                          corner: UIRectCorner = .allCorners,
                          capsule: Bool = false,
                          borderWidth: CGFloat? = nil,
                          borderColor: UIColor? = nil,
                          showValueLabel: Bool? = nil,
                          valueLabelFont: UIFont? = nil,
                          valueLabelColor: UIColor? = nil,
                          uniCount: Int? = nil,
                          emptyImage: UIImage? = nil,
                          /// English: Optional maximum display size used for image downsampling.
                          /// Español: Tamaño máximo opcional para reducir la imagen al decodificarla.
                          /// 中文：可选的最大显示尺寸，用于图片解码时降采样。
                          targetSize: CGSize? = nil,
                          /// English: Optional display scale used to convert point sizes into source pixels.
                          /// Español: Escala de pantalla opcional para convertir puntos en píxeles de origen.
                          /// 中文：可选的显示比例，用于把点尺寸转换为源图片像素。
                          displayScale: CGFloat? = nil,
                          progressHandle: (@MainActor @Sendable (_ receivedSize: Int64, _ totalSize: Int64) -> Void)? = nil,
                          setImageBlock: @escaping @MainActor @Sendable (UIImage?) -> Void,
                          preserveCurrentImage: Bool = false,
                          loadFinish: (@MainActor @Sendable (PTLoadImageResult) -> Void)? = nil) {
        
        let borderW = borderWidth ?? PTAppBaseConfig.share.loadImageProgressBorderWidth
        let borderC = borderColor ?? PTAppBaseConfig.share.loadImageProgressBorderColor
        let showValueL = showValueLabel ?? PTAppBaseConfig.share.loadImageShowValueLabel
        let valueLabelF = valueLabelFont ?? PTAppBaseConfig.share.loadImageShowValueFont
        let valueLabelC = valueLabelColor ?? PTAppBaseConfig.share.loadImageShowValueColor
        let uniC = uniCount ?? PTAppBaseConfig.share.loadImageShowValueUniCount
        let placeholder = emptyImage ?? PTAppBaseConfig.share.defaultEmptyImage
        let resolvedDisplayScale = displayScale ?? window?.screen.scale ?? PTSceneContext.activeWindow()?.screen.scale ?? 1
        let validBounds = bounds.width > 0 && bounds.height > 0
        let validRequestedTarget = targetSize.flatMap { value -> CGSize? in
            guard value.width.isFinite, value.height.isFinite,
                  value.width > 0, value.height > 0 else { return nil }
            return value
        }
        let requestTargetSize = validRequestedTarget ?? (validBounds ? bounds.size : nil)

        // 取消旧任务
        cancelImageLoad()

        let loadID = UUID()
        self.ptLoadUUID = loadID

        // 内部安全校验：由于整个上下文是 @MainActor，直接比对是安全的
        let isValid: @MainActor @Sendable () -> Bool = { [weak self] in
            return self?.ptLoadUUID == loadID
        }

        let setEmpty: @MainActor @Sendable () -> Void = {
            guard isValid() else { return }
            // Keep a previously valid image during an explicit retry. New
            // bindings still receive the normal placeholder first.
            if !preserveCurrentImage || (self as? UIImageView)?.image == nil {
                setImageBlock(placeholder)
            }
        }

        // English: Show the placeholder before any asynchronous source starts so stale content is never exposed.
        // Español: Muestra el marcador antes de iniciar cualquier fuente asíncrona para no exponer contenido obsoleto.
        // 中文：在启动任何异步来源前先显示占位图，避免暴露已经过期的内容。
        setEmpty()

        // English: Wait for a real layout size instead of decoding a full-size image for a zero-sized view.
        // Español: Espera un tamaño de diseño real en lugar de decodificar una imagen completa para una vista de tamaño cero.
        // 中文：等待真实布局尺寸，避免零尺寸视图先解码整张大图。
        if requestTargetSize == nil {
            ptLoadTask = Task { @MainActor [weak self] in
                // A cell may be measured several run-loop turns after the
                // request is admitted. Keep the request pending for a bounded
                // window instead of silently returning after one yield.
                for _ in 0..<90 {
                    guard let self, !Task.isCancelled else { return }
                    if self.bounds.width > 0, self.bounds.height > 0 {
                        self.pt_loadCoreImage(contentData: contentData,
                                              iCloudDocumentName: iCloudDocumentName,
                                              radius: radius,
                                              topLeft: topLeft,
                                              topRight: topRight,
                                              bottomLeft: bottomLeft,
                                              bottomRight: bottomRight,
                                              corner: corner,
                                              capsule: capsule,
                                              borderWidth: borderWidth,
                                              borderColor: borderColor,
                                              showValueLabel: showValueLabel,
                                              valueLabelFont: valueLabelFont,
                                              valueLabelColor: valueLabelColor,
                                              uniCount: uniCount,
                                              emptyImage: emptyImage,
                                              targetSize: self.bounds.size,
                                              displayScale: resolvedDisplayScale,
                                              progressHandle: progressHandle,
                                              setImageBlock: setImageBlock,
                                              preserveCurrentImage: preserveCurrentImage,
                                              loadFinish: loadFinish)
                        return
                    }
                    try? await Task.sleep(nanoseconds: 16_000_000)
                }

                // A view that never receives a usable size must reach a
                // terminal state. Keep the placeholder, release the pending
                // task reference, and notify the caller instead of silently
                // leaving an immortal zero-size request behind.
                guard let self,
                      self.ptLoadUUID == loadID,
                      !Task.isCancelled else { return }
                loadFinish?(PTLoadImageResult(allImages: nil,
                                              firstImage: nil,
                                              loadTime: 0,
                                              imageType: .unknown))
                self.ptLoadTask = nil
            }
            return
        }

        let showImage: @MainActor @Sendable (UIImage) -> Void = { [weak self] image in
            guard let self = self, isValid() else { return }
            
            setImageBlock(image)
            self.layerProgress(value: 1,
                               radius: radius,
                               topLeft: topLeft,
                               topRight: topRight,
                               bottomLeft: bottomLeft,
                               bottomRight: bottomRight,
                               corner: corner,
                               capsule: capsule,
                               borderWidth: borderW,
                               borderColor: borderC,
                               showValueLabel: showValueL,
                               valueLabelFont: valueLabelF,
                               valueLabelColor: valueLabelC,
                               uniCount: uniC)
        }

        let finish: @MainActor @Sendable (PTLoadImageResult) -> Void = { result in
            guard isValid() else { return }
            
            guard let images = result.allImages, !images.isEmpty else {
                setEmpty()
                loadFinish?(result)
                return
            }

            if images.count > 1 {
                let loadTime = result.loadTime
                guard let gif = UIImage.animatedImage(with: images, duration: loadTime) else {
                    setEmpty()
                    loadFinish?(result)
                    return
                }
                showImage(gif)
                loadFinish?(result)
            } else {
                guard let image = result.firstImage else {
                    setEmpty()
                    loadFinish?(result)
                    return
                }
                showImage(image)
                loadFinish?(result)
            }
        }

        let loadVideo: @MainActor @Sendable (URL) -> Void = { [weak self] url in
            guard let self else { return }
            self.ptLoadTask = Task { @MainActor in
                guard !Task.isCancelled else { return }
                let result = await PTLoadImageFunction.loadImage(
                    source: .videoURL(url,
                                     frameNumber: 10,
                                     maximumSize: requestTargetSize.map {
                                         CGSize(width: $0.width * resolvedDisplayScale,
                                                height: $0.height * resolvedDisplayScale)
                                     } ?? PTVideoThumbnailService.defaultMaximumSize),
                    displayScale: resolvedDisplayScale
                )
                guard !Task.isCancelled else { return }
                finish(result)
            }
        }

        func loadFromURL(_ url: URL) {
            if url.pt_isVideoResource {
                loadVideo(url)
                return
            }

            ptLoadTask = Task { @MainActor in
                if Task.isCancelled { return }

                let result = await PTLoadImageFunction.loadImage(
                    source: .url(url),
                    iCloudDocumentName: iCloudDocumentName,
                    progressHandle: { @MainActor @Sendable received, total in
                    guard self.ptLoadUUID == loadID else { return }
                    if let progressHandle {
                        progressHandle(received, total)
                    } else {
                        let progress = total > 0
                            ? min(max(CGFloat(received) / CGFloat(total), 0), 1)
                            : 0
                        self.layerProgress(
                            value: progress,
                            radius: radius,
                            topLeft: topLeft,
                            topRight: topRight,
                            bottomLeft: bottomLeft,
                            bottomRight: bottomRight,
                            corner: corner,
                            capsule: capsule,
                            borderWidth: borderW,
                            borderColor: borderC,
                            showValueLabel: showValueL,
                            valueLabelFont: valueLabelF,
                            valueLabelColor: valueLabelC,
                            uniCount: uniC
                        )
                    }
                    },
                    targetSize: requestTargetSize,
                    displayScale: resolvedDisplayScale
                )
                
                if Task.isCancelled { return }
                finish(result)
            }
        }

        switch contentData {
        case let source as PTImageSource:
            ptLoadTask = Task { @MainActor in
                guard !Task.isCancelled else { return }
                let result = await PTLoadImageFunction.loadImage(source: source,
                                                                 iCloudDocumentName: iCloudDocumentName,
                                                                 progressHandle: progressHandle,
                                                                 targetSize: requestTargetSize,
                                                                 displayScale: resolvedDisplayScale)
                guard !Task.isCancelled else { return }
                finish(result)
            }
        case let image as UIImage:
            finish(PTLoadImageResult(allImages: [image], firstImage: image, loadTime: 0, imageType: .other))
        case let color as UIColor:
            let image = color.createImageWithColor()
            finish(PTLoadImageResult(allImages: [image], firstImage: image, loadTime: 0, imageType: .other))
        case let data as Data:
            ptLoadTask = Task { @MainActor in
                guard !Task.isCancelled else { return }
                let result = await PTLoadImageFunction.loadImage(source: .data(data),
                                                                 targetSize: requestTargetSize,
                                                                 displayScale: resolvedDisplayScale)
                guard !Task.isCancelled else { return }
                finish(result)
            }
        case let asset as PHAsset:
            ptLoadTask = Task { @MainActor in
                if Task.isCancelled { return }
                let result = await PTLoadImageFunction.handleAssetContent(asset: asset,
                                                                           targetSize: requestTargetSize,
                                                                           displayScale: resolvedDisplayScale)
                if Task.isCancelled { return }
                finish(result)
            }
        case let avasset as AVAsset:
            ptLoadTask = Task { @MainActor in
                guard !Task.isCancelled else { return }
                let result = await PTLoadImageFunction.loadImage(source: .avAsset(avasset),
                                                                 targetSize: requestTargetSize,
                                                                 displayScale: resolvedDisplayScale)
                guard !Task.isCancelled else { return }
                finish(result)
            }
        case let url as URL:
            loadFromURL(url)
        case let string as String:
            if FileManager.default.fileExists(atPath: string) {
                ptLoadTask = Task { @MainActor in
                    guard !Task.isCancelled else { return }
                    let result = await PTLoadImageFunction.loadImage(
                        contentData: string,
                        iCloudDocumentName: iCloudDocumentName,
                        targetSize: requestTargetSize,
                        displayScale: resolvedDisplayScale
                    )
                    guard !Task.isCancelled else { return }
                    finish(result)
                }
                return
            }
            let normalizedString = string.trimmingCharacters(in: .whitespacesAndNewlines)
            if let url = URL(string: normalizedString),
               let scheme = url.scheme,
               !scheme.isEmpty {
                // English: Keep string sources consistent with the typed URL pipeline.
                // Español: Mantiene las fuentes String coherentes con el canal URL tipado.
                // 中文：让 String 来源与类型化 URL 加载管线保持一致。
                loadFromURL(url)
            } else if let image = UIImage(named: normalizedString) ?? UIImage(systemName: normalizedString) {
                finish(PTLoadImageResult(allImages: [image], firstImage: image, loadTime: 0, imageType: .other))
            } else {
                finish(PTLoadImageResult(allImages: nil, firstImage: nil, loadTime: 0, imageType: .unknown))
            }
        default:
            finish(PTLoadImageResult(allImages: nil, firstImage: nil, loadTime: 0, imageType: .unknown))
        }
    }
}

public extension UIView {

    @objc func jx_layoutSubviews() {
        jx_layoutSubviews()
        layoutSubviewsCallback?(self)
    }

    var layoutSubviewsCallback: ((UIView) -> Void)? {
        get {
            objc_getAssociatedObject(self, &AssociatedKeys.layoutSubviewsCallback) as? (UIView) -> Void
        } set {
            objc_setAssociatedObject(self, &AssociatedKeys.layoutSubviewsCallback, newValue, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        }
    }

    static func swizzle() {
        Swizzle(UIView.self) {
            #selector(layoutSubviews) <-> #selector(jx_layoutSubviews)
        }
    }
}

public extension UIView {
    @objc func viewUI_shake() {
        let keyFrame = CAKeyframeAnimation(keyPath: "position.x")
        keyFrame.duration = 0.3
        let x = layer.position.x
        keyFrame.values = [(x - 30),(x - 30),(x + 20),(x - 20),(x + 10),(x - 10),(x + 5),(x - 5)]
        layer.add(keyFrame, forKey: "shake")
    }
    
    @objc func pt_createLabel(text: String = "",
                              font: UIFont = .systemFont(ofSize: 15),
                              bgColor: UIColor = .clear,
                              textColor: UIColor = .black,
                              textAlignment: NSTextAlignment = .left) -> UILabel {
        
        let label = UILabel()
        label.backgroundColor = bgColor
        label.textColor = textColor
        label.text = text
        label.numberOfLines = 0
        label.adjustsFontSizeToFitWidth = true
        label.sizeToFit()
        label.font = font
        label.textAlignment = textAlignment
        return label
    }
}


// MARK: - 截图-对当前视图进行快照
public extension UIView {
    
    /** 是否正在截屏*/
    var isCapturing: Bool {
        get { (objc_getAssociatedObject(self, &AssociatedKeys.viewCapturing) as? Bool) ?? false }
        set { objc_setAssociatedObject(self, &AssociatedKeys.viewCapturing, newValue, .OBJC_ASSOCIATION_RETAIN_NONATOMIC) }
    }
    
    /**  是否包含了WKWebView*/
    func isContainWKWebView() -> Bool {
        if self.isKind(of: WKWebView.self) {
            return true
        }
        return subviews.contains { $0.isContainWKWebView() }
    }
    
    /** 快照回调*/
    typealias captureCompletion = (UIImage?) -> Void
    
    /// 对视图进行快照
    ///
    /// - Parameter completion: 回调
    func captureCurrent(_ completion: captureCompletion) {
        self.isCapturing = true

        guard !bounds.isEmpty else {
            self.isCapturing = false
            completion(nil)
            return
        }
        
        let format = UIGraphicsImageRendererFormat()
        format.opaque = false
        format.scale = max(window?.screen.scale ?? PTSceneContext.activeWindow()?.screen.scale ?? 1, 1)
        
        let renderer = UIGraphicsImageRenderer(bounds: self.bounds, format: format)
        let image = renderer.image { context in
            if self.isContainWKWebView() {
                self.drawHierarchy(in: bounds, afterScreenUpdates: true)
            } else {
                self.layer.render(in: context.cgContext)
            }
        }
        
        self.isCapturing = false
        completion(image)
    }
}

// MARK: - 截图
public extension UIView {
    
    /// 生成视图的截图 - bounds
    ///
    /// - Parameters:
    ///   - opaque: alpha通道 true:不透明 / false透明
    ///   - scale: 缩放清晰度
    /// - Returns: 截图
    func generateBoundsScreenshot(_ opaque: Bool = false, scale: CGFloat = 0) -> UIImage {
        guard !bounds.isEmpty else { return UIImage() }
        let format = UIGraphicsImageRendererFormat()
        format.opaque = opaque
        format.scale = scale.isFinite && scale > 0
            ? scale
            : max(window?.screen.scale ?? PTSceneContext.activeWindow()?.screen.scale ?? 1, 1)
        
        let renderer = UIGraphicsImageRenderer(bounds: self.bounds, format: format)
        return renderer.image { ctx in
            self.layer.render(in: ctx.cgContext)
        }
    }
    
    /// 生成视图的截图 - frame
    ///
    /// - Returns: 截图
    func generateFrameScreenshot() -> UIImage {
        let imageSize = self.frame.size
        guard imageSize.width > 0, imageSize.height > 0 else { return UIImage() }
        let orientation = AppWindows?.windowScene?.interfaceOrientation
            ?? UIInterfaceOrientation(rawValue: UIDevice.current.orientation.rawValue)
            ?? .portrait
        let format = UIGraphicsImageRendererFormat()
        format.opaque = false
        format.scale = max(window?.screen.scale ?? PTSceneContext.activeWindow()?.screen.scale ?? 1, 1)
        let image = UIGraphicsImageRenderer(size: imageSize, format: format).image { rendererContext in
            let context = rendererContext.cgContext
            context.saveGState()
            context.translateBy(x: center.x, y: center.y)
            context.concatenate(transform)
            context.translateBy(x: -bounds.size.width * layer.anchorPoint.x, y: -bounds.size.height * layer.anchorPoint.y)
            if orientation == .landscapeLeft {
                context.rotate(by: .pi / 2)
                context.translateBy(x: 0, y: -imageSize.width)
            } else if orientation == .landscapeRight {
                context.rotate(by: -.pi / 2)
                context.translateBy(x: -imageSize.height, y: 0)
            } else if orientation == .portraitUpsideDown {
                context.rotate(by: .pi)
                context.translateBy(x: -imageSize.width, y: -imageSize.height)
            }
            if self.responds(to: #selector(drawHierarchy(in:afterScreenUpdates:))) {
                self.drawHierarchy(in: bounds, afterScreenUpdates: true)
            } else {
                layer.render(in: context)
            }
            context.restoreGState()
        }
        return image
    }
    
    func toImage() -> UIImage {
        guard !bounds.isEmpty else { return UIImage() }
        let renderer = UIGraphicsImageRenderer(size: self.bounds.size)
        return renderer.image { ctx in
            self.layer.render(in: ctx.cgContext)
        }
    }
}

public protocol UIFadeOut {}

extension UIFadeOut where Self: UIView {
    
    /**
     Hide view with fade out animation.
     
     - parameter duration: Duration of all animation.
     - parameter delay: Pause when view dissapear in middle of animation.
     - parameter work: Apply view changes here.
     - parameter completion: Call after end of animation.
     */
    // 🌟 修复 1：明确整个扩展方法都在主线程执行
    @MainActor
    public func fadeUpdate(duration: TimeInterval = 1,
                           delay: TimeInterval = 0.15,
                           work: @escaping @MainActor (Self) -> Void,
                           completion: (@MainActor @Sendable () -> Void)? = nil) {
        
        let safeDuration = max(0, duration.isFinite ? duration : 0)
        let safeDelay = min(max(0, delay.isFinite ? delay : 0), safeDuration)
        let partDuration = max(0, (safeDuration - safeDelay) / 2)
        let storedAlpha = self.alpha
        
        // 第一阶段：淡出
        UIView.animate(withDuration: partDuration, delay: .zero, options: [.beginFromCurrentState, .allowUserInteraction], animations: { [weak self] in
            self?.alpha = .zero
        }, completion: { [weak self] finished in
            guard let self = self else { return }
            
            // 🌟 在这里执行外部传入的 UI 数据更新操作
            // 因为 work 被标记了 @MainActor，且当前在 UIView.animate 的主线程回调中，所以绝对安全
            work(self)
            
            // 第二阶段：淡入（嵌套动画）
            UIView.animate(withDuration: partDuration, delay: safeDelay, options: [.beginFromCurrentState, .allowUserInteraction], animations: { [weak self] in
                self?.alpha = storedAlpha
            }, completion: { finished in
                // 🌟 修复 4：UIView.animate 的 completion 天然就在 MainActor 上，
                // 直接调用即可，去掉了冗余的 Task { @MainActor in }，动画衔接会更丝滑
                completion?()
            })
        })
    }
}

extension UIView: UIFadeOut {}
#endif
