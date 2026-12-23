//
//  PTBaseNavControl.swift
//  PooTools_Example
//
//  Created by 邓杰豪 on 8/6/23.
//  Copyright © 2023 crazypoo. All rights reserved.
//

import UIKit
#if canImport(PToolsCore)
import PToolsCore
#endif

@objcMembers
@MainActor
open class PTBaseNavControl: UINavigationController {

    // English: The navigation controller exposes one stable vertical-bar policy for its whole stack.
    // Español: El controlador de navegación expone una política vertical estable para toda su pila.
    // 中文：导航控制器为整个导航栈提供稳定的垂直 Bar 策略。
    open var adaptiveBarPresentationPolicy: PTAdaptiveBarPresentationPolicy = PTAppBaseConfig.share.adaptiveBarPresentationPolicy {
        didSet {
            guard #available(iOS 27.1, *) else { return }
            setNeedsUpdateOfVerticalBarConfiguration()
        }
    }

    @available(iOS 27.1, *)
    open override var preferredVerticalBarBehavior: UIVerticalBarBehavior {
        switch adaptiveBarPresentationPolicy {
        case .legacyClassic, .preferClassicBarsForWideContent, .customAdaptive:
            return .disabled
        case .automatic, .preferSystemAdaptive:
            return .automatic
        }
    }

    @available(iOS 27.1, *)
    open override var childForPreferredVerticalBarBehavior: UIViewController? {
        visibleViewController
    }
    
    open override var supportedInterfaceOrientations: UIInterfaceOrientationMask {
        let mask = visibleViewController?.supportedInterfaceOrientations ?? .portrait
        return mask
    }
    
    open override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        PTBaseNavControl.globalNavControl(nav: self)
        PTNavigationBarManager.shared.bind(to: self)
        _ = PTNavigationBarManager.shared.reconcileNavigationBar(in: self, reason: .initialInstall)
        PTAdaptiveSystemBarBridge.apply(policy: adaptiveBarPresentationPolicy, to: self)

