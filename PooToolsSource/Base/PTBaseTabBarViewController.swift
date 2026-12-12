//
//  PTBaseTabBarViewController.swift
//  PooTools_Example
//
//  Created by 邓杰豪 on 9/17/24.
//  Copyright © 2024 crazypoo. All rights reserved.
//

import UIKit
import SnapKit
#if canImport(PToolsSymbols)
import PToolsSymbols
#endif

@MainActor
open class PTBaseTabBarViewController: UITabBarController {
    
    public var ptCustomBar = PTTabBarView()

    // English: Keep adaptive presentation state on this controller instead of the global configuration singleton.
    // Español: Mantiene el estado adaptativo en este controlador y no en el singleton de configuración global.
    // 中文：将自适应展示状态保存在当前控制器，不依赖全局单例的实时状态。
    public var adaptiveBarConfiguration: PTAdaptiveBarConfiguration = .init(
        presentationPolicy: PTAppBaseConfig.share.adaptiveBarPresentationPolicy,
        minimumTouchTarget: PTAppBaseConfig.share.adaptiveBarMinimumTouchTarget
    ) {
        didSet {
            adaptiveBarCoordinator?.configuration = adaptiveBarConfiguration
            ptCustomBar.hostMinimumTouchTarget = adaptiveBarConfiguration.minimumTouchTarget
            viewIfLoaded?.setNeedsLayout()
        }
    }

    public var adaptiveBarPresentationPolicy: PTAdaptiveBarPresentationPolicy {
        get { adaptiveBarConfiguration.presentationPolicy }
        set { adaptiveBarConfiguration.presentationPolicy = newValue }
    }

    public var adaptiveBarMinimumTouchTarget: CGFloat {
        get { adaptiveBarConfiguration.minimumTouchTarget }
        set {
            adaptiveBarConfiguration.minimumTouchTarget = newValue
            adaptiveBarCoordinator?.configuration = adaptiveBarConfiguration
            viewIfLoaded?.setNeedsLayout()
        }
    }

    // English: The overlay is opt-in and never participates in hit testing.
    // Español: La superposición es opcional y nunca participa en la detección de toques.
    // 中文：调试覆盖层默认关闭，且永远不参与触摸命中。
    public var showsAdaptiveBarDebugOverlay: Bool = false {
        didSet {
            adaptiveHostView?.isHidden = !showsAdaptiveBarDebugOverlay
            viewIfLoaded?.setNeedsLayout()
        }
    }

    private var adaptiveBarCoordinator: PTAdaptiveBarCoordinator?
    private var adaptiveHostView: PTAdaptiveBarHostView?
    public private(set) var adaptiveBarGeometry: PTAdaptiveBarGeometry?
    private var adaptiveTabItemConfigs: [PTTabBarItemConfig] = []
    private var lastAppliedSystemAdaptiveRenderer: Bool?
    var systemCenterIndex: Int?
    
    public var centerRaisedSet:Bool = false {
        didSet {
            guard accessoryContainerInstalled else { return }
            updateAccessoryGeometry()
            viewIfLoaded?.setNeedsLayout()
        }
    }
    
    // 🌟 新增：全局挂载 Accessory 视图的容器
    public let accessoryContainerView = PTAccessoryContainerView()
    // 记录当前正在展示的子内容视图
    private var currentAccessoryContentView: UIView?
    private var lastAccessoryFrame: CGRect?
    private var lastAppliedCustomBarHeight: CGFloat?
    // 🌟 新增：专门用于毛玻璃效果的背景视图
    private let accessoryBlurView = UIVisualEffectView()
    // 🌟 新增：顶部分割线（可选，增加精致感）
    private let topBorderLine = UIView()

    // 🌟 新增：记录 TabBar 是否因为 Push 到了子页面而被整体隐藏
    private var isTabBarGloballyHidden: Bool = false
    // 🌟 新增：记录当前的最小化状态和圆圈尺寸
    private var isTabBarMinimized: Bool = false
    private var minimizedCircleSize: CGFloat { ptCustomBar.appearanceSnapshot.layout.tabbarMiniSize }
    
    // MARK: - ScrollView 监听相关属性
    
    /// 保存当前 KVO 监听对象，防止被释放
    private var scrollObservation: NSKeyValueObservation?
    private var scrollBindingTask: Task<Void, Never>?
    private var scrollUpdateTask: Task<Void, Never>?
    private var pendingScrollState: (distanceFromTop: CGFloat, offsetY: CGFloat)?
    private var accessoryContainerInstalled = false
    private var tabBarVisibilityGeneration = 0
    private var accessoryTransitionGeneration = 0
    // English: Ignore stale navigation callbacks that finish after a newer transition.
    // Español: Ignora callbacks de navegación antiguos que terminan después de una transición nueva.
    // 中文：忽略在新转场之后才完成的旧导航回调。
    private var tabBarTransitionGeneration = 0
    private var isSynchronizingSelection = false
    
    /// 滑动状态回调：是否已经向下滑动、当前的 Y 轴偏移量
    public var didScrollStateChange: ((_ isScrolled: Bool, _ offsetY: CGFloat) -> Void)?

    open override var selectedIndex: Int {
        didSet {
            synchronizeCustomSelection()
        }
    }

    open override var selectedViewController: UIViewController? {
        didSet {
            synchronizeCustomSelection()
        }
    }
    
