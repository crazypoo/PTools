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
    
    private var configuredMidSpacing: CGFloat = 0
    private var hasExplicitMidSpacing = false
    public var midSpacing: CGFloat {
        get { configuredMidSpacing }
        set {
            let oldResolvedValue = resolvedMidSpacing
            hasExplicitMidSpacing = true
            configuredMidSpacing = newValue
            if oldResolvedValue != resolvedMidSpacing {
                setNeedsConstraintUpdate()
            }
        }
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

    /// Uses the legacy `textAlignment` value when set to `.automatic`; the
    /// explicit style is the single canonical alignment override.
    public var titleAlignmentStyle: TitleAlignmentStyle = .automatic {
        didSet { if oldValue != titleAlignmentStyle { updateAppearance() } }
    }

    public var titlePadding: CGFloat = 0 {
        didSet { if oldValue != titlePadding { setNeedsConstraintUpdate() } }
    }

    /// Content insets retained for compatibility with the former PTLayoutButton API.
    /// They participate in intrinsic-size calculation and invalidate the layout
    /// whenever their value changes.
    private var configuredContentEdges: NSDirectionalEdgeInsets = .zero
    private var hasExplicitContentEdges = false
    public var contentEdges: NSDirectionalEdgeInsets {
        get { configuredContentEdges }
        set {
            let oldResolvedValue = resolvedContentEdges
            hasExplicitContentEdges = true
            configuredContentEdges = newValue
            if oldResolvedValue != resolvedContentEdges {
                setNeedsConstraintUpdate()
            }
        }
    }

    public var clearGlass: Bool = false {
        didSet { if oldValue != clearGlass { updateAppearance() } }
    }

    public var showHightlightActivity: Bool = false
    public var activityColor: UIColor = .systemPurple
    public var loadingCanTap: Bool = false {
        didSet {
            if oldValue != loadingCanTap {
                loadingCoordinator.updateInteractionPolicy()
                updateAppearance()
            }
        }
    }
    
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
    private var lastRenderSignature: RenderSignature?
    private enum ImageLoadState: Equatable {
        case idle
        case loading(token: String, generation: UInt64)
        case loaded(token: String, generation: UInt64)
        case failed(token: String, generation: UInt64)
    }
    private var imageLoadState: ImageLoadState = .idle
    private var imageLoadGeneration: UInt64 = 0
    private var forceImageReconcile = false
    private var imageSourceBindingRevision: UInt64 = 0
    private struct ImageSourceTokenCache {
        let revision: UInt64
        let bindingSlot: UInt
        let targetSize: CGSize?
        let token: String
    }
    private var imageSourceTokenCache: ImageSourceTokenCache?
    private var renderContentRevision: UInt64 = 0
    private var renderStyleRevision: UInt64 = 0
    private var renderLayoutRevision: UInt64 = 0
    private var renderResourceRevision: UInt64 = 0
    private var managedNotEnabledTrait = false
    private var hasCompletedCommonInit = false
    private var applyingCoordinatorInteraction = false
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
    private var managedAccessibilityValue: String?
    private lazy var loadingCoordinator = PTControlLoadingCoordinator(
        isInteractionEnabled: { [weak self] in self?.isUserInteractionEnabled ?? false },
        setInteractionEnabled: { [weak self] isEnabled in self?.setCoordinatorInteractionEnabled(isEnabled) },
        beginPresentation: { [weak self] in self?.applyLoadingPresentation() },
        endPresentation: { [weak self] in self?.restoreLoadingPresentation() },
        shouldDisableInteraction: { [weak self] in !(self?.loadingCanTap ?? false) }
    )

    public var isLoading: Bool { loadingCoordinator.isLoading }

    private var isActionInteractionAllowed: Bool {
        isUserInteractionEnabled && isEnabled && (!isLoading || loadingCanTap)
    }

    public override var isUserInteractionEnabled: Bool {
        get { super.isUserInteractionEnabled }
        set {
            super.isUserInteractionEnabled = newValue
            guard hasCompletedCommonInit, !applyingCoordinatorInteraction else { return }
            loadingCoordinator.hostInteractionDidChange(newValue)
            updateAccessibilityState()
        }
    }

    private func setCoordinatorInteractionEnabled(_ isEnabled: Bool) {
        applyingCoordinatorInteraction = true
        super.isUserInteractionEnabled = isEnabled
        applyingCoordinatorInteraction = false
    }

    private struct LayoutMetrics {
        let imageSize: CGSize
        let titleSize: CGSize
        let spacing: CGFloat
        let horizontalInsets: CGFloat
        let verticalInsets: CGFloat
        let titleInset: CGFloat
        let minimumSize: CGSize
    }

    private struct SizePreset {
        let minimumSize: CGSize
        let contentEdges: NSDirectionalEdgeInsets
        let spacing: CGFloat
    }

    private struct ColorSignature: Equatable {
        let token: String
    }

    private struct FontSignature: Equatable {
        let name: String
        let pointSize: CGFloat
        let symbolicTraits: UInt32
        let textStyle: String
    }

    private struct ContentRenderKey: Equatable {
        let title: String
        let attributedHash: String
        let titleColor: ColorSignature
        let font: FontSignature
        let alignment: Int
        let lineSpacing: CGFloat
        let lineCount: Int
        let lineBreakMode: Int
    }

    private struct StyleRenderKey: Equatable {
        let state: UInt
        let titleColor: ColorSignature
        let backgroundColor: ColorSignature
        let clearGlass: Bool
        let isLoading: Bool
        let loadingCanTap: Bool
        let cornerStyle: Int
        let cornerRadius: CGFloat
        let borderWidth: CGFloat
        let borderColor: ColorSignature
    }

    private struct LayoutRenderKey: Equatable {
        let layoutStyle: Int
        let imageSize: CGSize
        let spacing: CGFloat
        let contentEdges: NSDirectionalEdgeInsets
        let titlePadding: CGFloat
        let sizeStyle: Int
        let titleAlignmentStyle: Int
        let layoutDirection: Int
    }

    private struct ResourceRenderKey: Equatable {
        let imageToken: String
        let imageContentMode: Int
        let radius: CGFloat
        let topLeft: CGFloat
        let topRight: CGFloat
        let bottomLeft: CGFloat
        let bottomRight: CGFloat
        let corner: UInt
        let capsule: Bool
        let borderWidth: CGFloat
        let borderColor: ColorSignature
        let showValueLabel: Bool
        let valueLabelFont: FontSignature
        let valueLabelColor: ColorSignature
        let uniCount: Int
    }

    private struct RenderSignature: Equatable {
        let content: ContentRenderKey
        let style: StyleRenderKey
        let layout: LayoutRenderKey
        let resource: ResourceRenderKey
    }

    private var resolvedContentEdges: NSDirectionalEdgeInsets {
        hasExplicitContentEdges ? configuredContentEdges : sizePreset.contentEdges
    }

    private var resolvedMidSpacing: CGFloat {
        hasExplicitMidSpacing ? configuredMidSpacing : sizePreset.spacing
    }

    private var sizePreset: SizePreset {
        switch buttonSizeStyle {
        case .none:
            return SizePreset(minimumSize: .zero,
                              contentEdges: .zero,
                              spacing: 0)
        case .mini:
            return SizePreset(minimumSize: CGSize(width: 44, height: 32),
                              contentEdges: NSDirectionalEdgeInsets(top: 6, leading: 8, bottom: 6, trailing: 8),
                              spacing: 4)
        case .small:
            return SizePreset(minimumSize: CGSize(width: 64, height: 36),
                              contentEdges: NSDirectionalEdgeInsets(top: 8, leading: 10, bottom: 8, trailing: 10),
                              spacing: 6)
        case .medium:
            return SizePreset(minimumSize: CGSize(width: 88, height: 40),
                              contentEdges: NSDirectionalEdgeInsets(top: 10, leading: 12, bottom: 10, trailing: 12),
                              spacing: 8)
        case .large:
            return SizePreset(minimumSize: CGSize(width: 120, height: 48),
                              contentEdges: NSDirectionalEdgeInsets(top: 12, leading: 16, bottom: 12, trailing: 16),
                              spacing: 10)
        }
    }

    private var resolvedTitleAlignment: NSTextAlignment {
        let isRightToLeft = effectiveUserInterfaceLayoutDirection == .rightToLeft
        switch titleAlignmentStyle {
        case .automatic:
            return textAlignment
        case .leading:
            return isRightToLeft ? .right : .left
        case .center:
            return .center
        case .trailing:
            return isRightToLeft ? .left : .right
        }
    }

    private func measuredTitleSize(maxWidth: CGFloat,
                                   maxHeight: CGFloat) -> CGSize {
        guard maxWidth > 0, maxHeight > 0,
              !currentString.isEmpty || currentAtt != nil else {
            return .zero
        }

        let attributedTitle: NSAttributedString
        if let currentAtt {
            attributedTitle = currentAtt.value
        } else {
            let paragraphStyle = NSMutableParagraphStyle()
            paragraphStyle.alignment = resolvedTitleAlignment
            paragraphStyle.lineSpacing = max(0, labelLineSpace)
            paragraphStyle.lineBreakMode = textLineBreakMode
            attributedTitle = NSAttributedString(string: currentString,
                                                  attributes: [
                                                    .font: currentFont,
                                                    .foregroundColor: currentTitleColor,
                                                    .paragraphStyle: paragraphStyle
                                                  ])
        }

        let safeWidth = maxWidth.isFinite ? max(0, maxWidth) : CGFloat.greatestFiniteMagnitude
        let safeHeight = maxHeight.isFinite ? max(0, maxHeight) : CGFloat.greatestFiniteMagnitude
        guard safeWidth > 0, safeHeight > 0 else { return .zero }

        let measured = attributedTitle.boundingRect(
            with: CGSize(width: safeWidth, height: safeHeight),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            context: nil)
        var result = CGSize(width: ceil(max(0, measured.width)),
                            height: ceil(max(0, measured.height)))

        if numbersOfLine > 0 {
            let lineHeight = max(1, currentFont.lineHeight + max(0, labelLineSpace))
            let lineLimit = ceil(lineHeight * CGFloat(numbersOfLine))
            result.height = min(result.height, lineLimit)
        }
        result.width = min(result.width, safeWidth)
        result.height = min(result.height, safeHeight)
        return result
    }

    private func makeLayoutMetrics(for availableSize: CGSize? = nil) -> LayoutMetrics {
        let edges = resolvedContentEdges
        let safeImageSize = CGSize(width: max(0, imageSize.width),
                                   height: max(0, imageSize.height))
        let safeSpacing = max(0, resolvedMidSpacing)
        let horizontalInsets = max(0, edges.leading) + max(0, edges.trailing)
        let verticalInsets = max(0, edges.top) + max(0, edges.bottom)
        let titleInset = max(0, titlePadding) * 2
        let contentWidth = availableSize.map { max(0, $0.width - horizontalInsets) }
            ?? CGFloat.greatestFiniteMagnitude
        let contentHeight = availableSize.map { max(0, $0.height - verticalInsets) }
            ?? CGFloat.greatestFiniteMagnitude

        let titleWidthLimit: CGFloat
        let titleHeightLimit: CGFloat
        switch layoutStyle {
        case .leftImageRightTitle, .leftTitleRightImage:
            titleWidthLimit = max(0, contentWidth - safeImageSize.width - safeSpacing - titleInset)
            titleHeightLimit = max(0, contentHeight - titleInset)
        case .upImageDownTitle, .upTitleDownImage:
            titleWidthLimit = max(0, contentWidth - titleInset)
            titleHeightLimit = max(0, contentHeight - safeImageSize.height - safeSpacing - titleInset)
        case .title:
            titleWidthLimit = max(0, contentWidth - titleInset)
            titleHeightLimit = contentHeight
        case .image:
            titleWidthLimit = 0
            titleHeightLimit = 0
        }

        let titleSize = measuredTitleSize(maxWidth: titleWidthLimit,
                                          maxHeight: titleHeightLimit)
        return LayoutMetrics(
            imageSize: safeImageSize,
            titleSize: titleSize,
            spacing: safeSpacing,
            horizontalInsets: horizontalInsets,
            verticalInsets: verticalInsets,
            titleInset: titleInset,
            minimumSize: sizePreset.minimumSize)
    }
    
    public override var intrinsicContentSize: CGSize {
        let metrics = makeLayoutMetrics()
        let titleSize = metrics.titleSize
        let safeImageSize = metrics.imageSize
        let horizontalInsets = metrics.horizontalInsets
        let verticalInsets = metrics.verticalInsets
        let titleInset = metrics.titleInset
        
        let measuredSize: CGSize
        switch layoutStyle {
        case .image:
            // 单图模式下，固有尺寸就是图片尺寸
            measuredSize = CGSize(width: safeImageSize.width + horizontalInsets,
                                  height: safeImageSize.height + verticalInsets)
        case .title:
            measuredSize = CGSize(width: titleSize.width + horizontalInsets + titleInset,
                                  height: titleSize.height + verticalInsets + titleInset)
        case .leftImageRightTitle, .leftTitleRightImage:
            let width = safeImageSize.width + max(0, resolvedMidSpacing) + titleSize.width + horizontalInsets + titleInset
            let height = max(safeImageSize.height, titleSize.height) + verticalInsets
            measuredSize = CGSize(width: width, height: height + titleInset)
        case .upImageDownTitle, .upTitleDownImage:
            let width = max(safeImageSize.width, titleSize.width + titleInset) + horizontalInsets
            let height = safeImageSize.height + max(0, resolvedMidSpacing) + titleSize.height + verticalInsets
            measuredSize = CGSize(width: width, height: height + titleInset)
        }
        return CGSize(width: max(measuredSize.width, metrics.minimumSize.width),
                      height: max(measuredSize.height, metrics.minimumSize.height))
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
        hasCompletedCommonInit = true
        loadingCoordinator.hostInteractionDidChange(super.isUserInteractionEnabled)
    }

    public override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        guard previousTraitCollection == nil
                || previousTraitCollection?.userInterfaceStyle != traitCollection.userInterfaceStyle
                || previousTraitCollection?.preferredContentSizeCategory != traitCollection.preferredContentSizeCategory
                || previousTraitCollection?.accessibilityContrast != traitCollection.accessibilityContrast else {
            return
        }
        setNeedsConstraintUpdate()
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
        updateAccessibilityState()
        updateAppearance()
    }

    private func restoreLoadingPresentation() {
        loadingIndicator.stopAnimating()
        imageView.alpha = 1
        titleLabel.alpha = 1
        updateAccessibilityState()
        updateAppearance()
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

    /// Retries the current image binding after an explicit failure without
    /// allowing an unrelated style update to create an implicit retry loop.
    public func retryImageLoad() {
        guard currentImage != nil else { return }
        imageLoadGeneration &+= 1
        imageView.cancelImageLoad()
        imageLoadState = .idle
        forceImageReconcile = true
        updateAppearance()
    }

    private func updateAccessibilityState(currentState: UIControl.State? = nil) {
        let resolvedState = currentState ?? {
            let controlState = state
            if controlState.contains(.disabled) { return UIControl.State.disabled }
            if controlState.contains(.highlighted) { return UIControl.State.highlighted }
            if controlState.contains(.selected) { return UIControl.State.selected }
            return UIControl.State.normal
        }()
        let loadingText = "Loading".localized()
        let disabledText = "Disabled".localized()

        if isLoading {
            if accessibilityValue == nil || accessibilityValue == managedAccessibilityValue {
                accessibilityValue = loadingText
                managedAccessibilityValue = loadingText
            }
        } else {
            if accessibilityValue == managedAccessibilityValue {
                if resolvedState == .disabled {
                    accessibilityValue = disabledText
                    managedAccessibilityValue = disabledText
                } else {
                    accessibilityValue = nil
                    managedAccessibilityValue = nil
                }
            }
        }

        let shouldInsertNotEnabledTrait = !isEnabled || (isLoading && !loadingCanTap)
        if shouldInsertNotEnabledTrait,
           !accessibilityTraits.contains(.notEnabled) {
            accessibilityTraits.insert(.notEnabled)
            managedNotEnabledTrait = true
        } else if !shouldInsertNotEnabledTrait, managedNotEnabledTrait {
            accessibilityTraits.remove(.notEnabled)
            managedNotEnabledTrait = false
        }
    }

    private func setNeedsConstraintUpdate() {
        needsConstraintUpdate = true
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
        let edges = resolvedContentEdges
        let leadingInset = max(0, edges.leading)
        let trailingInset = max(0, edges.trailing)
        let topInset = max(0, edges.top)
        let bottomInset = max(0, edges.bottom)
        contentLayoutGuide.snp.remakeConstraints { make in
            make.leading.equalToSuperview().offset(leadingInset)
            make.trailing.equalToSuperview().inset(trailingInset)
            make.top.equalToSuperview().offset(topInset)
            make.bottom.equalToSuperview().inset(bottomInset)
        }
        let metrics = makeLayoutMetrics(for: bounds.size)
        let safeImageSize = metrics.imageSize
        let safeSpacing = metrics.spacing
        let availableWidth = max(0, bounds.width - metrics.horizontalInsets)
        let availableHeight = max(0, bounds.height - metrics.verticalInsets)
        let safeTitlePadding = max(0, titlePadding)
        let titleHorizontalInset = min(safeTitlePadding, availableWidth / 2)
        let titleVerticalInset = min(safeTitlePadding, availableHeight / 2)

        switch layoutStyle {
        case .leftImageRightTitle:
            imageView.isHidden = false
            titleLabel.isHidden = false

            let maxWidth = max(0, availableWidth - safeImageSize.width - safeSpacing)
            let measuredTitleWidth = max(0, metrics.titleSize.width + metrics.titleInset)
            let titleWidth = min(measuredTitleWidth, maxWidth)
            let labelX = max(0, (availableWidth - (safeImageSize.width + safeSpacing + titleWidth)) / 2)

            imageView.snp.remakeConstraints { make in
                make.leading.equalTo(contentLayoutGuide).offset(labelX)
                make.size.equalTo(safeImageSize)
                make.centerY.equalTo(contentLayoutGuide)
            }
            titleLabel.snp.remakeConstraints { make in
                make.width.equalTo(titleWidth)
                make.top.bottom.equalTo(contentLayoutGuide).inset(titleVerticalInset)
                make.leading.equalTo(self.imageView.snp.trailing).offset(safeSpacing)
            }

        case .leftTitleRightImage:
            imageView.isHidden = false
            titleLabel.isHidden = false

            let maxWidth = max(0, availableWidth - safeImageSize.width - safeSpacing)
            let measuredTitleWidth = max(0, metrics.titleSize.width + metrics.titleInset)
            let titleWidth = min(measuredTitleWidth, maxWidth)
            let labelX = max(0, (availableWidth - (safeImageSize.width + safeSpacing + titleWidth)) / 2)

            titleLabel.snp.remakeConstraints { make in
                make.width.equalTo(titleWidth)
                make.top.bottom.equalTo(contentLayoutGuide).inset(titleVerticalInset)
                make.leading.equalTo(contentLayoutGuide).offset(labelX)
            }
            imageView.snp.remakeConstraints { make in
                make.leading.equalTo(self.titleLabel.snp.trailing).offset(safeSpacing)
                make.size.equalTo(safeImageSize)
                make.centerY.equalTo(contentLayoutGuide)
            }

        case .upImageDownTitle:
            imageView.isHidden = false
            titleLabel.isHidden = false

            let maxHeight = max(0, availableHeight - safeImageSize.height - safeSpacing)
            let measuredTitleHeight = max(0, metrics.titleSize.height + metrics.titleInset)
            let titleHeight = min(measuredTitleHeight, maxHeight)
            let labelY = max(0, (availableHeight - (titleHeight + safeImageSize.height + safeSpacing)) / 2)
            imageView.snp.remakeConstraints { make in
                make.centerX.equalTo(contentLayoutGuide)
                make.size.equalTo(safeImageSize)
                make.top.equalTo(contentLayoutGuide).inset(labelY)
            }

            titleLabel.snp.remakeConstraints { make in
                make.leading.trailing.equalTo(contentLayoutGuide).inset(titleHorizontalInset)
                make.top.equalTo(self.imageView.snp.bottom).offset(safeSpacing)
                make.height.equalTo(titleHeight)
            }
            
        case .upTitleDownImage:
            imageView.isHidden = false
            titleLabel.isHidden = false
            
            let maxHeight = max(0, availableHeight - safeImageSize.height - safeSpacing)
            let measuredTitleHeight = max(0, metrics.titleSize.height + metrics.titleInset)
            let titleHeight = min(measuredTitleHeight, maxHeight)
            let labelY = max(0, (availableHeight - (titleHeight + safeImageSize.height + safeSpacing)) / 2)

            titleLabel.snp.remakeConstraints { make in
                make.leading.trailing.equalTo(contentLayoutGuide).inset(titleHorizontalInset)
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
                make.leading.trailing.equalTo(contentLayoutGuide).inset(titleHorizontalInset)
                make.top.bottom.equalTo(contentLayoutGuide).inset(titleVerticalInset)
            }
            
        case .image:
            titleLabel.isHidden = true
            imageView.isHidden = false

            imageView.snp.remakeConstraints { make in
                make.centerX.centerY.equalTo(contentLayoutGuide)
                make.size.equalTo(safeImageSize)
                make.edges.equalTo(contentLayoutGuide).priority(.high)
            }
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
        didSet {
            imageSourceBindingRevision &+= 1
            imageSourceTokenCache = nil
            updateAppearance()
        }
    }
    public var highlightedImage: Any? {
        didSet {
            imageSourceBindingRevision &+= 1
            imageSourceTokenCache = nil
            updateAppearance()
        }
    }
    public var disabledImage: Any? {
        didSet {
            imageSourceBindingRevision &+= 1
            imageSourceTokenCache = nil
            updateAppearance()
        }
    }
    public var selectedImage: Any? {
        didSet {
            imageSourceBindingRevision &+= 1
            imageSourceTokenCache = nil
            updateAppearance()
        }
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

    public var progressLayerRadius: CGFloat = 0 { didSet { if oldValue != progressLayerRadius { updateAppearance() } } }
    public var progressLayerTopLeft: CGFloat = 0 { didSet { if oldValue != progressLayerTopLeft { updateAppearance() } } }
    public var progressLayerTopRight: CGFloat = 0 { didSet { if oldValue != progressLayerTopRight { updateAppearance() } } }
    public var progressLayerBottomLeft: CGFloat = 0 { didSet { if oldValue != progressLayerBottomLeft { updateAppearance() } } }
    public var progressLayerBottomRight: CGFloat = 0 { didSet { if oldValue != progressLayerBottomRight { updateAppearance() } } }
    public var progressLayerCorner: UIRectCorner = .allCorners { didSet { if oldValue != progressLayerCorner { updateAppearance() } } }
    public var progressLayerCapsule: Bool = false { didSet { if oldValue != progressLayerCapsule { updateAppearance() } } }
    public var progressLayerBorderWidth: CGFloat = PTAppBaseConfig.share.loadImageProgressBorderWidth { didSet { if oldValue != progressLayerBorderWidth { updateAppearance() } } }
    public var progressLayerBorderColor: UIColor = PTAppBaseConfig.share.loadImageProgressBorderColor { didSet { if oldValue != progressLayerBorderColor { updateAppearance() } } }
    public var progressLayerShowValueLabel: Bool = PTAppBaseConfig.share.loadImageShowValueLabel { didSet { if oldValue != progressLayerShowValueLabel { updateAppearance() } } }
    public var progressLayerValueLabelFont: UIFont = PTAppBaseConfig.share.loadImageShowValueFont { didSet { if oldValue != progressLayerValueLabelFont { updateAppearance() } } }
    public var progressLayerValueLabelColor: UIColor = PTAppBaseConfig.share.loadImageShowValueColor { didSet { if oldValue != progressLayerValueLabelColor { updateAppearance() } } }
    public var progressLayerUniCount: Int = PTAppBaseConfig.share.loadImageShowValueUniCount { didSet { if oldValue != progressLayerUniCount { updateAppearance() } } }
    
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
                                          targetSize: resolvedImageTargetSize(),
                                          bindingSlot: currentState.rawValue)
        let renderSignature = makeRenderSignature(for: controlState, imageToken: imageToken)
        let previousSignature = lastRenderSignature
        let signatureChanged = previousSignature != renderSignature
        guard signatureChanged || forceImageReconcile else { return }

        let contentChanged = previousSignature?.content != renderSignature.content
        let styleChanged = previousSignature?.style != renderSignature.style
        let layoutChanged = previousSignature?.layout != renderSignature.layout
        let resourceChanged = previousSignature?.resource != renderSignature.resource
        if signatureChanged {
            lastRenderSignature = renderSignature
            if contentChanged {
                renderContentRevision &+= 1
                invalidateIntrinsicContentSize()
                needsConstraintUpdate = true
            }
            if styleChanged {
                renderStyleRevision &+= 1
            }
            if layoutChanged {
                renderLayoutRevision &+= 1
                needsConstraintUpdate = true
                invalidateIntrinsicContentSize()
            }
            if resourceChanged {
                renderResourceRevision &+= 1
            }
            updateRenderReceipt()
        }

        if contentChanged {
            titleLabel.numberOfLines = numbersOfLine
            titleLabel.textAlignment = resolvedTitleAlignment
            titleLabel.lineBreakMode = textLineBreakMode

            if let att = currentAtt {
                // A custom attributed string owns its paragraph styling.
                titleLabel.attributedText = att.value
            } else {
                let nameAtt: PTRichText = """
                            \(wrap: .embedding("""
                            \(self.currentString,.foreground(self.currentTitleColor),.font(self.currentFont),.paragraph(.alignment(self.resolvedTitleAlignment),.lineSpacing(self.labelLineSpace),.lineBreakMode(self.textLineBreakMode)))
                            """))
                            """
                self.titleLabel.attributedText = nameAtt.value
            }
            if !(titleLabel.gestureRecognizers?.contains(labelTapGesture) ?? false) {
                titleLabel.addGestureRecognizer(labelTapGesture)
            }
        }

        if styleChanged {
            backgroundColor = clearGlass ? .clear : currentBGColor
            applyGlassBackground(isVisible: clearGlass)
            applyCornerAppearance()
        }
        if layoutChanged || resourceChanged {
            imageView.contentMode = self.imageContentMode
        }

        if renderedImageToken != imageToken {
            renderedImageToken = imageToken
            imageView.cancelImageLoad()
            imageView.image = nil
            imageLoadState = .idle
        }

        if let currentImage {
            // An explicit retry may start a new request while the last
            // successful image is still visible. Keep that image when the
            // binding did not change; only a new binding is allowed to clear
            // the presentation immediately.
            let shouldPreserveCurrentImage = forceImageReconcile
                && renderedImageToken == imageToken
                && imageView.image != nil
            let shouldStartImageLoad: Bool
            if forceImageReconcile {
                shouldStartImageLoad = true
            } else {
                switch imageLoadState {
                case .loading(let token, _), .loaded(let token, _), .failed(let token, _):
                    shouldStartImageLoad = token != imageToken
                case .idle:
                    shouldStartImageLoad = true
                }
            }

            if shouldStartImageLoad {
                imageLoadGeneration &+= 1
                let generation = imageLoadGeneration
                imageLoadState = .loading(token: imageToken, generation: generation)
                imageView.cancelImageLoad()
                if !shouldPreserveCurrentImage {
                    imageView.image = nil
                }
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
                                    preserveCurrentImage: shouldPreserveCurrentImage,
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
        forceImageReconcile = false

        accessibilityLabel = currentString
        updateAccessibilityState(currentState: currentState)
        renderState = PTActionLayoutButtonRenderState(controlStateRawValue: controlState.rawValue,
                                                       title: currentString,
                                                       imageToken: imageToken,
                                                       receipt: renderReceipt)
        setNeedsLayout()
    }

    private func makeRenderSignature(for state: UIControl.State, imageToken: String) -> RenderSignature {
        let content = ContentRenderKey(
            title: currentString,
            attributedHash: currentAtt?.contentHash ?? "",
            titleColor: currentAtt == nil
                ? colorSignature(currentTitleColor)
                : ColorSignature(token: "custom-attributed-title"),
            font: fontSignature(currentFont),
            alignment: resolvedTitleAlignment.rawValue,
            lineSpacing: labelLineSpace,
            lineCount: numbersOfLine,
            lineBreakMode: textLineBreakMode.rawValue)

        let style = StyleRenderKey(
            state: state.rawValue,
            titleColor: colorSignature(currentTitleColor),
            backgroundColor: colorSignature(currentBGColor),
            clearGlass: clearGlass,
            isLoading: isLoading,
            loadingCanTap: loadingCanTap,
            cornerStyle: cornerStyle.rawValue,
            cornerRadius: cornerRadius,
            borderWidth: borderWidth,
            borderColor: colorSignature(borderColor))

        let layout = LayoutRenderKey(
            layoutStyle: layoutStyle.rawValue,
            imageSize: imageSize,
            spacing: resolvedMidSpacing,
            contentEdges: resolvedContentEdges,
            titlePadding: titlePadding,
            sizeStyle: buttonSizeStyle.rawValue,
            titleAlignmentStyle: titleAlignmentStyle.rawValue,
            layoutDirection: effectiveUserInterfaceLayoutDirection.rawValue)

        let resource = ResourceRenderKey(
            imageToken: imageToken,
            imageContentMode: imageContentMode.rawValue,
            radius: progressLayerRadius,
            topLeft: progressLayerTopLeft,
            topRight: progressLayerTopRight,
            bottomLeft: progressLayerBottomLeft,
            bottomRight: progressLayerBottomRight,
            corner: progressLayerCorner.rawValue,
            capsule: progressLayerCapsule,
            borderWidth: progressLayerBorderWidth,
            borderColor: colorSignature(progressLayerBorderColor),
            showValueLabel: progressLayerShowValueLabel,
            valueLabelFont: fontSignature(progressLayerValueLabelFont),
            valueLabelColor: colorSignature(progressLayerValueLabelColor),
            uniCount: progressLayerUniCount)

        return RenderSignature(content: content,
                               style: style,
                               layout: layout,
                               resource: resource)
    }

    private func fontSignature(_ font: UIFont) -> FontSignature {
        FontSignature(name: font.fontName,
                      pointSize: font.pointSize,
                      symbolicTraits: font.fontDescriptor.symbolicTraits.rawValue,
                      textStyle: String(describing: font.fontDescriptor.object(forKey: .textStyle) ?? ""))
    }

    private func colorSignature(_ color: UIColor) -> ColorSignature {
        let resolved = color.resolvedColor(with: traitCollection)
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        var alpha: CGFloat = 0
        if resolved.getRed(&red, green: &green, blue: &blue, alpha: &alpha) {
            return ColorSignature(token: [red, green, blue, alpha]
                .map { String(format: "%.5f", Double($0)) }
                .joined(separator: ","))
        }
        var white: CGFloat = 0
        if resolved.getWhite(&white, alpha: &alpha) {
            return ColorSignature(token: [white, alpha]
                .map { String(format: "%.5f", Double($0)) }
                .joined(separator: ","))
        }
        return ColorSignature(token: resolved.description)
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

    private func imageSourceToken(_ source: Any?,
                                  targetSize: CGSize?,
                                  bindingSlot: UInt) -> String {
        guard let source else { return "none" }
        if let cache = imageSourceTokenCache,
           cache.revision == imageSourceBindingRevision,
           cache.bindingSlot == bindingSlot,
           cache.targetSize == targetSize {
            return cache.token
        }

        let sizeToken: String
        if let targetSize {
            let widthToken = renderValueToken(targetSize.width)
            let heightToken = renderValueToken(targetSize.height)
            sizeToken = widthToken + "x" + heightToken
        } else {
            sizeToken = "automatic"
        }

        // Progress-layer typography/colors are presentation-only. They must
        // not become part of the image resource identity and should never
        // cancel/restart a network request.
        let prefix = encodedRenderToken(["size", sizeToken])
        let token: String
        if let image = source as? UIImage {
            let imageIdentifier = String(describing: ObjectIdentifier(image))
            let imageWidth = renderValueToken(image.size.width)
            let imageHeight = renderValueToken(image.size.height)
            token = encodedRenderToken([prefix, "image", imageIdentifier, imageWidth, imageHeight])
        } else if let url = source as? URL {
            token = encodedRenderToken([prefix, "url", url.absoluteString])
        } else if let string = source as? String {
            token = encodedRenderToken([prefix, "string", string])
        } else if let data = source as? Data {
            let dataCount = renderValueToken(data.count)
            token = encodedRenderToken([prefix, "data", dataCount, stableDataToken(data)])
        } else {
            token = encodedRenderToken([prefix, "other", String(reflecting: source)])
        }
        imageSourceTokenCache = ImageSourceTokenCache(revision: imageSourceBindingRevision,
                                                      bindingSlot: bindingSlot,
                                                      targetSize: targetSize,
                                                      token: token)
        return token
    }

    private func encodedRenderToken(_ components: [String]) -> String {
        components.map { value in
            "\(value.utf8.count):\(value)"
        }.joined(separator: "|")
    }

    private func stableDataToken(_ data: Data) -> String {
        var hash: UInt64 = 14_695_981_039_346_656_037
        for byte in data {
            hash ^= UInt64(byte)
            hash &*= 1_099_511_628_211
        }
        return String(format: "%016llx", hash)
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
        guard isActionInteractionAllowed else { return }
        self.sendActions(for: .touchUpInside)
    }

    public override func accessibilityActivate() -> Bool {
        guard isActionInteractionAllowed else { return false }
        sendActions(for: .touchUpInside)
        return true
    }
    
    public func getKitTitleSize(lineSpacing:CGFloat = 2.5,
                                height:CGFloat = CGFloat.greatestFiniteMagnitude,
                                width:CGFloat = CGFloat.greatestFiniteMagnitude) -> CGSize {
        if let att = currentAtt {
            let safeWidth = width.isFinite ? max(0, width) : CGFloat.greatestFiniteMagnitude
            let safeHeight = height.isFinite ? max(0, height) : CGFloat.greatestFiniteMagnitude
            guard safeWidth > 0, safeHeight > 0 else { return .zero }
            return att.value.boundingRect(with: CGSize(width: safeWidth, height: safeHeight),
                                          options: [.usesLineFragmentOrigin, .usesFontLeading],
                                          context: nil).size
        } else {
            return UIView.sizeFor(string: currentString,
                                  font: currentFont,
                                  lineSpacing: lineSpacing,
                                  lineBreakMode: textLineBreakMode,
                                  height: height,
                                  width: width)
        }
    }
    
    public func getKitCurrentDimension(lineSpacing:CGFloat = 2.5,
                                       height:CGFloat = CGFloat.greatestFiniteMagnitude,
                                       width:CGFloat = CGFloat.greatestFiniteMagnitude) -> CGFloat {
        var total:CGFloat = 0
        switch layoutStyle {
        case .leftImageRightTitle,.leftTitleRightImage:
            total = self.getKitTitleSize(lineSpacing: lineSpacing,height: height,width: width).width + imageSize.width + resolvedMidSpacing
        case .title:
            total = self.getKitTitleSize(lineSpacing: lineSpacing,height: height,width: width).width
        default:
            total = self.getKitTitleSize(lineSpacing: lineSpacing,height: height,width: width).height + imageSize.height + resolvedMidSpacing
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
