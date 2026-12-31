//
//  PTSearchBar.swift
//  PooTools_Example
//
//  Created by ken lam on 2021/10/27.
//  Copyright © 2021 crazypoo. All rights reserved.
//

import UIKit
#if SWIFT_PACKAGE
import ptools
#endif

// English: Keep visual treatment independent from the search request pipeline.
// Español: Mantiene el tratamiento visual independiente de la canalización de solicitudes.
// 中文：让视觉样式与搜索请求管线保持解耦。
public enum PTSearchVisualStyle: Sendable, Equatable {
    case automatic
    case classic
    case glass
    case custom
}

@objcMembers
public class PTSearchBarTextFieldClearButtonConfig: NSObject {
    public var clearAction: PTActionTask?
    public var clearImage: Any?
    public var clearTopSpace: CGFloat = 2
}

@objcMembers
public class PTSearchBar: UISearchBar {
    private var isRefreshingLocalizedPlaceholder = false
    private var usesDefaultLocalizedPlaceholder = true
    private var searchTask: Task<Void, Never>?
    private var searchGeneration: UInt = 0
    private var searchImageTask: Task<Void, Never>?
    private var clearImageTask: Task<Void, Never>?
    private var searchImageGeneration: UInt = 0
    private var clearImageGeneration: UInt = 0
    private var requestedSearchImageSize: CGSize?
    private var requestedClearImageSize: CGSize?
    private var previousSearchText = ""
    private var didInstallTextFieldTargets = false
    private var visualBackgroundView: UIVisualEffectView?

    // English: These callbacks observe UIKit editing events without taking ownership of the caller's delegate.
    // Español: Estos callbacks observan los eventos de edición de UIKit sin apropiarse del delegate del cliente.
    // 中文：这些回调只观察 UIKit 编辑事件，不接管调用方的 delegate。
    @nonobjc open var textChangeHandler: (@MainActor @Sendable (String) -> Void)?

    @nonobjc open var returnHandler: (@MainActor @Sendable (String) -> Void)?

    @nonobjc open var editingBeganHandler: (@MainActor @Sendable () -> Void)?

    @nonobjc open var editingEndedHandler: (@MainActor @Sendable () -> Void)?
    open var visualStyle: PTSearchVisualStyle = .automatic {
        didSet { updateVisualStyle() }
    }

    // MARK: - 🎨 UI 属性配置
    open var searchPlaceholder: String = "PT Input text".localized() {
        didSet {
            if !isRefreshingLocalizedPlaceholder {
                usesDefaultLocalizedPlaceholder = false
            }
            updateTextUI()
        }
    }
    open var searchPlaceholderFont: UIFont = .systemFont(ofSize: 16) { didSet { updateTextUI() } }
    open var searchBarTextFieldBorderColor: UIColor = .separator { didSet { updateBorderUI() } }
    open var cursorColor: UIColor = .lightGray { didSet { updateTextUI() } }
    open var searchPlaceholderColor: UIColor = .placeholderText { didSet { updateTextUI() } }
    open var searchTextColor: UIColor = .label { didSet { updateTextUI() } }
    open var searchBarOutViewColor: UIColor = .clear { didSet { updateBackgroundUI() } }
    open var searchBarTextFieldCornerRadius: CGFloat = 5 { didSet { updateBorderUI() } }
    open var searchBarTextFieldBorderWidth: CGFloat = 0.5 { didSet { updateBorderUI() } }
    open var searchTextFieldBackgroundColor: UIColor = .secondarySystemBackground { didSet { updateTextUI() } }

    // English: Debounce text changes before starting an asynchronous search.
    // Español: Aplica debounce a los cambios de texto antes de iniciar una búsqueda asíncrona.
    // 中文：在启动异步搜索前对文本变化执行防抖。
    open var searchDebounceInterval: TimeInterval = 0.3
    // English: The handler is optional so existing delegate-based callers keep their behavior.
    // Español: El controlador es opcional para conservar el comportamiento de los clientes que usan delegate.
    // 中文：搜索处理器保持可选，兼容现有基于 delegate 的调用方。
    @nonobjc open var searchHandler: (@MainActor @Sendable (String) async -> Void)? {
        didSet {
            let text = safeSearchTextField?.text ?? ""
            if !text.isEmpty {
                scheduleSearch(for: text)
            }
        }
    }