    open override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        syncInitialTabBarState()
    }

    deinit {
        scrollBindingTask?.cancel()
        scrollUpdateTask?.cancel()
        scrollObservation?.invalidate()
        NotificationCenter.default.removeObserver(self,
                                                   name: UIAccessibility.reduceTransparencyStatusDidChangeNotification,
                                                   object: nil)
    }
    
    open override func viewDidLoad() {
        super.viewDidLoad()
        
        /*
         //如果想要类似iPad的展示形式需要在scene或者appdelegate上设置
         //tabBarController.mode = .tabSidebar
         */
        let coordinator = PTAdaptiveBarCoordinator(hostView: view,
                                                   configuration: adaptiveBarConfiguration)
        adaptiveBarCoordinator = coordinator
        let hostView = PTAdaptiveBarHostView(frame: .zero)
        hostView.isHidden = !showsAdaptiveBarDebugOverlay
        hostView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(hostView)
        hostView.frame = view.bounds
        adaptiveHostView = hostView

        setupTabBar()
        setupAccessoryContainer() // 🌟 初始化容器

        registerNavigationControllers(from: viewControllers)
    }

    open override func setViewControllers(_ viewControllers: [UIViewController]?, animated: Bool) {
        super.setViewControllers(viewControllers, animated: animated)
        registerNavigationControllers(from: viewControllers)
    }
    
    open override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()

        updateAdaptiveBarLayout()
        applyAdaptiveRendererVisibility()
        updateAccessoryGeometry()
    }

    // English: Recalculate custom bar and accessory geometry after safe-area changes.
    // Español: Recalcula la geometría de la barra y del accessory tras cambios del área segura.
    // 中文：安全区变化后重新计算自定义 TabBar 和附属视图布局。
    open override func viewSafeAreaInsetsDidChange() {
        super.viewSafeAreaInsetsDidChange()
        updateAdaptiveBarLayout()
        ptCustomBar.invalidateLayout()
        accessoryContainerView.setNeedsLayout()
    }

    // English: Keep split-view, Stage Manager and rotation layouts synchronized with the active tab.
    // Español: Mantiene sincronizados los layouts de split-view, Stage Manager y rotación con la pestaña activa.
    // 中文：让分屏、台前调度和旋转布局与当前 Tab 保持同步。
    open override func viewWillTransition(to size: CGSize,
                                          with coordinator: UIViewControllerTransitionCoordinator) {
        super.viewWillTransition(to: size, with: coordinator)
        coordinator.animate(alongsideTransition: { [weak self] _ in
            self?.ptCustomBar.invalidateLayout()
            self?.updateAdaptiveBarLayout()
            self?.accessoryContainerView.setNeedsLayout()
            self?.view.layoutIfNeeded()
        }, completion: { [weak self] _ in
            self?.restoreVisibilityState()
        })
    }

    // English: Restore the custom bar from the currently visible controller without starting a new transition.
    // Español: Restaura la barra usando el controlador visible sin iniciar una transición nueva.
    // 中文：根据当前可见控制器恢复自定义 TabBar 状态，不启动新的转场。
    public func restoreVisibilityState() {
        guard let target = currentContentViewController() else { return }
        updateTabBar(to: target, animated: false)
        ptCustomBar.invalidateLayout()
    }
    
    // MARK: 设置UIViewController
    public func configViewController(viewController: UIViewController, title: String) -> PTBaseNavControl {
        let navigationController = PTBaseNavControl(rootViewController: viewController)
        return navigationController
    }
    
    private func setupTabBar() {
        tabBar.isHidden = false
        tabBar.backgroundImage = UIImage()
        tabBar.shadowImage = UIImage()
        tabBar.isTranslucent = true
        tabBar.alpha = 0
        
        let appearance = UITabBarAppearance()
        appearance.configureWithTransparentBackground()
        appearance.backgroundColor = .clear
        
        tabBar.standardAppearance = appearance
        tabBar.scrollEdgeAppearance = appearance
        delegate = self

        view.addSubview(ptCustomBar)
        ptCustomBar.hostMinimumTouchTarget = adaptiveBarMinimumTouchTarget
        ptCustomBar.snp.makeConstraints {
            $0.left.right.equalToSuperview()
            $0.bottom.equalToSuperview()
            $0.height.equalTo(ptCustomBar.horizontalMetrics.containerHeight)
        }
        
        ptCustomBar.dynamicMenuVisibilityChanged = { [weak self] open in
            guard let self else { return }
            if open {
                self.accessoryContainerView.isHidden = true
                self.accessoryContainerView.isUserInteractionEnabled = false
            } else if !self.isTabBarGloballyHidden {
                self.accessoryContainerView.isUserInteractionEnabled = true
                self.refreshCurrentAccessoryViewIfNeeded()
            }
        }
        ptCustomBar.didSelectInsideIndex =  { [weak self] index in
            guard let self,
                  self.viewControllers?.indices.contains(index) == true else { return }

            if self.selectedIndex != index {
                self.isSynchronizingSelection = true
                self.selectedIndex = index
                self.isSynchronizingSelection = false
            }
            self.syncInitialTabBarState()
        }
    }

    private var isUsingSystemAdaptiveRenderer: Bool {
        guard let adaptiveBarGeometry else { return false }
        return adaptiveBarGeometry.axis == .verticalEdge &&
            adaptiveBarGeometry.renderer == .systemAdaptive
    }

    // English: Resolve geometry once per real context change and apply it to the selected renderer.
    // Español: Resuelve la geometría una vez por cambio real de contexto y la aplica al renderizador elegido.
    // 中文：只在上下文真正变化时重新解算，并把结果交给当前渲染器。
    private func updateAdaptiveBarLayout() {
        guard isViewLoaded, let adaptiveBarCoordinator else { return }
        let tabIDs = (viewControllers ?? []).indices.map { String($0) }
        let selectedID = viewControllers?.indices.contains(selectedIndex) == true ? String(selectedIndex) : nil
        let current = currentContentViewController()
        let navigationActionCount = (current?.navigationItem.leftBarButtonItems?.count ?? 0)
            + (current?.navigationItem.rightBarButtonItems?.count ?? 0)
        let accessoryHeight = current?.pt_tabBarAccessoryView == nil ? 0 : PTAppBaseConfig.share.tabBarAccessoryHeight
        guard let geometry = adaptiveBarCoordinator.update(navigationActionCount: navigationActionCount,
                                                           tabItemIDs: tabIDs,
                                                           selectedTabID: selectedID,
                                                           accessoryHeight: accessoryHeight) else { return }

        guard geometry != adaptiveBarGeometry else {
            adaptiveHostView?.apply(geometry: geometry, showDebugOverlay: showsAdaptiveBarDebugOverlay)
            if !isUsingSystemAdaptiveRenderer, geometry.axis == .horizontalClassic,
               !isTabBarMinimized,
               lastAppliedCustomBarHeight != resolvedCustomBarHeight {
                applyCustomAdaptiveGeometry(geometry)
            }
            if lastAppliedSystemAdaptiveRenderer != isUsingSystemAdaptiveRenderer {
                applyAdaptiveRenderer(geometry)
            } else {
                applyAdaptiveRendererVisibility()
            }
            return
        }
        adaptiveBarGeometry = geometry
        adaptiveHostView?.apply(geometry: geometry, showDebugOverlay: showsAdaptiveBarDebugOverlay)
        adaptiveHostView?.isHidden = !showsAdaptiveBarDebugOverlay
        applyAdaptiveRenderer(geometry)
    }

    // English: Switch ownership between UIKit and the custom bar without changing item or controller identity.
    // Español: Cambia la propiedad entre UIKit y la barra personalizada sin cambiar la identidad de elementos o controladores.
    // 中文：在 UIKit 与自定义 Bar 之间切换所有权，不改变项目和控制器身份。
    private func applyAdaptiveRenderer(_ geometry: PTAdaptiveBarGeometry) {
        ptCustomBar.hostMinimumTouchTarget = adaptiveBarMinimumTouchTarget
        ptCustomBar.setAdaptiveAxis(geometry.axis)
        let useSystem = isUsingSystemAdaptiveRenderer
        lastAppliedSystemAdaptiveRenderer = useSystem

        if useSystem {
            ptCustomBar.isHidden = true
            ptCustomBar.alpha = 0
            tabBar.isHidden = isTabBarGloballyHidden
            tabBar.alpha = isTabBarGloballyHidden ? 0 : 1
            accessoryContainerView.isHidden = true
            applySystemTabItemsIfNeeded()
        } else {
            systemCenterIndex = nil
            ptCustomBar.isHidden = isTabBarGloballyHidden
            ptCustomBar.alpha = isTabBarGloballyHidden ? 0 : 1
            applyCustomAdaptiveGeometry(geometry)
            applyAdaptiveRendererVisibility()
        }
    }

    // English: Keep the inactive renderer out of hit testing after visibility or state changes.
    // Español: Mantiene el renderizador inactivo fuera de los toques tras cambios de visibilidad o estado.
    // 中文：可见性或状态变化后，让未使用的渲染器不参与触摸命中。
    private func applyAdaptiveRendererVisibility() {
        guard adaptiveBarGeometry != nil else { return }
        if isUsingSystemAdaptiveRenderer {
            tabBar.isHidden = isTabBarGloballyHidden
            tabBar.alpha = isTabBarGloballyHidden ? 0 : 1
            ptCustomBar.isHidden = true
            ptCustomBar.alpha = 0
            applySystemTabItemsIfNeeded()
        } else {
            if !tabBar.isHidden { tabBar.isHidden = true }
            tabBar.alpha = 0
            if !tabBar.frame.equalTo(.zero) { tabBar.frame = .zero }
        }
    }

    private var resolvedCustomBarHeight: CGFloat {
        let preferred = ptCustomBar.horizontalMetrics.containerHeight
        return view.bounds.height > 0 ? min(preferred, view.bounds.height) : preferred
    }

    /// Host-level theme replacement preserves controller containment and the
    /// current selection, and refreshes the accessory material in the same pass.
    public func applyTabBarAppearance(_ appearance: PTTabBarAppearance,
                                      adoptMediaAppearance: Bool = false) {
        ptCustomBar.applyAppearance(appearance, adoptMediaAppearance: adoptMediaAppearance)
        guard isViewLoaded else { return }
        lastAppliedCustomBarHeight = nil
        if let geometry = adaptiveBarGeometry, !isUsingSystemAdaptiveRenderer {
            applyCustomAdaptiveGeometry(geometry)
        }
        accessibilityAppearanceDidChange()
        view.setNeedsLayout()
    }

    private func applyCustomAdaptiveGeometry(_ geometry: PTAdaptiveBarGeometry) {
        if isTabBarMinimized {
            updateTabBarMinimizeState(shouldMinimize: true, animated: false, force: true)
            updateAccessoryGeometry()
            return
        }
        if geometry.axis == .verticalEdge, !geometry.customRailRect.isEmpty {
            let rail = geometry.customRailRect
            lastAppliedCustomBarHeight = nil
            ptCustomBar.snp.remakeConstraints { make in
                make.left.equalToSuperview().offset(rail.minX)
                make.top.equalToSuperview().offset(rail.minY)
                make.width.equalTo(rail.width)
                make.height.equalTo(rail.height)
            }
        } else {
            let height = resolvedCustomBarHeight
            lastAppliedCustomBarHeight = height
            ptCustomBar.snp.remakeConstraints { make in
                make.left.right.equalToSuperview()
                make.bottom.equalToSuperview()
                make.height.equalTo(height)
            }
        }
        updateAccessoryGeometry()
    }

    private func updateAccessoryGeometry() {
        guard accessoryContainerInstalled, isViewLoaded else { return }
        let safe = view.safeAreaLayoutGuide.layoutFrame
        let keyboard = view.keyboardLayoutGuide.layoutFrame
        let requestedHeight = PTTabBarLayoutEngine.validSpacing(PTAppBaseConfig.share.tabBarAccessoryHeight)
        let gap = PTTabBarLayoutEngine.validSpacing(PTAppBaseConfig.share.tabBarAccessoryBottomSpacing)
        let obstruction = keyboard.height > view.safeAreaInsets.bottom + 1 ? keyboard : .zero
        var preferred = CGRect.zero
        if currentAccessoryContentView != nil, requestedHeight > 0,
           !isTabBarGloballyHidden, !isUsingSystemAdaptiveRenderer, !ptCustomBar.dynamicMenuOpen {
            if let geometry = adaptiveBarGeometry, geometry.axis == .verticalEdge {
                let content = geometry.contentSafeRect.intersection(safe)
                let rail = geometry.customRailRect
                let intrinsic = currentAccessoryContentView?.intrinsicContentSize.width ?? 0
                if !content.isEmpty, intrinsic > rail.width {
                    let width = min(content.width, intrinsic)
                    preferred = CGRect(x: content.midX - width / 2, y: content.maxY - gap - requestedHeight,
                                       width: width, height: requestedHeight)
                } else if !geometry.accessoryRect.isEmpty {
                    preferred = geometry.accessoryRect
                    preferred.size.height = min(preferred.height, requestedHeight)
                }
            } else {
                let insets = ptCustomBar.resolvedHorizontalInsets
                let left = max(safe.minX, view.bounds.minX + insets.left)
                let right = min(safe.maxX, view.bounds.maxX - insets.right)
                let barTop = ptCustomBar.bounds.height > 0 ? ptCustomBar.frame.minY : view.bounds.maxY - resolvedCustomBarHeight
                let centerLift = centerRaisedSet && !ptCustomBar.usesScrollableFallback && !isTabBarMinimized
                    ? ptCustomBar.resolvedCenterButtonSize / 2 : 0
                preferred = CGRect(x: left, y: barTop - gap - centerLift - requestedHeight,
                                   width: max(0, right - left), height: requestedHeight)
            }
        }
        let frame = PTTabBarLayoutEngine.accessoryFrame(preferred: preferred, safe: safe, keyboard: obstruction)
        if lastAccessoryFrame != frame {
            lastAccessoryFrame = frame
            accessoryContainerView.snp.remakeConstraints { make in
                make.left.equalToSuperview().offset(frame.minX)
                make.top.equalToSuperview().offset(frame.minY)
                make.width.equalTo(frame.width)
                make.height.equalTo(frame.height)
            }
            accessoryContainerView.viewCorner(radius: min(frame.width, frame.height) / 2)
        }
        accessoryContainerView.isHidden = frame.isEmpty
        accessoryContainerView.isUserInteractionEnabled = !frame.isEmpty
    }

    // 🌟 新增：设置卡槽容器的初始布局
    private func setupAccessoryContainer() {
        view.addSubview(accessoryContainerView)
        accessoryContainerView.clipsToBounds = true
        accessoryContainerView.backgroundColor = .clear
        
        // 1. 配置毛玻璃材质 (与你的 CustomBar 保持视觉统一)
        PTVisualStyleResolver.apply(to: accessoryBlurView,
                                    style: ptCustomBar.appearanceSnapshot.visualStyle.coreStyle,
                                    blurStyle: ptCustomBar.appearanceSnapshot.layout.tab26Mode ? .systemUltraThinMaterial : .systemMaterial,
                                    fallbackColor: .secondarySystemBackground)
        accessoryContainerView.addSubview(accessoryBlurView)
        accessoryBlurView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }
        
        // 2. 添加顶部半透明高光线
        topBorderLine.backgroundColor = UIColor.white.withAlphaComponent(0.2)
        accessoryContainerView.addSubview(topBorderLine)
        topBorderLine.snp.makeConstraints { make in
            make.top.left.right.equalToSuperview()
            make.height.equalTo(0.5)
        }
        
        // 3. 基础容器约束 (初始高度为 0)
        accessoryContainerView.snp.makeConstraints { make in
            make.left.equalToSuperview().offset(ptCustomBar.resolvedHorizontalInsets.left)
                make.right.equalToSuperview().inset(ptCustomBar.resolvedHorizontalInsets.right)
            make.bottom.equalTo(ptCustomBar.snp.top).offset(-(PTAppBaseConfig.share.tabBarAccessoryBottomSpacing + (centerRaisedSet ? ptCustomBar.resolvedCenterButtonSize / 2 : 0)))
            make.height.equalTo(0)
        }
        accessoryContainerInstalled = true
        updateAccessoryGeometry()
        NotificationCenter.default.addObserver(self,
                                               selector: #selector(accessibilityAppearanceDidChange),
                                               name: UIAccessibility.reduceTransparencyStatusDidChangeNotification,
                                               object: nil)
    }

    // English: Re-applies the accessory surface when Reduce Transparency changes.
    // Español: Vuelve a aplicar la superficie accessory cuando cambia Reducir transparencia.
    // 中文：当“降低透明度”设置变化时重新应用 Accessory 表面效果。
    @objc private func accessibilityAppearanceDidChange() {
        PTVisualStyleResolver.apply(to: accessoryBlurView,
                                    style: ptCustomBar.appearanceSnapshot.visualStyle.coreStyle,
                                    blurStyle: ptCustomBar.appearanceSnapshot.layout.tab26Mode ? .systemUltraThinMaterial : .systemMaterial,
                                    fallbackColor: .secondarySystemBackground)
    }

    open func configure(items: [PTTabBarItemConfig]) {
        adaptiveTabItemConfigs = items
        let vcs = items.map { item -> UIViewController in
            return item.viewController
        }
        viewControllers = vcs
        Task { @MainActor [weak self] in
            await Task.yield()
            self?.syncInitialTabBarState()
        }
    }

    // English: Give UIKit semantic titles and a safe fallback image only when it owns the adaptive bar.
    // Español: Entrega a UIKit títulos semánticos y una imagen de respaldo segura solo cuando posee la barra adaptativa.
    // 中文：仅在 UIKit 接管自适应 Bar 时提供语义标题和安全图标兜底。
    private func applySystemTabItemsIfNeeded() {
        guard adaptiveBarGeometry?.renderer == .systemAdaptive else { return }
        systemCenterIndex = nil
        guard let viewControllers else { return }
        for (index, config) in adaptiveTabItemConfigs.enumerated() {
            guard viewControllers.indices.contains(index),
                  let item = viewControllers[index].tabBarItem else { continue }
            let title = config.title.isEmpty ? "Tab \(index + 1)" : config.title
            item.title = title
            if let image = config.content.systemImage {
                item.image = image
            }
            if let selectedImage = config.content.systemSelectedImage {
                item.selectedImage = selectedImage
            }
            if item.image == nil {
                item.image = PTSymbolResolver.image(.circle)
            }
            if item.selectedImage == nil {
                item.selectedImage = item.image
            }
            item.accessibilityLabel = title
        }

        guard ptCustomBar.hasCenterAction,
              !viewControllers.isEmpty else { return }

        let index = min(viewControllers.count / 2, viewControllers.count - 1)
        systemCenterIndex = index
        guard let item = viewControllers[index].tabBarItem else { return }
        let configuredTitle = adaptiveTabItemConfigs.indices.contains(index)
            ? adaptiveTabItemConfigs[index].title
            : "Tab \(index + 1)"
        let title = ptCustomBar.centerTitle.isEmpty ? configuredTitle : ptCustomBar.centerTitle
        item.title = title.isEmpty ? "Tab \(index + 1)" : title
        if let image = ptCustomBar.systemCenterImage {
            item.image = image
        }
        if item.image == nil {
            item.image = PTSymbolResolver.image(.circle)
        }
        if let selectedImage = ptCustomBar.systemCenterSelectedImage {
            item.selectedImage = selectedImage
        } else if item.selectedImage == nil {
            item.selectedImage = item.image
        }
        item.accessibilityLabel = item.title
    }

    private func registerNavigationControllers(from viewControllers: [UIViewController]?) {
        guard let viewControllers else { return }

        var registered = Set<ObjectIdentifier>()
        for viewController in viewControllers {
            for navigationController in navigationControllers(in: viewController) {
                guard registered.insert(ObjectIdentifier(navigationController)).inserted else { continue }

                let manager = PTNavigationBarManager.shared
                manager.bind(to: navigationController)
                manager.setTabBarHandler({ [weak self] nav, toVC, animated, coordinator in
                    guard let self, self.ownsNavigationController(nav) else { return }
                    self.handleTabBar(nav: nav, to: toVC, animated: animated, coordinator: coordinator)
                }, for: navigationController)
            }
        }
    }

    private func navigationControllers(in viewController: UIViewController) -> [UINavigationController] {
        if let navigationController = viewController as? UINavigationController {
            return [navigationController]
        }

        var result: [UINavigationController] = []
        if let sideMenu = viewController as? PTSideMenuControl,
           let contentViewController = sideMenu.contentViewController {
            result.append(contentsOf: navigationControllers(in: contentViewController))
        }

        for child in viewController.children {
            result.append(contentsOf: navigationControllers(in: child))
        }
        return result
    }

    private func ownsNavigationController(_ navigationController: UINavigationController) -> Bool {
        if navigationController.tabBarController === self {
            return true
        }

        return (viewControllers ?? []).contains { viewController in
            navigationControllers(in: viewController).contains { $0 === navigationController }
        }
    }
    
    private func handleTabBar(nav: UINavigationController,
                              to viewController: UIViewController,
                              animated: Bool,
                              coordinator: UIViewControllerTransitionCoordinator?) {
        tabBarTransitionGeneration &+= 1
        let generation = tabBarTransitionGeneration
        
        // 👉 fallback（无动画）
        guard let coordinator else {
            guard generation == tabBarTransitionGeneration else { return }
            updateTabBar(to: viewController, animated: animated)
            return
        }
        
        // 👉 动画同步（push / pop）
        coordinator.animate(alongsideTransition: { _ in
            // The transition coordinator owns the animation. Starting a nested
            // UIView animation here can leave the custom bar in a stale state.
            guard generation == self.tabBarTransitionGeneration else { return }
            self.updateTabBar(to: viewController, animated: false)
        }, completion: { context in
            guard generation == self.tabBarTransitionGeneration else { return }
            
            // ❗取消手势
            if context.isCancelled {
                if let fromVC = context.viewController(forKey: .from) {
                    self.updateTabBar(to: fromVC, animated: false)
                }
            } else {
                // ✅ 最终状态（popToRoot 关键）
                if let toVC = context.viewController(forKey: .to) {
                    self.updateTabBar(to: toVC, animated: false)
                }
            }
        })
    }
    
    private func syncInitialTabBarState() {
        guard let target = currentContentViewController() else { return }
        let targetVC = target
        // 🌟 核心补救：强制加载当前目标页面的 View，确保它的 viewDidLoad 立刻执行！
        targetVC.loadViewIfNeeded()

        updateTabBar(to: targetVC, animated: false)
    }

    private func currentContentViewController() -> UIViewController? {
        guard let selectedVC = selectedViewController else { return nil }

        return PTUtils.getCurrentVC(from: selectedVC)
    }

    private func synchronizeCustomSelection() {
        guard !isSynchronizingSelection,
              selectedIndex >= 0,
              selectedIndex < ptCustomBar.items.count else { return }

        isSynchronizingSelection = true
        ptCustomBar.synchronizeSelection(to: selectedIndex)
        isSynchronizingSelection = false

        if isViewLoaded {
            syncInitialTabBarState()
        }
    }
    
    // 🌟 新增：执行外层容器的形变动画
    private func updateTabBarMinimizeState(shouldMinimize: Bool, animated: Bool = true, force: Bool = false) {
        
        if isTabBarGloballyHidden && !force { return }
        if ptCustomBar.dynamicMenuOpen && shouldMinimize { return }
        
        let stateChanged = (isTabBarMinimized != shouldMinimize)
        guard force || stateChanged else { return }
        isTabBarMinimized = shouldMinimize
        
        if force || stateChanged {
            
            ptCustomBar.toggleMinimize(isMinimized: shouldMinimize, selectedIndex: selectedIndex)
            
            let normalHeight = resolvedCustomBarHeight
            
            // 🌟 将更新约束的逻辑单独提取出来
            let updateConstraints = {
                self.ptCustomBar.snp.remakeConstraints { make in
                    if let geometry = self.adaptiveBarGeometry,
                       geometry.axis == .verticalEdge,
                       !geometry.customRailRect.isEmpty,
                       shouldMinimize {
                        let rail = geometry.customRailRect
                        let size = min(self.minimizedCircleSize, min(rail.width, rail.height))
                        let x = geometry.edge == .trailing ? rail.maxX - size : rail.minX
                        make.left.equalToSuperview().offset(x)
                        make.top.equalToSuperview().offset(max(rail.minY, rail.maxY - size))
                        make.width.height.equalTo(size)
                    } else if shouldMinimize {
                        // English: Use the host view's current safe area instead of device-family inference.
                        // Español: Usa el área segura actual del host en lugar de inferir la familia del dispositivo.
                        // 中文：使用宿主当前 safe area，不再通过设备类型推断底部间距。
                        let safeBottom = max(16, self.view.safeAreaInsets.bottom)
                        let safeLeft = max(20, self.view.safeAreaInsets.left)
                        let available = max(0, min(self.view.bounds.width - safeLeft - self.view.safeAreaInsets.right,
                                                   self.view.bounds.height - safeBottom - self.view.safeAreaInsets.top))
                        let size = min(PTTabBarLayoutEngine.validSpacing(self.minimizedCircleSize), available)
                        make.left.equalToSuperview().offset(safeLeft)
                        make.bottom.equalToSuperview().offset(-safeBottom)
                        make.width.height.equalTo(size)
                    } else if let geometry = self.adaptiveBarGeometry,
                              geometry.axis == .verticalEdge, !geometry.customRailRect.isEmpty {
                        let rail = geometry.customRailRect
                        make.left.equalToSuperview().offset(rail.minX)
                        make.top.equalToSuperview().offset(rail.minY)
                        make.width.equalTo(rail.width)
                        make.height.equalTo(rail.height)
                    } else {
                        make.left.right.equalToSuperview()
                        make.bottom.equalToSuperview()
                        make.height.equalTo(normalHeight)
                    }
                }
            }
            
            if animated {
                // 有滑动动画时，先更新约束，再在动画块里强刷布局
                updateConstraints()
                UIView.animate(withDuration: PTUIAccessibility.animationDuration(0.4),
                               delay: 0,
                               usingSpringWithDamping: 0.8,
                               initialSpringVelocity: 0.5,
                               options: [.curveEaseInOut, .beginFromCurrentState, .allowUserInteraction],
                               animations: {
                    self.view.layoutIfNeeded()
                    self.ptCustomBar.layoutIfNeeded()
                })
            } else {
                // 🌟 修复点 2：在无动画（例如 Push 转场）时，只更新约束方程！
                // 绝不调用 self.view.layoutIfNeeded()，让系统在下一个生命周期自然渲染，防止打断 B 界面的 ScrollView 布局！
                updateConstraints()
            }
        }
    }
}

