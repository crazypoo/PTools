//
//  PTTabBarView.swift
//  PooTools_Example
//
//  Created by 邓杰豪 on 20/1/2026.
//  Copyright © 2026 crazypoo. All rights reserved.
//

import UIKit
import QuartzCore
import Lottie
import SnapKit
#if canImport(PToolsCore)
import PToolsCore
#endif
#if canImport(PToolsSymbols)
import PToolsSymbols
#endif

@MainActor
public enum PTTabBarLayoutStyle {
    case normal
    case centerRaised
}

@MainActor
public protocol PTTabBarItemContent {
    var view: UIView { get }
    func setSelected(_ selected: Bool, animated: Bool)
    /// Applies a visual-only selection override. `nil` clears the override and
    /// restores the last committed state; it must never trigger business work.
    func setSelectionPreview(_ selected: Bool?, animated: Bool)
    /// Receives the resolved item-media transition style without breaking old conformers.
    func setSelectionAnimationStyle(_ style: PTTabBarItemAnimationStyle)
    /// Receives the complete visual-only item transition policy without breaking old conformers.
    func setSelectionAnimationConfiguration(_ configuration: PTTabBarSelectionAnimationConfiguration)
    /// Optional explicit theme adoption. Existing custom content can keep its own appearance.
    func applyTabBarAppearance(_ appearance: PTTabBarAppearance)
    // English: Expose an optional raster image for UIKit's native TabBar item.
    // Español: Expone una imagen rasterizada opcional para el elemento nativo de TabBar de UIKit.
    // 中文：为 UIKit 原生 TabBar 项目提供可选的位图图标。
    var systemImage: UIImage? { get }
    // English: Expose an optional selected-state image for UIKit's native TabBar item.
    // Español: Expone una imagen opcional del estado seleccionado para el elemento nativo de TabBar de UIKit.
    // 中文：为 UIKit 原生 TabBar 项目提供可选的选中状态图标。
    var systemSelectedImage: UIImage? { get }
}

@MainActor
public extension PTTabBarItemContent {
    // English: Custom content remains compatible; non-raster content uses UIKit's fallback image.
    // Español: El contenido personalizado sigue siendo compatible; el contenido no rasterizado usa la imagen de respaldo de UIKit.
    // 中文：保持自定义内容兼容；非位图内容由 UIKit 使用安全兜底图标。
    var systemImage: UIImage? { nil }
    var systemSelectedImage: UIImage? { nil }
    func setSelectionPreview(_ selected: Bool?, animated: Bool) {}
    func setSelectionAnimationStyle(_ style: PTTabBarItemAnimationStyle) {}
    func setSelectionAnimationConfiguration(_ configuration: PTTabBarSelectionAnimationConfiguration) {}
    func applyTabBarAppearance(_ appearance: PTTabBarAppearance) {}
}

@MainActor
public struct PTTabBarItemConfig {
    public let title: String
    // Optional stable business identity; existing callers retain controller-instance identity.
    public let identifier: String?
    public let content: PTTabBarItemContent
    public let viewController: UIViewController
    // English: Optional per-item padding overrides the global content inset.
    // Español: El relleno opcional por elemento tiene prioridad sobre el inset global.
    // 中文：项目级可选内边距优先于全局内容内边距。
    public let contentInsets: UIEdgeInsets?
    // English: Optional per-item translation overrides the global content offset.
    // Español: La traslación opcional por elemento tiene prioridad sobre el offset global.
    // 中文：项目级可选偏移优先于全局内容偏移。
    public let contentOffset: UIOffset?
    /// Optional media transition override for this item. Nil inherits the bar configuration.
    public let itemAnimationOverride: PTTabBarItemAnimationStyle?
    
    public init(title: String,
                content: PTTabBarItemContent,
                viewController: UIViewController,
                contentInsets: UIEdgeInsets? = nil,
                contentOffset: UIOffset? = nil,
                itemAnimationOverride: PTTabBarItemAnimationStyle? = nil) {
        self.title = title
        self.identifier = nil
        self.content = content
        self.viewController = viewController
        self.contentInsets = contentInsets
        self.contentOffset = contentOffset
        self.itemAnimationOverride = itemAnimationOverride
    }

    public init(identifier: String,
                title: String,
                content: PTTabBarItemContent,
                viewController: UIViewController,
                contentInsets: UIEdgeInsets? = nil,
                contentOffset: UIOffset? = nil,
                itemAnimationOverride: PTTabBarItemAnimationStyle? = nil) {
        self.identifier = identifier
        self.title = title
        self.content = content
        self.viewController = viewController
        self.contentInsets = contentInsets
        self.contentOffset = contentOffset
        self.itemAnimationOverride = itemAnimationOverride
    }

    var dynamicIdentity: String {
        if let identifier { return "explicit:" + identifier }
        return "controller:" + String(describing: ObjectIdentifier(viewController))
    }
}

/// Appearance of the overflow affordance, independent of the Sendable capacity policy.
/// Offset is measured in points from the default top-trailing position.
/// Positive X moves physically right, positive Y moves down, in both LTR and RTL.
@MainActor
public struct PTTabBarOverflowIndicatorAppearance {
    /// Image shown when the overflow menu is closed. nil hides the indicator.
    public var collapsedImage: UIImage?
    /// Image shown when the overflow menu is open. nil hides the indicator.
    public var expandedImage: UIImage?
    public var size: CGSize
    public var offsetX: CGFloat
    public var offsetY: CGFloat
    /// Set nil to inherit tint, or use an original-rendering UIImage for its own colors.
    public var tintColor: UIColor?

    public init(collapsedImage: UIImage? = PTSymbolResolver.image(PTSymbol(rawValue: "chevron.up")),
                expandedImage: UIImage? = PTSymbolResolver.image(PTSymbol(rawValue: "chevron.down")),
                size: CGSize = CGSize(width: 13, height: 13),
                offsetX: CGFloat = 0,
                offsetY: CGFloat = 0,
                tintColor: UIColor? = .label) {
        self.collapsedImage = collapsedImage
        self.expandedImage = expandedImage
        self.size = size
        self.offsetX = offsetX
        self.offsetY = offsetY
        self.tintColor = tintColor
    }

    var resolvedSize: CGSize {
        CGSize(width: size.width.isFinite ? max(0, size.width) : 13,
               height: size.height.isFinite ? max(0, size.height) : 13)
    }

    var resolvedX: CGFloat { offsetX.isFinite ? offsetX : 0 }
    var resolvedY: CGFloat { offsetY.isFinite ? offsetY : 0 }

    func image(isExpanded: Bool) -> UIImage? {
        isExpanded ? expandedImage : collapsedImage
    }
}

@MainActor
final public class PTTabBarView: UIView {

    /// The presentation renderer is driven by one immutable input signature.
    /// UIKit can call `layoutSubviews` repeatedly without any semantic change;
    /// rebuilding slot constraints and renderer layers for those calls creates
    /// avoidable work and can interrupt an in-flight visual transaction.
    private struct PTTabBarPresentationInputSignature: Equatable {
        let configuration: PTTabBarPresentationConfiguration
        let itemIDs: [String]
        let bounds: CGRect
        let visualIndex: Int
        let intrinsicWidths: [CGFloat]
        let adaptiveAxis: PTAdaptiveBarAxis
        let isMinimized: Bool
        let hasOverflowProjection: Bool
        let hasCenterAction: Bool
        let usesScrollableFallback: Bool
        let safeAreaInsets: UIEdgeInsets
        let layoutDirection: UIUserInterfaceLayoutDirection
        let userInterfaceStyle: UIUserInterfaceStyle
        let contentSizeCategory: String
        let displayScale: CGFloat
        let effectiveTouchTarget: CGFloat
        let tabContentSpacing: CGFloat
        let reduceMotion: Bool
        let transitionVelocity: CGFloat
        let interactive: Bool
        let transitionProgress: CGFloat?
    }

    /// 是否允许选中（可拦截）
    public var shouldSelectIndex: ((Int) -> Bool)?
    /// 即将选中
    public var willSelectIndex: ((Int) -> Void)?
    /// 已经选中
    public var didSelectIndex: ((Int) -> Void)?
    /// 已经选中
    var didSelectInsideIndex: ((Int) -> Void)?
    // 🌟 新增：双击 Item 的 Callback
    public var didDoubleTapIndex: ((Int) -> Void)?
    /// 中间点击
    public var didTapCenter: PTActionTask?
    /// Badge removecallback
    public var badgeDragRemoveIndex: ((Int) -> Void)?

    public var items: [PTTabBarItemView] = []
    // English: Keep one immutable appearance snapshot for all items in this bar.
    // Español: Mantiene una única instantánea inmutable de apariencia para todos los elementos de esta barra.
    // 中文：为当前 TabBar 的所有项目保存一份不可变外观快照。
    public private(set) var appearanceSnapshot: PTTabBarAppearance
    private var localPresentationOverride: PTTabBarPresentationConfiguration?
    private var lastEffectivePresentationStyle = PTTabBarEffectivePresentationStyle()
    private var lastPresentationItemIDs: [String] = []
    private var lastPresentationInputSignature: PTTabBarPresentationInputSignature?
    private var presentationLayoutRevision: UInt64 = 0
    private var presentationWidthConstraints: [NSLayoutConstraint] = []
    private var isRefreshingPresentationSnapshot = false
    public private(set) var effectivePresentationStyle = PTTabBarEffectivePresentationStyle()
    public private(set) var presentationLayoutSnapshot = PTTabBarLayoutSnapshot()
    private let presentationLifecycle = PTTabBarPresentationLifecycle()
    private let presentationRenderer = PTTabBarPresentationRenderer()

    /// Typed V7 presentation configuration.  Setting it is a local override;
    /// it never mutates PTAppBaseConfig or another TabBar's appearance.
    public var presentationConfiguration: PTTabBarPresentationConfiguration {
        get { (localPresentationOverride ?? appearanceSnapshot.presentationConfiguration).resolved }
        set {
            let resolved = newValue.resolved
            guard localPresentationOverride != resolved else { return }
            localPresentationOverride = resolved
            applyPresentationConfiguration(resolved)
        }
    }

    /// Restores the bar to the presentation value captured by its appearance.
    public func clearPresentationOverride() {
        guard localPresentationOverride != nil else { return }
        localPresentationOverride = nil
        applyPresentationConfiguration(presentationConfiguration)
    }

    var tabBarState = PTTabBarState()

    /// Opt-in overflow rendering. Existing callers retain the legacy layout.
    public var dynamicConfiguration = PTTabBarDynamicConfiguration() {
        didSet {
            guard oldValue != dynamicConfiguration else { return }
            uninstallDynamicSurface()
            setNeedsLayout()
        }
    }
    /// Live visual customization; never rebuilds tabs, controllers, badges or the overflow menu.
    public var overflowIndicatorAppearance = PTTabBarOverflowIndicatorAppearance() {
        didSet { updateOverflowIndicatorAppearance(updateGeometry: true) }
    }
    private var dynamicIndicatorLayoutDirection: UIUserInterfaceLayoutDirection?
    private var dynamicConfigs: [PTTabBarItemConfig] = []
    private var dynamicBadges = PTTabBarDynamicBadgeStore()
    private var dynamicSurface: PTTabBarDynamicSurface?
    private var isUninstallingDynamicSurface = false
    private var lastDynamicIdentityDiagnostic: String?
    private var lastSelectionHostSize: CGSize?
    private let dynamicStack = UIStackView()
    private let dynamicChevron = UIImageView(image: PTSymbolResolver.image(PTSymbol(rawValue: "chevron.up")))
    private let dynamicAggregate = UILabel()
    private var dynamicVisibleIndices: [Int] = []
    private var dynamicRepresentativeIndex: Int?
    private(set) var dynamicMenuOpen = false
    var dynamicMenuVisibilityChanged: ((Bool) -> Void)?
    var dynamicVisibleRealIndices: [Int] { dynamicVisibleIndices }

    override public var isHidden: Bool {
        didSet {
            if isHidden {
                cancelSelectionPreview()
                interruptSelectionAnimation()
                closeDynamicMenu(animated: false)
            }
            else { setNeedsLayout() }
        }
    }
    var currentIndex: Int {
        get { tabBarState.currentIndex }
        set { tabBarState.currentIndex = newValue }
    }
    let glassBackgroundView = UIVisualEffectView()
    private let leftStackView = UIStackView()
    private let rightStackView = UIStackView()
    private let classicScrollView = UIScrollView()
    private let classicScrollRow = UIView()
    private let classicScrollAction = UIView()
    private struct ScrollGeometry: Equatable {
        let viewportInsets: UIEdgeInsets
        let capacity: PTTabBarLayoutEngine.AxisCapacity
        let vertical: Bool
        let crossLength: CGFloat
    }
    private var lastScrollGeometry: ScrollGeometry?
    public var usesScrollableFallback: Bool { classicScrollView.superview != nil }
    private var centerButton = UIView()
    private let centerEffectView = UIVisualEffectView()
    private var centerContent:PTTabBarItemContent?
    private var centerTitleOverride: String?
    private var minimizedItemIndex: Int?
    private var lastMinimizedMediaSize: CGSize?
    private var centerMediaConstraints: [NSLayoutConstraint] = []
    private var miniMediaConstraints: [NSLayoutConstraint] = []
    private let highlightLayer = CAGradientLayer()
    
    public var centerTitle:String {
        get {
            centerTitleOverride ?? appearanceSnapshot.layout.tabbarCenterName
        }
        set {
            centerTitleOverride = newValue
            centerNameLabel.text = newValue
            centerNameLabel.isHidden = newValue.isEmpty || adaptiveAxis == .verticalEdge || !hasCenterAction
            centerButton.accessibilityLabel = newValue.isEmpty ? "PT TabBar action".localized() : newValue
            lastScrollGeometry = nil
            setNeedsLayout()
        }
    }
    
    private lazy var centerNameLabel:UILabel = {
        let view = UILabel()
        PTUIAccessibility.applyDynamicType(to: view,
                                           font: appearanceSnapshot.layout.tabbarCenterNameFont)
        view.textColor = appearanceSnapshot.layout.tabbarCenterNameColor
        view.textAlignment = .center
        view.numberOfLines = 0
        view.lineBreakMode = .byTruncatingTail
        view.isHidden = appearanceSnapshot.layout.tabbarCenterName.stringIsEmpty()
        view.text = centerTitle
        return view
    }()
    
    var layoutStyle: PTTabBarLayoutStyle {
        get { tabBarState.layoutStyle }
        set { tabBarState.layoutStyle = newValue }
    }
    public var currentBarLayoutStyle : PTTabBarLayoutStyle {
        get {
            layoutStyle
        }
    }