    // English: Expose the in-flight state without exposing the task itself.
    // Español: Expone el estado en curso sin exponer la tarea interna.
    // 中文：只暴露加载状态，不暴露内部任务。
    public private(set) var isSearching = false {
        didSet { updateLoadingAccessibility() }
    }
    open var searchImageTopSpacing: CGFloat = 2 {
        didSet {
            requestedSearchImageSize = nil
            reloadIconImagesIfNeeded()
        }
    }
    open var searchBarImage: Any? {
        didSet { loadSearchImage() }
    }
    open var clearConfig: PTSearchBarTextFieldClearButtonConfig? {
        didSet {
            loadClearImage()
            setupClearAction()
        }
    }

    // MARK: - 🛠 内部属性：安全获取 TextField
    private var safeSearchTextField: UITextField? {
        return self.searchTextField
    }

    // MARK: - Search Field Layout

    /// 搜索框与外层 UISearchBar 的上下间距（例如外层 44pt / 上下 4pt -> 内层 36pt）。
    /// The height is resolved from the *actual* laid-out bounds, not init(frame:).
    open var searchFieldVerticalInset: CGFloat = 4 {
        didSet {
            guard oldValue != searchFieldVerticalInset else { return }
            invalidateSearchFieldSizing()
        }
    }

    /// 是否启用原生 UISearchBar 的高度适配。
    /// 关闭后保持 UIKit 默认内部布局；不会再手动写 searchTextField.frame。
    open var limitsSearchFieldHeight: Bool = true {
        didSet {
            guard oldValue != limitsSearchFieldHeight else { return }
            invalidateSearchFieldSizing()
        }
    }

    /// 若不为 nil，则优先使用明确的内部输入框高度；否则使用 bounds.height - 2 * inset。
    /// Note: UISearchBar still owns its internal layout; UIKit may impose a platform minimum.
    open var searchFieldHeight: CGFloat? {
        didSet { invalidateSearchFieldSizing() }
    }

    // UIKit owns searchTextField's view hierarchy. Manipulating its frame during
    // layoutSubviews is undone by a subsequent system layout pass (iOS 26 in particular).
    // Ask UIKit for the desired height through its public background-image API,
    // and use a non-required constraint only as a best-effort size preference.
    private var searchFieldHeightConstraint: NSLayoutConstraint?
    private var appliedSearchFieldHeight: CGFloat?
    private var appliedSizingField: UISearchTextField?
    #if DEBUG
    private var lastReportedLayout: String?
    #endif

    private func invalidateSearchFieldSizing() {
        appliedSearchFieldHeight = nil
        setNeedsLayout()
    }

    private func updateSearchFieldLayout() {
        guard bounds.height > 0 else { return }
        let field = searchTextField

        guard limitsSearchFieldHeight else {
            // Do not reset UIKit appearance on *every* layout pass: that can
            // repeatedly invalidate its own layout and cause a layout loop.
            if searchFieldHeightConstraint != nil || appliedSizingField != nil {
                searchFieldHeightConstraint?.isActive = false
                searchFieldHeightConstraint = nil
                appliedSizingField = nil
                appliedSearchFieldHeight = nil
                setSearchFieldBackgroundImage(nil, for: .normal)
                clipsToBounds = false
            }
            return
        }

        let inset = max(0, searchFieldVerticalInset)
        let maximumHeight = max(1, bounds.height)
        let requested = searchFieldHeight ?? (bounds.height - inset * 2)
        let target = min(max(1, requested), maximumHeight)
        let displayScale = max(window?.screen.scale ?? PTSceneContext.activeWindow()?.screen.scale ?? 1, 1)
        let roundedHeight = (target * displayScale).rounded() / displayScale

        guard appliedSearchFieldHeight != roundedHeight || appliedSizingField !== field else {
            return
        }

        // Give the search field a background asset of the requested intrinsic height.
        // Transparent pixels allow searchTextField's normal backgroundColor / layer border.
        let format = UIGraphicsImageRendererFormat()
        format.opaque = false
        format.scale = displayScale
        let background = UIGraphicsImageRenderer(
            size: CGSize(width: 2, height: roundedHeight),
            format: format
        ).image { _ in }
        setSearchFieldBackgroundImage(background, for: .normal)

        if appliedSizingField !== field {
            searchFieldHeightConstraint?.isActive = false
            let constraint = field.heightAnchor.constraint(equalToConstant: roundedHeight)
            constraint.identifier = "PTSearchBar.preferredSearchFieldHeight"
            // Don't use .required: UIKit's internal constraints can be required.
            constraint.priority = UILayoutPriority(999)
            constraint.isActive = true
            searchFieldHeightConstraint = constraint
            appliedSizingField = field
        } else {
            searchFieldHeightConstraint?.constant = roundedHeight
        }
        appliedSearchFieldHeight = roundedHeight
        // The search-bar container must never draw beyond its explicitly assigned height.
        clipsToBounds = true
    }
    