extension PTBaseTabBarViewController {
    private func updateTabBar(to viewController: UIViewController,
                              animated: Bool) {
        let hidden = viewController.pt_prefersTabBarHidden
        let targetAccessoryView = hidden ? nil : viewController.pt_tabBarAccessoryView
        // 🌟 第一时间上锁，告诉全局：“我要进入二级页面了，谁也别动 TabBar 的约束！”
        isTabBarGloballyHidden = hidden
        
        if hidden || targetAccessoryView == nil {
            accessoryContainerView.isHidden = true
            accessoryContainerView.isUserInteractionEnabled = false
        } else {
            accessoryContainerView.isHidden = false
            accessoryContainerView.isUserInteractionEnabled = true
        }

        // Reset only when necessary. Rebuilding constraints for every page
        // transition causes needless layout work and animation interruptions.
        if isTabBarMinimized {
            updateTabBarMinimizeState(shouldMinimize: false, animated: false, force: true)
        }
        setTabBar(hidden: hidden, animated: animated)
        
        // 2. 🌟 切换 AccessoryView 逻辑
        // 如果整体 TabBar 都要隐藏，Accessory 自然也要强制隐藏
        switchAccessoryView(to: targetAccessoryView, animated: animated)

        // 🌟 新增：更新 TabBar 状态的同时，监听新页面的 ScrollView 滑动状态
        if hidden {
            cancelScrollObservation()
            PTNSLogConsole("拦截：TabBar 已隐藏，跳过 ScrollView 绑定")
        } else {
            // 只有 TabBar 需要显示时，才去绑定监听
            if PTAppBaseConfig.share.tabbarScrollEnabled {
                observeScrollView(in: viewController)
            } else {
                cancelScrollObservation()
                PTNSLogConsole("拦截：TabBar 已隐藏，跳过 ScrollView 绑定")
            }
        }
    }
    
