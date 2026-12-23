//
//  UIViewController+PTEX.swift
//  PooTools_Example
//
//  Created by Macmini on 2022/6/14.
//  Copyright © 2022 crazypoo. All rights reserved.
//

import UIKit
import SnapKit
import AVKit
import Photos
import Dispatch

@objc public enum PTSheetPresentType:Int {
    case large
    case medium
    case custom
}

// MARK: - 状态栏扩展
public extension UIViewController {
    
    /**
     Indicate if controller is loaded and presented.
     */
    var isVisible: Bool {
        isViewLoaded && view.window != nil
    }
    
    var systemSafeAreaInsets: UIEdgeInsets {
        UIEdgeInsets(top: view.safeAreaInsets.top - additionalSafeAreaInsets.top,
                     left: view.safeAreaInsets.left - additionalSafeAreaInsets.left,
                     bottom: view.safeAreaInsets.bottom - additionalSafeAreaInsets.bottom,
                     right: view.safeAreaInsets.right - additionalSafeAreaInsets.right)
    }
    
    func addChildWithView(_ childController: UIViewController, to containerView: UIView) {
        childController.willMove(toParent: self)
        addChild(childController)
        switch childController {
        case let collectionController as UICollectionViewController:
            containerView.addSubview(collectionController.collectionView)
        case let tableController as UITableViewController:
            containerView.addSubview(tableController.tableView)
        default:
            containerView.addSubview(childController.view)
        }
        childController.didMove(toParent: self)
    }
    
    //MARK: 控制器的状态栏唯一键
    /// 控制器的状态栏唯一键
    var statusBarKey: String {
        "\(self)"
    }
    
    //MARK: 设置该控制器的状态栏状态
    /// 设置该控制器的状态栏状态
    func setStatusBar(isHidden: Bool? = nil,
                      style: UIStatusBarStyle? = nil,
                      animation: UIStatusBarAnimation? = nil) {
        StatusBarManager.shared.setState(for: statusBarKey, isHidden: isHidden, style: style, animation: animation)
    }
    
    //MARK: 添加一个子状态
    /// 添加一个子状态
    func addSubStatusBar(for viewController: UIViewController) {
        let superKey = statusBarKey
        let subKey = viewController.statusBarKey
        StatusBarManager.shared.addSubState(with: subKey, root: superKey)
    }
    
    //MARK: 批量添加子状态,树横向生长
    /// 批量添加子状态,树横向生长
    func addSubStatusBars(for viewControllers: [UIViewController]) {
        viewControllers.forEach { (vc) in
            addSubStatusBar(for: vc)
        }
    }
    
    //MARK: 从整个状态树上删除当前状态
    /// 从整个状态树上删除当前状态
    func removeFromSuperStatusBar() {
        let key = statusBarKey
        StatusBarManager.shared.removeState(with: key)
    }
    
    //MARK: 设置当前状态下的所有子状态
    /// 设置当前状态下的所有子状态
    func setSubStatusBars(for viewControllers: [UIViewController]?) {
        clearSubStatusBars()
        if let vcs = viewControllers {
            addSubStatusBars(for: vcs)
        }
    }
    
    //MARK: 通过类似压栈的形式,压入一组状态,树纵向生长
    /// 通过类似压栈的形式,压入一组状态,树纵向生长
    func pushStatusBars(for viewControllers: [UIViewController]) {
        var lastVC: UIViewController? = self
        viewControllers.forEach { (vc) in
            if let superController = lastVC {
                superController.addSubStatusBar(for: vc)
                lastVC = vc
            }
        }
    }
    
    //MARK: 切换多个子状态的某个子状态
    /// 切换多个子状态的某个子状态
    func showStatusBar(for viewController: UIViewController?) {
        guard let vc = viewController else { return }
        let superKey = statusBarKey
        let subKey = vc.statusBarKey
        StatusBarManager.shared.showState(for: subKey, root: superKey)
    }
    
    //MARK: 清楚所有子状态
    /// 清楚所有子状态
    func clearSubStatusBars(isUpdate: Bool = true) {
        StatusBarManager.shared.clearSubStates(with: statusBarKey, isUpdate: isUpdate)
    }
    