    #if DEBUG
    /// 供真机诊断：58.667 可能来自 UIKit 约束，也可能来自 field.transform。
    /// Bounds / frame 的差异是区分两者的关键，避免错误地反复修改 frame。
    private func reportUnexpectedSearchFieldHeightIfNeeded() {
        guard limitsSearchFieldHeight, bounds.height > 0 else { return }
        let field = searchTextField
        let expected = appliedSearchFieldHeight ?? max(1, bounds.height - 2 * max(0, searchFieldVerticalInset))
        guard abs(field.frame.height - expected) > 1 else {
            lastReportedLayout = nil
            return
        }
        let message = "[PTSearchBar] bar=\(bounds.height), fieldFrame=\(field.frame.height), fieldBounds=\(field.bounds.height), expected=\(expected), fieldTransform=\(field.transform)"
        guard lastReportedLayout != message else { return }
        lastReportedLayout = message
        PTNSLogConsole(message)
    }
    #endif

    // MARK: - 🚀 生命周期
    public override init(frame: CGRect) {
        super.init(frame: frame)

        initialSetup()
    }
    
    public required init?(coder: NSCoder) {
        super.init(coder: coder)

        initialSetup()
    }
    
    private func initialSetup() {

        // 初始化时统一刷新一次 UI
        updateTextUI()
        updateBackgroundUI()
        updateLoadingAccessibility()
        updateVisualStyle()
    }
    
    public override func layoutSubviews() {
        super.layoutSubviews()

        updateSearchFieldLayout()
        updateBorderUI()
        setupClearAction()
        installTextFieldTargetsIfNeeded()
        updateVisualStyleLayout()
        reloadIconImagesIfNeeded()
    }

    public override func didMoveToWindow() {
        super.didMoveToWindow()
        if window == nil {
            searchImageGeneration &+= 1
            clearImageGeneration &+= 1
            searchImageTask?.cancel()
            clearImageTask?.cancel()
            searchImageTask = nil
            clearImageTask = nil
        } else {
            requestedSearchImageSize = nil
            requestedClearImageSize = nil
            reloadIconImagesIfNeeded()
        }
    }

    deinit {
        searchImageTask?.cancel()
        clearImageTask?.cancel()
    }

    // MARK: - 🖌 私有更新方法

    /// 更新文字、颜色等静态 UI（不需要放在 layoutSubviews 中重复执行）
    private func updateTextUI() {
        guard let searchTextField = safeSearchTextField else { return }

        searchTextField.backgroundColor = searchTextFieldBackgroundColor
        searchTextField.tintColor = cursorColor
        searchTextField.textColor = searchTextColor
        searchTextField.font = searchPlaceholderFont
        searchTextField.attributedPlaceholder = NSAttributedString(
            string: searchPlaceholder,
            attributes: [
                .font: searchPlaceholderFont,
                .foregroundColor: searchPlaceholderColor
            ]
        )
    }

    /// 更新边框与圆角
    private func updateBorderUI() {
        guard let searchTextField = safeSearchTextField else { return }
        searchTextField.viewCorner(
            radius: searchBarTextFieldCornerRadius,
            borderWidth: searchBarTextFieldBorderWidth,
            borderColor: searchBarTextFieldBorderColor
        )
    }

    /// 更新背景颜色
    private func updateBackgroundUI() {
        backgroundImage = searchBarOutViewColor.createImageWithColor()
    }