    public func setTabBar(hidden: Bool, animated: Bool) {
        if hidden { ptCustomBar.closeDynamicMenu(animated: false) }
        tabBarVisibilityGeneration &+= 1
        let generation = tabBarVisibilityGeneration

        if isUsingSystemAdaptiveRenderer {
            tabBar.isHidden = hidden
            tabBar.alpha = hidden ? 0 : 1
            ptCustomBar.isHidden = true
            ptCustomBar.alpha = 0
            return
        }

        tabBar.isHidden = true
                
        let height = ptCustomBar.horizontalMetrics.containerHeight

        let offsetY: CGFloat = hidden ? height : 0
        let transform = CGAffineTransform(translationX: 0, y: offsetY)
        
        // 🌟 修复点 2：双重保险的透明度
        let targetAlpha: CGFloat = hidden ? 0 : 1

        // English: Skip a completed state transition to avoid redundant animations during repeated lifecycle callbacks.
        // Español: Omite una transición ya completada para evitar animaciones redundantes durante callbacks repetidos del ciclo de vida.
        // 中文：生命周期回调重复触发且状态已完成时，跳过多余动画。
        let isAlreadyApplied = hidden
            ? (ptCustomBar.isHidden && ptCustomBar.alpha <= 0.001)
            : (!ptCustomBar.isHidden && ptCustomBar.alpha >= 0.999 && ptCustomBar.transform == .identity)
        if isAlreadyApplied {
            return
        }

        let updateState = {
            self.ptCustomBar.transform = transform
            self.ptCustomBar.alpha = targetAlpha
        }
        
        // 确保显示前，物理隐藏状态是打开的
        if !hidden {
            self.ptCustomBar.isHidden = false
            self.ptCustomBar.minimizedCenterView.isHidden = false
        }

        if animated {
            UIView.animate(withDuration: PTUIAccessibility.animationDuration(0.25),
                           delay: 0,
                           options: [.curveEaseInOut, .beginFromCurrentState],
                           animations: {
                updateState()
            }, completion: { [weak self] _ in
                guard let self, generation == self.tabBarVisibilityGeneration else { return }
                if hidden && self.isTabBarGloballyHidden {
                    self.ptCustomBar.isHidden = true
                }
            })
        } else {
            updateState()
            self.ptCustomBar.isHidden = hidden
        }
    }
    
