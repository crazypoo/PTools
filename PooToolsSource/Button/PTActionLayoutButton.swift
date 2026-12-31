//
//  PTActionLayoutButton.swift
//  YD1688
//
//  Created by 邓杰豪 on 12/29/24.
//  Copyright © 2024 YongDong. All rights reserved.
//

import UIKit
#if canImport(PToolsUIFoundation)
import PToolsUIFoundation
#endif
import SnapKit

@objc public enum PTLayoutButtonStyle: Int {
    case leftImageRightTitle
    case leftTitleRightImage
    case upImageDownTitle
    case upTitleDownImage
    case title
    case image
}

@MainActor
public struct PTActionLayoutButtonRenderState {
    public let controlStateRawValue: UInt
    public let title: String
    public let imageToken: String
    public let receipt: PTUIRenderReceipt

    public init(controlStateRawValue: UInt,
                title: String,
                imageToken: String,
                receipt: PTUIRenderReceipt) {
        self.controlStateRawValue = controlStateRawValue
        self.title = title
        self.imageToken = imageToken
        self.receipt = receipt
    }
}

@MainActor
public class PTActionLayoutButton: UIControl {

    // These types are scoped to the canonical control. The former global
    // Conner/mediun enums were legacy PTLayoutButton surface area and made it
    // too easy to mix old and new button implementations.
    public enum CornerStyle: Int {
        case none
        case fixed
        case dynamic
        case small
        case medium
        case large
        case capsule
    }

    public enum SizeStyle: Int {
        case none
        case mini
        case small
        case medium
        case large
    }

    public enum TitleAlignmentStyle: Int {
        case automatic
        case leading
        case center
        case trailing
    }

    public var actionMargin:CGFloat = 10
    
    // English: Mark layout changes and refresh constraints only when a value actually changes.
    // Español: Marca los cambios de diseño y actualiza las restricciones solo cuando cambia un valor.
    // 中文：只有属性真正变化时才标记布局并刷新约束。
    public var layoutStyle: PTLayoutButtonStyle = .leftImageRightTitle {
        didSet { if oldValue != layoutStyle { setNeedsConstraintUpdate() } }
    }
        
    public var imageSize: CGSize = .zero {
        didSet { if oldValue != imageSize { setNeedsConstraintUpdate() } }
    }
    
    public var midSpacing: CGFloat = 0 {
        didSet { if oldValue != midSpacing { setNeedsConstraintUpdate() } }
    }
        
    public var labelLineSpace: CGFloat = 2 {
        didSet { if oldValue != labelLineSpace { setNeedsConstraintUpdate() } }
    }

    // Compatibility properties kept on the canonical button while the old
    // PTLayoutButton implementation is removed. They intentionally route
    // through the same render state used by the modern control.
    public var cornerStyle: CornerStyle = .none {
        didSet { if oldValue != cornerStyle { applyCornerAppearance() } }
    }

    public var cornerRadius: CGFloat = 0 {
        didSet { if oldValue != cornerRadius { applyCornerAppearance() } }
    }

    /// Border configuration formerly provided by PTLayoutButton. The layer is
    /// the canonical renderer for both the iOS 17 fallback and newer systems.
    public var borderWidth: CGFloat = 0 {
        didSet { if oldValue != borderWidth { applyCornerAppearance(); updateAppearance() } }
    }

    public var borderColor: UIColor = .clear {
        didSet { if oldValue != borderColor { applyCornerAppearance(); updateAppearance() } }
    }

    public var buttonSizeStyle: SizeStyle = .none {
        didSet { if oldValue != buttonSizeStyle { setNeedsConstraintUpdate() } }
    }
    public var titlePadding: CGFloat = 0 {
        didSet { if oldValue != titlePadding { setNeedsConstraintUpdate() } }
    }

    /// Content insets retained for compatibility with the former PTLayoutButton API.
    /// They participate in intrinsic-size calculation and invalidate the layout
    /// whenever their value changes.
    public var contentEdges: NSDirectionalEdgeInsets = .zero {
        didSet {
            if oldValue != contentEdges {
                setNeedsConstraintUpdate()
            }
        }
    }

    public var clearGlass: Bool = false {
        didSet { if oldValue != clearGlass { updateAppearance() } }
    }

    public var showHightlightActivity: Bool = false
    public var activityColor: UIColor = .systemPurple
    public var loadingCanTap: Bool = false
    
    public var textAlignment: NSTextAlignment = .center {
        didSet { if oldValue != textAlignment { updateAppearance() } }
    }
    
    public var numbersOfLine: Int = 0 {
        didSet { if oldValue != numbersOfLine { updateAppearance() } }
    }
    
    public var textLineBreakMode: NSLineBreakMode = .byCharWrapping {
        didSet { if oldValue != textLineBreakMode { updateAppearance() } }
    }
    
    public var imageContentMode: UIView.ContentMode = .scaleAspectFit {
        didSet { if oldValue != imageContentMode { updateAppearance() } }
    }
        
    // English: Refresh the appearance only after a state transition.
    // Español: Actualiza la apariencia solo después de una transición de estado.
    // 中文：只在状态发生变化后刷新外观，避免不必要的重绘。
    public override var isEnabled: Bool {
        didSet { if oldValue != isEnabled { updateAppearance() } }
    }
    public override var isSelected: Bool {
        didSet { if oldValue != isSelected { updateAppearance() } }
    }
    public override var isHighlighted: Bool {
        didSet { if oldValue != isHighlighted { updateAppearance() } }
    }
        
    fileprivate lazy var imageView: UIImageView = {
        let view = UIImageView()
        view.clipsToBounds = true
        view.isUserInteractionEnabled = false
        return view
    }()
    
    fileprivate lazy var titleLabel: UILabel = {
        let view = UILabel()
        view.isUserInteractionEnabled = true
        view.clipsToBounds = true
        return view
    }()

