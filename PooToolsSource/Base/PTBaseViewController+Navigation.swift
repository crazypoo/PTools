//
//  PTBaseViewController+Navigation.swift
//  PooTools
//
// English: Navigation container implementation is isolated from the base controller behavior.
// Español: La implementación del contenedor de navegación está aislada del comportamiento del controlador base.
// 中文：导航栏容器实现与基础控制器行为分离。
//

import UIKit
import SnapKit

// English: The title container participates in navigation-bar layout on MainActor.
// Español: El contenedor del título participa en el layout de navegación dentro de MainActor.
// 中文：标题容器参与导航栏布局，固定在 MainActor 上执行。
@MainActor
open class PTNavTitleContainer: UIView {

    public override init(frame: CGRect) {
        super.init(frame: frame)
    }

    required public init?(coder: NSCoder) { fatalError() }

    open override var intrinsicContentSize: CGSize {
        return CGSize(width: UIView.noIntrinsicMetric, height: PTAppBaseConfig.share.bavTitleContainerHeight) // 保持标准高度
    }
}

@MainActor
open class PTNavigationBarContainer: UIView {

    struct PTContentEdgeLayoutSignature: Equatable {
        let leading: CGFloat
        let trailing: CGFloat
        let leftWidth: CGFloat
        let rightWidth: CGFloat
    }
    
    private var fromStyle: PTNavigationBarStyle?
    private var toStyle: PTNavigationBarStyle?
    private weak var ownerNavigationController: UINavigationController?
    private var backgroundAlpha: CGFloat = 1
    private var largeTitleBackgroundVisible = false
    private var largeTitleBackgroundHeight: CGFloat = 0
    private var renderedProgress: CGFloat = 1

    // English: Store the last host-local row so repeated layout passes remain idempotent.
    // Español: Guarda la última fila local del host para que las pasadas repetidas sean idempotentes.
    // 中文：保存最近一次宿主局部内容行，让重复布局保持幂等。
    private(set) var lastAppliedContentRect: CGRect = .null
    private(set) var lastContentRowInput: PTNavigationContentRowInput?
    private(set) var lastValidCompactRow: PTNavigationContentRowSnapshot?
    private var preferredItemSizes: [ObjectIdentifier: CGSize] = [:]

    let backgroundView = UIView()
    let contentView = UIView()
        
    public var leftContainerWidth: CGFloat = 0
    public var rightContainerWidth: CGFloat = 0

    // English: Store scene-local edge insets so buttons and title share one safe horizontal row.
    // Español: Guarda los insets laterales locales de la escena para que botones y título compartan una fila horizontal segura.
    // 中文：保存场景局部的左右边距，让按钮和标题共用一条安全的横向内容行。
    var contentRowLeadingInset: CGFloat = 0
    var contentRowTrailingInset: CGFloat = 0
    private(set) var contentEdgeLayoutSignature: PTContentEdgeLayoutSignature?
    
    // ✅ 新增三块区域
    public lazy var leftContainer:UIStackView = {
        let view = UIStackView()
        view.axis = .horizontal
        view.alignment = .center
        view.distribution = .fillProportionally
        return view
    }()
    public let rightContainer:UIStackView = {
        let view = UIStackView()
        view.axis = .horizontal
        view.alignment = .center
        view.distribution = .fillProportionally
        return view
    }()
    
    public let titleContainer = UIView()

    // English: Cache only the value signature and weak view identity used by the title adapters.
    // Español: Guarda solo la firma de valores y la identidad débil de la vista usada por los adaptadores.
    // 中文：只缓存标题适配器使用的值签名和弱引用视图身份。
    var titleLayoutSignature: PTNavigationTitleLayoutInput?
    weak var titleLayoutView: UIView?
    var titleLayoutMode: PTNavigationTitleLayoutMode?
    var titleLayoutUpdateHandler: (() -> Void)?
    private var isUpdatingTitleLayout = false
    
    let topBarContainer = UIView()   // ← 放 left/right/title
    let largeTitleContainer = UIView() // ← 单独一层
    let largeTitleLabel = UILabel()
    let largeTitleHeight: CGFloat = PTAppBaseConfig.share.navLargeTitleBarHeight