    // 🌟 新增：执行 Accessory 视图的无缝插拔动画
    private func switchAccessoryView(to newContentView: UIView?, animated: Bool) {
        guard newContentView !== currentAccessoryContentView else {
            updateAccessoryGeometry()
            return
        }

        accessoryTransitionGeneration &+= 1
        let generation = accessoryTransitionGeneration
                
        let oldView = currentAccessoryContentView
        currentAccessoryContentView = newContentView
        
        // 1. 将新视图添加到卡槽顶层 (盖在 blurView 和 borderLine 上面)
        if let newView = newContentView {
            accessoryContainerView.addSubview(newView)
            newView.snp.remakeConstraints { make in
                // 顶部避开 0.5pt 的高光线
                make.top.equalToSuperview().offset(0.5)
                make.left.right.bottom.equalToSuperview()
            }
            if !isTabBarGloballyHidden && !isUsingSystemAdaptiveRenderer {
                accessoryContainerView.isHidden = false
            }
        }
        
        // 2. 🌟 核心固化：直接读取全局统一配置的高度常量
        updateAccessoryGeometry()
        
        // 🌟 核心动作封装
        let updateUIBlock = {
            oldView?.alpha = 0
            newContentView?.alpha = 1
            // ⚠️ 局部刷新自身布局即可，绝不调用 self.view.layoutIfNeeded() 干扰 UINavigationController！
            self.accessoryContainerView.layoutIfNeeded()
        }

        let completionBlock = { [weak self] in
            guard let self, generation == self.accessoryTransitionGeneration else { return }

            // Remove every stale content view, not just the immediately
            // previous one. This also covers rapid A -> B -> C switches.
            self.accessoryContainerView.subviews
                .filter { $0 !== self.accessoryBlurView && $0 !== self.topBorderLine && $0 !== newContentView }
                .forEach { $0.removeFromSuperview() }

            // 🌟 闭环保护：如果收缩为 0，立刻彻底物理隐藏
            self.updateAccessoryGeometry()
        }
        
        // 3. 执行丝滑转场动画
        if animated {
            newContentView?.alpha = 0
            UIView.animate(withDuration: PTUIAccessibility.animationDuration(0.25),
                          delay: 0,
                          options: [.curveEaseInOut],
                          animations: {
                updateUIBlock()
            }) { _ in
                completionBlock()
            }
        } else {
            updateUIBlock()
            completionBlock()
        }
    }
}