        // English: Prime the visible root item because a presented navigation stack may not emit willShow after binding.
        // Español: Prepara el elemento visible porque una pila presentada puede no emitir willShow después de enlazarse.
        // 中文：预先配置当前可见页面，因为 modal 导航栈绑定 delegate 后可能不会再次触发 willShow。
        if let baseViewController = visibleViewController as? PTBaseViewController,
           baseViewController.allowControlNavBar() {
            baseViewController.prepareDefaultNavigationBarItem()
            PTNavigationBarManager.shared.restoreIfNeeded(for: baseViewController)
        }
    }
    
    open override func viewDidLoad() {
        super.viewDidLoad()        
        pushStatusBars(for: viewControllers)
        PTNavigationBarManager.shared.bind(to: self)
        _ = PTNavigationBarManager.shared.reconcileNavigationBar(in: self, reason: .initialInstall)
        PTAdaptiveSystemBarBridge.apply(policy: adaptiveBarPresentationPolicy, to: self)
        // English: Keep the navigation-controller backing transparent; the child controller owns the content surface.
        // Español: Mantiene transparente el fondo del controlador de navegación; el controlador hijo posee la superficie de contenido.
        // 中文：保持导航控制器底层背景透明，由子控制器负责内容背景。
        view.backgroundColor = .clear
        
        registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (self: Self, _: UITraitCollection) in
            let style = self.traitCollection.userInterfaceStyle
            StatusBarManager.shared.style = style == .dark ? .lightContent : .darkContent
            self.baseTraitCollectionDidChange(style: style)
            self.setNeedsStatusBarAppearanceUpdate()
        }

        if #available(iOS 27.1, *) {
            registerForTraitChanges(UITraitCollection.systemTraitsAffectingVerticalBarEdge) { (self: Self, previousTraitCollection: UITraitCollection) in
                guard previousTraitCollection.verticalBarEdge != self.traitCollection.verticalBarEdge else { return }
                _ = PTNavigationBarManager.shared.reconcileNavigationBar(in: self, reason: .traitChange)
                PTAdaptiveSystemBarBridge.apply(policy: self.adaptiveBarPresentationPolicy, to: self)
            }
        }
    }

    // English: Re-evaluate bar ownership after a scene resize or vertical-bar trait change.
    // Español: Reevalúa el propietario de la barra después de redimensionar la escena o cambiar el trait vertical.
    // 中文：场景尺寸或垂直 Bar trait 变化后重新判断 Bar 的唯一拥有者。
    open override func viewSafeAreaInsetsDidChange() {
        super.viewSafeAreaInsetsDidChange()
        guard isViewLoaded else { return }
        _ = PTNavigationBarManager.shared.reconcileNavigationBar(in: self, reason: .safeArea)
        PTAdaptiveSystemBarBridge.apply(policy: adaptiveBarPresentationPolicy, to: self)
    }

    // English: Let the manager refresh measured navigation geometry after UIKit lays out the bar.
    // Español: Permite que el gestor actualice la geometría medida después del layout de UIKit.
    // 中文：UIKit 完成导航栏布局后，由 Manager 刷新实测几何。
    open override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        PTNavigationBarManager.shared.reconcileNavigationBar(in: self, reason: .viewDidLayout)
    }

    // English: Treat a size transition as a supplementary reconciliation signal; the measured scene geometry remains authoritative.
    // Español: Trata el cambio de tamaño como una señal suplementaria; la geometría medida de la escena sigue siendo la autoridad.
    // 中文：将尺寸转场作为补充收敛信号，最终仍以当前 Scene 的实测几何为准。
    open override func viewWillTransition(to size: CGSize,
                                          with coordinator: UIViewControllerTransitionCoordinator) {
        super.viewWillTransition(to: size, with: coordinator)
        _ = PTNavigationBarManager.shared.reconcileNavigationBar(in: self, reason: .sceneResize)
        coordinator.animate(alongsideTransition: nil) { [weak self] _ in
            guard let self else { return }
            _ = PTNavigationBarManager.shared.reconcileNavigationBar(in: self, reason: .sceneResize)
        }
    }

    open func baseTraitCollectionDidChange(style:UIUserInterfaceStyle) { }
    
    open override func setViewControllers(_ viewControllers: [UIViewController], animated: Bool) {
        clearSubStatusBars(isUpdate: false)
        pushStatusBars(for: viewControllers)
        super.setViewControllers(viewControllers, animated: animated)
    }
    
    @objc open func navigationControllerSupportedInterfaceOrientations(_ navigationController: UINavigationController) -> UIInterfaceOrientationMask {
        navigationController.visibleViewController?.supportedInterfaceOrientations ?? .portrait
    }
    
    /// 修改导航栏返回按钮
    open override func pushViewController(_ viewController: UIViewController, animated: Bool) {
        topViewController?.addSubStatusBar(for: viewController)
        super.pushViewController(viewController, animated: animated)
        PTFeedbackCenter.shared.emit(.navigation)
    }
    
    open override func present(_ viewControllerToPresent: UIViewController, animated flag: Bool, completion: (() -> Void)? = nil) {
        
        // iOS13 默认 UIModalPresentationAutomatic 模式，所以要判断处理一下
        // 当 modalPresentationStyle == .automatic , 才需要处理.
        // 如果不加这个判断,可能会导致 present 出来是一个黑色背景的界面. 比如, 做背景半透明的弹窗的时候.
        if viewControllerToPresent.modalPresentationStyle == .automatic {
            viewControllerToPresent.modalPresentationStyle = .fullScreen
        }
        super.present(viewControllerToPresent, animated: flag, completion: completion)
    }
    
    @objc public func back() {
        if viewControllers.count > 1 {
            PTFeedbackCenter.shared.emit(.navigation)
            popViewController(animated: true)
        } else if self.presentingViewController != nil {
            PTFeedbackCenter.shared.emit(.navigation)
            self.dismiss(animated: true, completion: nil)
        }
    }
    
    open override var childForStatusBarStyle: UIViewController? {
        /**
         自定义UINavigationController，需要重写childForStatusBarStyle。
         否则preferredStatusBarStyle不执行。
         */
        visibleViewController
    }
    
    open override var childForStatusBarHidden: UIViewController? {
        visibleViewController
    }
    
}