    //MARK: 檢查當前的ViewController是Push還是Pop
    ///檢查當前的ViewController是Push還是Pop
    func checkVCIsPresenting() -> Bool {
        guard let viewControllers = navigationController?.viewControllers else { return true }
        return viewControllers.count <= 1
    }
    
    //MARK: ViewController退出
    ///ViewController退出
    func viewDismiss(dismissBolck:PTActionTask? = nil) {
        if let presentingVC = self.presentingViewController {
            dismiss(animated: true) {
                PTNavigationBarManager.shared.restoreIfNeeded(for: presentingVC)
                dismissBolck?()
            }
        } else {
            navigationController?.popViewController(animated: true)
            dismissBolck?()
        }
    }
    
    //MARK: Pop to ViewController
    ///Pop to ViewController
    func popToViewController(vcType:AnyClass) -> Bool {
        guard let childrens = navigationController?.children else { return false }
        for thisVC in childrens {
            if thisVC.isKind(of: vcType) {
                navigationController?.popToViewController(thisVC, animated: true)
                return true
            }
        }
        return false
    }
    
    //MARK: Popover
    ///Popover
    private func pt_presentPopover(_ popoverVC: UIViewController,
                                   size: CGSize,
                                   sender: UIView,
                                   arrowDirections: UIPopoverArrowDirection,
                                   backgroundColor: UIColor? = nil) {
        guard sender.window != nil else { return }
        popoverVC.preferredContentSize = size
        popoverVC.modalPresentationStyle = .popover
        let presentationController = popoverVC.popoverPresentationController
        presentationController?.sourceView = sender
        presentationController?.sourceRect = sender.bounds
        presentationController?.permittedArrowDirections = arrowDirections
        presentationController?.delegate = self
        presentationController?.backgroundColor = backgroundColor
        (navigationController ?? self).present(popoverVC, animated: true)
    }

    @objc func popover(popoverVC:UIViewController,
                       popoverSize:CGSize,
                       sender:UIView,
                       arrowDirections:UIPopoverArrowDirection) {
        pt_presentPopover(popoverVC,
                          size: popoverSize,
                          sender: sender,
                          arrowDirections: arrowDirections)
    }
    
    @objc func listPopover(popoverConfig:PTPopoverConfig? = nil,
                           items:[PTPopoverItem],
                           popoverWidth:CGFloat,
                           sender:UIView,
                           arrowDirections:UIPopoverArrowDirection,
                           selectedHandler:@escaping PTPopoverHandler) {
        let config = popoverConfig ?? PTPopoverConfig()
        let popoverVC = PTPopoverMenuContent(config:config,viewModel: items)
        popoverVC.didSelectedHandler = selectedHandler
        let popoverSize = CGSize(width: popoverWidth, height: CGFloat(items.count) * config.rowHeight)
        pt_presentPopover(popoverVC,
                          size: popoverSize,
                          sender: sender,
                          arrowDirections: arrowDirections,
                          backgroundColor: config.backgroundColor)
    }
    
    /* .restricted     ---> 受限制，系统原因，无法访问
     * .notDetermined  ---> 系统还未知是否访问，第一次开启时
     * .authorized     ---> 允许、已授权
     * .denied         ---> 受限制，系统原因，无法访问
     */
    
    //MARK: 定位权限
    /// 定位权限
    func locationAuthorize() {
        Task { @MainActor in
            UIAlertController.base_alertVC(title:String.LocationAuthorizationFail,msg: String.authorizationSet(type: PTPermission.Kind.location(access: .whenInUse)),okBtns: ["PT Setting".localized()],cancelBtn: "PT Button cancel".localized(),moreBtn: { index, title in
                PTOpenSystemFunction.openSystemFunction(config:  PTOpenSystemConfig())
            })
        }
    }
    