    public override init(frame: CGRect) {
        super.init(frame: frame)
        
        addSubviews([backgroundView,contentView])
        contentView.addSubviews([topBarContainer, largeTitleContainer])
        topBarContainer.addSubviews([leftContainer, rightContainer, titleContainer])
        largeTitleContainer.addSubview(largeTitleLabel)
        clipsToBounds = false
        backgroundView.isUserInteractionEnabled = false
        backgroundView.isAccessibilityElement = false
        backgroundView.accessibilityElementsHidden = true
        contentView.backgroundColor = .clear
        topBarContainer.backgroundColor = .clear
        largeTitleContainer.backgroundColor = .clear
        topBarContainer.snp.makeConstraints { make in
            make.left.right.equalToSuperview()
            // English: Use only a temporary non-negative seed until the real host row is measured.
            // Español: Usa solo una semilla temporal no negativa hasta medir la fila real del host.
            // 中文：在获取宿主真实内容行前，仅使用非负的临时种子高度。
            make.top.equalToSuperview()
            make.height.equalTo(max(0, frame.height))
        }

        titleContainer.snp.makeConstraints { make in
            make.center.equalToSuperview()
            make.width.height.equalTo(0)
        }
        
        largeTitleContainer.snp.makeConstraints { make in
            make.top.equalTo(topBarContainer.snp.bottom)
            make.left.right.equalToSuperview()
            make.height.equalTo(0) // LargeTitle 高度
        }
        largeTitleContainer.isHidden = true
        leftContainer.isHidden = true
        rightContainer.isHidden = true
        titleContainer.isHidden = true
        
        backgroundView.frame = bounds
        contentView.frame = bounds
        
        backgroundView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        contentView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        
        PTUIAccessibility.applyDynamicType(to: largeTitleLabel,
                                           font: PTAppBaseConfig.share.navLargeTitleFont)
        largeTitleLabel.textColor = PTAppBaseConfig.share.navTitleTextColor
        largeTitleLabel.numberOfLines = 0
        largeTitleLabel.lineBreakMode = .byTruncatingTail
        largeTitleLabel.alpha = 0
        largeTitleLabel.snp.makeConstraints { make in
            make.left.right.equalToSuperview().inset(PTAppBaseConfig.share.defaultViewSpace)
            make.bottom.top.equalToSuperview()
        }
    }
    
    public required init?(coder: NSCoder) { fatalError() }

    // English: Bind the container to its navigation stack so multiple stacks cannot share a render target.
    // Español: Vincula el contenedor con su pila de navegación para que varias pilas no compartan el destino de renderizado.
    // 中文：将容器绑定到所属导航栈，避免多个导航栈共用错误的渲染目标。
    func bind(to navigationController: UINavigationController) {
        ownerNavigationController = navigationController
        navigationController.navigationBar.clipsToBounds = false
        setNeedsLayout()
    }

    // English: Expose only the measured large-title height needed by the host-row adapter.
    // Español: Expone solo la altura medida del título grande que necesita el adaptador de la fila.
    // 中文：只提供宿主内容行适配器需要的大标题实测高度。
    var largeTitleContentHeightForLayout: CGFloat {
        max(largeTitleBackgroundHeight, largeTitleContainer.bounds.height)
    }

    // English: Treat a visible positive large-title area as expanded; a collapsed title uses the compact row.
    // Español: Considera expandido un título visible con altura positiva; el título colapsado usa la fila compacta.
    // 中文：大标题可见且高度大于零时视为展开，否则使用紧凑内容行。
    var isLargeTitleExpandedForLayout: Bool {
        largeTitleBackgroundVisible && largeTitleBackgroundHeight > 0.5
    }

    // English: Expose only local host geometry to PTNavBar; never infer layout from a global status-bar constant.
    // Español: Expone solo la geometría local al PTNavBar; nunca infiere el layout desde una constante global.
    // 中文：只向 PTNavBar 提供当前宿主几何，不再使用全局状态栏常量推算布局。
    var navigationHostTopInset: CGFloat {
        guard let navigationController = ownerNavigationController else {
            return max(0, safeAreaInsets.top)
        }
        let navigationBar = navigationController.navigationBar
        let convertedTop = navigationBar.convert(.zero, to: navigationController.view).y
        return max(0, convertedTop)
    }
    
    public func apply(style: PTNavigationBarStyle) {
        // English: Commit the settled style so later layout updates do not reuse an old transition pair.
        // Español: Confirma el estilo estable para que las actualizaciones posteriores no reutilicen un par de transición antiguo.
        // 中文：提交当前稳定样式，避免后续布局更新继续使用旧的转场样式对。
        fromStyle = style
        toStyle = style
        renderedProgress = 1
        backgroundAlpha = 1
        backgroundView.alpha = 1
        largeTitleContainer.alpha = 1
        render(from: style, to: style, progress: 1)
    }
    
    public override func layoutSubviews() {
        super.layoutSubviews()
        updateBackgroundFrame()
        requestTitleLayoutUpdate()
    }

    // English: Reconcile once when the embedded container enters a window so deferred zero-window installs self-heal.
    // Español: Reconcilia una vez cuando el contenedor entra en una ventana para reparar instalaciones aplazadas sin temporizadores.
    // 中文：自定义容器进入 Window 后主动收敛一次，让此前因无 Window 延后的安装自动恢复。
    open override func didMoveToWindow() {
        super.didMoveToWindow()
        guard window != nil,
              let navigationController = ownerNavigationController else { return }
        PTNavigationBarManager.shared.reconcileNavigationBar(in: navigationController,
                                                              reason: .sceneResize)
    }
}