    /// Public-API-only glass fallback. A UIVisualEffectView keeps clearGlass
    /// useful on iOS 17–25 and remains a safe material fallback on later OSes.
    private lazy var glassBackgroundView: UIVisualEffectView = {
        let view = UIVisualEffectView(effect: UIBlurEffect(style: .systemMaterial))
        view.isUserInteractionEnabled = false
        view.isHidden = true
        return view
    }()
    
    // 🚀 Bug修复：使用单一的手势实例，避免状态切换时无限增加手势对象
    private lazy var labelTapGesture: UITapGestureRecognizer = {
        let tap = UITapGestureRecognizer(target: self, action: #selector(handleLabelTap))
        return tap
    }()
    private let contentLayoutGuide = UILayoutGuide()
    
    // English: Cache the last layout size to avoid rebuilding identical constraints.
    // Español: Guarda el último tamaño para evitar reconstruir restricciones idénticas.
    // 中文：缓存上一次布局尺寸，避免重复创建相同约束。
    private var lastLayoutSize: CGSize = .zero
    private var needsConstraintUpdate: Bool = true
    private var renderedImageToken: String?
    private var lastRenderSignature: String?
    private enum ImageLoadState: Equatable {
        case idle
        case loading(token: String, generation: UInt64)
        case loaded(token: String, generation: UInt64)
        case failed(token: String, generation: UInt64)
    }
    private var imageLoadState: ImageLoadState = .idle
    private var imageLoadGeneration: UInt64 = 0
    private var renderContentRevision: UInt64 = 0
    private var renderStyleRevision: UInt64 = 0
    private var renderLayoutRevision: UInt64 = 0
    private var renderResourceRevision: UInt64 = 0
    private var compatibilityImageLoadID = UUID()
    // English: Every button gets an opaque instance identity; receipts must never
    // be interchangeable merely because the controls share the same class.
    // Español: Cada botón recibe una identidad opaca de instancia; los recibos no
    // pueden confundirse solo porque los controles compartan la misma clase.
    // 中文：每个按钮拥有独立的不透明实例身份，不能因同属一个类型而共享回执。
    private let renderOwnerID = UUID().uuidString
    /// A payload-free proof that asynchronous rendering still belongs to this button state.
    public private(set) lazy var renderReceipt = PTUIRenderReceipt(ownerID: renderOwnerID)
    public private(set) lazy var renderState = PTActionLayoutButtonRenderState(controlStateRawValue: 0,
                                                                                 title: "",
                                                                                 imageToken: "none",
                                                                                 receipt: renderReceipt)
    private lazy var loadingIndicator: UIActivityIndicatorView = {
        let view = UIActivityIndicatorView(style: .medium)
        view.hidesWhenStopped = true
        view.isUserInteractionEnabled = false
        return view
    }()
    private var loadingIndicatorColor: UIColor = .white
    private var loadingAccessibilityTraits: UIAccessibilityTraits?
    private var loadingAccessibilityValue: String?
    private lazy var loadingCoordinator = PTControlLoadingCoordinator(
        isInteractionEnabled: { [weak self] in self?.isUserInteractionEnabled ?? false },
        setInteractionEnabled: { [weak self] isEnabled in self?.isUserInteractionEnabled = isEnabled },
        beginPresentation: { [weak self] in self?.applyLoadingPresentation() },
        endPresentation: { [weak self] in self?.restoreLoadingPresentation() },
        shouldDisableInteraction: { [weak self] in !(self?.loadingCanTap ?? false) }
    )

    public var isLoading: Bool { loadingCoordinator.isLoading }

    private struct LayoutMetrics {
        let imageSize: CGSize
        let titleSize: CGSize
        let spacing: CGFloat
        let horizontalInsets: CGFloat
        let verticalInsets: CGFloat
        let titleInset: CGFloat
    }

    private func makeLayoutMetrics(for availableSize: CGSize? = nil) -> LayoutMetrics {
        let size = availableSize ?? CGSize(width: CGFloat.greatestFiniteMagnitude,
                                           height: CGFloat.greatestFiniteMagnitude)
        let titleSize = getKitTitleSize(lineSpacing: labelLineSpace,
                                        height: max(0, size.height),
                                        width: max(0, size.width))
        return LayoutMetrics(
            imageSize: CGSize(width: max(0, imageSize.width), height: max(0, imageSize.height)),
            titleSize: titleSize,
            spacing: max(0, midSpacing),
            horizontalInsets: max(0, contentEdges.leading) + max(0, contentEdges.trailing),
            verticalInsets: max(0, contentEdges.top) + max(0, contentEdges.bottom),
            titleInset: max(0, titlePadding) * 2)
    }
    
    public override var intrinsicContentSize: CGSize {
        let metrics = makeLayoutMetrics()
        let titleSize = metrics.titleSize
        let safeImageSize = metrics.imageSize
        let horizontalInsets = metrics.horizontalInsets
        let verticalInsets = metrics.verticalInsets
        let titleInset = metrics.titleInset
        
        switch layoutStyle {
        case .image:
            // 单图模式下，固有尺寸就是图片尺寸
            return CGSize(width: safeImageSize.width + horizontalInsets,
                          height: safeImageSize.height + verticalInsets)
        case .title:
            return CGSize(width: titleSize.width + horizontalInsets + titleInset,
                          height: titleSize.height + verticalInsets)
        case .leftImageRightTitle, .leftTitleRightImage:
            let width = safeImageSize.width + max(0, midSpacing) + titleSize.width + horizontalInsets + titleInset
            let height = max(safeImageSize.height, titleSize.height) + verticalInsets
            return CGSize(width: width, height: height)
        case .upImageDownTitle, .upTitleDownImage:
            let width = max(safeImageSize.width, titleSize.width + titleInset) + horizontalInsets
            let height = safeImageSize.height + max(0, midSpacing) + titleSize.height + verticalInsets
            return CGSize(width: width, height: height)
        default:
            return super.intrinsicContentSize
        }
    }

    public override init(frame: CGRect) {
        super.init(frame: frame)
        commonInit()
    }
    
    public required init?(coder: NSCoder) {
        super.init(coder: coder)
        commonInit()
    }

    private func commonInit() {
        addLayoutGuide(contentLayoutGuide)
        addSubviews([imageView, titleLabel])
        isAccessibilityElement = true
        accessibilityTraits = .button
        applyCornerAppearance()
        updateAppearance()
    }

    private func applyCornerAppearance() {
        let radius: CGFloat
        switch cornerStyle {
        case .capsule:
            radius = max(bounds.height, 0) / 2
        case .small:
            radius = cornerRadius > 0 ? cornerRadius : 4
        case .medium:
            radius = cornerRadius > 0 ? cornerRadius : 8
        case .large:
            radius = cornerRadius > 0 ? cornerRadius : 16
        case .fixed, .dynamic:
            radius = max(0, cornerRadius)
        case .none:
            radius = 0
        }
        layer.cornerRadius = radius
        layer.masksToBounds = radius > 0
        layer.borderWidth = borderWidth.isFinite ? max(0, borderWidth) : 0
        layer.borderColor = borderColor.resolvedColor(with: traitCollection).cgColor
    }

    // English: Let UIKit create the context-menu interaction and reuse the shared provider.
    // Español: Permite que UIKit cree la interacción de menú contextual y reutiliza el proveedor compartido.
    // 中文：让 UIKit 创建 context-menu interaction，并复用统一的菜单提供器。
    public override func contextMenuInteraction(_ interaction: UIContextMenuInteraction,
                                                configurationForMenuAtLocation location: CGPoint) -> UIContextMenuConfiguration? {
        PTControlMenuCoordinator.configuration(for: self, location: location)
    }

    /// English: Hides only the action content and keeps the existing layout constraints intact.
    /// Español: Oculta solo el contenido de acción y conserva las restricciones existentes.
    /// 中文：只隐藏动作内容，保持现有布局约束不变。
    private func applyLoadingPresentation() {
        loadingAccessibilityTraits = accessibilityTraits
        loadingAccessibilityValue = accessibilityValue
        if loadingIndicator.superview == nil {
            addSubview(loadingIndicator)
            loadingIndicator.snp.makeConstraints { make in
                make.center.equalToSuperview()
            }
        }
        imageView.alpha = 0
        titleLabel.alpha = 0
        loadingIndicator.color = loadingIndicatorColor
        loadingIndicator.startAnimating()
        accessibilityValue = "Loading"
        if !loadingCanTap {
            accessibilityTraits.insert(.notEnabled)
        }
    }

    private func restoreLoadingPresentation() {
        loadingIndicator.stopAnimating()
        imageView.alpha = 1
        titleLabel.alpha = 1
        accessibilityValue = loadingAccessibilityValue
        if let loadingAccessibilityTraits {
            accessibilityTraits = loadingAccessibilityTraits
        }
        self.loadingAccessibilityTraits = nil
        self.loadingAccessibilityValue = nil
    }

    /// English: Starts loading without changing the UIControl inheritance contract.
    /// Español: Inicia la carga sin cambiar el contrato de herencia de UIControl.
    /// 中文：在不改变 UIControl 继承关系的前提下开始加载。
    public func startLoading(indicatorColor: UIColor = .white) {
        loadingIndicatorColor = indicatorColor
        _ = loadingCoordinator.start()
    }

    public func stopLoading() {
        loadingCoordinator.stop()
    }

    @discardableResult
    public func performAsync(_ operation: @escaping @MainActor @Sendable () async throws -> Void,
                             completion: @escaping @MainActor @Sendable (Bool) -> Void = { _ in }) -> Task<Void, Never> {
        loadingCoordinator.perform(operation, completion: completion)
    }

    public func cancelLoading() {
        loadingCoordinator.cancel()
    }

    private func setNeedsConstraintUpdate() {
        needsConstraintUpdate = true
        renderLayoutRevision &+= 1
        updateRenderReceipt()
        invalidateIntrinsicContentSize()
        setNeedsLayout()
        updateAppearance()
    }

    private func updateRenderReceipt() {
        renderReceipt = PTUIRenderReceipt(
            ownerID: renderOwnerID,
            contentRevision: renderContentRevision,
            styleRevision: renderStyleRevision,
            layoutRevision: renderLayoutRevision,
            resourceRevision: renderResourceRevision)
    }
    
    // English: Rebuild SnapKit constraints only when the bounds or layout values change.
    // Español: Reconstruye las restricciones de SnapKit solo cuando cambian los límites o el diseño.
    // 中文：仅在尺寸或布局属性变化时重建 SnapKit 约束。
    public override func layoutSubviews() {
        super.layoutSubviews()

        if cornerStyle == .capsule {
            applyCornerAppearance()
        }
        
        // English: Avoid repeated constraint work during ordinary layout passes.
        // Español: Evita recalcular restricciones durante los ciclos de diseño normales.
        // 中文：避免普通布局周期中重复计算约束。
        if bounds.size != lastLayoutSize || needsConstraintUpdate {
            lastLayoutSize = bounds.size
            needsConstraintUpdate = false
            updateLayoutConstraints()
            updateAppearance()
        }
    }
    
    // English: Keep the layout calculation in one place so every state uses the same rules.
    // Español: Mantén el cálculo del diseño en un solo lugar para que todos los estados usen las mismas reglas.
    // 中文：将布局计算集中到一个入口，保证所有状态使用相同规则。
    private func updateLayoutConstraints() {
        let leadingInset = max(0, contentEdges.leading)
        let trailingInset = max(0, contentEdges.trailing)
        let topInset = max(0, contentEdges.top)
        let bottomInset = max(0, contentEdges.bottom)
        contentLayoutGuide.snp.remakeConstraints { make in
            make.left.equalToSuperview().offset(leadingInset)
            make.right.equalToSuperview().inset(trailingInset)
            make.top.equalToSuperview().offset(topInset)
            make.bottom.equalToSuperview().inset(bottomInset)
        }
        let metrics = makeLayoutMetrics(for: bounds.size)
        let safeImageSize = metrics.imageSize
        let safeSpacing = metrics.spacing
        let availableWidth = max(0, bounds.width - metrics.horizontalInsets)
        let availableHeight = max(0, bounds.height - metrics.verticalInsets)

        switch layoutStyle {
        case .leftImageRightTitle:
            imageView.isHidden = false
            titleLabel.isHidden = false

            let maxWidth = max(0, availableWidth - safeImageSize.width - safeSpacing)
            let measuredTitleWidth = max(0, metrics.titleSize.width + metrics.titleInset + 5)
            let titleWidth = min(measuredTitleWidth, maxWidth)
            let labelX = max(0, (availableWidth - (safeImageSize.width + safeSpacing + titleWidth)) / 2)
            
            let isRTL = effectiveUserInterfaceLayoutDirection == .rightToLeft
            if isRTL {
                titleLabel.snp.remakeConstraints { make in
                    make.width.equalTo(titleWidth)
                    make.top.bottom.equalTo(contentLayoutGuide)
                    make.left.equalTo(contentLayoutGuide).inset(labelX)
                }
                imageView.snp.remakeConstraints { make in
                    make.left.equalTo(self.titleLabel.snp.right).offset(safeSpacing)
                    make.size.equalTo(safeImageSize)
                    make.centerY.equalTo(contentLayoutGuide)
                }
            } else {
                imageView.snp.remakeConstraints { make in
                    make.left.equalTo(contentLayoutGuide).inset(labelX)
                    make.size.equalTo(safeImageSize)
                    make.centerY.equalTo(contentLayoutGuide)
                }
                titleLabel.snp.remakeConstraints { make in
                    make.width.equalTo(titleWidth)
                    make.top.bottom.equalTo(contentLayoutGuide)
                    make.left.equalTo(self.imageView.snp.right).offset(safeSpacing)
                }
            }
            
        case .leftTitleRightImage:
            imageView.isHidden = false
            titleLabel.isHidden = false

            let maxWidth = max(0, availableWidth - safeImageSize.width - safeSpacing)
            let measuredTitleWidth = max(0, metrics.titleSize.width + metrics.titleInset + 5)
            let titleWidth = min(measuredTitleWidth, maxWidth)
            let labelX = max(0, (availableWidth - (safeImageSize.width + safeSpacing + titleWidth)) / 2)
            
            let isRTL = effectiveUserInterfaceLayoutDirection == .rightToLeft
            if isRTL {
                imageView.snp.remakeConstraints { make in
                    make.left.equalTo(contentLayoutGuide).inset(labelX)
                    make.size.equalTo(safeImageSize)
                    make.centerY.equalTo(contentLayoutGuide)
                }
                titleLabel.snp.remakeConstraints { make in
                    make.width.equalTo(titleWidth)
                    make.top.bottom.equalTo(contentLayoutGuide)
                    make.left.equalTo(self.imageView.snp.right).offset(safeSpacing)
                }
            } else {
                titleLabel.snp.remakeConstraints { make in
                    make.width.equalTo(titleWidth)
                    make.top.bottom.equalTo(contentLayoutGuide)
                    make.left.equalTo(contentLayoutGuide).inset(labelX)
                }
                imageView.snp.remakeConstraints { make in
                    make.left.equalTo(self.titleLabel.snp.right).offset(safeSpacing)
                    make.size.equalTo(safeImageSize)
                    make.centerY.equalTo(contentLayoutGuide)
                }
            }
            
        case .upImageDownTitle:
            imageView.isHidden = false
            titleLabel.isHidden = false

            let maxHeight = max(0, availableHeight - safeImageSize.height - safeSpacing)
            let measuredTitleHeight = max(0, metrics.titleSize.height + 5)
            let titleHeight = min(measuredTitleHeight, maxHeight)
            let labelY = max(0, (availableHeight - (titleHeight + safeImageSize.height + safeSpacing)) / 2)
            imageView.snp.remakeConstraints { make in
                make.centerX.equalTo(contentLayoutGuide)
                make.size.equalTo(safeImageSize)
                make.top.equalTo(contentLayoutGuide).inset(labelY)
            }

            titleLabel.snp.remakeConstraints { make in
                make.left.right.equalTo(contentLayoutGuide)
                make.top.equalTo(self.imageView.snp.bottom).offset(safeSpacing)
                make.height.equalTo(titleHeight)
            }
            
        case .upTitleDownImage:
            imageView.isHidden = false
            titleLabel.isHidden = false
            
            let maxHeight = max(0, availableHeight - safeImageSize.height - safeSpacing)
            let measuredTitleHeight = max(0, metrics.titleSize.height + 5)
            let titleHeight = min(measuredTitleHeight, maxHeight)
            let labelY = max(0, (availableHeight - (titleHeight + safeImageSize.height + safeSpacing)) / 2)

            titleLabel.snp.remakeConstraints { make in
                make.left.right.equalTo(contentLayoutGuide)
                make.top.equalTo(contentLayoutGuide).inset(labelY)
                make.height.equalTo(titleHeight)
            }
            
            imageView.snp.remakeConstraints { make in
                make.centerX.equalTo(contentLayoutGuide)
                make.size.equalTo(safeImageSize)
                make.top.equalTo(self.titleLabel.snp.bottom).offset(safeSpacing)
            }
            
        case .title:
            titleLabel.isHidden = false
            imageView.isHidden = true
            
            titleLabel.snp.remakeConstraints { make in
                make.edges.equalTo(contentLayoutGuide) // 简写
            }
            
        case .image:
            titleLabel.isHidden = true
            imageView.isHidden = false

            imageView.snp.remakeConstraints { make in
                make.centerX.centerY.equalTo(contentLayoutGuide)
                make.size.equalTo(safeImageSize)
                make.edges.equalTo(contentLayoutGuide).priority(.high)
            }
            
        default:
            imageView.isHidden = true
            titleLabel.isHidden = true
        }
    }
    
    fileprivate var normalString = ""
    fileprivate var highlightedString = ""
    fileprivate var disabledString = ""
    fileprivate var selectedString = ""
    public var currentString = ""

    public var normalTitle: String {
        get { normalString }
        set {
            guard normalString != newValue else { return }
            normalString = newValue
            selectedString = newValue
            updateAppearance()
        }
    }

    public var selectedTitle: String {
        get { selectedString.isEmpty ? normalString : selectedString }
        set { if selectedString != newValue { selectedString = newValue; updateAppearance() } }
    }

    public var hightlightTitle: String {
        get { highlightedString.isEmpty ? normalString : highlightedString }
        set { if highlightedString != newValue { highlightedString = newValue; updateAppearance() } }
    }

    public var disabledTitle: String {
        get { disabledString.isEmpty ? normalString : disabledString }
        set { if disabledString != newValue { disabledString = newValue; updateAppearance() } }
    }
    
    public var normalImage: Any? {
        didSet { updateAppearance() }
    }
    public var highlightedImage: Any? {
        didSet { updateAppearance() }
    }
    public var disabledImage: Any? {
        didSet { updateAppearance() }
    }
    public var selectedImage: Any? {
        didSet { updateAppearance() }
    }

    public var hightlightImage: Any? {
        get { highlightedImage }
        set { highlightedImage = newValue }
    }
    public var currentImage: Any? = nil

    public var normalTitleColor: UIColor = .black {
        didSet { if oldValue != normalTitleColor { updateAppearance() } }
    }
    public var highlightedTitleColor: UIColor = .black {
        didSet { if oldValue != highlightedTitleColor { updateAppearance() } }
    }
    public var disabledTitleColor: UIColor = .black {
        didSet { if oldValue != disabledTitleColor { updateAppearance() } }
    }
    public var selectedTitleColor: UIColor = .black {
        didSet { if oldValue != selectedTitleColor { updateAppearance() } }
    }
    public var currentTitleColor: UIColor = .black

    public var hightlightTitleColor: UIColor {
        get { highlightedTitleColor }
        set { highlightedTitleColor = newValue }
    }

    fileprivate var normalFont: UIFont = .systemFont(ofSize: 14) // 假设你内部的 .appfont
    fileprivate var highlightedFont: UIFont?
    fileprivate var disabledFont: UIFont?
    fileprivate var selectedFont: UIFont?
    public var currentFont: UIFont = .systemFont(ofSize: 14)

    public var normalTitleFont: UIFont {
        get { normalFont }
        set { if normalFont != newValue { normalFont = newValue; updateAppearance() } }
    }

    public var selectedTitleFont: UIFont {
        get { selectedFont ?? normalFont }
        set { if selectedFont != newValue { selectedFont = newValue; updateAppearance() } }
    }

    public var hightlightTitleFont: UIFont {
        get { highlightedFont ?? normalFont }
        set { if highlightedFont != newValue { highlightedFont = newValue; updateAppearance() } }
    }

    public var disabledTitleFont: UIFont {
        get { disabledFont ?? normalFont }
        set { if disabledFont != newValue { disabledFont = newValue; updateAppearance() } }
    }
    
    fileprivate var normalBGColor: UIColor = .clear
    fileprivate var highlightedBGColor: UIColor = .clear
    fileprivate var disabledBGColor: UIColor = .clear
    fileprivate var selectedBGColor: UIColor = .clear
    public var currentBGColor: UIColor = .clear

    public var configBackgroundColor: UIColor {
        get { normalBGColor }
        set { if normalBGColor != newValue { normalBGColor = newValue; updateAppearance() } }
    }

    public var configBackgroundSelectedColor: UIColor {
        get { selectedBGColor }
        set { if selectedBGColor != newValue { selectedBGColor = newValue; updateAppearance() } }
    }

    public var configBackgroundHightlightColor: UIColor {
        get { highlightedBGColor }
        set { if highlightedBGColor != newValue { highlightedBGColor = newValue; updateAppearance() } }
    }

    public var configBackgroundDisableColor: UIColor {
        get { disabledBGColor }
        set { if disabledBGColor != newValue { disabledBGColor = newValue; updateAppearance() } }
    }

    fileprivate var normalAtt: PTRichText?
    fileprivate var highlightedAtt: PTRichText?
    fileprivate var disabledAtt: PTRichText?
    fileprivate var selectedAtt: PTRichText?
    public var currentAtt: PTRichText? = nil

    public var progressLayerRadius: CGFloat = 0
    public var progressLayerTopLeft: CGFloat = 0
    public var progressLayerTopRight: CGFloat = 0
    public var progressLayerBottomLeft: CGFloat = 0
    public var progressLayerBottomRight: CGFloat = 0
    public var progressLayerCorner: UIRectCorner = .allCorners
    public var progressLayerCapsule: Bool = false
    public var progressLayerBorderWidth: CGFloat = PTAppBaseConfig.share.loadImageProgressBorderWidth
    public var progressLayerBorderColor: UIColor = PTAppBaseConfig.share.loadImageProgressBorderColor
    public var progressLayerShowValueLabel: Bool = PTAppBaseConfig.share.loadImageShowValueLabel
    public var progressLayerValueLabelFont: UIFont = PTAppBaseConfig.share.loadImageShowValueFont
    public var progressLayerValueLabelColor: UIColor = PTAppBaseConfig.share.loadImageShowValueColor
    public var progressLayerUniCount: Int = PTAppBaseConfig.share.loadImageShowValueUniCount
    
    // English: Render the complete appearance for the current control state.
    // Español: Renderiza la apariencia completa del estado actual del control.
    // 中文：根据当前控件状态完整渲染外观。
    private func updateAppearance() {
        let controlState = state
        let currentState: UIControl.State
        if controlState.contains(.disabled) {
            currentState = .disabled
        } else if controlState.contains(.highlighted) {
            currentState = .highlighted
        } else if controlState.contains(.selected) {
            currentState = .selected
        } else {
            currentState = .normal
        }

        switch currentState {
        case .normal:
            currentString = normalString
            currentImage = normalImage
            currentTitleColor = normalTitleColor
            currentFont = normalFont
            currentBGColor = normalBGColor
            currentAtt = normalAtt
        case .highlighted:
            currentString = highlightedString.isEmpty ? normalString : highlightedString
            currentImage = highlightedImage ?? normalImage
            currentTitleColor = highlightedTitleColor
            currentFont = highlightedFont ?? normalFont
            currentBGColor = highlightedBGColor
            currentAtt = highlightedAtt
        case .disabled:
            currentString = disabledString.isEmpty ? normalString : disabledString
            currentImage = disabledImage ?? normalImage
            currentTitleColor = disabledTitleColor
            currentFont = disabledFont ?? normalFont
            currentBGColor = disabledBGColor
            currentAtt = disabledAtt
        case .selected:
            currentString = selectedString.isEmpty ? normalString : selectedString
            currentImage = selectedImage ?? normalImage
            currentTitleColor = selectedTitleColor
            currentFont = selectedFont ?? normalFont
            currentBGColor = selectedBGColor
            currentAtt = selectedAtt
        default:
            currentString = normalString
            currentImage = normalImage
            currentTitleColor = normalTitleColor
            currentFont = normalFont
            currentBGColor = normalBGColor
            currentAtt = normalAtt
        }

        let imageToken = imageSourceToken(currentImage,
                                          targetSize: resolvedImageTargetSize())
        let renderSignature = makeRenderSignature(for: controlState, imageToken: imageToken)
        guard lastRenderSignature != renderSignature else { return }
        lastRenderSignature = renderSignature
        
        titleLabel.numberOfLines = numbersOfLine
        
        if let att = currentAtt {
            titleLabel.attributedText = att.value
            
            if !(titleLabel.gestureRecognizers?.contains(labelTapGesture) ?? false) {
                titleLabel.addGestureRecognizer(labelTapGesture)
            }
        } else {
            let nameAtt: PTRichText = """
                        \(wrap: .embedding("""
                        \(self.currentString,.foreground(self.currentTitleColor),.font(self.currentFont),.paragraph(.alignment(self.textAlignment),.lineSpacing(self.labelLineSpace),.lineBreakMode(self.textLineBreakMode)))
                        """))
                        """
            self.titleLabel.attributedText = nameAtt.value
            if !(titleLabel.gestureRecognizers?.contains(labelTapGesture) ?? false) {
                titleLabel.addGestureRecognizer(labelTapGesture)
            }
        }
        
        backgroundColor = clearGlass ? .clear : currentBGColor
        applyGlassBackground(isVisible: clearGlass)
        applyCornerAppearance()
        imageView.contentMode = self.imageContentMode
        
        if renderedImageToken != imageToken {
            renderedImageToken = imageToken
            renderResourceRevision &+= 1
            imageLoadGeneration &+= 1
            imageView.cancelImageLoad()
            imageView.image = nil
            imageLoadState = .idle
        }

        if let currentImage {
            let shouldStartImageLoad: Bool
            switch imageLoadState {
            case .loading(let token, _), .loaded(let token, _), .failed(let token, _):
                shouldStartImageLoad = token != imageToken
            case .idle:
                shouldStartImageLoad = true
            }

            if shouldStartImageLoad {
                imageLoadGeneration &+= 1
                let generation = imageLoadGeneration
                imageLoadState = .loading(token: imageToken, generation: generation)
                imageView.cancelImageLoad()
                imageView.image = nil
            imageView.loadImage(contentData: currentImage,
                                radius: self.progressLayerRadius,
                                topLeft: self.progressLayerTopLeft,
                                topRight: self.progressLayerTopRight,
                                bottomLeft: self.progressLayerBottomLeft,
                                bottomRight: self.progressLayerBottomRight,
                                corner: self.progressLayerCorner,
                                capsule: self.progressLayerCapsule,
                                borderWidth: self.progressLayerBorderWidth,
                                borderColor: self.progressLayerBorderColor,
                                showValueLabel: self.progressLayerShowValueLabel,
                                valueLabelFont: self.progressLayerValueLabelFont,
                                valueLabelColor: self.progressLayerValueLabelColor,
                                uniCount: self.progressLayerUniCount,
                                targetSize: resolvedImageTargetSize(),
                                loadFinish: { [weak self] result in
                guard let self,
                      self.renderedImageToken == imageToken,
                      self.imageLoadGeneration == generation else { return }
                if result.firstImage != nil {
                    self.imageLoadState = .loaded(token: imageToken, generation: generation)
                } else {
                    self.imageLoadState = .failed(token: imageToken, generation: generation)
                }
            })
            }
        } else {
            imageLoadGeneration &+= 1
            imageLoadState = .idle
        }
        
        accessibilityLabel = currentString
        accessibilityValue = currentState == .disabled ? "Disabled" : nil
        renderContentRevision &+= 1
        renderStyleRevision &+= 1
        updateRenderReceipt()
        renderState = PTActionLayoutButtonRenderState(controlStateRawValue: controlState.rawValue,
                                                       title: currentString,
                                                       imageToken: imageToken,
                                                       receipt: renderReceipt)
        setNeedsLayout()
    }

    private func makeRenderSignature(for state: UIControl.State, imageToken: String) -> String {
        let fontSignature = "\(currentFont.fontName):\(currentFont.pointSize):\(currentFont.fontDescriptor.symbolicTraits.rawValue)"
        let backgroundSignature = String(describing: currentBGColor)
        let titleColorSignature = String(describing: currentTitleColor)

        // Keep each conversion separate. A large heterogeneous-looking array
        // of interpolated values makes Swift's type checker spend excessive
        // time inferring the element type in this hot path.
        let stateToken = renderValueToken(state.rawValue)
        let layoutToken = renderValueToken(layoutStyle.rawValue)
        let imageWidthToken = renderValueToken(imageSize.width)
        let imageHeightToken = renderValueToken(imageSize.height)
        let spacingToken = renderValueToken(midSpacing)
        let lineSpacingToken = renderValueToken(labelLineSpace)
        let alignmentToken = renderValueToken(textAlignment.rawValue)
        let lineCountToken = renderValueToken(numbersOfLine)
        let lineBreakToken = renderValueToken(textLineBreakMode.rawValue)
        let imageContentModeToken = renderValueToken(imageContentMode.rawValue)
        let leadingInsetToken = renderValueToken(contentEdges.leading)
        let trailingInsetToken = renderValueToken(contentEdges.trailing)
        let topInsetToken = renderValueToken(contentEdges.top)
        let bottomInsetToken = renderValueToken(contentEdges.bottom)
        let titlePaddingToken = renderValueToken(titlePadding)
        let attributedTitleToken = currentAtt?.value.string ?? ""

        let components: [String] = [
            stateToken,
            currentString,
            imageToken,
            fontSignature,
            titleColorSignature,
            backgroundSignature,
            layoutToken,
            imageWidthToken,
            imageHeightToken,
            spacingToken,
            lineSpacingToken,
            alignmentToken,
            lineCountToken,
            lineBreakToken,
            imageContentModeToken,
            leadingInsetToken,
            trailingInsetToken,
            topInsetToken,
            bottomInsetToken,
            titlePaddingToken,
            attributedTitleToken
        ]
        return components.joined(separator: "|")
    }

    private func renderValueToken<T>(_ value: T) -> String {
        String(describing: value)
    }

    private func resolvedImageTargetSize() -> CGSize? {
        let explicitSize = CGSize(width: max(0, imageSize.width), height: max(0, imageSize.height))
        if explicitSize.width > 0, explicitSize.height > 0,
           explicitSize.width.isFinite, explicitSize.height.isFinite {
            return explicitSize
        }
        let boundsSize = bounds.size
        guard boundsSize.width > 0, boundsSize.height > 0,
              boundsSize.width.isFinite, boundsSize.height.isFinite else {
            return nil
        }
        return boundsSize
    }

    private func imageSourceToken(_ source: Any?, targetSize: CGSize?) -> String {
        guard let source else { return "none" }
        let sizeToken: String
        if let targetSize {
            let widthToken = renderValueToken(targetSize.width)
            let heightToken = renderValueToken(targetSize.height)
            sizeToken = widthToken + "x" + heightToken
        } else {
            sizeToken = "automatic"
        }

        let processingComponents: [String] = [
            renderValueToken(progressLayerRadius),
            renderValueToken(progressLayerTopLeft),
            renderValueToken(progressLayerTopRight),
            renderValueToken(progressLayerBottomLeft),
            renderValueToken(progressLayerBottomRight),
            renderValueToken(progressLayerBorderWidth),
            renderValueToken(progressLayerUniCount),
            renderValueToken(progressLayerCapsule)
        ]
        let processingToken = processingComponents.joined(separator: ",")
        let prefix = "size:" + sizeToken + "|processing:" + processingToken + "|"
        if let image = source as? UIImage {
            let imageIdentifier = String(describing: ObjectIdentifier(image))
            let imageWidth = renderValueToken(image.size.width)
            let imageHeight = renderValueToken(image.size.height)
            return prefix + "image:" + imageIdentifier + ":" + imageWidth + "x" + imageHeight
        }
        if let url = source as? URL {
            return prefix + "url:" + url.absoluteString
        }
        if let string = source as? String {
            return prefix + "string:" + string
        }
        if let data = source as? Data {
            let dataCount = renderValueToken(data.count)
            let dataHash = renderValueToken(data.hashValue)
            return prefix + "data:" + dataCount + ":" + dataHash
        }
        return prefix + String(reflecting: source)
    }

    private func applyGlassBackground(isVisible: Bool) {
        if isVisible {
            if glassBackgroundView.superview == nil {
                insertSubview(glassBackgroundView, at: 0)
                glassBackgroundView.snp.makeConstraints { make in
                    make.edges.equalToSuperview()
                }
            }
            glassBackgroundView.isHidden = false
        } else {
            glassBackgroundView.isHidden = true
        }
    }
    
    @objc private func handleLabelTap() {
        guard isEnabled, (!isLoading || loadingCanTap) else { return }
        self.sendActions(for: .touchUpInside)
    }
    
    public func getKitTitleSize(lineSpacing:CGFloat = 2.5,
                                height:CGFloat = CGFloat.greatestFiniteMagnitude,
                                width:CGFloat = CGFloat.greatestFiniteMagnitude) -> CGSize {
        if let att = currentAtt {
            return att.value.sizeOfAttributedString()
        } else {
            return UIView.sizeFor(string: currentString, font: currentFont,lineSpacing: lineSpacing,height: height,width: width)
        }
    }
    
    public func getKitCurrentDimension(lineSpacing:CGFloat = 2.5,
                                       height:CGFloat = CGFloat.greatestFiniteMagnitude,
                                       width:CGFloat = CGFloat.greatestFiniteMagnitude) -> CGFloat {
        var total:CGFloat = 0
        switch layoutStyle {
        case .leftImageRightTitle,.leftTitleRightImage:
            total = self.getKitTitleSize(lineSpacing: lineSpacing,height: height,width: width).width + 5 + imageSize.width + midSpacing
        case .title:
            total = self.getKitTitleSize(lineSpacing: lineSpacing,height: height,width: width).width + 5
        default:
            total = self.getKitTitleSize(lineSpacing: lineSpacing,height: height,width: width).height + 5 + imageSize.height + midSpacing
        }
        return total
    }

    public override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        let margin: CGFloat = actionMargin
        // 以自身 bounds 为基础的可点击区域
        var largerBounds = bounds.insetBy(dx: -margin, dy: -margin)
        
        // 🚀 Bug修复（核心）：主动将子视图的 Frame 纳入可点击范围！
        // 如果 Button 自身没有被撑开 (bounds = 0)，但图片显示出来了，只要点击在图片上就能响应。
        if !imageView.isHidden {
            let imageBounds = imageView.frame.insetBy(dx: -margin, dy: -margin)
            largerBounds = largerBounds.union(imageBounds)
        }
        
        if !titleLabel.isHidden {
            let titleBounds = titleLabel.frame.insetBy(dx: -margin, dy: -margin)
            largerBounds = largerBounds.union(titleBounds)
        }
        
        return largerBounds.contains(point)
    }
}

