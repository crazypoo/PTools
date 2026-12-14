//
//  PTTabBarMediaContent.swift
//  PooTools
//
//  English: Tab-bar media rendering is isolated from the tab-bar container.
//  Español: La representación multimedia de la barra de pestañas está aislada del contenedor.
//  中文：将标签栏媒体渲染职责从标签栏容器中独立出来。
//

import UIKit
import Lottie
import SnapKit
#if canImport(PToolsCore)
import PToolsCore
#endif

@MainActor
private final class PTTabBarRasterView: UIImageView {
    var onValidLayout: (() -> Void)?
    override func layoutSubviews() {
        super.layoutSubviews()
        if bounds.width > 0, bounds.height > 0 { onValidLayout?() }
    }
}

@MainActor
final public class PTTabBarImageContent: @MainActor PTTabBarItemContent {

    private let container = UIView()
    private let imageView = PTTabBarRasterView()
    private var pendingRasterMedia: Any?
    var hasPendingRasterLayout: Bool { pendingRasterMedia != nil }
    private let lottieView = LottieAnimationView()

    private let normalImage: Any
    private let selectedImage: Any?
    private var appearance: PTTabBarAppearance
    private var lottieLoadTask: Task<Void, Never>?
    private var lottieAnimations: [String: LottieAnimation] = [:]
    private var mediaGeneration = 0
    private var dynamicRenderingSuspended = false
    private var latestSelected = false
    private var selectionPreview: Bool?
    private var selectionAnimationStyle: PTTabBarItemAnimationStyle = .crossFade
    private var selectionAnimationConfiguration = PTTabBarSelectionAnimationConfiguration()
    private var renderedSelection: Bool?
    private var rasterAppearanceDirty = false

    public init(normal: Any,
                selected: Any? = nil,
                appearance: PTTabBarAppearance = .legacyDefault) {
        self.normalImage = normal
        self.selectedImage = selected
        self.appearance = appearance
        self.selectionAnimationConfiguration = appearance.layout.selectionAnimationConfiguration.resolved
        self.selectionAnimationStyle = self.selectionAnimationConfiguration.itemAnimationStyle
        container.isUserInteractionEnabled = false
        imageView.isHidden = true
        imageView.contentMode = .scaleAspectFit
        imageView.onValidLayout = { [weak self] in self?.startPendingRasterIfPossible() }

        container.addSubviews([imageView, lottieView])
        imageView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }

        lottieView.isHidden = true
        lottieView.loopMode = .autoReverse
        lottieView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }
        NotificationCenter.default.addObserver(self,
                                               selector: #selector(reduceMotionStatusDidChange),
                                               name: UIAccessibility.reduceMotionStatusDidChangeNotification,
                                               object: nil)
    }

    public var view: UIView { container }

    // English: Resolve only local raster assets; remote URLs and Lottie remain in the custom renderer.
    // Español: Resuelve solo recursos rasterizados locales; las URL remotas y Lottie permanecen en el renderizador personalizado.
    // 中文：这里只解析本地位图资源；远程 URL 和 Lottie 继续由自定义渲染器处理。
    public var systemImage: UIImage? {
        resolveSystemImage(normalImage)
    }

    public var systemSelectedImage: UIImage? {
        guard let selectedImage else { return nil }
        return resolveSystemImage(selectedImage)
    }

    @MainActor public func setSelected(_ selected: Bool, animated: Bool) {
        latestSelected = selected
        guard selectionPreview == nil else { return }
        renderSelection(selected, animated: animated)
    }

    public func setSelectionPreview(_ selected: Bool?, animated: Bool) {
        selectionPreview = selected
        guard !dynamicRenderingSuspended else { return }
        renderSelection(selected ?? latestSelected, animated: animated)
    }

    public func setSelectionAnimationStyle(_ style: PTTabBarItemAnimationStyle) {
        selectionAnimationStyle = style
        selectionAnimationConfiguration.itemAnimationStyle = style
    }

    public func setSelectionAnimationConfiguration(_ configuration: PTTabBarSelectionAnimationConfiguration) {
        selectionAnimationConfiguration = configuration
        selectionAnimationStyle = configuration.itemAnimationStyle
    }

    public func applyTabBarAppearance(_ appearance: PTTabBarAppearance) {
        self.appearance = appearance
        // Pending asynchronous loads use the new snapshot at completion.
        // Active Lottie progress is not reset by a theme change.
        rasterAppearanceDirty = true
        guard !dynamicRenderingSuspended, lottieLoadTask == nil, !imageView.isHidden else { return }
        displayRasterImage(media: (selectionPreview ?? latestSelected) ? (selectedImage ?? normalImage) : normalImage)
    }

    // Preserve the configured Center visual when it becomes a trailing action.
    // Reparenting must not restart a pending remote Lottie load.
    func resumeDynamicActionPresentation() {
        if dynamicRenderingSuspended {
            latestSelected = true
            setDynamicRenderingSuspended(false)
        } else if !latestSelected {
            setSelected(true, animated: false)
        } else if lottieLoadTask == nil {
            if lottieView.animation != nil, !lottieView.isHidden {
                updateLottieMotionState()
            } else if imageView.isHidden {
                imageSet(media: selectedImage ?? normalImage)
            }
        }
        container.setNeedsLayout()
    }

    // TAB-035: the dynamic host may suspend detached content without changing legacy rendering.
    func setDynamicRenderingSuspended(_ value: Bool) {
        guard dynamicRenderingSuspended != value else { return }
        dynamicRenderingSuspended = value
        if value {
            mediaGeneration &+= 1
            if lottieLoadTask != nil {
                lottieLoadTask?.cancel()
                lottieLoadTask = nil
                renderedSelection = nil
            }
            // Pause rather than stop: a previously loaded animation retains progress.
            lottieView.pause()
            if pendingRasterMedia != nil { rasterAppearanceDirty = true }
            pendingRasterMedia = nil
            imageView.cancelImageLoad()
            // A cancelled raster may have only displayed a placeholder.
            if !imageView.isHidden { rasterAppearanceDirty = true }
        } else if renderedSelection == latestSelected, !lottieView.isHidden, lottieView.animation != nil {
            updateLottieMotionState()
        } else if renderedSelection == latestSelected, !imageView.isHidden, !rasterAppearanceDirty {
            return
        } else {
            renderSelection(selectionPreview ?? latestSelected, animated: false, force: true)
        }
    }

    // English: Native UIKit bars may tint automatic raster images; preserve ordinary assets while keeping explicit symbol modes.
    // Español: Las barras nativas de UIKit pueden teñir imágenes rasterizadas automáticas; conserva los recursos normales y respeta los modos explícitos de los símbolos.
    // 中文：UIKit 原生 Bar 可能会给 automatic 位图重新着色；保留普通资源原色，同时保留符号的显式渲染模式。
    private func resolveSystemImage(_ media: Any) -> UIImage? {
        if let image = media as? UIImage {
            return normalizedSystemBarImage(image)
        }
        guard let name = media as? String, !name.isEmpty else { return nil }
        if let namedImage = UIImage(named: name) {
            return normalizedSystemBarImage(namedImage)
        }
        // English: SF Symbols remain template images so the system bar can apply its selected-state tint.
        // Español: Los SF Symbols siguen siendo imágenes de plantilla para que la barra aplique el tinte del estado seleccionado.
        // 中文：SF Symbols 保持模板图片，让系统 Bar 继续应用选中态颜色。
        return UIImage(systemName: name)
    }

    // English: Only automatic images are converted; caller-selected template/original rendering remains authoritative.
    // Español: Solo se convierten las imágenes automáticas; el modo de plantilla/original elegido por el llamador sigue siendo prioritario.
    // 中文：只转换 automatic 图片；调用方明确指定的 template/original 渲染模式保持不变。
    private func normalizedSystemBarImage(_ image: UIImage) -> UIImage {
        switch image.renderingMode {
        case .automatic:
            return image.withRenderingMode(.alwaysOriginal)
        case .alwaysOriginal, .alwaysTemplate:
            return image
        @unknown default:
            return image.withRenderingMode(.alwaysOriginal)
        }
    }

    @MainActor private func renderSelection(_ selected: Bool, animated: Bool, force: Bool = false) {
        guard !dynamicRenderingSuspended else { return }
        guard force || renderedSelection != selected else { return }
        renderedSelection = selected
        let update = { [weak self] in
            guard let self else { return }
            self.imageSet(media: selected ? (self.selectedImage ?? self.normalImage) : self.normalImage)
        }
        let configuration = selectionAnimationConfiguration.resolved
        let duration = configuration.itemAnimationDuration
        guard animated, selectionAnimationStyle != .none, duration > 0,
              !UIAccessibility.isReduceMotionEnabled else {
            update()
            return
        }
        container.layer.removeAllAnimations()
        switch selectionAnimationStyle {
        case .crossFade, .symbolTransition:
            UIView.transition(with: container, duration: duration,
                              options: [.transitionCrossDissolve, .beginFromCurrentState, .allowAnimatedContent],
                              animations: update)
        case .scale, .spring, .bounce, .liquid:
            let initialScale: CGFloat = selectionAnimationStyle == .liquid ? 0.92 : 0.88
            container.transform = CGAffineTransform(scaleX: initialScale, y: initialScale)
            update()
            let usingSpring = selectionAnimationStyle == .spring || selectionAnimationStyle == .bounce || selectionAnimationStyle == .liquid
            if usingSpring {
                let damping: CGFloat = selectionAnimationStyle == .bounce ? 0.55 : 0.82
                UIView.animate(withDuration: duration, delay: 0,
                               usingSpringWithDamping: damping,
                               initialSpringVelocity: 0.15,
                               options: [.beginFromCurrentState, .allowUserInteraction]) {
                    self.container.transform = .identity
                }
            } else {
                UIView.animate(withDuration: duration, delay: 0,
                               options: [.beginFromCurrentState, .allowUserInteraction]) {
                    self.container.transform = .identity
                }
            }
        case .none:
            update()
        }
    }

    @MainActor private func imageSet(media: Any) {
        mediaGeneration &+= 1
        let generation = mediaGeneration
        lottieLoadTask?.cancel()
        lottieLoadTask = nil
        pendingRasterMedia = nil
        imageView.cancelImageLoad()
        imageView.clearProgressLayer()

        switch media {
        case let string as String:
            if string.lowercased().contains("json") {
                if string.isURL(), let lottieURL = URL(string: string) {
                    if let cached = lottieAnimations[string] {
                        lottieAnimationSet(findAnimation: cached)
                        return
                    }
                    let requestedSelection = selectionPreview ?? latestSelected
                    // English: Guard asynchronous Lottie results with the current media generation.
                    // Español: Protege los resultados asíncronos de Lottie con la generación multimedia actual.
                    // 中文：使用当前媒体 generation 校验异步 Lottie 结果，避免回写旧图标。
                    lottieLoadTask = Task { @MainActor [weak self] in
                        let lottieAnimation = await LottieAnimation.loadedFrom(url: lottieURL)
                        guard !Task.isCancelled,
                              let self,
                              self.mediaGeneration == generation else { return }
                        self.lottieLoadTask = nil
                        if let findAnimation = lottieAnimation {
                            self.lottieAnimations[string] = findAnimation
                            self.lottieAnimationSet(findAnimation: findAnimation)
                        } else {
                            self.displayRasterImage(media: requestedSelection
                                ? (self.selectedImage ?? self.normalImage) : self.normalImage)
                        }
                    }
                } else {
                    displayRasterImage(media: media)
                }
            } else if let findAnimation = LottieAnimation.named(string) {
                lottieAnimations[string] = findAnimation
                lottieAnimationSet(findAnimation: findAnimation)
            } else {
                displayRasterImage(media: media)
            }
        case let animation as LottieAnimation:
            lottieAnimationSet(findAnimation: animation)
        default:
            displayRasterImage(media: media)
        }
    }

    // English: Render non-Lottie media through the existing image-loading pipeline.
    // Español: Renderiza medios que no son Lottie mediante el pipeline de imágenes existente.
    // 中文：非 Lottie 媒体继续复用现有图片加载管线。
    private func displayRasterImage(media: Any) {
        rasterAppearanceDirty = false
        imageView.isHidden = false
        lottieView.isHidden = true
        lottieView.pause()
        imageView.cancelImageLoad()
        imageView.clearProgressLayer()
        applyPersistentRasterStyle()
        // UIImageView's shared loader only retries a zero-sized view once.
        // Wait for the actual media slot, even after several layout passes.
        pendingRasterMedia = media
        imageView.setNeedsLayout()
        startPendingRasterIfPossible()
    }

    private func applyPersistentRasterStyle() {
        let layout = appearance.layout
        guard layout.adaptiveConfiguration.appliesPersistentMediaCorners else {
            imageView.removeViewCorner()
            return
        }
        imageView.viewCornerRectCorner(radius: layout.tabbarRadius,
            topLeft: layout.tabbarTopLeft, topRight: layout.tabbarTopRight,
            bottomLeft: layout.tabbarBottomLeft, bottomRight: layout.tabbarBottomRight,
            borderWidth: layout.tabbarBorderWidth, borderColor: layout.tabbarBorderColor,
            corner: layout.tabbarCorner, capsule: layout.tabbarCapsule)
    }

    private func startPendingRasterIfPossible() {
        guard !dynamicRenderingSuspended, !imageView.isHidden,
              imageView.bounds.width > 0, imageView.bounds.height > 0,
              let media = pendingRasterMedia else { return }
        pendingRasterMedia = nil
        imageView.loadImage(contentData: media,
                            radius: appearance.layout.tabbarRadius,
                            topLeft: appearance.layout.tabbarTopLeft,
                            topRight: appearance.layout.tabbarTopRight,
                            bottomLeft: appearance.layout.tabbarBottomLeft,
                            bottomRight: appearance.layout.tabbarBottomRight,
                            corner: appearance.layout.tabbarCorner,
                            capsule: appearance.layout.tabbarCapsule,
                            borderWidth: appearance.layout.tabbarBorderWidth,
                            borderColor: appearance.layout.tabbarBorderColor,
                            showValueLabel: appearance.layout.tabbarShowValueLabel,
                            valueLabelFont: appearance.layout.tabbarValueLabelFont ?? appearance.layout.loadImageShowValueFont,
                            valueLabelColor: appearance.layout.tabbarValueLabelColor)
    }

    private func lottieAnimationSet(findAnimation: LottieAnimation) {
        pendingRasterMedia = nil
        imageView.cancelImageLoad()
        imageView.clearProgressLayer()
        lottieView.contentMode = .scaleAspectFit
        imageView.isHidden = true
        lottieView.isHidden = false
        lottieView.animation = findAnimation
        updateLottieMotionState()
    }

    // English: Keeps Lottie still when Reduce Motion is enabled and resumes it when allowed.
    // Español: Mantiene Lottie quieto cuando se reduce el movimiento y lo reanuda cuando se permite.
    // 中文：开启“减弱动态效果”时停止 Lottie，允许动态效果时恢复播放。
    private func updateLottieMotionState() {
        guard lottieView.animation != nil else { return }
        if dynamicRenderingSuspended || UIAccessibility.isReduceMotionEnabled || lottieView.isHidden {
            lottieView.pause()
        } else {
            lottieView.play()
        }
    }

    @objc private func reduceMotionStatusDidChange() {
        updateLottieMotionState()
    }

    deinit {
        lottieLoadTask?.cancel()
        NotificationCenter.default.removeObserver(self,
                                                   name: UIAccessibility.reduceMotionStatusDidChangeNotification,
                                                   object: nil)
    }
}