extension PTNavigationBarContainer {
    // English: Keep the overlay and its frame-based backing views aligned with the UIKit host bounds.
    // Español: Mantiene el overlay y sus vistas de respaldo basadas en frame alineados con el host de UIKit.
    // 中文：让覆盖层及其基于 frame 的背景视图与 UIKit 宿主 bounds 保持一致。
    @discardableResult
    func syncHostBounds(_ hostBounds: CGRect) -> Bool {
        guard hostBounds.width >= 0,
              hostBounds.height >= 0,
              hostBounds.width.isFinite,
              hostBounds.height.isFinite else { return false }
        let changed = frame != hostBounds
        if changed {
            frame = hostBounds
            // English: A resized host cannot reuse a compact row measured in the old coordinate space.
            // Español: Un host redimensionado no puede reutilizar una fila medida en el sistema anterior.
            // 中文：宿主尺寸变化后，不能继续使用旧坐标系中的紧凑行缓存。
            lastValidCompactRow = nil
        }
        let localBounds = bounds
        if contentView.frame != localBounds {
            contentView.frame = localBounds
        }
        if backgroundView.frame != localBounds {
            backgroundView.frame = localBounds
        }
        return changed
    }

    // English: Apply the measured host-local row only when its geometry or input signature changes.
    // Español: Aplica la fila local medida solo cuando cambia su geometría o su firma de entrada.
    // 中文：仅当内容行几何或输入签名变化时，才更新宿主局部内容行约束。
    @discardableResult
    func applyNavigationContentRow(_ rect: CGRect,
                                   input: PTNavigationContentRowInput? = nil) -> Bool {
        let hostBounds = contentView.bounds
        let clippedRect = rect.intersection(hostBounds)
        guard !clippedRect.isNull,
              !clippedRect.isEmpty,
              clippedRect.origin.x.isFinite,
              clippedRect.origin.y.isFinite,
              clippedRect.width.isFinite,
              clippedRect.height.isFinite else {
            return false
        }

        if let input,
           !PTNavigationRowUsability.isUsable(clippedRect,
                                              requiredContentHeight: input.requiredContentHeight,
                                              in: hostBounds) {
            return false
        }

        let geometryChanged = lastAppliedContentRect != clippedRect
        let signatureChanged = lastContentRowInput != input
        guard geometryChanged || signatureChanged else {
            rememberValidCompactRow(clippedRect, input: input)
            return false
        }

        lastAppliedContentRect = clippedRect
        lastContentRowInput = input
        rememberValidCompactRow(clippedRect, input: input)

        if geometryChanged {
            topBarContainer.snp.remakeConstraints { make in
                make.left.equalToSuperview().offset(clippedRect.minX)
                make.top.equalToSuperview().offset(clippedRect.minY)
                make.width.equalTo(clippedRect.width)
                make.height.equalTo(clippedRect.height)
            }
            setNeedsLayout()
        }
        return true
    }

    // English: Cache only an expanded large-title compact row that satisfies the current content requirement.
    // Español: Guarda solo una fila compacta de título grande expandido que cumpla el requisito actual.
    // 中文：只缓存满足当前内容高度要求的大标题展开紧凑行。
    func rememberValidCompactRow(_ rect: CGRect,
                                 input: PTNavigationContentRowInput?) {
        guard let input,
              input.isLargeTitleExpanded,
              let required = input.requiredContentHeight,
              required.isFinite,
              required >= 0,
              rect.height < input.hostBounds.height - 0.5,
              PTNavigationRowUsability.isUsable(rect,
                                                requiredContentHeight: required,
                                                in: input.hostBounds) else { return }
        lastValidCompactRow = PTNavigationContentRowSnapshot(
            contentRect: rect,
            hostBounds: input.hostBounds,
            hostSafeRect: input.hostSafeRect,
            exclusionRects: input.exclusionRects,
            requiredContentHeight: required
        )
    }

    // English: Reuse a compact row only while every geometry input still matches its snapshot.
    // Español: Reutiliza la fila compacta solo mientras coincidan todas las entradas geométricas guardadas.
    // 中文：只有所有几何输入仍与快照一致时，才复用紧凑行。
    func validatedCompactRowHeight(hostBounds: CGRect,
                                   hostSafeRect: CGRect,
                                   exclusionRects: [CGRect],
                                   requiredContentHeight: CGFloat) -> CGFloat? {
        guard let snapshot = lastValidCompactRow,
              approximatelyEqual(snapshot.hostBounds, hostBounds),
              approximatelyEqual(snapshot.hostSafeRect, hostSafeRect),
              snapshot.exclusionRects.count == exclusionRects.count,
              zip(snapshot.exclusionRects, exclusionRects).allSatisfy({ approximatelyEqual($0.0, $0.1) }),
              abs(snapshot.requiredContentHeight - requiredContentHeight) <= 0.5,
              PTNavigationRowUsability.isUsable(snapshot.contentRect,
                                                requiredContentHeight: requiredContentHeight,
                                                in: hostBounds) else {
            lastValidCompactRow = nil
            return nil
        }
        return snapshot.contentRect.height
    }