extension PTBaseTabBarViewController {
    // MARK: - ScrollView 监听逻辑
        
    /// 在给定的 View 层级中递归寻找第一个 UIScrollView
    private func findScrollView(in view: UIView) -> UIScrollView? {
        if let scrollView = view as? UIScrollView {
            let verticalContentHeight = scrollView.contentSize.height
                + scrollView.adjustedContentInset.top
                + scrollView.adjustedContentInset.bottom
            let canScrollVertically = scrollView.alwaysBounceVertical
                || verticalContentHeight > scrollView.bounds.height + 1
            if scrollView.isScrollEnabled && canScrollVertically {
                return scrollView
            }
        }
        
        for subview in view.subviews {
            if let found = findScrollView(in: subview) {
                return found
            }
        }
        return nil
    }
    
    /// 为指定的 ViewController 绑定滑动监听
    private func observeScrollView(in viewController: UIViewController) {
        cancelScrollObservation()
        
        viewController.loadViewIfNeeded()
        // 让新页面先完成一轮布局，同时保留页面切换时的取消能力。
        scrollBindingTask = Task { @MainActor [weak self, weak viewController] in
            await Task.yield()
            guard !Task.isCancelled,
                  let self,
                  let viewController,
                  !self.isTabBarGloballyHidden,
                  self.currentContentViewController() === viewController else { return }

            // 1. 优先获取 VC 主动指定的 ScrollView
            let targetScrollView = viewController.pt_observedScrollView ?? self.findScrollView(in: viewController.view)
                        
            guard let scrollView = targetScrollView else {
                // 如果真的没有 ScrollView，说明这是一个纯静态页面
                PTNSLogConsole("⚠️ 当前页面没有找到可监听的 ScrollView: \(viewController)")
                // 此时也可以主动抛出一个初始状态给外部，告诉它“没有滑动”
                self.didScrollStateChange?(false, 0)
                return
            }
            
            PTNSLogConsole("✅ 成功绑定 ScrollView 监听: \(viewController)")

            
            let adjustedTopInset = scrollView.adjustedContentInset.top
            self.scrollObservation = scrollView.observe(\.contentOffset, options: [.new]) { [weak self] _, change in
                guard let offsetY = change.newValue?.y else { return }
                let distanceFromTop = offsetY + adjustedTopInset
                Task { @MainActor [weak self] in
                    self?.enqueueScrollUpdate(distanceFromTop: distanceFromTop, offsetY: offsetY)
                }
            }

            let initialOffsetY = scrollView.contentOffset.y
            let initialDistanceFromTop = initialOffsetY + adjustedTopInset
            self.updateTabBarMinimizeState(shouldMinimize: initialDistanceFromTop > PTAppBaseConfig.share.tabbarScrollOffset, animated: false)
            self.didScrollStateChange?(initialDistanceFromTop > 0, initialOffsetY)
        }
    }