    //MARK: 相机、麦克风权限
    /// 相机、麦克风权限
    func avCaptureDeviceAuthorize(avMediaType: AVMediaType) -> Bool {
        let status = AVCaptureDevice.authorizationStatus(for: avMediaType)
        switch status {
        case .authorized:
            return true
        case .notDetermined:
            // 请求授权
            AVCaptureDevice.requestAccess(for: avMediaType) { (granted) in
                if granted {
                    Task { @MainActor in
                        _ = self.avCaptureDeviceAuthorize(avMediaType: avMediaType)
                    }
                }
            }
            return false
        default:
            var title: String = ""
            var msg: String = ""
            switch avMediaType {
            case .video:
                title = String.CameraAuthorizationFail
                msg = String.authorizationSet(type: PTPermission.Kind.camera)
            case .audio:
                title = String.MicAuthorizationFail
                msg = String.authorizationSet(type: PTPermission.Kind.microphone)
            default:
                break
            }
            Task { @MainActor in
                UIAlertController.base_alertVC(title:title,msg: msg,okBtns: ["PT Setting".localized()],cancelBtn: "PT Button cancel".localized(),moreBtn: { index, title in
                    PTOpenSystemFunction.openSystemFunction(config:  PTOpenSystemConfig())
                })
            }
            return false
        }
    }
    
    //MARK: 相册权限
    /// 相册权限
    func photoAuthorize() -> Bool {
        
        switch PTPermission.photoLibrary.status {
        case .authorized:
            return true
        case .notDetermined:
            PTPermission.photoLibrary.request {
                Task { @MainActor in
                    _ = self.photoAuthorize()
                }
            }
            return false
        default:
            Task { @MainActor in
                UIAlertController.base_alertVC(title:String.PhotoAuthorizationFail,msg: String.authorizationSet(type: PTPermission.Kind.photoLibrary),okBtns: ["PT Setting".localized()],cancelBtn: "PT Button cancel".localized(),moreBtn: { index,title in
                    PTOpenSystemFunction.openSystemFunction(config:  PTOpenSystemConfig())
                })
            }
            return false
        }
    }
    
    //MARK: 弹出框
    /// - Parameters:
    ///   - title: 标题
    ///   - titleFont: 标题字号
    ///   - titleColor: 字体颜色
    ///   - subTitle: 子标题
    ///   - subTitleFont: 子标题字号
    ///   - subTitleColor: 子标题颜色
    ///   - duration: 点击回调
    ///   - bannerBackgroundColor: 背景颜色
    ///   - notifiTap: 点击回调
    ///   - notifiDismiss:
    // English: Present a lightweight notification using the configured banner or alert adapter.
    // Español: Presenta una notificación ligera mediante el adaptador de banner o alerta configurado.
    // 中文：使用当前配置的通知条或弹窗适配器展示轻量提示。
    @objc class func drop(title:String = "",
                                titleFont:UIFont = UIFont.appfont(size: 16),
                                titleColor:UIColor = .black,
                                subTitle:String = "",
                                subTitleFont:UIFont = UIFont.appfont(size: 16),
                                subTitleColor:UIColor = .black,
                                duration:CGFloat = 1.5,
                                bannerBackgroundColor:UIColor = .white,
                                notifiTap:PTActionTask? = nil,
                                notifiDismiss:PTActionTask? = nil) {
#if POOTOOLS_BANNER
        // English: Route the legacy notification API through the native Banner implementation when it is linked.
        // Español: Dirige la API de notificación heredada a la implementación nativa de Banner cuando está enlazada.
        // 中文：当 Banner 模块被链接时，将旧通知 API 转发到原生 Banner 实现。
        let content = PTBannerContent(
            title: title.isEmpty ? nil : .attributed(NSAttributedString(string: title, attributes: [
                .font: titleFont,
                .foregroundColor: titleColor
            ])),
            subtitle: subTitle.isEmpty ? nil : .attributed(NSAttributedString(string: subTitle, attributes: [
                .font: subTitleFont,
                .foregroundColor: subTitleColor
            ]))
        )
        var configuration = PooToolsBannerConfiguration()
        configuration.duration = duration > 0 ? .seconds(TimeInterval(duration)) : .persistent
        configuration.backgroundColor = bannerBackgroundColor
        configuration.allowsTapToDismiss = true

        let tap = notifiTap
        let dismiss = notifiDismiss
        let banner = PTBanner(content: content,
                               style: .neutral,
                               configuration: configuration,
                               onTap: {
                                   tap?()
                               })
        let handle = PTBannerCenter.shared.show(banner,
                                                 context: .automatic,
                                                 enqueuePosition: .front)
        Task { @MainActor in
            _ = await handle.result()
            dismiss?()
        }
#else
        let titleStr = title
        let subTitleStr = subTitle
        UIAlertController.base_alertVC(title: titleStr,titleColor: titleColor,titleFont: titleFont,msg: subTitleStr,msgColor: subTitleColor,msgFont: subTitleFont,cancelBtn: "PT Button comfirm".localized()) {
            notifiTap?()
            notifiDismiss?()
        }
#endif
    }