    private func approximatelyEqual(_ lhs: CGRect, _ rhs: CGRect) -> Bool {
        abs(lhs.minX - rhs.minX) <= 0.5 &&
            abs(lhs.minY - rhs.minY) <= 0.5 &&
            abs(lhs.width - rhs.width) <= 0.5 &&
            abs(lhs.height - rhs.height) <= 0.5
    }

    // English: Resolve the usable title region from the navigation host's local bounds and safe regions.
    // Español: Resuelve la región utilizable del título desde los bounds y regiones seguras locales del host.
    // 中文：根据导航宿主的局部 bounds 和安全区域解析标题可用范围。
    func navigationTitleVisibleRect() -> CGRect {
        guard !topBarContainer.bounds.isEmpty else { return .zero }
        let rowBounds = topBarContainer.bounds
        let context = PTAdaptiveBarLayoutContext.make(for: topBarContainer)

        // English: Consume only horizontal safe-area data; the row already owns its vertical geometry.
        // Español: Consume solo el área segura horizontal; la fila ya posee su geometría vertical.
        // 中文：只消费水平方向安全区，垂直几何已经由内容行统一管理。
        let horizontalContext = PTAdaptiveBarLayoutContext(
            bounds: rowBounds,
            safeAreaInsets: UIEdgeInsets(top: 0,
                                         left: max(0, context.safeAreaInsets.left),
                                         bottom: 0,
                                         right: max(0, context.safeAreaInsets.right)),
            verticalBarEdge: context.verticalBarEdge,
            reservedRegions: context.reservedRegions.filter { $0.frame.height > $0.frame.width },
            layoutDirection: context.layoutDirection,
            isHorizontalRegular: context.isHorizontalRegular,
            isVerticalRegular: context.isVerticalRegular
        )
        let region = PTAdaptiveVisibleRegionResolver.region(for: horizontalContext)
        var visible = region.visibleRect.intersection(rowBounds)
        if visible.isEmpty {
            visible = rowBounds
        }
        visible.origin.y = rowBounds.minY
        visible.size.height = rowBounds.height

        // English: Reserve only the extra horizontal displacement introduced by active status or occlusion regions.
        // Español: Reserva solo el desplazamiento horizontal adicional causado por regiones activas de estado u oclusión.
        // 中文：只扣除状态栏或遮挡区导致的额外横向偏移，避免重复计算基础安全边距。
        let baseInset = max(0, PTAppBaseConfig.share.defaultViewSpace)
        let leadingExtra = max(0, contentRowLeadingInset - baseInset)
        let trailingExtra = max(0, contentRowTrailingInset - baseInset)
        let availableWidth = visible.width - leadingExtra - trailingExtra
        if availableWidth > 0 {
            visible.origin.x += leadingExtra
            visible.size.width = availableWidth
        }
        return visible
    }

    // English: Update the shared horizontal safe row without changing the public navigation-bar API.
    // Español: Actualiza la fila horizontal segura compartida sin cambiar la API pública de la barra de navegación.
    // 中文：在不改变公开导航栏 API 的前提下，更新共享的横向安全内容行。
    @discardableResult
    func applyContentRowEdgeInsets(leading: CGFloat,
                                   trailing: CGFloat,
                                   leftWidth: CGFloat? = nil,
                                   rightWidth: CGFloat? = nil) -> Bool {
        let normalizedLeading = leading.isFinite ? max(0, leading) : 0
        let normalizedTrailing = trailing.isFinite ? max(0, trailing) : 0
        let requestedLeftWidth = leftWidth ?? leftContainerWidth
        let requestedRightWidth = rightWidth ?? rightContainerWidth
        let normalizedLeftWidth = requestedLeftWidth.isFinite ? max(0, requestedLeftWidth) : 0
        let normalizedRightWidth = requestedRightWidth.isFinite ? max(0, requestedRightWidth) : 0
        let nextSignature = PTContentEdgeLayoutSignature(leading: normalizedLeading,
                                                         trailing: normalizedTrailing,
                                                         leftWidth: normalizedLeftWidth,
                                                         rightWidth: normalizedRightWidth)
        let changed = contentRowLeadingInset != normalizedLeading ||
            contentRowTrailingInset != normalizedTrailing ||
            contentEdgeLayoutSignature != nextSignature
        contentRowLeadingInset = normalizedLeading
        contentRowTrailingInset = normalizedTrailing
        contentEdgeLayoutSignature = nextSignature
        return changed
    }