    private func cancelScrollObservation() {
        scrollBindingTask?.cancel()
        scrollBindingTask = nil
        scrollUpdateTask?.cancel()
        scrollUpdateTask = nil
        pendingScrollState = nil
        scrollObservation?.invalidate()
        scrollObservation = nil
    }

    private func enqueueScrollUpdate(distanceFromTop: CGFloat, offsetY: CGFloat) {
        guard !isTabBarGloballyHidden else { return }

        pendingScrollState = (distanceFromTop: distanceFromTop, offsetY: offsetY)
        guard scrollUpdateTask == nil else { return }

        scrollUpdateTask = Task { @MainActor [weak self] in
            await Task.yield()
            guard let self, !Task.isCancelled else { return }

            let state = self.pendingScrollState
            self.pendingScrollState = nil
            self.scrollUpdateTask = nil

            guard let state, !self.isTabBarGloballyHidden else { return }

            let shouldMinimize = state.distanceFromTop > PTAppBaseConfig.share.tabbarScrollOffset
            self.updateTabBarMinimizeState(shouldMinimize: shouldMinimize)
            self.didScrollStateChange?(state.distanceFromTop > 0, state.offsetY)
        }
    }
}

extension PTBaseTabBarViewController {
    // 🌟 修复处 2：新增暴露给协议调用的即时刷新接口
    public func refreshCurrentAccessoryViewIfNeeded() {
        guard !ptCustomBar.dynamicMenuOpen, let targetVC = currentContentViewController() else { return }
        // 只有当全局没有隐藏 TabBar 时，才去主动切换卡槽内容
        if !isTabBarGloballyHidden {
            switchAccessoryView(to: targetVC.pt_tabBarAccessoryView, animated: true)
        }
    }
}