public extension PTActionLayoutButton {
    
    func setBackgroundColor(_ color:UIColor,state:UIControl.State) {
        switch state {
        case .normal:
            normalBGColor = color
        case .highlighted:
            highlightedBGColor = color
        case .disabled:
            disabledBGColor = color
        case .selected:
            selectedBGColor = color
        default:
            break
        }
        updateAppearance()
    }
    
    func setTitleColor(_ titleColor:UIColor,state:UIControl.State) {
        switch state {
        case .normal:
            normalTitleColor = titleColor
        case .highlighted:
            highlightedTitleColor = titleColor
        case .disabled:
            disabledTitleColor = titleColor
        case .selected:
            selectedTitleColor = titleColor
        default:
            break
        }
        updateAppearance()
    }
    
    func setTitle(_ title:String,state:UIControl.State) {
        switch state {
        case .normal:
            normalString = title
        case .highlighted:
            highlightedString = title
        case .disabled:
            disabledString = title
        case .selected:
            selectedString = title
        default:
            break
        }
        updateAppearance()
    }
    
    func setTitleFont(_ font:UIFont,state:UIControl.State) {
        switch state {
        case .normal:
            normalFont = font
        case .highlighted:
            highlightedFont = font
        case .disabled:
            disabledFont = font
        case .selected:
            selectedFont = font
        default:
            break
        }
        updateAppearance()
    }