    // English: Share one measurement input between the system-container and standalone-bar adapters.
    // Español: Comparte una única entrada de medición entre el contenedor del sistema y la barra independiente.
    // 中文：让系统容器和独立导航栏适配器共用同一套测量输入。
    func navigationTitleLayout(for view: UIView,
                               mode: PTNavigationTitleLayoutMode,
                               visibleRect: CGRect,
                               availableHeight: CGFloat? = nil,
                               fixedWidth: CGFloat? = nil) -> (input: PTNavigationTitleLayoutInput,
                                                               result: PTNavigationTitleLayoutResult) {
        let height = availableHeight ?? visibleRect.height
        let desiredSize = PTNavigationTitleSizeResolver.resolve(view: view,
                                                                availableHeight: height,
                                                                fixedWidth: fixedWidth)
        let input = PTNavigationTitleLayoutResolver.makeInput(
            visibleRect: visibleRect,
            leftWidth: leftContainerWidth,
            rightWidth: rightContainerWidth,
            desiredTitleSize: desiredSize,
            minimumEdgeInset: PTAppBaseConfig.share.defaultViewSpace,
            itemSpacing: PTAppBaseConfig.share.navContainerSpacing,
            mode: mode
        )
        return (input, PTNavigationTitleLayoutResolver.resolve(input))
    }

    // English: Re-enter an adapter only once per layout pass so geometry changes cannot create a layout loop.
    // Español: Entra en el adaptador una sola vez por pasada para evitar bucles de layout por cambios geométricos.
    // 中文：每次布局只进入一次适配器，避免几何变化造成布局循环。
    private func requestTitleLayoutUpdate() {
        guard !isUpdatingTitleLayout, titleLayoutUpdateHandler != nil else { return }
        isUpdatingTitleLayout = true
        titleLayoutUpdateHandler?()
        isUpdatingTitleLayout = false
    }

    // English: Remove the title view and collapse its owner constraints when the renderer changes or title becomes nil.
    // Español: Elimina el título y colapsa sus restricciones cuando cambia el renderer o el título pasa a nil.
    // 中文：渲染器切换或标题为空时，移除标题并收拢其所属约束。
    func clearTitleLayout(removeView: Bool = true) {
        let hasTitleState = titleLayoutSignature != nil ||
            titleLayoutView != nil ||
            titleLayoutMode != nil ||
            !titleContainer.isHidden ||
            !titleContainer.subviews.isEmpty
        guard hasTitleState else { return }
        if removeView {
            titleContainer.subviews.forEach {
                // English: Remove adapter-owned constraints before changing the view hierarchy.
                // Español: Elimina las restricciones del adaptador antes de cambiar la jerarquía de vistas.
                // 中文：切换视图层级前，先移除适配器拥有的约束。
                $0.snp.removeConstraints()
                $0.removeFromSuperview()
            }
        }
        titleLayoutSignature = nil
        titleLayoutView = nil
        titleLayoutMode = nil
        titleContainer.isHidden = true
        titleContainer.isUserInteractionEnabled = false
        titleContainer.snp.remakeConstraints { make in
            make.center.equalToSuperview()
            make.width.height.equalTo(0)
        }
    }

    // English: Snapshot custom item sizes before reparenting them into a navigation stack.
    // Español: Captura el tamaño de cada elemento antes de cambiarlo a la jerarquía de la barra.
    // 中文：在把自定义按钮重新加入导航栏层级前，先快照它们的尺寸。
    func navigationBarItemSize(for view: UIView) -> CGSize {
        let cacheKey = ObjectIdentifier(view)
        // Explicit requested size wins over the last laid-out bounds. A previous
        // SnapKit width constraint can otherwise undo a language button shrink.
        if let explicitSize = view.ptExplicitNavigationItemSize {
            preferredItemSizes[cacheKey] = explicitSize
            return explicitSize
        }
        let cachedSize = preferredItemSizes[cacheKey]
        let boundsSize = view.bounds.size
        let frameSize = view.frame.size
        let intrinsicSize = view.intrinsicContentSize
        let defaultSize = PTAppBaseConfig.share.navBarButtonSize
        let fallbackSize = view is UISwitch ? CGSize(width: 51, height: 31) : CGSize(width: defaultSize, height: defaultSize)

        func resolvedDimension(bounds: CGFloat,
                               frame: CGFloat,
                               intrinsic: CGFloat,
                               cached: CGFloat?,
                               fallback: CGFloat) -> CGFloat {
            // English: A 0/1-point reparenting frame is compressed UIKit state, not an explicit size.
            // Español: Un frame de 0/1 punto durante el reparenting es estado comprimido de UIKit, no un tamaño explícito.
            // 中文：重新挂载期间的 0/1 点 frame 是 UIKit 的压缩中间态，不是调用方的显式尺寸。
            if bounds.isFinite, bounds > 1 { return bounds }
            if intrinsic.isFinite, intrinsic > 1 { return intrinsic }
            if frame.isFinite, frame > 1 { return frame }
            if let cached, cached.isFinite, cached > 0 { return cached }
            if bounds.isFinite, bounds > 0 { return bounds }
            if intrinsic.isFinite, intrinsic > 0 { return intrinsic }
            if frame.isFinite, frame > 0 { return frame }
            return fallback
        }

        let resolved = CGSize(width: resolvedDimension(bounds: boundsSize.width,
                                                       frame: frameSize.width,
                                                       intrinsic: intrinsicSize.width,
                                                       cached: cachedSize?.width,
                                                       fallback: fallbackSize.width),
                              height: resolvedDimension(bounds: boundsSize.height,
                                                        frame: frameSize.height,
                                                        intrinsic: intrinsicSize.height,
                                                        cached: cachedSize?.height,
                                                        fallback: fallbackSize.height))
        preferredItemSizes[cacheKey] = resolved
        return resolved
    }