    // English: Keep the historical misspelling as a source-compatible forwarding adapter.
    // Español: Mantiene la grafía histórica como adaptador de reenvío compatible con el código existente.
    // 中文：保留历史拼写，并将其作为兼容现有代码的转发适配器。
    @available(*, deprecated, renamed: "drop(title:titleFont:titleColor:subTitle:subTitleFont:subTitleColor:duration:bannerBackgroundColor:notifiTap:notifiDismiss:)", message: "Use drop(...) instead")
    @objc class func gobal_drop(title:String = "",
                                titleFont:UIFont = UIFont.appfont(size: 16),
                                titleColor:UIColor = .black,
                                subTitle:String = "",
                                subTitleFont:UIFont = UIFont.appfont(size: 16),
                                subTitleColor:UIColor = .black,
                                duration:CGFloat = 1.5,
                                bannerBackgroundColor:UIColor = .white,
                                notifiTap:PTActionTask? = nil,
                                notifiDismiss:PTActionTask? = nil) {
        drop(title: title,
             titleFont: titleFont,
             titleColor: titleColor,
             subTitle: subTitle,
             subTitleFont: subTitleFont,
             subTitleColor: subTitleColor,
             duration: duration,
             bannerBackgroundColor: bannerBackgroundColor,
             notifiTap: notifiTap,
             notifiDismiss: notifiDismiss)
    }
    
    @available(iOS 13, tvOS 13, *)
    @available(iOSApplicationExtension, unavailable)
    @available(tvOSApplicationExtension, unavailable)
    func destruct(scene name: String) {
        guard let session = view.window?.windowScene?.session else {
            dismissAnimated()
            return
        }
        if session.configuration.name == name {
            UIApplication.shared.requestSceneSessionDestruction(session, options: nil)
        } else {
            dismissAnimated()
        }
    }
    
    @objc func dismissAnimated(finish:PTActionTask? = nil) {
        if let presentingVC = self.presentingViewController {
            dismiss(animated: true, completion: {
                PTNavigationBarManager.shared.restoreIfNeeded(for: presentingVC)
                finish?()
            })
        }
    }
    
#if os(iOS)
    var closeBarButtonItem: UIBarButtonItem {
        return UIBarButtonItem(systemItem: .close, primaryAction: .init(handler: { [weak self] (action) in
            self?.dismissAnimated()
        }), menu: nil)
    }
    
    @available(iOSApplicationExtension, unavailable)
    func closeBarButtonItem(sceneName: String? = nil) -> UIBarButtonItem {
        UIBarButtonItem(systemItem: .close, primaryAction: .init(handler: { [weak self] (action) in
            guard let self = self else {
                return
            }
            if let name = sceneName {
                self.destruct(scene: name)
            } else {
                self.dismissAnimated()
            }
        }), menu: nil)
    }
#endif
    