    // English: Use native Liquid Glass on iOS 26 and a semantic blur fallback on iOS 17–25.
    // Español: Usa Liquid Glass nativo en iOS 26 y un desenfoque semántico de respaldo en iOS 17–25.
    // 中文：iOS 26 使用原生 Liquid Glass，iOS 17–25 使用语义模糊兼容实现。
    private func updateVisualStyle() {
        let resolvedStyle: PTSearchVisualStyle
        switch visualStyle {
        case .automatic:
            resolvedStyle = .classic
        case .custom, .classic, .glass:
            resolvedStyle = visualStyle
        }
        if resolvedStyle == .glass {
            if UIAccessibility.isReduceTransparencyEnabled {
                visualBackgroundView?.isHidden = true
                backgroundColor = .secondarySystemBackground
                backgroundImage = UIImage()
            } else {
                if visualBackgroundView == nil {
                    let blurView = UIVisualEffectView(effect: makeGlassEffect())
                    blurView.isUserInteractionEnabled = false
                    blurView.layer.cornerRadius = searchBarTextFieldCornerRadius
                    blurView.clipsToBounds = true
                    insertSubview(blurView, at: 0)
                    visualBackgroundView = blurView
                } else {
                    visualBackgroundView?.effect = makeGlassEffect()
                }
                backgroundImage = UIImage()
                backgroundColor = .clear
                visualBackgroundView?.isHidden = false
            }
        } else {
            visualBackgroundView?.isHidden = true
            if resolvedStyle == .custom {
                backgroundImage = UIImage()
            } else {
                updateBackgroundUI()
            }
        }

        updateVisualStyleLayout()
    }