    // English: Use measured controls and title content to reject rows that cannot contain their hit targets.
    // Español: Usa los controles y el título medidos para rechazar filas que no pueden contener sus áreas táctiles.
    // 中文：根据按钮和标题实测高度，拒绝无法容纳点击区域的内容行。
    func requiredNavigationContentHeight(hostHeight: CGFloat) -> CGFloat {
        let candidateViews = leftContainer.arrangedSubviews +
            rightContainer.arrangedSubviews +
            titleContainer.subviews
        let measured = candidateViews.map { view in
            let intrinsic = view.intrinsicContentSize.height
            let bounds = view.bounds.height
            let frame = view.frame.height
            return [intrinsic, bounds, frame]
                .first(where: { $0.isFinite && $0 > 1 }) ?? 0
        }.max() ?? 0
        if measured > 0 { return measured }
        let fallback = CGFloat.kNavBarHeight
        return min(max(0, hostHeight), max(0, fallback))
    }

    // English: Apply one deterministic item layout to both native navigation content and PTNavBar.
    // Español: Aplica un único layout determinista a los contenidos nativos y a PTNavBar.
    // 中文：让系统导航栏内容和 PTNavBar 共用同一套确定性布局。
    @discardableResult
    func configureNavigationBarItems(_ views: [UIView],
                                    in stack: UIStackView,
                                    spacing: CGFloat) -> CGFloat {
        let measuredViews = views.map { ($0, navigationBarItemSize(for: $0)) }

        stack.spacing = max(0, spacing)
        stack.alignment = .center
        stack.distribution = .fill
        stack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        stack.isHidden = measuredViews.isEmpty

        for (view, size) in measuredViews {
            stack.addArrangedSubview(view)
            view.snp.remakeConstraints { make in
                make.width.equalTo(size.width)
                make.height.equalTo(size.height)
            }
        }

        return measuredViews.reduce(0) { partialResult, element in
            partialResult + element.1.width
        } + CGFloat(max(0, measuredViews.count - 1)) * stack.spacing
    }

    // English: Keep one background surface continuous through the status bar and navigation bar.
    // Español: Mantiene una única superficie de fondo continua entre la barra de estado y la barra de navegación.
    // 中文：让同一个背景层连续覆盖状态栏和导航栏，避免渐变重新起算。
    private func updateBackgroundFrame() {
        let topExtension = navigationBarTopExtension
        let largeTitleBottom: CGFloat
        if largeTitleBackgroundVisible {
            let laidOutBottom = largeTitleContainer.frame.maxY
            let expectedBottom = max(topBarContainer.frame.maxY, 0) + largeTitleBackgroundHeight
            largeTitleBottom = max(laidOutBottom, expectedBottom)
        } else {
            largeTitleBottom = 0
        }
        let visibleContentHeight = max(bounds.height, largeTitleBottom)
        backgroundView.frame = CGRect(
            x: 0,
            y: -topExtension,
            width: bounds.width,
            height: visibleContentHeight + topExtension
        )
        backgroundView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    }

    private var navigationBarTopExtension: CGFloat {
        guard let navigationController = ownerNavigationController else {
            return max(0, safeAreaInsets.top)
        }

        let navigationBar = navigationController.navigationBar
        let topInNavigationView = navigationBar.convert(.zero, to: navigationController.view).y
        if topInNavigationView > 0 {
            return topInNavigationView
        }

        return max(0, navigationController.view.safeAreaInsets.top)
    }

    private var backgroundRenderSize: CGSize {
        updateBackgroundFrame()
        return CGSize(width: max(backgroundView.bounds.width, 1),
                      height: max(backgroundView.bounds.height, 1))
    }

    func setBackgroundAlpha(_ alpha: CGFloat) {
        backgroundAlpha = min(max(alpha, 0), 1)
        backgroundView.alpha = backgroundAlpha
    }

    // English: Keep the background extension synchronized with the large-title visibility state.
    // Español: Mantiene la extensión del fondo sincronizada con el estado de visibilidad del título grande.
    // 中文：让背景扩展区域与大标题的显示状态保持同步。
    func setLargeTitleBackgroundVisible(_ visible: Bool) {
        largeTitleBackgroundVisible = visible
        largeTitleBackgroundHeight = visible ? largeTitleHeight : 0
        largeTitleContainer.isHidden = !visible
        updateBackgroundLayout()
    }

    // English: Re-layout the custom surface after a title constraint changes without rebuilding the data hierarchy.
    // Español: Reorganiza la superficie personalizada después de cambiar las restricciones del título sin reconstruir la jerarquía de datos.
    // 中文：大标题约束变化后只重新布局自定义背景，不重建数据层级。
    func updateBackgroundLayout() {
        setNeedsLayout()
        layoutIfNeeded()
        updateBackgroundFrame()
    }