    //MARK: 增加了当点击需要隐藏键盘时观察的手势。应该添加下面的使用视图，如文本字段。
    func dismissKeyboardWhenTappedAround() {
        let tap = UITapGestureRecognizer(target: self, action: #selector(UIViewController.dismissKeyboardTappedAround(_:)))
        tap.cancelsTouchesInView = false
        view.addGestureRecognizer(tap)
    }
    
    @objc func dismissKeyboardTappedAround(_ gestureRecognizer: UIPanGestureRecognizer) {
        dismissKeyboard()
    }
    
    func dismissKeyboard() {
        view.endEditing(true)
    }
    
    func pt_present(_ vc:UIViewController,animated:Bool = true,completion:PTActionTask? = nil) {
        present(vc, animated: animated, completion:completion)
    }
    
    @available(iOS 15.0,*)
    func restApiSheetPresent(modalViewController:UIViewController,type:PTSheetPresentType,@PTClampedPropertyWrapper(range:0.2...1) scale:CGFloat,completion:PTActionTask? = nil) {
        if let sheet = modalViewController.sheetPresentationController {
            // 支持的自定义显示大小
            switch type {
            case .large:
                sheet.detents = [.large()]
                sheet.prefersGrabberVisible = true
            case .medium:
                sheet.detents = [.medium()]
                sheet.prefersGrabberVisible = true
            case .custom:
                let small = UISheetPresentationController.Detent.Identifier("small")
                sheet.detents = [
                    .custom(identifier: small) { context in
                        scale * context.maximumDetentValue
                    }
                ]
                sheet.largestUndimmedDetentIdentifier = small
                sheet.prefersGrabberVisible = true

            }
        }
        present(modalViewController, animated: true,completion: completion)
    }
    
    @MainActor
    class func currentPresentToSheet(vc:UIViewController,overlayColor:UIColor = UIColor(white: 0, alpha: 0.25), sizes: [PTSheetSize] = [.intrinsic], options: PTSheetOptions? = nil,completion:PTActionTask? = nil,dismissPanGes:Bool = true) {
        let sheet = PTSheetViewController(controller: vc,sizes:sizes,options: options,dismissPanGes: dismissPanGes)
        sheet.overlayColor = overlayColor
        guard let presenter = PTUtils.getCurrentVC(),
              presenter.isBeingDismissed == false,
              presenter.presentedViewController == nil else {
            return
        }
        presenter.present(sheet, animated: true, completion: completion)
    }
    
}

extension UIViewController {
    
    public static let swizzlePresentOnce: Void = {
        Swizzle(UIViewController.self) {
            #selector(present(_:animated:completion:)) <-> #selector(pt_swizzled_present(_:animated:completion:))
        }
    }()
    
    @objc func pt_swizzled_present(_ vc: UIViewController,
                                  animated: Bool,
                                  completion: PTActionTask?) {
        
        PTUIKitRuntimeHooks.presentationWillBegin?()
        
        // ⚠️ 注意：这里其实调用的是原始 present
        pt_swizzled_present(vc, animated: animated) {
            completion?()
            Task { @MainActor in
                PTUIKitRuntimeHooks.presentationDidComplete?()
            }
        }

    }
}

#if swift(>=5.9)
extension UIViewController:@retroactive UIPopoverPresentationControllerDelegate {
    public func adaptivePresentationStyle(for controller: UIPresentationController) -> UIModalPresentationStyle {
        .none
    }
}
#else
extension UIViewController: UIPopoverPresentationControllerDelegate {
    public func adaptivePresentationStyle(for controller: UIPresentationController) -> UIModalPresentationStyle {
        .none
    }
}
#endif

extension UIViewController {
    public func popoverPresentationController(_ popoverPresentationController: UIPopoverPresentationController, willRepositionPopoverTo rect: UnsafeMutablePointer<CGRect>, in view: AutoreleasingUnsafeMutablePointer<UIView>) {
        if let vc = popoverPresentationController.presentedViewController as? PTPopoverMenuContent {
            vc.arrowDirections = popoverPresentationController.arrowDirection
        }
    }
}

@available(iOS 18.0, *)
extension UIViewController {
    public class func newPresentStyleWithoutZoom(current:UIViewController,target:UIViewController,type:UIViewController.Transition = .partialCurl,animated:Bool = true,completion:PTActionTask? = nil) {
        switch type {
        case .partialCurl:
            target.modalPresentationStyle = .fullScreen
            target.preferredTransition = type
        case .crossDissolve:
            target.preferredTransition = type
        case .flipHorizontal:
            target.preferredTransition = type
        case .coverVertical:
            target.preferredTransition = type
        default:
            break
        }
        current.present(target, animated: animated, completion: completion)
    }
    
    public class func newZoomPresentStyle(current:UIViewController,target:UIViewController,source:UIView,animated:Bool = true,completion:PTActionTask? = nil) {
        
        target.preferredTransition = .zoom(sourceViewProvider: { context in
            // English: A transition callback must always return a view; use the supplied source when runtime metadata changes.
            // Español: El callback de transición siempre debe devolver una vista; usa la fuente si cambia el metadato en tiempo de ejecución.
            // 中文：转场回调必须始终返回视图；运行时类型元数据变化时回退到传入的源视图。
            guard let targetClass = NSClassFromString(target.className),
                  context.zoomedViewController.isKind(of: targetClass) else { return source }
            return source
        })
        current.present(target, animated: animated, completion: completion)
    }
}