    func setImage(_ image:Any?,state:UIControl.State) {
        switch state {
        case .normal:
            normalImage = image
        case .highlighted:
            highlightedImage = image
        case .disabled:
            disabledImage = image
        case .selected:
            selectedImage = image
        default:
            break
        }
        updateAppearance()
    }

    /// Compatibility loader for callers migrated from PTLayoutButton. The
    /// result is still committed through the canonical button state/token path.
    @MainActor
    func layoutLoadImage(contentData: Any,
                                iCloudDocumentName: String = "",
                                borderWidth: CGFloat? = nil,
                                borderColor: UIColor? = nil,
                                showValueLabel: Bool? = nil,
                                valueLabelFont: UIFont? = nil,
                                valueLabelColor: UIColor? = nil,
                                uniCount: Int? = nil,
                                emptyImage: UIImage? = nil,
                                controlState: UIControl.State = .normal) {
        let requestID = UUID()
        compatibilityImageLoadID = requestID
        imageView.loadImage(contentData: contentData,
                            iCloudDocumentName: iCloudDocumentName,
                            borderWidth: borderWidth,
                            borderColor: borderColor,
                            showValueLabel: showValueLabel,
                            valueLabelFont: valueLabelFont,
                            valueLabelColor: valueLabelColor,
                            uniCount: uniCount,
                            emptyImage: emptyImage,
                            loadFinish: { [weak self] result in
            guard let self, self.compatibilityImageLoadID == requestID else { return }
            setImage(result.firstImage ?? emptyImage, state: controlState)
        })
    }
    