    // English: Re-render the current style after the large-title area changes size.
    // Español: Vuelve a renderizar el estilo actual después de cambiar el tamaño del área del título grande.
    // 中文：大标题区域尺寸变化后，按当前样式重新渲染背景。
    func rerenderCurrentStyle() {
        updateBackgroundLayout()
        guard let fromStyle, let toStyle else { return }
        render(from: fromStyle, to: toStyle, progress: renderedProgress)
    }

    func updateLargeTitle(progress: CGFloat) {
        // 大标题高度收缩
        let maxHeight: CGFloat = largeTitleHeight
        // ===== 1. Stretch（下拉放大）=====
        if progress < 0 {
            let stretch = abs(progress)
            let height = maxHeight + stretch * 40   // 拉伸幅度
            
            largeTitleContainer.snp.updateConstraints { make in
                make.height.equalTo(height)
            }
            largeTitleBackgroundHeight = height
            
            // 字体轻微放大（系统类似效果）
            let scale = 1 + stretch * 0.08
            largeTitleLabel.transform = CGAffineTransform(scaleX: scale, y: scale)
            
            // 始终显示大标题
            largeTitleLabel.alpha = 1
            titleContainer.alpha = 0
            updateBackgroundLayout()
            
            return
        }

        let p = min(1, max(0, progress))
        
        // ===== 正常收缩 =====
        let height = maxHeight * (1 - p)
        
        largeTitleContainer.snp.updateConstraints { make in
            make.height.equalTo(height)
        }
        largeTitleBackgroundHeight = height
        
        // ===== alpha 渐变 =====
        largeTitleLabel.alpha = 1 - p
        titleContainer.alpha = p
        
        // ===== scale（系统 subtle 动画）=====
        let scale = 1 - 0.05 * p
        largeTitleLabel.transform = CGAffineTransform(scaleX: scale, y: scale)
        
        // ===== 字重动态变化（🔥重点）=====
        let baseFont = PTAppBaseConfig.share.navLargeTitleFont
        let fontSize = baseFont.pointSize
        
        let weight: UIFont.Weight = p > 0.5 ? .semibold : .bold
        
        PTUIAccessibility.applyDynamicType(to: largeTitleLabel,
                                           font: UIFont.systemFont(ofSize: fontSize, weight: weight))
        updateBackgroundLayout()

    }
}

extension PTNavigationBarContainer {
    func prepareTransition(from: PTNavigationBarStyle, to: PTNavigationBarStyle) {
        self.fromStyle = from
        self.toStyle = to
        
        // English: Render the starting state without replacing the from/to pair.
        // Español: Renderiza el estado inicial sin reemplazar el par from/to.
        // 中文：渲染起始状态，但不要覆盖当前的 from/to 样式对。
        updateTransition(progress: 0)
    }

    /// 核心：根据 progress 渐变
    func updateTransition(progress: CGFloat) {
        guard let from = fromStyle, let to = toStyle else { return }
        renderedProgress = min(max(progress, 0), 1)
        render(from: from, to: to, progress: renderedProgress)
    }