extension PTBaseNavControl {
    
    open override var prefersStatusBarHidden: Bool {
        StatusBarManager.shared.isHidden
    }
    
    open override var preferredStatusBarStyle: UIStatusBarStyle {
        StatusBarManager.shared.style
    }
    
    open override var preferredStatusBarUpdateAnimation: UIStatusBarAnimation {
        StatusBarManager.shared.animation
    }
    
    // English: Apply the shared navigation-bar appearance used by Core base controllers.
    // Español: Aplica la apariencia compartida de la barra de navegación usada por los controladores base de Core.
    // 中文：应用 Core 基类控制器共用的导航栏外观。
    public class func globalNavControl(nav:UINavigationController,
                                      textColor:UIColor? = nil,
                                      navColor:UIColor = .clear) {
        let colors:UIColor = navColor
        let textColors:UIColor = textColor ?? PTAppBaseConfig.share.navTitleTextColor
        
        //修改导航栏文字颜色字号
        let attrs = [NSAttributedString.Key.foregroundColor: textColors,
                     NSAttributedString.Key.font: PTUIAccessibility.scaledFont(PTAppBaseConfig.share.navTitleFont)]
        
        let images = UIColor.clear.createImageWithColor()
        let navigationBarAppearance = UINavigationBarAppearance()
        navigationBarAppearance.configureWithTransparentBackground()
        navigationBarAppearance.backgroundEffect = nil
        navigationBarAppearance.backgroundColor = colors
        navigationBarAppearance.titleTextAttributes = attrs as [NSAttributedString.Key : Any]
        // English: Keep UIKit large-title text styling aligned with the custom navigation container.
        // Español: Mantiene el estilo del título grande de UIKit alineado con el contenedor de navegación personalizado.
        // 中文：让 UIKit 原生大标题文字样式与自定义导航容器保持一致。
        navigationBarAppearance.largeTitleTextAttributes = [
            .foregroundColor: textColors,
            .font: PTUIAccessibility.scaledFont(PTAppBaseConfig.share.navLargeTitleFont)
        ]
        navigationBarAppearance.shadowImage = images
        navigationBarAppearance.setBackIndicatorImage(colors.createImageWithColor(), transitionMaskImage: colors.createImageWithColor())
        nav.navigationBar.scrollEdgeAppearance = navigationBarAppearance
        nav.navigationBar.standardAppearance = navigationBarAppearance
        nav.navigationBar.compactScrollEdgeAppearance = navigationBarAppearance
        nav.navigationBar.compactAppearance = navigationBarAppearance
        // English: Keep the legacy UIKit properties aligned with the transparent appearance.
        // Español: Mantiene las propiedades UIKit heredadas alineadas con la apariencia transparente.
        // 中文：让 UIKit 旧式属性与透明外观保持一致。
        nav.navigationBar.backgroundColor = colors
        nav.navigationBar.barTintColor = colors
        nav.navigationBar.isTranslucent = true
        nav.navigationBar.tintColor = textColors
        nav.topViewController?.navigationItem.leftBarButtonItem?.tintColor = textColors

        let toolBarAppearance = UIToolbarAppearance()
        toolBarAppearance.backgroundColor = colors
        nav.toolbar.scrollEdgeAppearance = toolBarAppearance
        nav.toolbar.standardAppearance = toolBarAppearance
        nav.toolbar.compactScrollEdgeAppearance = toolBarAppearance
        nav.toolbar.isTranslucent = false
    }

    @available(*, deprecated, renamed: "globalNavControl(nav:textColor:navColor:)", message: "Use globalNavControl(nav:textColor:navColor:) instead")
    public class func GobalNavControl(nav:UINavigationController,
                                      textColor:UIColor? = nil,
                                      navColor:UIColor = .clear) {
        globalNavControl(nav: nav, textColor: textColor, navColor: navColor)
    }
}