    func setAtt(_ att:PTRichText?,state:UIControl.State) {
        switch state {
        case .normal:
            normalAtt = att
        case .highlighted:
            highlightedAtt = att
        case .disabled:
            disabledAtt = att
        case .selected:
            selectedAtt = att
        default:
            break
        }
        updateAppearance()
    }
}

@MainActor
extension PTActionLayoutButton: PTNativeControlMenuHost {}

extension NSAttributedString {
    func containsAction() -> Bool {
        var hasAction = false
        self.enumerateAttributes(in: NSRange(location: 0, length: self.length), options: []) { attrs, _, stop in
            if attrs.keys.contains(where: { key in
                // 檢查任一 key 表示為 action attribute
                String(describing: key).contains("action")
            }) {
                hasAction = true
                stop.pointee = true
            }
        }
        return hasAction
    }
}

public typealias PTControlTouchedBlock = (_ sender:PTActionLayoutButton) -> Void

public extension PTActionLayoutButton {
    
    @objc func addActionHandlers(handler:@escaping PTControlTouchedBlock) {
        self.addActionHandler(for: .touchUpInside) { [weak self] (sender:PTActionLayoutButton) in
            handler(sender)
            self?.updateAppearance()
        }
    }

    @objc func removeTargetAndAction() {
        removeTarget(nil, action: nil, for: .allEvents)
    }

}