    // English: Render both the custom surfaces and the UIKit appearance from one style pair.
    // Español: Renderiza las superficies personalizadas y la apariencia de UIKit desde un único par de estilos.
    // 中文：使用同一组样式同时渲染自定义背景和 UIKit 导航栏外观。
    private func render(from: PTNavigationBarStyle,
                       to: PTNavigationBarStyle,
                       progress: CGFloat) {
        let progress = min(max(progress, 0), 1)
        let backgroundSize = backgroundRenderSize
        
        let appearance = UINavigationBarAppearance()
        appearance.configureWithTransparentBackground()
        appearance.backgroundEffect = nil   // ❗关键（去 blur）

        switch (from, to) {
        case let (.solid(c1), .solid(c2)):// MARK: - Solid -> Solid
            appearance.backgroundColor = c1.interpolate(to: c2, progress: progress)
            appearance.backgroundImage = UIImage()
        case let (.transparent, .solid(c)):// MARK: - Transparent -> Solid
            appearance.backgroundColor = c.withAlphaComponent(progress)
            appearance.backgroundImage = UIImage()
        case let (.solid(c), .transparent):// MARK: - Solid -> Transparent
            appearance.backgroundColor = c.withAlphaComponent(1 - progress)
            appearance.backgroundImage = UIImage()
        case (.transparent, .transparent):// MARK: - Transparent -> Transparent
            appearance.backgroundColor = .clear
            appearance.backgroundImage = UIImage()
        case let (.gradient(type1, colors1),.gradient(type2, colors2)):// MARK: - Gradient -> Gradient
            let image = makeTransitionGradientImage(fromType: type1, fromColors: colors1, toType: type2, toColors: colors2, boundsSize: backgroundSize, progress: progress)
            appearance.backgroundColor = .clear
            appearance.backgroundImage = image
        case let (.gradient(type, colors), .solid(color)):// MARK: - Gradient -> Solid
            let gradientColors = colors.map { $0 }
            let transitionColors = gradientColors.map {
                $0.interpolate(to: color, progress: progress)
            }

            let image = UIImage.gradient(colors: transitionColors, size: backgroundSize, direction: type)
            appearance.backgroundColor = .clear
            appearance.backgroundImage = image
        case let ( .solid(color), .gradient(type, colors)):// MARK: - Solid -> Gradient
            let gradientColors = colors.map { $0 }
            let transitionColors = gradientColors.map {
                color.interpolate(to: $0, progress: progress)
            }

            let image = UIImage.gradient(colors: transitionColors, size: backgroundSize, direction: type)
            appearance.backgroundColor = .clear
            appearance.backgroundImage = image
        case let (.gradient(type, colors), .transparent):// MARK: - Gradient -> Transparent
            let transitionColors = colors.map {
                $0.withAlphaComponent(1 - progress)
            }

            let image = UIImage.gradient(colors: transitionColors, size: backgroundSize, direction: type)
            appearance.backgroundColor = .clear
            appearance.backgroundImage = image
        case let (.transparent, .gradient(type, colors)):// MARK: - Transparent -> Gradient
            let transitionColors = colors.map {
                $0.withAlphaComponent(progress)
            }

            let image = UIImage.gradient(colors: transitionColors, size: backgroundSize, direction: type)
            appearance.backgroundColor = .clear
            appearance.backgroundImage = image
        }

        appearance.shadowColor = .clear
        appearance.shadowImage = UIImage()
        appearance.titleTextAttributes = [
            .font: PTUIAccessibility.scaledFont(PTAppBaseConfig.share.navTitleFont),
            .foregroundColor: PTAppBaseConfig.share.navTitleTextColor
        ]
        appearance.largeTitleTextAttributes = [
            .font: PTUIAccessibility.scaledFont(PTAppBaseConfig.share.navLargeTitleFont),
            .foregroundColor: PTAppBaseConfig.share.navTitleTextColor
        ]

        // English: The custom surface is the only color renderer; UIKit receives a transparent appearance.
        // Español: La superficie personalizada es el único renderizador de color; UIKit recibe una apariencia transparente.
        // 中文：自定义背景层作为唯一颜色渲染源，UIKit 外观保持透明，避免重复绘制。
        backgroundView.backgroundColor = appearance.backgroundColor ?? .clear
        backgroundView.layer.contentsGravity = .resize
        backgroundView.layer.contents = appearance.backgroundImage?.cgImage
        backgroundView.alpha = backgroundAlpha

        if PTUIAccessibility.reduceTransparencyEnabled,
           styleNeedsOpaqueFallback(from) || styleNeedsOpaqueFallback(to) {
            backgroundView.layer.contents = nil
            backgroundView.backgroundColor = PTAppBaseConfig.share.viewControllerBaseBackgroundColor
                .resolvedColor(with: traitCollection)
            backgroundView.alpha = 1
        }

        largeTitleContainer.backgroundColor = .clear
        largeTitleContainer.layer.contents = nil
        
        guard !PTNavigationGlassCompatibility.requiresWorkaround,
              let nav = ownerNavigationController else {
            return
        }

        appearance.backgroundColor = .clear
        appearance.backgroundImage = nil

        let bar = nav.navigationBar
        bar.standardAppearance = appearance
        bar.scrollEdgeAppearance = appearance
        bar.compactAppearance = appearance
        bar.compactScrollEdgeAppearance = appearance

        bar.backgroundColor = .clear
        bar.barTintColor = .clear
        bar.isTranslucent = true
    }

    private func styleNeedsOpaqueFallback(_ style: PTNavigationBarStyle) -> Bool {
        switch style {
        case .transparent:
            return true
        case .solid(let color):
            return color.resolvedColor(with: traitCollection).cgColor.alpha < 0.999
        case .gradient:
            return false
        }
    }
    
    private func makeTransitionGradientImage(fromType: Imagegradien,
                                             fromColors: [DynamicColor],
                                             toType: Imagegradien,
                                             toColors: [DynamicColor],
                                             boundsSize:CGSize,
                                             progress: CGFloat) -> UIImage? {

        let direction: Imagegradien = progress < 0.5 ? fromType : toType

        let colors = interpolateGradientColors(from: fromColors, to: toColors, progress: progress)

        return UIImage.gradient(colors: colors, size: boundsSize,direction: direction)
    }
    
    private func interpolateGradientColors(from: [DynamicColor], to: [DynamicColor], progress: CGFloat) -> [UIColor] {
        
        guard !from.isEmpty else {
            return to.map( {$0.withAlphaComponent(progress)} )
        }
        
        guard !to.isEmpty else {
            return from.map( { $0.withAlphaComponent(progress)} )
        }
        
        let count = min(from.count, to.count)
        
        return (0..<count).map { index in
            from[index].interpolate(to: to[index], progress: progress)
        }
    }
}