    // English: Keep the availability check in one place so the rest of the visual code stays identical.
    // Español: Mantiene la comprobación de disponibilidad en un solo lugar para que el resto sea idéntico.
    // 中文：把系统可用性判断集中在一个方法内，保证其余视觉逻辑只有一套。
    private func makeGlassEffect() -> UIVisualEffect {
        if #available(iOS 26.0, *) {
            return UIGlassEffect(style: .regular)
        }
        return UIBlurEffect(style: .systemMaterial)
    }
    private func updateVisualStyleLayout() {
        guard let visualBackgroundView else { return }

        visualBackgroundView.frame = bounds

        visualBackgroundView.layer.cornerRadius = searchBarTextFieldCornerRadius

        sendSubviewToBack(visualBackgroundView)
    }

    // English: Install target-actions once because UISearchBar's text field is created lazily by UIKit.
    // Español: Instala los target-actions una sola vez porque UIKit crea el campo de texto de forma diferida.
    // 中文：只安装一次 target-action，因为 UIKit 会延迟创建搜索文本框。
    private func installTextFieldTargetsIfNeeded() {
        guard !didInstallTextFieldTargets, let textField = safeSearchTextField else { return }
        textField.addTarget(self, action: #selector(textFieldEditingChanged(_:)), for: .editingChanged)
        textField.addTarget(self, action: #selector(textFieldDidBeginEditing(_:)), for: .editingDidBegin)
        textField.addTarget(self, action: #selector(textFieldDidEndEditing(_:)), for: .editingDidEnd)
        textField.addTarget(self, action: #selector(textFieldDidEndOnExit(_:)), for: .editingDidEndOnExit)
        didInstallTextFieldTargets = true
    }

    // MARK: - 🖼 图片加载逻辑

    private func targetIconSize(topSpacing: CGFloat) -> CGSize? {
        guard bounds.height.isFinite, bounds.height > 0 else { return nil }
        let safeTopSpacing = min(max(topSpacing.isFinite ? topSpacing : 0, 0), bounds.height * 0.5)
        let height = max(16, bounds.height - safeTopSpacing * 2)
        let scale = max(window?.screen.scale ?? PTSceneContext.activeWindow()?.screen.scale ?? 1, 1)
        let rounded = (height * scale).rounded() / scale
        guard rounded.isFinite, rounded > 0 else { return nil }
        return CGSize(width: rounded, height: rounded)
    }

    private func reloadIconImagesIfNeeded() {
        if searchBarImage == nil {
            requestedSearchImageSize = nil
        } else if let target = targetIconSize(topSpacing: searchImageTopSpacing),
                  requestedSearchImageSize != target {
            loadSearchImage()
        }

        guard clearConfig?.clearImage != nil else {
            requestedClearImageSize = nil
            if clearConfig == nil {
                clearImageTask?.cancel()
            }
            return
        }
        if let target = targetIconSize(topSpacing: clearConfig?.clearTopSpace ?? 2),
           requestedClearImageSize != target {
            loadClearImage()
        }
    }

    /// 异步加载放大镜图标
    private func loadSearchImage() {
        searchImageGeneration &+= 1
        let generation = searchImageGeneration
        searchImageTask?.cancel()

        guard let content = searchBarImage,
              let targetSize = targetIconSize(topSpacing: searchImageTopSpacing) else {
            requestedSearchImageSize = nil
            setImage(nil, for: .search, state: .normal)
            return
        }
        requestedSearchImageSize = targetSize
        let displayScale = window?.screen.scale ?? PTSceneContext.activeWindow()?.screen.scale ?? 1
        searchImageTask = Task { @MainActor [weak self] in
            guard let self else { return }
            let result = await PTLoadImageFunction.loadImage(contentData: content,
                                                             targetSize: targetSize,
                                                             displayScale: displayScale)
            guard !Task.isCancelled, self.searchImageGeneration == generation else { return }
            self.processAndSetImage(result: result, targetHeight: targetSize.height, iconState: .search)
        }
    }

    /// 异步加载清除按钮图标
    private func loadClearImage() {
        clearImageGeneration &+= 1
        let generation = clearImageGeneration
        clearImageTask?.cancel()
        guard let config = clearConfig,
              let clearImage = config.clearImage,
              let targetSize = targetIconSize(topSpacing: config.clearTopSpace) else {
            requestedClearImageSize = nil
            setImage(nil, for: .clear, state: .normal)
            return
        }
        requestedClearImageSize = targetSize
        let displayScale = window?.screen.scale ?? PTSceneContext.activeWindow()?.screen.scale ?? 1

        clearImageTask = Task { @MainActor [weak self] in
            guard let self = self else { return }
            let result = await PTLoadImageFunction.loadImage(contentData: clearImage,
                                                             targetSize: targetSize,
                                                             displayScale: displayScale)
            guard !Task.isCancelled, self.clearImageGeneration == generation else { return }

            // 使用原生的 .clear 状态设置图片，无需手动干预控件大小，系统会自适应我们传入的图片尺寸
            self.processAndSetImage(result: result, targetHeight: targetSize.height, iconState: .clear)
        }
    }

    /// 通用图片处理与赋值方法
    private func processAndSetImage(result: PTLoadImageResult, targetHeight: CGFloat, iconState: UISearchBar.Icon) {

        // 假设 result 是你的图片加载结果模型 (根据你的代码推导)
        // 注意：如果你代码里的 result 类型有变，请调整此处的动态解析或强转
        let allImages = result.allImages
        let firstImage = result.firstImage
        let loadTime = result.loadTime
        let targetSize = CGSize(width: targetHeight, height: targetHeight)
        if let images = allImages, !images.isEmpty {
            if images.count > 1 {
                let animatedImg = UIImage.animatedImage(with: images, duration: loadTime)?.transformImage(size: targetSize)
                self.setImage(animatedImg, for: iconState, state: .normal)
            } else if let image = firstImage {
                let reNewImage = image.transformImage(size: targetSize)
                self.setImage(reNewImage, for: iconState, state: .normal)
            } else {
                self.setImage(PTAppBaseConfig.share.defaultEmptyImage, for: iconState, state: .normal)
            }
        }
    }

    // MARK: - 🎯 行为绑定

    /// 绑定自定义的 Clear 按钮事件
    private func setupClearAction() {

        // English: The shared editing target already observes the native clear-button change event.
        // Español: El target de edición compartido ya observa el cambio emitido por el botón nativo de borrar.
        // 中文：统一的编辑 target 已经能够监听原生清除按钮发出的文本变化。
        guard let searchTextField = safeSearchTextField else { return }

        installTextFieldTargetsIfNeeded()
        if clearConfig == nil {
            previousSearchText = searchTextField.text ?? ""
        }
    }

    @objc private func textFieldDidChange(_ textField: UITextField) {
        let text = textField.text ?? ""
        if text.isEmpty, !previousSearchText.isEmpty {
            clearConfig?.clearAction?()
        }
        previousSearchText = text
        textChangeHandler?(text)
        // During IME composition UIKit emits editingChanged while marked text
        // is still provisional.  Cancel the old request but wait for the
        // committed text event before starting a new search.
        if textField.markedTextRange != nil {
            cancelScheduledSearch()
            return
        }
        scheduleSearch(for: text)
    }

    @objc private func textFieldEditingChanged(_ textField: UITextField) {
        textFieldDidChange(textField)
    }

    @objc private func textFieldDidBeginEditing(_ textField: UITextField) {
        editingBeganHandler?()
    }

    @objc private func textFieldDidEndEditing(_ textField: UITextField) {
        editingEndedHandler?()
    }

    @objc private func textFieldDidEndOnExit(_ textField: UITextField) {
        returnHandler?(textField.text ?? "")
    }

    // English: Update text programmatically through the same event path when requested.
    // Español: Actualiza el texto programáticamente usando la misma ruta de eventos cuando se solicita.
    // 中文：按需通过同一套事件路径更新程序设置的文本。
    public func setSearchText(_ text: String?, notify: Bool = true) {
        guard let textField = safeSearchTextField else { return }
        cancelScheduledSearch()
        textField.text = text
        previousSearchText = text ?? ""
        if notify {
            textField.sendActions(for: .editingChanged)
        }
    }
    
    public func focusSearchField() {
        safeSearchTextField?.becomeFirstResponder()
    }
    
    public func resignSearchField() {
        safeSearchTextField?.resignFirstResponder()
    }

    // English: Cancel the pending debounce or the active handler without touching the caller's delegate.
    // Español: Cancela el debounce pendiente o el controlador activo sin modificar el delegate del cliente.
    // 中文：取消待执行的防抖或正在运行的处理器，不干扰调用方 delegate。
    public func cancelSearch() {
        cancelScheduledSearch()
    }

    // English: Clear the native field and emit the same editing event as a user action.
    // Español: Limpia el campo nativo y emite el mismo evento de edición que una acción del usuario.
    // 中文：清空原生输入框，并发出与用户操作一致的编辑事件。
    public func clearSearch() {
        guard let textField = safeSearchTextField else { return }
        textField.text = nil
        textField.sendActions(for: .editingChanged)
    }

    // English: Refresh only the default localized placeholder; custom text is never overwritten.
    // Español: Actualiza solo el placeholder localizado predeterminado; nunca sobrescribe el texto personalizado.
    // 中文：只刷新默认本地化占位文字，不覆盖调用方自定义的文字。
    public func refreshLocalizedText() {
        if usesDefaultLocalizedPlaceholder {
            isRefreshingLocalizedPlaceholder = true
            searchPlaceholder = "PT Input text".localized()
            isRefreshingLocalizedPlaceholder = false
        } else {
            updateTextUI()
        }
        accessibilityLabel = searchPlaceholder
    }
    
    private func scheduleSearch(for query: String) {

        searchGeneration &+= 1
        let generation = searchGeneration

        searchTask?.cancel()

        isSearching = false
        guard let handler = searchHandler, !query.isEmpty else { return }
        guard let delay = PTTimeSchedulerDuration.clamped(searchDebounceInterval,
                                                          minimum: 0,
                                                          maximum: 24 * 60 * 60),
              let nanoseconds = PTTimeSchedulerDuration.nanoseconds(for: delay) else {
            return
        }

        searchTask = Task { @MainActor [weak self] in

            do {
                try await Task.sleep(nanoseconds: nanoseconds)
            } catch {
                return
            }
            guard let self, !Task.isCancelled, self.searchGeneration == generation else { return }
            self.isSearching = true

            await handler(query)
            guard !Task.isCancelled, self.searchGeneration == generation else { return }
            self.isSearching = false
        }
    }

    // English: One cancellation path keeps clear, IME composition and programmatic text changes
    // from allowing an old generation to publish a result.
    // 中文：统一取消入口，避免清空、IME 组字和程序设置文本时旧世代继续发布结果。
    private func cancelScheduledSearch() {
        searchGeneration &+= 1
        searchTask?.cancel()
        searchTask = nil
        isSearching = false
    }
    
    private func updateLoadingAccessibility() {
        accessibilityValue = isSearching ? "Loading".localized() : nil
    }
}