    // English: The coordinator changes only the presentation axis; item identity and content instances remain intact.
    // Español: El coordinador cambia solo el eje de presentación; conserva la identidad y el contenido de cada elemento.
    // 中文：协调器只切换展示轴，不重建 Tab 项身份和内容实例。
    public private(set) var adaptiveAxis: PTAdaptiveBarAxis = .horizontalClassic

    public var hasCenterAction: Bool {
        centerContent != nil && (dynamicSurface != nil || !centerButton.isHidden)
    }

    // English: Reuse raster center content in a native TabBar without creating a fake controller.
    // Español: Reutiliza el contenido rasterizado central en un TabBar nativo sin crear un controlador falso.
    // 中文：在系统 TabBar 中复用中间位图内容，不创建伪造控制器。
    var systemCenterImage: UIImage? {
        centerContent?.systemImage
    }

    var systemCenterSelectedImage: UIImage? {
        centerContent?.systemSelectedImage
    }

    // English: Preserve the existing center action when the center item is merged into a native item.
    // Español: Conserva la acción central existente cuando el elemento central se integra en un elemento nativo.
    // 中文：中间项目合并到系统项目后继续保留原有中间操作。
    func triggerCenterAction() {
        didTapCenter?()
    }
    
    // 🌟 新增：用于最小化时展示当前 Icon 的容器
    lazy var minimizedCenterView: UIView = {
        let view = UIView()
        view.isUserInteractionEnabled = true // 让点击事件穿透
        // 单击手势
        let singleTap = UITapGestureRecognizer(target: self, action: #selector(handleMinimizedSingleTap))
        view.addGestureRecognizer(singleTap)
        
        // 双击手势（保持和你原有 Item 一致的逻辑）
        let doubleTap = UITapGestureRecognizer(target: self, action: #selector(handleMinimizedDoubleTap))
        doubleTap.numberOfTapsRequired = 2
        doubleTap.cancelsTouchesInView = false
        view.addGestureRecognizer(doubleTap)
        return view
    }()

    // 🌟 新增：全局共享的选中底色遮罩容器
    let sharedSelectionMaskView = UIView()
    let sharedMaskGlassView = UIVisualEffectView()
    let selectionFusionView = UIVisualEffectView()
    let selectionTrailView = UIVisualEffectView()
    /// One reusable iOS 17+ shape layer for the Viscous contour. It is kept
    /// behind the item stacks and never creates per-frame views or effects.
    let selectionFluidLayer = CAShapeLayer()
    private var selectionFluidHost: UIView?
    var selectionFluidState: PTTabBarFluidState?
    var selectionFluidSourceFrame: CGRect?
    var selectionFluidMaximumDistance: CGFloat = 0
    var selectionMagneticCapturedIndex: Int?
    var selectionLastMagneticHapticTime: CFTimeInterval = 0
    var selectionDebugMetrics = PTTabBarSelectionDebugMetrics()
    var selectionTransitionPending = false
    var selectionRequestGeneration: UInt = 0
    var selectionPressActive = false
    var selectionInteractionActive = false
    var selectionFeedbackActive = false
    var selectionMaterialNeedsRefresh = false
    var selectionFadeAnimator: UIViewPropertyAnimator?
    var selectionReleaseVelocity: CGFloat = 0
    var selectionReleaseFromDrag = false
    var selectionDragMotion: PTTabBarDragMotion?
    // The drag display link is consumed by PTTabBarSelectionCoordinator.swift,
    // which is an extension of this view. Keep the runtime resource owned by
    // the view, but do not touch it from deinit under Swift 6 isolation rules.
    var selectionDragDisplayLink: CADisplayLink?
    var selectionDragLastTimestamp: CFTimeInterval = 0
    var selectionDragLastInputTime: CFTimeInterval = 0
    var selectionDragGrabOffset: CGFloat = 0
    var selectionTargetFrame: CGRect?
    /// Runtime animation policy is independent of the appearance/material snapshot.
    public var selectionAnimationConfiguration = PTTabBarSelectionAnimationConfiguration() {
        didSet {
            guard oldValue != selectionAnimationConfiguration else { return }
            cancelSelectionPreview()
            interruptSelectionAnimation()
            for item in items { item.applySelectionAnimationConfiguration(selectionAnimationConfiguration) }
            setupSharedSelectionMask()
            updateSelectionMaskFrame(to: currentIndex, animated: false)
        }
    }
    var selectionAnimator: UIViewPropertyAnimator?
    var selectionAnimationGeneration: UInt = 0
    var selectionPreviewIndex: Int? {
        didSet {
            guard oldValue != selectionPreviewIndex else { return }
            if let oldValue, items.indices.contains(oldValue) {
                items[oldValue].setSelectionDragPreview(nil, showFallbackSurface: false)
            }
            if let index = selectionPreviewIndex, items.indices.contains(index) {
                if currentIndex != index, items.indices.contains(currentIndex) {
                    items[currentIndex].setSelectionDragPreview(false, showFallbackSurface: false)
                }
                items[index].setSelectionDragPreview(true,
                    showFallbackSurface: !hasSelectionSurface)
            } else if items.indices.contains(currentIndex) {
                items[currentIndex].setSelectionDragPreview(nil, showFallbackSurface: false)
            }
            selectionDebugMetrics.recordPreviewCandidateChange()
            refreshPresentationSnapshot(visualSelectedIndex: selectionPreviewIndex,
                                        interactive: selectionPreviewIndex != nil)
        }
    }
    lazy var selectionPanGesture: UIPanGestureRecognizer = {
        let gesture = UIPanGestureRecognizer(target: self, action: #selector(handleSelectionPan(_:)))
        gesture.maximumNumberOfTouches = 1
        gesture.cancelsTouchesInView = true
        gesture.delegate = self
        return gesture
    }()

    // English: Enable the native glass surface automatically on iOS 27 while keeping explicit legacy styles authoritative.
    // Español: Activa automáticamente la superficie de vidrio nativa en iOS 27 y conserva la autoridad de los estilos heredados explícitos.
    // 中文：iOS 27 自动启用系统玻璃表面，同时保留显式旧样式的优先级。
    private var usesGlassSurfaceContainer: Bool {
        if appearanceSnapshot.layout.tab26Mode || appearanceSnapshot.layout.tabbarMetailMode {
            return true
        }

        if #available(iOS 26.0, *), case .glass = appearanceSnapshot.visualStyle { return true }
        guard #available(iOS 27.0, *) else { return false }

        switch appearanceSnapshot.visualStyle {
        case .automatic, .glass:
            return true
        case .classic, .material:
            return false
        }
    }

    private var lastHorizontalMetrics: PTTabBarLayoutEngine.HorizontalMetrics?
    var hostMinimumTouchTarget: CGFloat = 44 {
        didSet { if oldValue != hostMinimumTouchTarget { setNeedsLayout() } }
    }
    var effectiveTouchTarget: CGFloat {
        max(appearanceSnapshot.layout.adaptiveConfiguration.touchTarget,
            PTTabBarLayoutEngine.validSpacing(hostMinimumTouchTarget))
    }
    var horizontalMetrics: PTTabBarLayoutEngine.HorizontalMetrics {
        let layout = appearanceSnapshot.layout
        let titleHeight = ceil(max(
            UIFontMetrics.default.scaledFont(for: appearanceSnapshot.normalFont, compatibleWith: traitCollection).lineHeight,
            UIFontMetrics.default.scaledFont(for: appearanceSnapshot.selectedFont, compatibleWith: traitCollection).lineHeight))
        let padding = [layout.tabTopSpacing, layout.tabBottomSpacing, layout.tabContentSpacing]
            .reduce(CGFloat.zero) { $0 + ($1.isFinite ? max(0, $1) : 0) }
        let policy = layout.adaptiveConfiguration
        let minimum = policy.minimumSurfaceHeight.isFinite ? max(44, policy.minimumSurfaceHeight) : 49
        return PTTabBarLayoutEngine.horizontalMetrics(
            safeBottom: superview?.safeAreaInsets.bottom ?? safeAreaInsets.bottom,
            appearance: layout, minimumRowHeight: max(minimum, effectiveTouchTarget +
                PTTabBarLayoutEngine.validSpacing(layout.tabTopSpacing) +
                PTTabBarLayoutEngine.validSpacing(layout.tabBottomSpacing), titleHeight + padding + 18))
    }

    private var actualRowInsets: PTTabBarLayoutEngine.RowInsets {
        let height = bounds.height > 0 ? bounds.height : horizontalMetrics.containerHeight
        return PTTabBarLayoutEngine.rowInsets(height: height, metrics: horizontalMetrics,
            appearance: appearanceSnapshot.layout, hasGlassContainer: usesGlassSurfaceContainer,
            touchTarget: effectiveTouchTarget)
    }

    private var rendererGeometry: PTTabBarLayoutEngine.RendererGeometry {
        let height = bounds.height > 0 ? bounds.height : horizontalMetrics.containerHeight
        let menuTop = superview.map {
            convert(CGPoint(x: 0, y: $0.safeAreaLayoutGuide.layoutFrame.minY), from: $0).y
        } ?? 0
        return PTTabBarLayoutEngine.rendererGeometry(size: CGSize(width: bounds.width, height: height),
            sides: surfaceSideInsets,
            dynamicSides: resolveSideInsets(preferred: max(12, appearanceSnapshot.layout.tabbarBar26LRSpacing)),
            rowInsets: actualRowInsets, hasGlassContainer: usesGlassSurfaceContainer,
            vertical: adaptiveAxis == .verticalEdge, classicSafeArea: horizontalMetrics.classicSafeArea,
            touchTarget: effectiveTouchTarget, menuTop: menuTop)
    }

    private var rendererFloatingGap: CGFloat {
        max(0, (bounds.height > 0 ? bounds.height : horizontalMetrics.containerHeight) - rendererGeometry.surface.height)
    }

    private var hostSideInsets: UIEdgeInsets {
        // Local safe area already intersects the host with this bar's actual frame.
        // Avoid importing a whole window's left/right insets into an inset standalone preview.
        safeAreaInsets
    }

    private func resolveSideInsets(preferred: CGFloat) -> PTTabBarLayoutEngine.SideInsets {
        let policy = appearanceSnapshot.layout.adaptiveConfiguration
        let split = layoutStyle == .centerRaised && centerContent != nil
        let center = split ? max(effectiveTouchTarget, resolvedCenterButtonSize) : 0
        let capacity = PTTabBarLayoutEngine.axisCapacity(viewport: bounds.width, touchTarget: effectiveTouchTarget,
            center: center, leading: split ? items.count / 2 : items.count,
            trailing: split ? items.count - items.count / 2 : 0)
        return PTTabBarLayoutEngine.sideInsets(width: bounds.width,
            safeLeft: hostSideInsets.left, safeRight: hostSideInsets.right,
            preferred: preferred, required: capacity.centeredRequiredLength,
            allowsCompression: policy.adapts && policy.allowsHorizontalInsetCompression)
    }

    var resolvedHorizontalInsets: PTTabBarLayoutEngine.SideInsets {
        resolveSideInsets(preferred: appearanceSnapshot.layout.tabbarBar26LRSpacing)
    }

    var resolvedHorizontalInset: CGFloat {
        min(resolvedHorizontalInsets.left, resolvedHorizontalInsets.right)
    }

    private var surfaceSideInsets: PTTabBarLayoutEngine.SideInsets {
        resolveSideInsets(preferred: appearanceSnapshot.layout.tab26Mode ? appearanceSnapshot.layout.tabbarBar26LRSpacing : 0)
    }

    var resolvedCenterButtonSize: CGFloat {
        let configured = PTTabBarLayoutEngine.validSpacing(appearanceSnapshot.layout.tabbarCenterButtonSize)
        let policy = appearanceSnapshot.layout.adaptiveConfiguration
        if adaptiveAxis == .verticalEdge, bounds.width > 0, bounds.height > 0 {
            return min(configured, bounds.width, bounds.height)
        }
        guard bounds.width > 0, policy.adapts, policy.allowsCenterButtonScaling else { return configured }
        let available = max(0, bounds.width - hostSideInsets.left - hostSideInsets.right)
        let itemCount = layoutStyle == .centerRaised && centerContent != nil
            ? max(items.count / 2, items.count - items.count / 2) * 2 : items.count
        return min(configured, max(effectiveTouchTarget, available - CGFloat(itemCount) * effectiveTouchTarget))
    }

    private var lastHorizontalInsets: PTTabBarLayoutEngine.SideInsets?
    private var lastRowInsets: PTTabBarLayoutEngine.RowInsets?
    private var lastCenterButtonSize: CGFloat?
    private var lastRailBounds: CGSize?
    private var classicRowBottomInset: CGFloat {
        let geometry = rendererGeometry
        let parentHeight = usesGlassSurfaceContainer ? geometry.surface.height :
            (bounds.height > 0 ? bounds.height : horizontalMetrics.containerHeight)
        return max(0, parentHeight - geometry.row.maxY)
    }
    private var classicRowTopInset: CGFloat { rendererGeometry.row.minY }

    // MARK: - Init
    public override init(frame: CGRect) {
        let appearance = PTTabBarAppearance.legacyDefault
        self.appearanceSnapshot = appearance
        self.selectionAnimationConfiguration = appearance.layout.selectionAnimationConfiguration
        super.init(frame: frame)
        setupUI()
        installAccessibilityObservers()
    }

    // English: Allow new callers to inject a stable appearance without changing the legacy initializer.
    // Español: Permite inyectar una apariencia estable sin cambiar el inicializador heredado.
    // 中文：允许新调用方注入稳定外观，同时保持旧初始化方法不变。
    public init(frame: CGRect, appearance: PTTabBarAppearance) {
        self.appearanceSnapshot = appearance
        self.selectionAnimationConfiguration = appearance.layout.selectionAnimationConfiguration
        super.init(frame: frame)
        setupUI()
        installAccessibilityObservers()
    }

    required init?(coder: NSCoder) {
        let appearance = PTTabBarAppearance.legacyDefault
        self.appearanceSnapshot = appearance
        self.selectionAnimationConfiguration = appearance.layout.selectionAnimationConfiguration
        super.init(coder: coder)
        setupUI()
        installAccessibilityObservers()
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    public override func didMoveToWindow() {
        super.didMoveToWindow()
        if window == nil {
            lastPresentationInputSignature = nil
            cancelSelectionPreview()
            interruptSelectionAnimation()
            presentationLifecycle.uninstall()
            presentationRenderer.uninstall()
            selectionPanGesture.delegate = nil
            selectionAnimator?.stopAnimation(true)
            selectionFadeAnimator?.stopAnimation(true)
        } else if presentationConfiguration.isCustomMode {
            lastPresentationInputSignature = nil
            if !presentationLifecycle.isInstalled { _ = presentationLifecycle.install() }
            setNeedsLayout()
        }
    }

    @objc private func selectionApplicationWillResignActive() {
        cancelSelectionPreview()
        interruptSelectionAnimation()
        updateSelectionMaskFrame(to: currentIndex, animated: false, ensuringLayout: false)
    }

    private func installAccessibilityObservers() {
        NotificationCenter.default.addObserver(self,
                                               selector: #selector(selectionApplicationWillResignActive),
                                               name: UIApplication.willResignActiveNotification,
                                               object: nil)
        NotificationCenter.default.addObserver(self,
                                               selector: #selector(accessibilityAppearanceDidChange),
                                               name: UIAccessibility.reduceTransparencyStatusDidChangeNotification,
                                               object: nil)
        NotificationCenter.default.addObserver(self,
                                               selector: #selector(selectionMotionAccessibilityDidChange),
                                               name: UIAccessibility.reduceMotionStatusDidChangeNotification,
                                               object: nil)
        registerForTraitChanges([UITraitUserInterfaceStyle.self, UITraitAccessibilityContrast.self]) {
            (bar: PTTabBarView, _: UITraitCollection) in
            bar.accessibilityAppearanceDidChange()
        }
        registerForTraitChanges([UITraitPreferredContentSizeCategory.self, UITraitLayoutDirection.self]) {
            (bar: PTTabBarView, _: UITraitCollection) in
            bar.setNeedsLayout()
        }
    }

    @objc private func selectionMotionAccessibilityDidChange() {
        cancelSelectionPreview()
        interruptSelectionAnimation()
        updateSelectionMaskFrame(to: currentIndex, animated: false)
    }

    @objc private func accessibilityAppearanceDidChange() {
        lastPresentationInputSignature = nil
        cancelSelectionPreview()
        interruptSelectionAnimation()
        updateVisualAppearance()
        closeDynamicMenu(animated: false)
        dynamicSurface?.refreshMaterial()
        updateSelectionMaskFrame(to: currentIndex, animated: false)
    }

    // MARK: - Setup

    private func setupUI() {

        backgroundColor = .clear

        setupGlassEffect()
        setupSharedSelectionMask() // 🌟 1. 优先初始化共享遮罩（保证在 StackView 底层）
        addGestureRecognizer(selectionPanGesture)
        selectionPanGesture.isEnabled = selectionAnimationConfiguration.allowsInteractiveDragging
        setupStackView()
        setupShadow()
        setupCenterButton()
    }

    /// Replace the captured appearance without rebuilding items, controllers or callbacks.
    /// Explicit media adoption is opt-in to preserve independently themed custom content.
    public func applyAppearance(_ appearance: PTTabBarAppearance,
                                adoptMediaAppearance: Bool = false,
                                resetCenterTitleOverride: Bool = false) {
        lastPresentationInputSignature = nil
        cancelSelectionPreview()
        interruptSelectionAnimation()
        removeClassicScrollFallback()
        uninstallDynamicSurface()
        let previousContainer = glassBackgroundView.superview != nil
        appearanceSnapshot = appearance
        if resetCenterTitleOverride { centerTitleOverride = nil }

        if previousContainer != usesGlassSurfaceContainer {
            for stack in [leftStackView, rightStackView] {
                stack.snp.removeConstraints()
                stack.removeFromSuperview()
            }
            sharedSelectionMaskView.removeFromSuperview()
            if usesGlassSurfaceContainer {
                setupGlassEffect()
                sendSubviewToBack(glassBackgroundView)
            } else {
                glassBackgroundView.snp.removeConstraints()
                glassBackgroundView.removeFromSuperview()
                glassBackgroundView.effect = nil
            }
            let parent = usesGlassSurfaceContainer ? glassBackgroundView.contentView : self
            for stack in [leftStackView, rightStackView] { parent.addSubview(stack) }
            bringSubviewToFront(centerButton)
            bringSubviewToFront(centerNameLabel)
        }

        centerButton.backgroundColor = appearance.layout.tabbarCenterBGColor
        centerNameLabel.text = centerTitle
        centerNameLabel.textColor = appearance.layout.tabbarCenterNameColor
        PTUIAccessibility.applyDynamicType(to: centerNameLabel, font: appearance.layout.tabbarCenterNameFont)
        centerButton.accessibilityLabel = centerTitle.isEmpty ? "PT TabBar action".localized() : centerTitle
        for item in items { item.applyAppearance(appearance, adoptMediaAppearance: adoptMediaAppearance) }
        if adoptMediaAppearance { centerContent?.applyTabBarAppearance(appearance) }

        lastHorizontalMetrics = nil
        lastHorizontalInsets = nil
        lastRowInsets = nil
        lastCenterButtonSize = nil
        lastRailBounds = nil
        lastMinimizedMediaSize = nil
        setupShadow()
        selectionAnimationConfiguration = appearance.layout.selectionAnimationConfiguration
        setupSharedSelectionMask()
        updateVisualAppearance()
        if minimizedCenterView.superview != nil {
            if glassBackgroundView.superview != nil {
                glassBackgroundView.snp.remakeConstraints { $0.edges.equalToSuperview() }
            }
            sharedSelectionMaskView.alpha = 0
            bringSubviewToFront(minimizedCenterView)
        } else {
            sharedSelectionMaskView.alpha = 1
            applyAdaptiveAxisLayout()
            settleSelectionSurface(animated: false)
        }
        refreshPresentationSnapshot()
        setNeedsLayout()
        superview?.setNeedsLayout()
    }

    // English: Switch the shared renderer contract without rebuilding item or media instances.
    // Español: Cambia el contrato compartido del renderer sin reconstruir los elementos ni sus medios.
    // 中文：切换共用 renderer 契约，但不重建 item、媒体、角标或控制器。
    private func applyPresentationConfiguration(_ configuration: PTTabBarPresentationConfiguration) {
        lastPresentationInputSignature = nil
        cancelSelectionPreview()
        interruptSelectionAnimation()
        if configuration.isCustomMode {
            if !presentationLifecycle.isInstalled { _ = presentationLifecycle.install() }
            else { _ = presentationLifecycle.update() }
        } else {
            presentationLifecycle.uninstall()
        }
        for item in items {
            item.applyPresentationPolicy(configuration.iconTitlePolicy,
                                        progress: 1,
                                        isActive: configuration.isCustomMode)
        }
        refreshPresentationSnapshot()
        setNeedsLayout()
    }

    private var presentationItemIDs: [String] {
        guard dynamicConfigs.count == items.count else {
            return items.indices.map { "index:\($0)" }
        }
        return dynamicConfigs.map(\.dynamicIdentity)
    }

    func refreshPresentationSnapshot(visualSelectedIndex: Int? = nil,
                                     transitionVelocity: CGFloat = 0,
                                     interactive: Bool = false,
                                     transitionProgress: CGFloat? = nil) {
        guard !isRefreshingPresentationSnapshot else { return }
        isRefreshingPresentationSnapshot = true
        defer { isRefreshingPresentationSnapshot = false }
        let configuration = presentationConfiguration.resolved
        let ids = presentationItemIDs
        let visualIndex = visualSelectedIndex.flatMap { items.indices.contains($0) ? $0 : nil } ?? currentIndex
        let selectedID = ids.indices.contains(visualIndex) ? ids[visualIndex] : nil
        let intrinsicWidths = items.enumerated().map { index, item in
            let titleWidth = item.titleLabelForLayout?.intrinsicContentSize.width ?? 0
            let contentWidth = item.preferredContentSize.width
            let base = max(effectiveTouchTarget, contentWidth + 16)
            let selectedExpansion: CGFloat = configuration.iconTitlePolicy == .selectedHorizontal && index == visualIndex
                ? titleWidth + max(4, appearanceSnapshot.layout.tabContentSpacing) + 8
                : 0
            return base + selectedExpansion
        }
        let environment = PTTabBarPresentationEnvironment(
            itemCount: items.count,
            availableWidth: bounds.width,
            requiredWidth: intrinsicWidths.reduce(0, +),
            isVerticalRail: adaptiveAxis == .verticalEdge,
            isMinimized: minimizedCenterView.superview != nil,
            isNativeRenderer: false,
            hasOverflowProjection: dynamicSurface != nil,
            hasCenterAction: hasCenterAction,
            allowsCustomRenderer: true
        )
        let signature = PTTabBarPresentationInputSignature(
            configuration: configuration,
            itemIDs: ids,
            bounds: bounds,
            visualIndex: visualIndex,
            intrinsicWidths: intrinsicWidths,
            adaptiveAxis: adaptiveAxis,
            isMinimized: minimizedCenterView.superview != nil,
            hasOverflowProjection: dynamicSurface != nil,
            hasCenterAction: hasCenterAction,
            usesScrollableFallback: usesScrollableFallback,
            safeAreaInsets: safeAreaInsets,
            layoutDirection: effectiveUserInterfaceLayoutDirection,
            userInterfaceStyle: traitCollection.userInterfaceStyle,
            contentSizeCategory: traitCollection.preferredContentSizeCategory.rawValue,
            displayScale: traitCollection.displayScale,
            effectiveTouchTarget: effectiveTouchTarget,
            tabContentSpacing: appearanceSnapshot.layout.tabContentSpacing,
            reduceMotion: UIAccessibility.isReduceMotionEnabled,
            transitionVelocity: transitionVelocity,
            interactive: interactive,
            transitionProgress: transitionProgress
        )
        guard signature != lastPresentationInputSignature else { return }
        lastPresentationInputSignature = signature
        let effective = PTTabBarEffectivePresentationStyle.resolve(configuration: configuration,
                                                                      environment: environment)
        let centered = effective.effective == .orbitCentered
        let nextSnapshot = PTTabBarLayoutSnapshot.make(
            ids: ids,
            viewport: bounds,
            selectedID: selectedID,
            intrinsicWidths: intrinsicWidths,
            minimumHitTarget: configuration.minimumHitTarget,
            centeredSelection: centered,
            revision: presentationLayoutRevision &+ 1
        )
        let previousSnapshot = presentationLayoutSnapshot
        presentationLayoutRevision &+= 1
        presentationLayoutSnapshot = nextSnapshot
        effectivePresentationStyle = effective
        // Constraints are applied from the deterministic snapshot first.  The
        // second pass below rebases it to the frames UIKit actually produced,
        // so renderer, selection mask and hit testing consume one coordinate
        // source instead of three subtly different layouts.
        applyPresentationSlotWidths()
        if effective.effective != .standard,
           adaptiveAxis == .horizontalClassic,
           layoutStyle == .normal,
           !usesScrollableFallback {
            layoutIfNeeded()
            presentationLayoutSnapshot = actualPresentationSnapshot(from: nextSnapshot,
                                                                      minimumHitTarget: configuration.minimumHitTarget)
        }
        let resolvedSnapshot = presentationLayoutSnapshot
        let layoutChanged = previousSnapshot.slots != resolvedSnapshot.slots
            || previousSnapshot.selectedID != resolvedSnapshot.selectedID
            || previousSnapshot.contentWidth != resolvedSnapshot.contentWidth
        let transition: PTTabBarPresentationTransitionFrame? = {
            guard let sourceID = previousSnapshot.selectedID,
                  let targetID = resolvedSnapshot.selectedID,
                  sourceID != targetID,
                  let source = previousSnapshot.slot(for: sourceID)?.presentationFrame,
                  let target = resolvedSnapshot.slot(for: targetID)?.presentationFrame else { return nil }
            let progress = transitionProgress ?? (interactive ? 1 : 0)
            return PTTabBarPresentationTransitionFrame(sourceID: sourceID,
                                                       targetID: targetID,
                                                       sourceFrame: source,
                                                       targetFrame: target,
                                                       progress: progress,
                                                       velocity: transitionVelocity,
                                                       isInteractive: interactive)
        }()

        if effective.effective != .standard {
            if !presentationLifecycle.isInstalled { _ = presentationLifecycle.install() }
            else if effective != lastEffectivePresentationStyle || layoutChanged || ids != lastPresentationItemIDs {
                _ = presentationLifecycle.update()
            }
            presentationRenderer.update(style: effective.effective,
                                        snapshot: resolvedSnapshot,
                                        configuration: configuration,
                                        palette: PTTabBarPresentationPalette(normalColor: appearanceSnapshot.normalColor,
                                                                             selectedColor: appearanceSnapshot.selectedColor,
                                                                             selectedSurfaceColor: appearanceSnapshot.layout.tabSelectedMetailColor),
                                        reduceMotion: UIAccessibility.isReduceMotionEnabled,
                                        items: items,
                                        itemIDs: ids,
                                        transition: transition)
        } else {
            if presentationLifecycle.isInstalled { presentationLifecycle.uninstall() }
            presentationRenderer.uninstall()
        }
        lastEffectivePresentationStyle = effective
        lastPresentationItemIDs = ids

        let policy = effective.effective == .standard ? .normalVertical : configuration.iconTitlePolicy
        // The renderer owns source/target progress while a transition exists.
        // Re-applying the committed state here would collapse the expansion
        // before the next display-link tick.
        if transition == nil {
            for (index, item) in items.enumerated() {
                item.applyPresentationPolicy(policy,
                                            progress: index == visualIndex ? 1 : 0,
                                            isActive: effective.effective != .standard)
            }
        }
    }

    private func actualPresentationSnapshot(from model: PTTabBarLayoutSnapshot,
                                            minimumHitTarget: CGFloat) -> PTTabBarLayoutSnapshot {
        let minimum = minimumHitTarget.isFinite ? max(44, minimumHitTarget) : 44
        let slots = model.slots.compactMap { slot -> PTTabBarSlotLayout? in
            guard let index = presentationItemIDs.firstIndex(of: slot.id),
                  items.indices.contains(index) else { return nil }
            let item = items[index]
            guard item.isDescendant(of: self), !item.bounds.isEmpty else { return nil }
            let frame = item.convert(item.bounds, to: self)
            guard frame.width.isFinite, frame.height.isFinite, !frame.isEmpty else { return nil }
            let hitHeight = max(minimum, frame.height)
            let hit = frame.union(CGRect(x: frame.minX,
                                         y: frame.midY - hitHeight / 2,
                                         width: frame.width,
                                         height: hitHeight))
            return PTTabBarSlotLayout(id: slot.id,
                                      modelFrame: slot.modelFrame,
                                      presentationFrame: frame,
                                      hitFrame: hit,
                                      order: slot.order)
        }
        guard slots.count == model.slots.count else { return model }
        let maxX = slots.map { $0.presentationFrame.maxX }.max() ?? 0
        return PTTabBarLayoutSnapshot(slots: slots,
                                      selectedID: model.selectedID,
                                      contentWidth: max(model.contentWidth, max(0, maxX)),
                                      requiresScroll: model.requiresScroll,
                                      revision: model.revision)
    }

    private func applyPresentationSlotWidths() {
        NSLayoutConstraint.deactivate(presentationWidthConstraints)
        presentationWidthConstraints.removeAll(keepingCapacity: true)
        let custom = effectivePresentationStyle.effective != .standard
            && adaptiveAxis == .horizontalClassic
            && layoutStyle == .normal
            && !usesScrollableFallback
            && presentationLayoutSnapshot.slots.count == items.count
        guard custom else {
            leftStackView.distribution = .fillEqually
            rightStackView.distribution = .fillEqually
            return
        }
        leftStackView.distribution = .fill
        let ids = presentationItemIDs
        for (index, item) in items.enumerated() {
            guard ids.indices.contains(index),
                  let slot = presentationLayoutSnapshot.slot(for: ids[index]) else { continue }
            let constraint = item.widthAnchor.constraint(equalToConstant: max(0, slot.presentationFrame.width))
            constraint.priority = .init(999)
            constraint.isActive = true
            presentationWidthConstraints.append(constraint)
        }
    }

    private func setupGlassEffect() {

        let tabContainerHeight = horizontalMetrics.surfaceHeight

        if usesGlassSurfaceContainer {
            PTVisualStyleResolver.apply(to: glassBackgroundView,
                                        style: appearanceSnapshot.visualStyle.coreStyle,
                                        blurStyle: appearanceSnapshot.layout.tab26Mode ? .systemUltraThinMaterial : .systemMaterial,
                                        fallbackColor: .secondarySystemBackground)
            updateGlassOpticalClipping()
            addSubview(glassBackgroundView)
            
            glassBackgroundView.snp.makeConstraints {
                $0.top.equalToSuperview()
                $0.left.equalToSuperview().offset(surfaceSideInsets.left)
                $0.right.equalToSuperview().inset(surfaceSideInsets.right)
                $0.bottom.equalToSuperview().inset(rendererFloatingGap)
            }

            glassBackgroundView.layer.cornerRadius = appearanceSnapshot.layout.tab26Mode ? tabContainerHeight / 2 : 0
            glassBackgroundView.layer.cornerCurve = .continuous

            // 细边框
            glassBackgroundView.layer.borderWidth = 0.5
            glassBackgroundView.layer.borderColor =
                UIColor.white.withAlphaComponent(0.25).cgColor

            // 顶部高光渐变
            highlightLayer.colors = [
                UIColor.white.withAlphaComponent(0.35).cgColor,
                UIColor.white.withAlphaComponent(0.08).cgColor,
                UIColor.clear.cgColor
            ]
            highlightLayer.startPoint = CGPoint(x: 0.5, y: 0)
            highlightLayer.endPoint = CGPoint(x: 0.5, y: 1)
            highlightLayer.cornerRadius = glassBackgroundView.layer.cornerRadius
            if highlightLayer.superlayer !== glassBackgroundView.layer {
                glassBackgroundView.layer.addSublayer(highlightLayer)
            }
        }
    }

    private func updateGlassOpticalClipping() {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *), glassBackgroundView.effect is UIGlassEffect {
            glassBackgroundView.clipsToBounds = false
            return
        }
        #endif
        glassBackgroundView.clipsToBounds = true
    }

    private func setupStackView() {

        [leftStackView, rightStackView].forEach {
            $0.axis = .horizontal
            $0.distribution = .fillEqually
            if usesGlassSurfaceContainer {
                glassBackgroundView.contentView.addSubview($0)
            } else {
                addSubview($0)
            }
        }
    }

    private func setupCenterButton() {

        addSubviews([centerButton,centerNameLabel])
        centerButton.backgroundColor = appearanceSnapshot.layout.tabbarCenterBGColor
        centetButtonEffect()
        
        centerButton.layer.shadowColor = UIColor.black.cgColor
        centerButton.layer.shadowOpacity = 0.2
        centerButton.layer.shadowRadius = 20
        centerButton.layer.shadowOffset = CGSize(width: 0, height: 10)
        let tap = UITapGestureRecognizer { [weak self] _ in
            self?.didTapCenter?()
        }
        centerButton.addGestureRecognizer(tap)
    }
    
    private func centetButtonEffect() {
        guard appearanceSnapshot.layout.tabbarCenterMetail else {
            centerEffectView.removeFromSuperview()
            return
        }
        PTVisualStyleResolver.apply(to: centerEffectView, style: appearanceSnapshot.visualStyle.coreStyle,
                                    blurStyle: appearanceSnapshot.layout.tab26Mode ? .systemUltraThinMaterial : .systemMaterial,
                                    fallbackColor: appearanceSnapshot.layout.tabbarCenterBGColor)
        centerEffectView.isUserInteractionEnabled = false
        centerEffectView.clipsToBounds = true
        centerEffectView.layer.cornerRadius = resolvedCenterButtonSize / 2
        centerEffectView.layer.cornerCurve = .continuous
        if centerEffectView.superview !== centerButton {
            centerButton.insertSubview(centerEffectView, at: 0)
            centerEffectView.snp.makeConstraints { $0.edges.equalToSuperview() }
        }
    }

    private func clearCenterMediaConstraints() {
        NSLayoutConstraint.deactivate(centerMediaConstraints)
        centerMediaConstraints.removeAll()
    }

    private func updateCenterMediaConstraints(offset: CGFloat) {
        guard let media = centerContent?.view, media.superview === centerButton else { return }
        if centerMediaConstraints.isEmpty {
            media.translatesAutoresizingMaskIntoConstraints = false
            centerMediaConstraints = [
                media.leftAnchor.constraint(equalTo: centerButton.leftAnchor, constant: offset),
                media.rightAnchor.constraint(equalTo: centerButton.rightAnchor, constant: -offset),
                media.topAnchor.constraint(equalTo: centerButton.topAnchor, constant: offset),
                media.bottomAnchor.constraint(equalTo: centerButton.bottomAnchor, constant: -offset)
            ]
            centerMediaConstraints.forEach { $0.priority = .init(998) }
            NSLayoutConstraint.activate(centerMediaConstraints)
        } else {
            centerMediaConstraints[0].constant = offset
            centerMediaConstraints[1].constant = -offset
            centerMediaConstraints[2].constant = offset
            centerMediaConstraints[3].constant = -offset
        }
    }

    private func clearMiniMediaConstraints() {
        NSLayoutConstraint.deactivate(miniMediaConstraints)
        miniMediaConstraints.removeAll()
        lastMinimizedMediaSize = nil
    }

    private var resolvedCenterInsideOffset: CGFloat {
        let value = appearanceSnapshot.layout.tabbarCenterInsideOffset
        let limit = max(0, resolvedCenterButtonSize / 2)
        return value.isFinite ? min(limit, max(-limit, value)) : 0
    }

    private func setupShadow() {
        if appearanceSnapshot.layout.tab26Mode {
            layer.shadowColor = UIColor.black.cgColor
            layer.shadowOpacity = 0.12
            layer.shadowRadius = 30
            layer.shadowOffset = CGSize(width: 0, height: 12)
        } else {
            layer.shadowOpacity = 0
            layer.shadowPath = nil
        }
    }

    // MARK: - Layout

    public override func safeAreaInsetsDidChange() {
        super.safeAreaInsetsDidChange()
        lastPresentationInputSignature = nil
        setNeedsLayout()
    }

    public override func layoutSubviews() {
        super.layoutSubviews()
        if let selectionFluidHost, selectionFluidLayer.frame != selectionFluidHost.bounds {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            selectionFluidLayer.frame = selectionFluidHost.bounds
            CATransaction.commit()
        }
        if lastSelectionHostSize != bounds.size {
            lastSelectionHostSize = bounds.size
            cancelSelectionPreview()
        }
        let geometryChanged = adaptiveAxis == .horizontalClassic
            ? (lastHorizontalMetrics != horizontalMetrics || lastHorizontalInsets != surfaceSideInsets ||
               lastRowInsets != actualRowInsets || lastCenterButtonSize != resolvedCenterButtonSize)
            : (lastRailBounds != bounds.size)
        if minimizedCenterView.superview == nil, geometryChanged {
            lastHorizontalMetrics = horizontalMetrics
            lastHorizontalInsets = surfaceSideInsets
            lastRowInsets = actualRowInsets
            lastCenterButtonSize = resolvedCenterButtonSize
            lastRailBounds = bounds.size
            if layoutStyle == .centerRaised {
                centerButton.layer.cornerRadius = resolvedCenterButtonSize / 2
                centerEffectView.layer.cornerRadius = resolvedCenterButtonSize / 2
                updateCenterMediaConstraints(offset: resolvedCenterInsideOffset)
            }
            cancelSelectionPreview()
            applyAdaptiveAxisLayout()
        }
        if minimizedCenterView.superview != nil {
            if let index = minimizedItemIndex { moveMinimizedContent(to: index) }
            let radius = min(bounds.width, bounds.height) / 2
            glassBackgroundView.layer.cornerRadius = radius
            highlightLayer.cornerRadius = radius
            highlightLayer.frame = glassBackgroundView.bounds
            refreshPresentationSnapshot()
            return
        }
        refreshDynamicProjection()
        if dynamicSurface != nil {
            updateSelectionMaskFrame(to: currentIndex, animated: false, ensuringLayout: false)
            refreshPresentationSnapshot()
            return
        }
        refreshClassicScrollFallback()
        if usesGlassSurfaceContainer {
            if adaptiveAxis == .verticalEdge, !bounds.isEmpty {
                // English: A vertical rail needs a full-height glass surface so its items are not compressed into the classic bar height.
                // Español: Una rail vertical necesita una superficie de vidrio de altura completa para no comprimir sus elementos.
                // 中文：垂直 Rail 必须使用完整高度的玻璃背景，避免项目被压缩到传统 TabBar 高度。
                glassBackgroundView.layer.cornerRadius = min(bounds.width, bounds.height) / 2
                highlightLayer.cornerRadius = glassBackgroundView.layer.cornerRadius
            }
            if adaptiveAxis == .horizontalClassic, appearanceSnapshot.layout.tab26Mode,
               minimizedCenterView.superview == nil {
                let radius = min(glassBackgroundView.bounds.width, glassBackgroundView.bounds.height) / 2
                glassBackgroundView.layer.cornerRadius = radius
                highlightLayer.cornerRadius = radius
            }
            if adaptiveAxis == .horizontalClassic, !appearanceSnapshot.layout.tab26Mode,
               minimizedCenterView.superview == nil {
                glassBackgroundView.layer.cornerRadius = 0
                highlightLayer.cornerRadius = 0
            }
            if highlightLayer.frame != glassBackgroundView.bounds {
                highlightLayer.frame = glassBackgroundView.bounds
            }
        }
        // 无动画强行刷正游标位置，避免初次从 (0,0) 飞过来的尴尬现象
        if let leftStack = leftStackView.superview, leftStack.frame.width > 0 {
            // 如果开启了底色遮罩游标，顺便对其进行无动画校正
            updateSelectionMaskFrame(to: currentIndex, animated: false, ensuringLayout: false)
        }
        refreshPresentationSnapshot()
    }

    // English: Re-layout the existing stacks for a vertical rail without rebuilding badges, Lottie or callbacks.
    // Español: Reorganiza los stacks existentes para una rail vertical sin reconstruir badges, Lottie ni callbacks.
    // 中文：将现有 Stack 切换为垂直 Rail，保留角标、Lottie 和回调。
    public func setAdaptiveAxis(_ axis: PTAdaptiveBarAxis) {
        guard adaptiveAxis != axis else { return }
        lastHorizontalMetrics = nil
        lastRailBounds = nil
        cancelSelectionPreview()
        interruptSelectionAnimation()
        removeClassicScrollFallback()
        adaptiveAxis = axis
        items.forEach { $0.setAdaptiveAxis(axis) }
        if minimizedCenterView.superview == nil { applyAdaptiveAxisLayout() }
        setNeedsLayout()
    }

    public func setup(configs: [PTTabBarItemConfig],
                      layoutStyle: PTTabBarLayoutStyle = .normal,
                      centerContent:PTTabBarItemContent? = nil) {
        cancelSelectionPreview()
        interruptSelectionAnimation()
        if let index = minimizedItemIndex, items.indices.contains(index) {
            toggleMinimize(isMinimized: false, selectedIndex: index)
        }
        removeClassicScrollFallback()
        uninstallDynamicSurface()
        selectionRequestGeneration &+= 1
        // The badge store is keyed by real identity. Preserve its presentation
        // configuration when setup replaces or reorders media instances.
        var savedBadges: [String: (configuration: PTBadgeConfiguration, media: UIView)] = [:]
        for (index, config) in dynamicConfigs.enumerated() where items.indices.contains(index) {
            if dynamicBadges.values[config.dynamicIdentity] != nil {
                let media = items[index].imageContent
                savedBadges[config.dynamicIdentity] = (media.badgeConfig, media)
            }
        }
        for (id, saved) in savedBadges {
            if !configs.contains(where: { $0.dynamicIdentity == id && $0.content.view === saved.media }) {
                saved.media.clearBadge()
                saved.media.badgeRemoveCallback = nil
            }
        }
        dynamicConfigs = configs
        dynamicBadges.reconcile(ids: configs.map(\.dynamicIdentity))
        self.layoutStyle = layoutStyle
        self.centerContent = centerContent
        configureItems(configs, centerContent: centerContent, savedBadges: savedBadges)
    }

    private func configureItems(_ configs: [PTTabBarItemConfig],
                                centerContent:PTTabBarItemContent? = nil,
                                savedBadges: [String: (configuration: PTBadgeConfiguration, media: UIView)] = [:]) {

        lastPresentationInputSignature = nil

        // 清空
        // A previous flip/renderer pass may retain item references for transform
        // cleanup. Clear that owner before the old item instances leave the bar.
        presentationRenderer.cancel()
        NSLayoutConstraint.deactivate(presentationWidthConstraints)
        presentationWidthConstraints.removeAll(keepingCapacity: true)
        items.forEach {
            $0.releaseContentForReuse()
            $0.removeFromSuperview()
        }
        clearCenterMediaConstraints()
        leftStackView.arrangedSubviews.forEach { $0.removeFromSuperview() }
        rightStackView.arrangedSubviews.forEach { $0.removeFromSuperview() }
        centerButton.subviews.forEach { $0.removeFromSuperview() }
        items.removeAll()

        switch layoutStyle {
        case .normal:
            normalCaseStack(configs: configs)
        case .centerRaised:
            if let findBig = centerContent?.view {
                centetButtonEffect()
                centerButton.isHidden = false
                centerButton.addSubviews([findBig])
                updateCenterMediaConstraints(offset: resolvedCenterInsideOffset)

                let midIndex = configs.count / 2

                for (index, config) in configs.enumerated() {

                    let item = makeItem(config: config, index: index)
                    item.tag = index
                    items.append(item)

                    if index < midIndex {
                        leftStackView.addArrangedSubview(item)
                    } else {
                        rightStackView.addArrangedSubview(item)
                    }
                }

                leftStackView.snp.remakeConstraints {
                    $0.left.equalToSuperview().offset(usesGlassSurfaceContainer ? 0 : surfaceSideInsets.left)
                    $0.top.equalToSuperview().inset(classicRowTopInset)
                    $0.bottom.equalToSuperview().inset(classicRowBottomInset)
                    $0.right.equalTo(self.centerButton.snp.left)
                }

                centerButton.snp.remakeConstraints {
                    if glassBackgroundView.superview != nil {
                        $0.centerX.equalTo(glassBackgroundView)
                    } else {
                        $0.centerX.equalToSuperview().offset((surfaceSideInsets.left - surfaceSideInsets.right) / 2)
                    }
                    if glassBackgroundView.superview != nil {
                        $0.centerY.equalTo(glassBackgroundView.snp.top)
                    } else {
                        $0.centerY.equalTo(self.snp.top)
                    }
                    $0.size.equalTo(resolvedCenterButtonSize)
                }
                centerButton.viewCorner(radius: resolvedCenterButtonSize / 2)

                centerNameLabel.snp.remakeConstraints { make in
                    make.left.right.equalTo(self.centerButton)
                    make.top.equalTo(self.centerButton.snp.bottom).offset(appearanceSnapshot.layout.tabbarCenterNameContentSpacing)
                    make.bottom.lessThanOrEqualTo(self.rightStackView).priority(999)
                }
                
                rightStackView.snp.remakeConstraints {
                    $0.right.equalToSuperview().inset(usesGlassSurfaceContainer ? 0 : surfaceSideInsets.right)
                    $0.top.equalTo(self.leftStackView)
                    $0.height.equalTo(self.leftStackView)
                    $0.left.equalTo(self.centerButton.snp.right)
                }
                
                centerContent?.setSelected(true, animated: true)
            } else {
                normalCaseStack(configs: configs)
            }
        }

        for (index, config) in configs.enumerated() where items.indices.contains(index) {
            let id = config.dynamicIdentity
            guard let content = dynamicBadges.values[id], let saved = savedBadges[id] else { continue }
            let item = items[index]
            if item.imageContent !== saved.media {
                item.imageContent.badgeConfig = saved.configuration
                item.imageContent.showBadge(content, animation: saved.configuration.animType)
            } else if item.imageContent.badge?.isHidden == true {
                item.imageContent.resumeBadge()
            }
            bindBadgeRemoval(to: item, at: index)
            item.setNeedsLayout()
        }
        currentIndex = min(max(currentIndex, 0), max(items.count - 1, 0))
        applyAdaptiveAxisLayout()
        if items.isEmpty {
            sharedSelectionMaskView.frame = .zero
            settleSelectionSurface(animated: false)
            tabBarState.dynamicSelection = nil
        } else {
            select(currentIndex)
        }
        setNeedsLayout()
    }

    @MainActor
    private func applyAdaptiveAxisLayout() {
        let vertical = adaptiveAxis == .verticalEdge
        if dynamicSurface != nil {
            if !vertical { return }
            uninstallDynamicSurface()
        }
        if usesGlassSurfaceContainer, glassBackgroundView.superview != nil {
            glassBackgroundView.snp.remakeConstraints { make in
                if vertical {
                    make.edges.equalToSuperview()
                } else {
                    make.top.equalToSuperview()
                    make.left.equalToSuperview().offset(surfaceSideInsets.left)
                    make.right.equalToSuperview().inset(surfaceSideInsets.right)
                    make.bottom.equalToSuperview().inset(rendererFloatingGap)
                }
            }
        }
        let stacks = [leftStackView, rightStackView]
        stacks.forEach {
            $0.axis = vertical ? .vertical : .horizontal
            $0.distribution = .fillEqually
            $0.alignment = .fill
        }
        items.forEach { $0.setAdaptiveAxis(adaptiveAxis) }
        if usesScrollableFallback {
            updateClassicScrollGeometry()
            return
        }

        if vertical {
            if layoutStyle == .centerRaised && !centerButton.isHidden {
                rightStackView.isHidden = false
                centerNameLabel.isHidden = true
                let available = bounds.height > 0 ? bounds.height : CGFloat(items.count) * effectiveTouchTarget + resolvedCenterButtonSize
                let leftHeight = PTTabBarLayoutEngine.railGroupLength(total: available,
                    actionSize: resolvedCenterButtonSize, count: leftStackView.arrangedSubviews.count, touchTarget: effectiveTouchTarget)
                let rightHeight = PTTabBarLayoutEngine.railGroupLength(total: available,
                    actionSize: resolvedCenterButtonSize, count: rightStackView.arrangedSubviews.count, touchTarget: effectiveTouchTarget)
                leftStackView.snp.remakeConstraints { make in
                    make.left.right.equalToSuperview()
                    make.top.equalToSuperview()
                    make.height.equalTo(leftHeight)
                }
                centerButton.snp.remakeConstraints { make in
                    make.centerX.equalToSuperview()
                    make.centerY.equalToSuperview()
                    make.size.equalTo(resolvedCenterButtonSize)
                }
                rightStackView.snp.remakeConstraints { make in
                    make.left.right.equalToSuperview()
                    make.bottom.equalToSuperview()
                    make.height.equalTo(rightHeight)
                }
            } else {
                rightStackView.isHidden = true
                centerButton.isHidden = true
                centerNameLabel.isHidden = true
                leftStackView.snp.remakeConstraints { make in
                    make.edges.equalToSuperview()
                }
            }
            return
        }

        centerNameLabel.isHidden = centerTitle.isEmpty || layoutStyle == .normal || centerButton.isHidden
        if layoutStyle == .normal || centerButton.isHidden {
            rightStackView.isHidden = true
            centerButton.isHidden = true
            leftStackView.snp.remakeConstraints { make in
                make.left.equalToSuperview().offset(usesGlassSurfaceContainer ? 0 : surfaceSideInsets.left)
                make.right.equalToSuperview().inset(usesGlassSurfaceContainer ? 0 : surfaceSideInsets.right)
                make.top.equalToSuperview().inset(classicRowTopInset)
                make.bottom.equalToSuperview().inset(classicRowBottomInset)
            }
        } else {
            rightStackView.isHidden = false
            leftStackView.snp.remakeConstraints {
                $0.left.equalToSuperview().offset(usesGlassSurfaceContainer ? 0 : surfaceSideInsets.left)
                $0.top.equalToSuperview().inset(classicRowTopInset)
                $0.bottom.equalToSuperview().inset(classicRowBottomInset)
                    $0.right.equalTo(self.centerButton.snp.left)
            }
            centerButton.snp.remakeConstraints {
                if glassBackgroundView.superview != nil {
                    $0.centerX.equalTo(glassBackgroundView)
                } else {
                    $0.centerX.equalToSuperview().offset((surfaceSideInsets.left - surfaceSideInsets.right) / 2)
                }
                if glassBackgroundView.superview != nil {
                    $0.centerY.equalTo(glassBackgroundView.snp.top)
                } else {
                    $0.centerY.equalTo(self.snp.top)
                }
                $0.size.equalTo(resolvedCenterButtonSize)
            }
            rightStackView.snp.remakeConstraints {
                $0.right.equalToSuperview().inset(usesGlassSurfaceContainer ? 0 : surfaceSideInsets.right)
                $0.top.equalTo(self.leftStackView)
                $0.height.equalTo(self.leftStackView)
                $0.left.equalTo(self.centerButton.snp.right)
            }
            centerNameLabel.snp.remakeConstraints {
                $0.left.right.equalTo(centerButton)
                $0.top.equalTo(centerButton.snp.bottom).offset(appearanceSnapshot.layout.tabbarCenterNameContentSpacing)
                $0.bottom.lessThanOrEqualTo(rightStackView).priority(999)
            }
        }
    }

    private var hasScrollableCenterAction: Bool {
        layoutStyle == .centerRaised && centerContent != nil
    }

    private var scrollCapacity: PTTabBarLayoutEngine.AxisCapacity {
        let vertical = adaptiveAxis == .verticalEdge
        let viewport = vertical ? rendererGeometry.row.height : rendererGeometry.row.width
        let split = hasScrollableCenterAction
        return PTTabBarLayoutEngine.axisCapacity(viewport: viewport, touchTarget: effectiveTouchTarget,
            center: split ? max(effectiveTouchTarget, resolvedCenterButtonSize) : 0,
            leading: split ? items.count / 2 : items.count,
            trailing: split ? items.count - items.count / 2 : 0)
    }

    /// All modes preserve original media/control instances. An active dynamic
    /// projection takes precedence; an infeasible projection falls back to scrolling.
    private func refreshClassicScrollFallback() {
        let policy = appearanceSnapshot.layout.adaptiveConfiguration
        let needsScroll = policy.adapts && policy.allowsScrollableFallback &&
            dynamicSurface == nil && scrollCapacity.requiresScroll
        if !needsScroll {
            if usesScrollableFallback {
                removeClassicScrollFallback()
                applyAdaptiveAxisLayout()
            }
            return
        }
        if !usesScrollableFallback {
            cancelSelectionPreview()
            interruptSelectionAnimation()
            let parent = glassBackgroundView.superview != nil ? glassBackgroundView.contentView : self
            for stack in [leftStackView, rightStackView] {
                stack.snp.removeConstraints()
                stack.removeFromSuperview()
            }
            classicScrollView.showsHorizontalScrollIndicator = false
            classicScrollView.showsVerticalScrollIndicator = false
            classicScrollView.contentInsetAdjustmentBehavior = .never
            classicScrollView.clipsToBounds = true
            parent.addSubview(classicScrollView)
            classicScrollView.addSubview(classicScrollRow)
            classicScrollRow.addSubview(leftStackView)
            classicScrollRow.addSubview(rightStackView)
            if hasScrollableCenterAction {
                centerButton.snp.removeConstraints()
                centerNameLabel.snp.removeConstraints()
                centerButton.removeFromSuperview()
                centerNameLabel.removeFromSuperview()
                classicScrollRow.addSubview(classicScrollAction)
                classicScrollAction.addSubview(centerButton)
                classicScrollAction.addSubview(centerNameLabel)
                centerButton.isHidden = false
                centerButton.isAccessibilityElement = true
                centerButton.accessibilityTraits = .button
                centerButton.accessibilityLabel = centerTitle.isEmpty ? "PT TabBar action".localized() : centerTitle
                rightStackView.isHidden = false
            }
            if hasSelectionSurface {
                classicScrollRow.insertSubview(sharedSelectionMaskView, at: 0)
                synchronizeSelectionFluidLayer(to: classicScrollRow)
            }
            lastScrollGeometry = nil
            updateClassicScrollGeometry()
            classicScrollView.layoutIfNeeded()
            revealSelectedScrollableTab(animated: false)
        } else {
            updateClassicScrollGeometry()
        }
    }

    private func updateClassicScrollGeometry() {
        guard usesScrollableFallback else { return }
        let vertical = adaptiveAxis == .verticalEdge
        let insets = vertical ? UIEdgeInsets.zero : UIEdgeInsets(top: classicRowTopInset,
            left: usesGlassSurfaceContainer ? 0 : surfaceSideInsets.left, bottom: classicRowBottomInset,
            right: usesGlassSurfaceContainer ? 0 : surfaceSideInsets.right)
        let crossLength = vertical ? rendererGeometry.row.width : rendererGeometry.row.height
        let capacity = scrollCapacity
        let signature = ScrollGeometry(viewportInsets: insets, capacity: capacity, vertical: vertical, crossLength: crossLength)
        guard lastScrollGeometry != signature else { return }
        lastScrollGeometry = signature
        classicScrollView.alwaysBounceHorizontal = !vertical
        classicScrollView.alwaysBounceVertical = vertical
        classicScrollView.snp.remakeConstraints { $0.edges.equalToSuperview().inset(insets) }
        classicScrollRow.snp.remakeConstraints {
            $0.edges.equalTo(classicScrollView.contentLayoutGuide)
            if vertical {
                $0.width.equalTo(classicScrollView.frameLayoutGuide)
                $0.height.equalTo(capacity.contentLength)
            } else {
                $0.height.equalTo(classicScrollView.frameLayoutGuide)
                $0.width.equalTo(capacity.contentLength)
            }
        }
        let extra = max(0, capacity.contentLength - capacity.requiredLength)
        let leftLength = CGFloat(capacity.leadingCount) * capacity.itemLength + (capacity.trailingCount == 0 ? extra : extra / 2)
        let rightLength = CGFloat(capacity.trailingCount) * capacity.itemLength + (capacity.trailingCount == 0 ? 0 : extra / 2)
        leftStackView.snp.remakeConstraints {
            if vertical {
                $0.top.left.right.equalToSuperview()
                $0.height.equalTo(leftLength)
            } else {
                $0.leading.top.bottom.equalToSuperview()
                $0.width.equalTo(leftLength)
            }
        }
        rightStackView.snp.remakeConstraints {
            if vertical {
                $0.bottom.left.right.equalToSuperview()
                $0.height.equalTo(rightLength)
            } else {
                $0.trailing.top.bottom.equalToSuperview()
                $0.width.equalTo(rightLength)
            }
        }
        if hasScrollableCenterAction, classicScrollAction.superview === classicScrollRow {
            classicScrollAction.snp.remakeConstraints {
                if vertical {
                    $0.top.equalTo(leftStackView.snp.bottom)
                    $0.bottom.equalTo(rightStackView.snp.top)
                    $0.left.right.equalToSuperview()
                } else {
                    $0.leading.equalTo(leftStackView.snp.trailing)
                    $0.trailing.equalTo(rightStackView.snp.leading)
                    $0.top.bottom.equalToSuperview()
                }
            }
            // In fallback the raised action is contained inside the scroll viewport;
            // its original media/gesture stays intact, and the title remains accessible.
            let diameter = min(capacity.centerLength, max(0, crossLength), resolvedCenterButtonSize)
            let labelHeight = ceil(centerNameLabel.font.lineHeight)
            let gap = PTTabBarLayoutEngine.validSpacing(appearanceSnapshot.layout.tabbarCenterNameContentSpacing)
            let showTitle = !vertical && !centerTitle.isEmpty && crossLength >= diameter + labelHeight + gap
            centerNameLabel.isHidden = !showTitle
            centerButton.snp.remakeConstraints {
                $0.centerX.equalToSuperview()
                $0.centerY.equalToSuperview().offset(showTitle ? -(labelHeight + gap) / 2 : 0)
                $0.size.equalTo(diameter)
            }
            centerNameLabel.snp.remakeConstraints {
                $0.leading.trailing.equalToSuperview()
                $0.top.equalTo(centerButton.snp.bottom).offset(gap)
            }
            centerButton.layer.cornerRadius = diameter / 2
            centerEffectView.layer.cornerRadius = diameter / 2
            updateCenterMediaConstraints(offset: min(resolvedCenterInsideOffset, diameter / 2))
        }
    }

    private func removeClassicScrollFallback() {
        guard usesScrollableFallback else { return }
        cancelSelectionPreview()
        interruptSelectionAnimation()
        let parent = glassBackgroundView.superview != nil ? glassBackgroundView.contentView : self
        for stack in [leftStackView, rightStackView] {
            stack.snp.removeConstraints()
            stack.removeFromSuperview()
            parent.addSubview(stack)
        }
        if classicScrollAction.superview != nil {
            centerNameLabel.snp.removeConstraints()
            centerButton.snp.removeConstraints()
            addSubview(centerButton)
            addSubview(centerNameLabel)
            classicScrollAction.snp.removeConstraints()
            classicScrollAction.removeFromSuperview()
            centerButton.layer.cornerRadius = resolvedCenterButtonSize / 2
            centerEffectView.layer.cornerRadius = resolvedCenterButtonSize / 2
            updateCenterMediaConstraints(offset: resolvedCenterInsideOffset)
        }
        if hasSelectionSurface {
            parent.insertSubview(sharedSelectionMaskView, at: 0)
            synchronizeSelectionFluidLayer(to: parent)
        }
        classicScrollRow.snp.removeConstraints()
        classicScrollRow.removeFromSuperview()
        classicScrollView.snp.removeConstraints()
        classicScrollView.removeFromSuperview()
        classicScrollView.contentOffset = .zero
        lastScrollGeometry = nil
    }

    func revealSelectedScrollableTab(animated: Bool) {
        guard usesScrollableFallback, items.indices.contains(currentIndex) else { return }
        classicScrollView.layoutIfNeeded()
        let rect = items[currentIndex].convert(items[currentIndex].bounds, to: classicScrollView)
        classicScrollView.scrollRectToVisible(rect, animated: animated && !UIAccessibility.isReduceMotionEnabled)
    }

    private func normalCaseStack(configs: [PTTabBarItemConfig]) {
        centerButton.isHidden = true

        for (index, config) in configs.enumerated() {

            let item = makeItem(config: config, index: index)
            item.tag = index
            items.append(item)
            leftStackView.addArrangedSubview(item)
        }

        leftStackView.snp.remakeConstraints {
            $0.left.equalToSuperview().offset(usesGlassSurfaceContainer ? 0 : surfaceSideInsets.left)
            $0.right.equalToSuperview().inset(usesGlassSurfaceContainer ? 0 : surfaceSideInsets.right)
            $0.top.equalToSuperview().inset(classicRowTopInset)
            $0.bottom.equalToSuperview().inset(classicRowBottomInset)
        }
    }
    
    private func makeItem(config: PTTabBarItemConfig,
                          index: Int) -> PTTabBarItemView {

        let item = PTTabBarItemView(
            content: config.content,
            title: config.title,
            appearance: appearanceSnapshot,
            contentInsets: config.contentInsets,
            contentOffset: config.contentOffset,
            itemAnimationOverride: config.itemAnimationOverride
        )
        item.applySelectionAnimationConfiguration(selectionAnimationConfiguration)

        item.addAction(UIAction { [weak self, weak item] _ in
            guard let self, let item, self.isCurrentInteractiveItem(item, at: index) else { return }
            self.beginSelectionPress(at: index)
        }, for: .touchDown)
        item.addAction(UIAction { [weak self, weak item] _ in
            guard let self, let item, self.isCurrentInteractiveItem(item, at: index) else { return }
            self.endSelectionPress()
        }, for: [.touchUpOutside, .touchCancel, .touchDragExit])
        item.addAction(UIAction { [weak self, weak item] _ in
            guard let self, let item, self.isCurrentInteractiveItem(item, at: index) else { return }
            if self.dynamicRepresentativeIndex == index, self.dynamicSurface != nil {
                self.toggleDynamicMenu()
            } else {
                self.select(index, userInitiated: true)
            }
            self.endSelectionPress()
        }, for: .touchUpInside)

        // 🌟 新增：2. 实例化并配置双击手势
        let doubleTapGesture = UITapGestureRecognizer(target: self, action: #selector(handleDoubleTap(_:)))
        doubleTapGesture.numberOfTapsRequired = 2 // 必须连续点击两次
        
        // ⚠️ 关键设置：设为 false 可以让系统不拦截单击事件。
        // 这保证了用户第一次点击时 Tab 能瞬间切换完毕，而在短时间内发生第二次点击时，触发双击回调。
        doubleTapGesture.cancelsTouchesInView = false
        
        // 3. 将手势添加到 item 视图上
        item.addGestureRecognizer(doubleTapGesture)

        return item
    }
    
    private func isCurrentInteractiveItem(_ item: PTTabBarItemView, at index: Int) -> Bool {
        items.indices.contains(index) && items[index] === item &&
            item.isDescendant(of: self) && !isHidden && minimizedCenterView.superview == nil
    }

    // 🌟 新增：双击手势的响应方法
    @objc private func handleDoubleTap(_ gesture: UITapGestureRecognizer) {
        guard let item = gesture.view as? PTTabBarItemView,
              isCurrentInteractiveItem(item, at: item.tag),
              dynamicSurface == nil || dynamicRepresentativeIndex != item.tag else { return }
        didDoubleTapIndex?(item.tag)
    }

    private func barItemWidth() -> CGFloat {
        // 🌟 核心修复：优先使用自身实际 bounds 宽度；若尚未布局完成，使用父容器或主窗口的安全宽度，绝不直接使用物理屏幕全局常量！
        var safeContainerWidth: CGFloat = self.bounds.width
        if safeContainerWidth <= 0 {
            // 兜底推导：当前 App 运行窗口的真实宽度
            safeContainerWidth = self.superview?.bounds.width
                ?? PTSceneContext.window(for: self)?.bounds.width
                ?? 375.0
        }

        return PTTabBarLayoutEngine.itemWidth(
            containerWidth: safeContainerWidth,
            itemCount: items.count,
            layoutStyle: layoutStyle,
            appearance: appearanceSnapshot.layout
        )
    }

    public func badge(index:Int,badgeValue:Any,badgeStyle:PTBadgeStyle = .number,anumationType:PTBadgeAnimType = .none,badgeCanDrag:Bool = false) {
        let content = PTBadgeContentResolver.content(style: badgeStyle, value: badgeValue)
        badge(index: index, content: content, animationType: anumationType, badgeCanDrag: badgeCanDrag)
    }

    /// 使用类型化内容设置角标，避免业务层在多个入口重复解析数字和文本。
    public func badge(index: Int,
                      content: PTBadgeContent,
                      animationType: PTBadgeAnimType = .none,
                      badgeCanDrag: Bool = false) {
        guard items.indices.contains(index) else { return }

        let item = items[index]
        var config = PTBadgeConfiguration()
        config.canDragToDelete = badgeCanDrag

        let badgeWidth = PTBadgeMetrics.size(for: content, configuration: config).width
        let contentWidth = item.resolvedContentSize.width
        switch content {
        case .text: config.centerOffset = CGPoint(x: contentWidth - badgeWidth / 4, y: 7)
        case .redDot, .number: config.centerOffset = CGPoint(x: contentWidth + badgeWidth / 2, y: 7)
        }
        let policy = appearanceSnapshot.layout.adaptiveConfiguration
        if policy.adapts && policy.allowsBadgeRepositioning {
            config.anchor = .topTrailing
        }
        item.imageContent.badgeConfig = config
        item.imageContent.showBadge(content, animation: animationType)
        if minimizedItemIndex == index, minimizedCenterView.superview != nil {
            moveMinimizedContent(to: index)
        } else {
            item.updateAdaptiveBadgeLayout()
        }
        item.setNeedsLayout()
        if dynamicConfigs.indices.contains(index) {
            _ = dynamicBadges.set(content, for: dynamicConfigs[index].dynamicIdentity,
                                  validIDs: dynamicConfigs.map(\.dynamicIdentity))
            updateDynamicBadgePresentation()
        }
        if !badgeCanDrag {
            item.imageContent.isUserInteractionEnabled = true
        }
        bindBadgeRemoval(to: item, at: index)
    }

    private func bindBadgeRemoval(to item: PTTabBarItemView, at index: Int) {
        item.imageContent.badgeRemoveCallback = { [weak self, weak item] in
            guard let self, let item, self.items.indices.contains(index),
                  self.items[index] === item else { return }
            if self.dynamicConfigs.indices.contains(index) {
                _ = self.dynamicBadges.remove(id: self.dynamicConfigs[index].dynamicIdentity,
                                             validIDs: self.dynamicConfigs.map(\.dynamicIdentity))
                self.updateDynamicBadgePresentation()
            }
            self.items[index].accessibilityValue = nil
            if self.minimizedItemIndex == index { self.minimizedCenterView.accessibilityValue = nil }
            self.badgeDragRemoveIndex?(index)
        }
    }
    
    public func removeBadge(index:Int) {
        guard items.indices.contains(index) else { return }
        items[index].imageContent.clearBadge()
        items[index].accessibilityValue = nil
        if minimizedItemIndex == index { minimizedCenterView.accessibilityValue = nil }
        if dynamicConfigs.indices.contains(index) {
            _ = dynamicBadges.remove(id: dynamicConfigs[index].dynamicIdentity, validIDs: dynamicConfigs.map(\.dynamicIdentity))
            updateDynamicBadgePresentation()
        }
    }


    // Render real item instances according to the shared G1 projection. The
    // overflow entry is the representative's existing item, never a fake VC.
    func refreshDynamicProjection() {
        guard !isUninstallingDynamicSurface else { return }
        guard dynamicConfiguration.overflowPolicy != .disabled,
              adaptiveAxis == .horizontalClassic,
              minimizedCenterView.superview == nil, !isHidden,
              !dynamicConfigs.isEmpty, items.count == dynamicConfigs.count,
              superview != nil, bounds.width > 0 else {
            if dynamicSurface != nil { uninstallDynamicSurface() }
            return
        }
        // The new horizontal renderer presently supports trailing independent
        // actions. Keep centerRaised on the existing renderer until its slot
        // reservation is verified.
        let hasAction = layoutStyle == .centerRaised && centerContent != nil
        guard !hasAction || dynamicConfiguration.actionPlacement == .trailing else {
            if dynamicSurface != nil { uninstallDynamicSurface() }
            return
        }
        let geometry = rendererGeometry
        let width = geometry.dynamicSurface.width
        let rowHeight = geometry.dynamicRowHeight
        guard rowHeight >= effectiveTouchTarget else {
            if dynamicSurface != nil { uninstallDynamicSurface() }
            return
        }
        var input = PTTabBarProjectionInput()
        input.configuration = dynamicConfiguration
        input.hasConfiguredAction = hasAction
        input.availableWidth = Double(width)
        input.actionWidth = Double(min(rowHeight, width))
        input.actionGap = 8
        input.minimumTouchTarget = Double(effectiveTouchTarget)
        let previous = tabBarState.dynamicSelection?.state.projection
        guard let byID = validatedDynamicIndices() else {
            if dynamicSurface != nil { uninstallDynamicSurface() }
            return
        }
        let ids = dynamicConfigs.map(\.dynamicIdentity)
        do {
            if tabBarState.dynamicSelection?.state.ids != ids || tabBarState.dynamicSelection?.state.input != input {
                try stageDynamicSelection(configs: dynamicConfigs, input: input)
            }
        } catch {
            if dynamicSurface != nil { uninstallDynamicSurface() }
            return
        }
        guard let transaction = tabBarState.dynamicSelection else { return }
        if dynamicConfigs.indices.contains(currentIndex),
           transaction.state.selectedID != dynamicConfigs[currentIndex].dynamicIdentity {
            transaction.synchronize(id: dynamicConfigs[currentIndex].dynamicIdentity)
        }
        let projection = transaction.state.projection
        guard !projection.requiresCompactFallback else {
            if dynamicSurface != nil { uninstallDynamicSurface() }
            return
        }
        let indices = projection.visibleIDs.compactMap { byID[$0] }
        let representative = projection.representativeID.flatMap { byID[$0] }
        if previous != projection || (dynamicMenuOpen && transaction.state.menu == .closed) {
            // A committed selection may change the projection during the
            // release transaction. Preserve its source geometry when the
            // renderer remains installed; unrelated projection changes cancel.
            if selectionTransitionPending && selectionPreviewIndex == nil && dynamicSurface != nil {
                interruptSelectionAnimation(preservingSurface: true)
            } else {
                cancelSelectionPreview()
                interruptSelectionAnimation()
            }
            if dynamicMenuOpen {
                let request = selectionRequestGeneration
                closeDynamicMenu(animated: false)
                // A callback may synchronously change the selection or configuration.
                guard selectionRequestGeneration == request,
                      tabBarState.dynamicSelection === transaction,
                      transaction.state.projection == projection,
                      dynamicConfiguration == input.configuration else {
                    setNeedsLayout()
                    return
                }
            }
        }
        if dynamicSurface == nil {
            removeClassicScrollFallback()
            let surface = PTTabBarDynamicSurface(frame: .zero)
            surface.applyMaterial(style: appearanceSnapshot.visualStyle.coreStyle)
            surface.onAction = { [weak self, weak surface] in
                guard let self, let surface, self.dynamicSurface === surface else { return }
                self.closeDynamicMenu(animated: false)
                guard self.dynamicSurface === surface, self.hasCenterAction else { return }
                self.triggerCenterAction()
            }
            surface.onEscape = { [weak self, weak surface] in
                guard let self, let surface, self.dynamicSurface === surface, self.dynamicMenuOpen else { return false }
                self.closeDynamicMenu(animated: true)
                return true
            }
            surface.menuView.onSelect = { [weak self, weak surface] id in
                guard let self, let surface, self.dynamicSurface === surface, self.dynamicMenuOpen,
                      self.tabBarState.dynamicSelection?.state.projection.overflowIDs.contains(id) == true,
                      let index = self.dynamicConfigs.firstIndex(where: { $0.dynamicIdentity == id }) else { return }
                self.select(index, userInitiated: true)
            }
            if hasAction, let centerContent {
                clearCenterMediaConstraints()
                centerContent.view.removeFromSuperview()
                _ = surface.configureAction(content: centerContent, placement: .trailing,
                                            title: centerTitle.isEmpty ? "Action" : centerTitle)
            }
            dynamicStack.axis = .horizontal
            dynamicStack.distribution = .fillEqually
            dynamicStack.alignment = .fill
            dynamicStack.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            surface.rowHost.addSubview(dynamicStack)
            if hasSelectionSurface {
                surface.rowHost.insertSubview(sharedSelectionMaskView, at: 0)
                synchronizeSelectionFluidLayer(to: surface.rowHost)
            }
            addSubview(surface)
            dynamicSurface = surface
            glassBackgroundView.isHidden = true
            leftStackView.isHidden = true
            rightStackView.isHidden = true
            centerButton.isHidden = true
            centerNameLabel.isHidden = true
        }
        guard let surface = dynamicSurface else { return }
        let nextFrame = geometry.dynamicSurface
        if surface.frame != nextFrame {
            if dynamicMenuOpen { closeDynamicMenu(animated: false) }
            surface.frame = nextFrame
        }
        surface.rowHeight = rowHeight
        surface.setNeedsLayout()
        surface.layoutIfNeeded()
        dynamicStack.frame = surface.rowHost.bounds
        if dynamicVisibleIndices != indices || dynamicRepresentativeIndex != representative || dynamicStack.arrangedSubviews.isEmpty {
            if let previousRepresentative = dynamicRepresentativeIndex, items.indices.contains(previousRepresentative),
               dynamicBadges.values[dynamicConfigs[previousRepresentative].dynamicIdentity] != nil {
                items[previousRepresentative].imageContent.resumeBadge()
            }
            dynamicChevron.removeFromSuperview()
            dynamicAggregate.removeFromSuperview()
            for stack in [leftStackView, rightStackView, dynamicStack] {
                for child in stack.arrangedSubviews {
                    stack.removeArrangedSubview(child)
                    child.removeFromSuperview()
                }
            }
            dynamicVisibleIndices = indices
            dynamicRepresentativeIndex = representative
            for (index, config) in dynamicConfigs.enumerated() {
                (config.content as? PTTabBarImageContent)?.setDynamicRenderingSuspended(!indices.contains(index))
            }
            for index in indices { dynamicStack.addArrangedSubview(items[index]) }
            if let representative {
                let item = items[representative]
                dynamicChevron.contentMode = .scaleAspectFit
                dynamicChevron.isUserInteractionEnabled = false
                dynamicChevron.isAccessibilityElement = false
                dynamicChevron.accessibilityIdentifier = "PTTabBar.overflowIndicator"
                item.addSubview(dynamicChevron)
                updateOverflowIndicatorAppearance(updateGeometry: true)
                dynamicAggregate.font = .systemFont(ofSize: 10, weight: .semibold)
                dynamicAggregate.textAlignment = .center
                dynamicAggregate.textColor = .white
                dynamicAggregate.backgroundColor = .systemRed
                dynamicAggregate.clipsToBounds = true
                dynamicAggregate.layer.cornerRadius = 8
                dynamicAggregate.isUserInteractionEnabled = false
                item.addSubview(dynamicAggregate)
                dynamicAggregate.snp.makeConstraints { make in
                    make.trailing.equalToSuperview().inset(2)
                    // Keep badge positioning independent of the customizable arrow.
                    make.top.equalToSuperview().offset(18)
                    make.height.equalTo(16)
                    make.width.greaterThanOrEqualTo(16)
                }
                item.accessibilityHint = "PT TabBar opens more tabs".localized()
            }
            dynamicStack.layoutIfNeeded()
            updateDynamicBadgePresentation()
        }
        if let item = dynamicChevron.superview,
           dynamicIndicatorLayoutDirection != item.effectiveUserInterfaceLayoutDirection {
            updateOverflowIndicatorAppearance(updateGeometry: true)
        }
    }

    /// Validates the public dynamic-item identity boundary before any lookup
    /// table is built. A duplicate ID used to be rejected by the guard above,
    /// but the failure was silent and the projection simply disappeared. Keep
    /// the fail-closed behavior while exposing a once-per-shape diagnostic.
    private func validatedDynamicIndices() -> [String: Int]? {
        var result: [String: Int] = [:]
        result.reserveCapacity(dynamicConfigs.count)
        for (index, config) in dynamicConfigs.enumerated() {
            let id = config.dynamicIdentity
            guard !id.isEmpty else {
                reportDynamicIdentityIssue("empty")
                return nil
            }
            guard result.updateValue(index, forKey: id) == nil else {
                reportDynamicIdentityIssue("duplicate")
                return nil
            }
        }
        lastDynamicIdentityDiagnostic = nil
        return result
    }

    private func reportDynamicIdentityIssue(_ reason: String) {
        let signature = "\(reason):\(dynamicConfigs.count)"
        guard lastDynamicIdentityDiagnostic != signature else { return }
        lastDynamicIdentityDiagnostic = signature
        PTNSLogConsole("[PTTabBar] dynamic item identity rejected (\(reason)); projection disabled.",
                       levelType: .error,
                       loggerType: .other)
    }

    private func updateOverflowIndicatorAppearance(updateGeometry: Bool = false) {
        let appearance = overflowIndicatorAppearance
        let size = appearance.resolvedSize
        dynamicChevron.image = appearance.image(isExpanded: dynamicMenuOpen)
        dynamicChevron.tintColor = appearance.tintColor
        dynamicChevron.isHidden = dynamicChevron.image == nil || size.width == 0 || size.height == 0
        guard updateGeometry, let item = dynamicChevron.superview else { return }

        let direction = item.effectiveUserInterfaceLayoutDirection
        dynamicIndicatorLayoutDirection = direction
        dynamicChevron.snp.remakeConstraints { make in
            // Physical anchors give X the same sign in either reading direction.
            if direction == .rightToLeft {
                make.left.equalToSuperview().offset(4 + appearance.resolvedX)
            } else {
                make.right.equalToSuperview().offset(-4 + appearance.resolvedX)
            }
            make.top.equalToSuperview().offset(3 + appearance.resolvedY)
            make.size.equalTo(size)
        }
        item.setNeedsLayout()
    }

    private func updateDynamicBadgePresentation() {
        guard let surface = dynamicSurface, let transaction = tabBarState.dynamicSelection else { return }
        if let representative = dynamicRepresentativeIndex {
            items[representative].imageContent.clearBadge()
            let badge = dynamicBadges.aggregate(ids: transaction.state.projection.overflowIDs)
            dynamicAggregate.isHidden = badge == nil
            if let badge {
                let value = PTBadgeLayoutMetrics.displayText(for: badge, configuration: .init())
                dynamicAggregate.text = value.map { " \($0) " } ?? "•"
            }
        }
        if dynamicMenuOpen { refreshDynamicMenuRows(surface) }
    }

    private func refreshDynamicMenuRows(_ surface: PTTabBarDynamicSurface) {
        guard let transaction = tabBarState.dynamicSelection else { return }
        let rows = PTTabBarDynamicMenuRow.rows(configs: dynamicConfigs, state: transaction.state, badges: dynamicBadges)
        surface.menuView.apply(rows: rows.map { row in
            let index = dynamicConfigs.firstIndex { $0.dynamicIdentity == row.id }
            let title = index.flatMap { items[$0].titleLabelForLayout?.text } ?? row.title
            return PTTabBarDynamicMenuRow(id: row.id, title: title, image: row.image, selected: row.selected, badge: row.badge)
        })
    }

    private func toggleDynamicMenu() {
        guard let surface = dynamicSurface, let host = superview else { return }
        if dynamicMenuOpen {
            closeDynamicMenu(animated: true)
            return
        }
        let row = surface.rowHost.convert(surface.rowHost.bounds, to: host)
        let keyboard = host.keyboardLayoutGuide.layoutFrame
        guard keyboard.height <= host.safeAreaInsets.bottom + 1 || !row.intersects(keyboard) else { return }
        refreshDynamicMenuRows(surface)
        let safeTop = host.safeAreaLayoutGuide.layoutFrame.minY
        let keyboardTop = keyboard.height > host.safeAreaInsets.bottom + 1 && keyboard.maxY <= row.minY
            ? keyboard.maxY : safeTop
        let limit = max(0, min(surface.bounds.height - surface.rowHeight, row.minY - max(safeTop, keyboardTop) - 8))
        guard limit >= min(44, surface.menuView.preferredHeight(for: surface.rowHost.bounds.width)),
              limit > 0, !surface.menuView.rows.isEmpty,
              let transaction = tabBarState.dynamicSelection,
              let token = transaction.toggleMenu() else { return }
        cancelSelectionPreview()
        interruptSelectionAnimation()
        dynamicMenuOpen = true
        host.bringSubviewToFront(self)
        updateOverflowIndicatorAppearance()
        surface.menuView.accessibilityViewIsModal = true
        dynamicMenuVisibilityChanged?(true)
        guard dynamicMenuOpen, dynamicSurface === surface,
              tabBarState.dynamicSelection === transaction, transaction.state.generation == token else { return }
        surface.transition(open: true, maxMenuHeight: limit) { [weak self, weak surface, weak transaction] in
            guard let self, let surface, let transaction, self.dynamicMenuOpen,
                  self.dynamicSurface === surface, self.tabBarState.dynamicSelection === transaction,
                  transaction.state.generation == token else { return }
            transaction.completeMenu(generation: token)
            surface.menuView.layoutIfNeeded()
            UIAccessibility.post(notification: .layoutChanged, argument: surface.menuView.tableView)
        }
    }

    func closeDynamicMenu(animated: Bool, notify: Bool = true) {
        guard dynamicMenuOpen, let surface = dynamicSurface else { return }
        dynamicMenuOpen = false
        tabBarState.dynamicSelection?.independentAction {}
        updateOverflowIndicatorAppearance()
        surface.menuView.accessibilityViewIsModal = false
        surface.transition(open: false, maxMenuHeight: 0, animated: animated)
        if notify { dynamicMenuVisibilityChanged?(false) }
    }

    private func uninstallDynamicSurface() {
        guard !isUninstallingDynamicSurface, let surface = dynamicSurface else { return }
        isUninstallingDynamicSurface = true
        let wasOpen = dynamicMenuOpen
        cancelSelectionPreview()
        interruptSelectionAnimation()
        closeDynamicMenu(animated: false, notify: false)
        surface.onAction = nil
        surface.onEscape = nil
        surface.menuView.onSelect = nil
        if let index = dynamicRepresentativeIndex, items.indices.contains(index),
           dynamicConfigs.indices.contains(index), dynamicBadges.values[dynamicConfigs[index].dynamicIdentity] != nil {
            items[index].imageContent.resumeBadge()
        }
        dynamicChevron.removeFromSuperview()
        dynamicAggregate.removeFromSuperview()
        for child in dynamicStack.arrangedSubviews {
            dynamicStack.removeArrangedSubview(child)
            child.removeFromSuperview()
        }
        _ = surface.configureAction(content: nil, placement: .trailing, title: "")
        if let centerContent, layoutStyle == .centerRaised {
            centerButton.addSubview(centerContent.view)
            updateCenterMediaConstraints(offset: resolvedCenterInsideOffset)
            centerButton.isHidden = false
            if let media = centerContent as? PTTabBarImageContent {
                media.resumeDynamicActionPresentation()
            } else {
                centerContent.setSelected(true, animated: false)
            }
        }
        let split = layoutStyle == .centerRaised && centerContent != nil
        for (index, item) in items.enumerated() {
            (split && index >= items.count / 2 ? rightStackView : leftStackView).addArrangedSubview(item)
            item.accessibilityHint = nil
        }
        dynamicConfigs.forEach { ($0.content as? PTTabBarImageContent)?.setDynamicRenderingSuspended(false) }
        if hasSelectionSurface {
            let target = glassBackgroundView.superview != nil ? glassBackgroundView.contentView : self
            target.insertSubview(sharedSelectionMaskView, at: 0)
            synchronizeSelectionFluidLayer(to: target)
        }
        surface.removeFromSuperview()
        dynamicSurface = nil
        dynamicVisibleIndices = []
        dynamicRepresentativeIndex = nil
        glassBackgroundView.isHidden = false
        leftStackView.isHidden = false
        rightStackView.isHidden = !split
        centerNameLabel.isHidden = centerTitle.isEmpty || !split
        applyAdaptiveAxisLayout()
        isUninstallingDynamicSurface = false
        if wasOpen { dynamicMenuVisibilityChanged?(false) }
    }

    var selectionDragIndices: [Int] {
        if usesScrollableFallback { return [] }
        if dynamicSurface != nil {
            return dynamicVisibleIndices.filter { $0 != dynamicRepresentativeIndex }
        }
        return Array(items.indices)
    }

    var selectionUsesVerticalAxis: Bool { adaptiveAxis == .verticalEdge }

    func selectionDisplayIndex(for index: Int) -> Int? {
        guard items.indices.contains(index) else { return nil }
        guard dynamicSurface != nil else { return index }
        return dynamicVisibleIndices.contains(index) ? index : dynamicRepresentativeIndex
    }

    public override func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        guard gestureRecognizer === selectionPanGesture else { return super.gestureRecognizerShouldBegin(gestureRecognizer) }
        guard canTrackSelectionDrag,
              let pan = gestureRecognizer as? UIPanGestureRecognizer else { return false }
        let velocity = pan.velocity(in: self)
        guard selectionUsesVerticalAxis ? abs(velocity.y) > abs(velocity.x) : abs(velocity.x) > abs(velocity.y) else { return false }
        let point = pan.location(in: self)
        let translation = pan.translation(in: self)
        let start = CGPoint(x: point.x - translation.x, y: point.y - translation.y)
        return selectionDragIndex(at: start) != nil
    }

    // MARK: - HitTest (支持凸起点击)
    public override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        guard !isHidden, alpha > 0.01, isUserInteractionEnabled else { return nil }
        if let surface = dynamicSurface {
            return surface.hitTest(convert(point, to: surface), with: event)
        }
        if !usesScrollableFallback, layoutStyle == .centerRaised && centerButton.alpha > 0.01 && !centerButton.isHidden {
            let centerPoint = convert(point, to: centerButton)
            if centerButton.bounds.contains(centerPoint) {
                return centerButton
            }
        }

        // V7 decorations may protrude beyond the model slot.  Route only the
        // approved hit extension back to the real UIControl; the decoration
        // itself never becomes an interactive overlay.
        if effectivePresentationStyle.effective != .standard {
            for slot in presentationLayoutSnapshot.slots
                where slot.hitFrame.contains(point) && !slot.modelFrame.contains(point) {
                guard let index = presentationItemIDs.firstIndex(of: slot.id), items.indices.contains(index) else { continue }
                return items[index]
            }
        }

        return super.hitTest(point, with: event)
    }
    
    /// Mini owns exactly one live media view; repeated minimize/resize is idempotent.
    func moveMinimizedContent(to index: Int) {
        guard items.indices.contains(index), minimizedCenterView.superview != nil else { return }
        if let previous = minimizedItemIndex, previous != index, items.indices.contains(previous) {
            clearMiniMediaConstraints()
            items[previous].restoreIconLayout()
        }
        let item = items[index]
        let icon = item.imageContent
        let preferred = item.preferredContentSize
        if icon.superview !== minimizedCenterView {
            clearMiniMediaConstraints()
            item.detachContentForMinimize()
            minimizedCenterView.addSubview(icon)
            icon.translatesAutoresizingMaskIntoConstraints = false
            miniMediaConstraints = [
                icon.centerXAnchor.constraint(equalTo: minimizedCenterView.centerXAnchor),
                icon.centerYAnchor.constraint(equalTo: minimizedCenterView.centerYAnchor),
                icon.widthAnchor.constraint(equalToConstant: 0),
                icon.heightAnchor.constraint(equalToConstant: 0)
            ]
            miniMediaConstraints[2].priority = .init(998)
            miniMediaConstraints[3].priority = .init(998)
            NSLayoutConstraint.activate(miniMediaConstraints)
        }
        minimizedItemIndex = index
        minimizedCenterView.accessibilityLabel = item.accessibilityLabel
        minimizedCenterView.accessibilityTraits = [.button, .selected]
        minimizedCenterView.isAccessibilityElement = true
        let configured = PTTabBarLayoutEngine.validSpacing(appearanceSnapshot.layout.tabbarMiniSize)
        let measured = minimizedCenterView.bounds.size
        let width = measured.width > 0 ? min(measured.width, configured) : configured
        let height = measured.height > 0 ? min(measured.height, configured) : configured
        let fitted = PTTabBarLayoutEngine.fittedSize(contentSize: preferred, inside: CGSize(width: width, height: height))
        if lastMinimizedMediaSize != fitted {
            lastMinimizedMediaSize = fitted
            if miniMediaConstraints.count == 4 {
                miniMediaConstraints[2].constant = fitted.width
                miniMediaConstraints[3].constant = fitted.height
            }
        }
        if icon.badge != nil, measured.width > 4, measured.height > 4 {
            let policy = appearanceSnapshot.layout.adaptiveConfiguration
            let region = policy.adapts && policy.allowsBadgeRepositioning
                ? minimizedCenterView.convert(minimizedCenterView.bounds.insetBy(dx: 2, dy: 2), to: icon) : nil
            icon.layoutTabBarBadge(in: region, allowsCompression: policy.adapts && policy.allowsBadgeCompression,
                                  direction: effectiveUserInterfaceLayoutDirection)
        }
        minimizedCenterView.accessibilityValue = icon.badge.flatMap { $0.isHidden ? nil : $0.accessibilityLabel }
    }

    public func toggleMinimize(isMinimized: Bool, selectedIndex: Int) {
        guard !isMinimized || items.indices.contains(selectedIndex) else { return }
        if isMinimized == (minimizedCenterView.superview != nil) {
            if isMinimized { moveMinimizedContent(to: selectedIndex) }
            return
        }
        cancelSelectionPreview()
        interruptSelectionAnimation()
        if isMinimized {
            removeClassicScrollFallback()
            applyAdaptiveAxisLayout()
            uninstallDynamicSurface()
            sharedSelectionMaskView.alpha = 0
            sharedSelectionMaskView.isHidden = true
            addSubview(minimizedCenterView)
            minimizedCenterView.snp.remakeConstraints { $0.edges.equalToSuperview() }
            moveMinimizedContent(to: selectedIndex)
            leftStackView.alpha = 0
            rightStackView.alpha = 0
            centerButton.alpha = 0
            centerNameLabel.alpha = 0
            if glassBackgroundView.superview != nil {
                glassBackgroundView.snp.remakeConstraints { $0.edges.equalToSuperview() }
            }
        } else {
            clearMiniMediaConstraints()
            if let previous = minimizedItemIndex, items.indices.contains(previous) {
                items[previous].restoreIconLayout()
            }
            minimizedItemIndex = nil
            minimizedCenterView.removeFromSuperview()
            leftStackView.alpha = 1
            rightStackView.alpha = 1
            centerButton.alpha = 1
            centerNameLabel.alpha = 1
            sharedSelectionMaskView.alpha = 1
            settleSelectionSurface(animated: false)
            lastHorizontalMetrics = nil
            lastRailBounds = nil
            applyAdaptiveAxisLayout()
            setNeedsLayout()
        }
    }

    @objc private func handleMinimizedSingleTap() {
        // 当点击左下角的小圆圈时，相当于点击了当前选中的 Item
        select(currentIndex)
    }
    
    @objc private func handleMinimizedDoubleTap() {
        // 触发外部的双击回调
        didDoubleTapIndex?(currentIndex)
    }
    
    // 🌟 新增方法：配置全局共享底色遮罩
    // English: Resolves the selected surface independently from the TabBar container style.
    // Español: Resuelve la superficie seleccionada de forma independiente del estilo del contenedor del TabBar.
    // 中文：让选中背景样式独立于 TabBar 容器样式解析。
    var selectedSurfaceVisualStyle: PTVisualStyle {
        appearanceSnapshot.layout.tabSelectedMetailStyle ?? appearanceSnapshot.visualStyle.coreStyle
    }

    private func synchronizeSelectionFluidLayer(to targetContainer: UIView?) {
        guard hasSelectionSurface, let targetContainer else {
            selectionFluidLayer.removeAllAnimations()
            selectionFusionView.isHidden = false
            selectionFluidLayer.removeFromSuperlayer()
            selectionFluidLayer.path = nil
            selectionFluidLayer.isHidden = true
            selectionFluidHost = nil
            return
        }
        selectionFluidLayer.fillColor = appearanceSnapshot.layout.tabSelectedMetailColor
            .withAlphaComponent(0.46).cgColor
        selectionFluidLayer.strokeColor = nil
        selectionFluidLayer.lineWidth = 0
        if selectionFluidLayer.superlayer !== targetContainer.layer {
            selectionFluidLayer.removeAllAnimations()
            selectionFluidLayer.path = nil
            selectionFluidLayer.isHidden = true
            selectionFusionView.isHidden = false
            selectionFluidLayer.removeFromSuperlayer()
            targetContainer.layer.insertSublayer(selectionFluidLayer, at: 0)
        }
        selectionFluidHost = targetContainer
        selectionFluidLayer.frame = targetContainer.bounds
    }

    private func setupSharedSelectionMask() {
        selectionPanGesture.isEnabled = selectionAnimationConfiguration.allowsInteractiveDragging
        guard hasSelectionSurface else {
            synchronizeSelectionFluidLayer(to: nil)
            sharedSelectionMaskView.removeFromSuperview()
            sharedSelectionMaskView.frame = .zero
            sharedSelectionMaskView.isHidden = true
            sharedMaskGlassView.effect = nil
            selectionFusionView.effect = nil
            selectionTrailView.effect = nil
            return
        }

        sharedSelectionMaskView.backgroundColor = .clear
        sharedSelectionMaskView.clipsToBounds = true
        
        sharedSelectionMaskView.isUserInteractionEnabled = false
        selectionFusionView.isUserInteractionEnabled = false
        selectionTrailView.isUserInteractionEnabled = false
        selectionTrailView.isHidden = true
        if selectionFusionView.superview !== sharedSelectionMaskView {
            sharedSelectionMaskView.addSubview(selectionFusionView)
            selectionFusionView.snp.makeConstraints { $0.edges.equalToSuperview() }
            selectionFusionView.contentView.addSubview(selectionTrailView)
            selectionFusionView.contentView.addSubview(sharedMaskGlassView)
            sharedMaskGlassView.snp.makeConstraints { $0.edges.equalToSuperview() }
        }
        refreshSelectionMaterial()
        
        // 决定父图层：如果主容器有毛玻璃，插在毛玻璃的 contentView 最底层；否则插在 self 最底层
        let targetContainer: UIView
        if let dynamicSurface {
            targetContainer = dynamicSurface.rowHost
        } else if usesScrollableFallback {
            targetContainer = classicScrollRow
        } else {
            targetContainer = glassBackgroundView.superview != nil ? glassBackgroundView.contentView : self
        }
        if sharedSelectionMaskView.superview !== targetContainer {
            targetContainer.insertSubview(sharedSelectionMaskView, at: 0)
        }
        selectionFluidLayer.removeAllAnimations()
        selectionFluidLayer.path = nil
        selectionFluidLayer.isHidden = true
        selectionFusionView.isHidden = false
        synchronizeSelectionFluidLayer(to: targetContainer)
        settleSelectionSurface(animated: false)
    }

    // English: Re-applies the TabBar material and selection surface after accessibility changes.
    // Español: Vuelve a aplicar el material del TabBar y la superficie seleccionada tras cambios de accesibilidad.
    // 中文：辅助功能设置变化后重新应用 TabBar 材质和选中项表面效果。
    private func updateVisualAppearance() {
        if glassBackgroundView.superview != nil {
            PTVisualStyleResolver.apply(to: glassBackgroundView,
                                    style: appearanceSnapshot.visualStyle.coreStyle,
                                    blurStyle: appearanceSnapshot.layout.tab26Mode ? .systemUltraThinMaterial : .systemMaterial,
                                    fallbackColor: .secondarySystemBackground)
            updateGlassOpticalClipping()
        }
        centetButtonEffect()
        refreshSelectionMaterial()
    }
}

@MainActor
public extension PTTabBarView {

    // English: Re-layout existing items without rebuilding content, badges or animations.
    // Español: Reorganiza los elementos existentes sin reconstruir contenido, badges ni animaciones.
    // 中文：只重新布局现有项目，不重建内容、角标或动画状态。
    func reloadData() {
        setNeedsLayout()
        layoutIfNeeded()
        updateSelectionMaskFrame(to: currentIndex, animated: false)
    }

    // English: Refresh one item while preserving the rest of the TabBar hierarchy.
    // Español: Actualiza un elemento conservando el resto de la jerarquía del TabBar.
    // 中文：只刷新一个项目，同时保留 TabBar 其他层级和运行状态。
    func reloadItem(at index: Int) {
        guard items.indices.contains(index) else { return }
        items[index].isSelectedItem = index == currentIndex
        items[index].applySelectionAppearance(force: true)
        items[index].setNeedsLayout()
        setNeedsLayout()
    }

    func reloadItem(at indexPath: IndexPath) {
        reloadItem(at: indexPath.item)
    }

    // English: Invalidate geometry after safe-area, rotation or Dynamic Type changes.
    // Español: Invalida la geometría tras cambios de área segura, rotación o Dynamic Type.
    // 中文：安全区、旋转或 Dynamic Type 变化后使布局失效并刷新。
    func invalidateLayout() {
        setNeedsLayout()
        layoutIfNeeded()
        updateSelectionMaskFrame(to: currentIndex, animated: false)
    }

    // English: Re-apply localization-dependent layout without changing item identity.
    // Español: Reaplica el layout dependiente de la localización sin cambiar la identidad de los elementos.
    // 中文：不改变项目身份，只刷新本地化相关布局。
    func refreshLocalization() {
        invalidateLayout()
    }

    /// Refresh only the localized titles of the existing TabBar items.
    ///
    /// This intentionally does NOT rebuild `PTTabBarItemView`, so it preserves:
    /// - current selected index
    /// - badge state
    /// - Lottie / image content instances
    /// - minimized state
    /// - selection callbacks / double-tap callbacks
    ///
    /// Important:
    /// The number of items and the "has title / no title" structure must remain
    /// unchanged. A language switch should normally satisfy this requirement.
    ///
    /// - Parameters:
    ///   - configs: Fresh configs created after the app language has changed.
    ///   - centerTitle: Fresh localized title for the center-raised button.
    ///   - animated: Whether title changes use a cross-dissolve animation.
    @discardableResult
    func reloadLanguage(with configs: [PTTabBarItemConfig], centerTitle: String? = nil, animated: Bool = false) -> Bool {
        let titles = configs.map(\.title)
        return reloadLanguage(
            titles: titles,
            centerTitle: centerTitle,
            animated: animated
        )
    }

    /// Refresh localized titles directly.
    ///
    /// Use this overload when the caller already has the new localized title array.
    ///
    /// Example:
    ///
    ///     ptCustomBar.reloadLanguage(titles: localizedTitles)
    ///
    @discardableResult
    func reloadLanguage(titles: [String], centerTitle: String? = nil, animated: Bool = false) -> Bool {
        guard titles.count == items.count else {
            assertionFailure(
                "PTTabBarView.reloadLanguage: titles.count (\(titles.count)) " +
                "must equal items.count (\(items.count))."
            )
            return false
        }

        // A language change should only change text, not TabBar structure.
        // Rebuilding the whole item hierarchy here would unnecessarily lose
        // badge/Lottie/runtime state, so reject structural title changes.
        for (index, item) in items.enumerated() {
            let title = titles[index]
            let titleLabel = pt_titleLabel(in: item)

            let currentlyHasTitle = titleLabel != nil
            let shouldHaveTitle = !title.isEmpty

            guard currentlyHasTitle == shouldHaveTitle else {
                assertionFailure(
                    "PTTabBarView.reloadLanguage: item \(index) changed between " +
                    "\"has title\" and \"no title\". Use setup(configs:layoutStyle:centerContent:) " +
                    "for structural TabBar changes."
                )
                return false
            }
        }

        let updates = { [weak self] in
            guard let self else { return }

            for (index, item) in self.items.enumerated() {
                guard let titleLabel = self.pt_titleLabel(in: item) else {
                    // This item intentionally has no title.
                    continue
                }

                let title = titles[index]
                titleLabel.text = title

                // Keep VoiceOver text synchronized with the visible localized title.
                item.accessibilityLabel = title
                item.setNeedsLayout()
            }

            if let centerTitle {
                self.pt_applyCenterTitle(centerTitle)
            }

            self.setNeedsLayout()
            self.layoutIfNeeded()
            if let surface = self.dynamicSurface, self.dynamicMenuOpen { self.refreshDynamicMenuRows(surface) }
        }

        if animated && !UIAccessibility.isReduceMotionEnabled {
            UIView.transition(
                with: self,
                duration: PTUIAccessibility.animationDuration(0.20),
                options: [.transitionCrossDissolve, .allowUserInteraction, .beginFromCurrentState],
                animations: updates
            )
        } else {
            updates()
        }

        return true
    }
}

// MARK: - Private helpers

@MainActor
private extension PTTabBarView {

    // English: Resolve the item-owned title label instead of inspecting the content container.
    // Español: Resuelve la etiqueta de título del elemento sin inspeccionar el contenedor de contenido.
    // 中文：直接解析项目自己的标题 Label，避免误把内容容器里的 Label 当成标题。
    func pt_titleLabel(in item: PTTabBarItemView) -> UILabel? {
        item.titleLabelForLayout
    }

    /// Refresh the center-raised localized title without rebuilding centerContent.
    ///
    /// `centerTitle`'s existing setter updates the private label's text. The extra
    /// direct-label lookup also keeps its hidden state correct when empty/non-empty
    /// values are used.
    func pt_applyCenterTitle(_ title: String) {
        centerTitle = title

        // The title may be reparented in the scroll renderer. Update the
        // actual owned label rather than searching unrelated direct subviews.
        centerNameLabel.accessibilityLabel = title
        dynamicSurface?.actionButton.accessibilityLabel = title.isEmpty
            ? "PT TabBar action".localized() : title
    }
}
