//
//  PTTestTabbarViewController.swift
//  PooTools_Example
//
//  Created by 邓杰豪 on 20/1/2026.
//  Copyright © 2026 crazypoo. All rights reserved.
//

import UIKit
#if SWIFT_PACKAGE
import PToolsSymbols
#endif
import ptools
import PooTools
import PooToolsRouter

class PTTestTabbarViewController: PTBaseTabBarViewController {
    #if DEBUG
    private var lastAdaptiveDebugSummary = ""
    #endif
    
    override var supportedInterfaceOrientations: UIInterfaceOrientationMask {
        // 🌟 深度 Debug：打印具体类型
        if let selected = self.selectedViewController {
            PTNSLogConsole("【DEBUG】TabBarController 发现选中的 VC 类型是: \(type(of: selected))")
            let mask = selected.supportedInterfaceOrientations
            PTNSLogConsole("【DEBUG】TabBarController 成功读取到的子VC权限: \(mask.rawValue)")
            return mask
        } else {
            PTNSLogConsole("【DEBUG】TabBarController 报错：selectedViewController 是 nil！")
            return .portrait
        }
    }
    
    override var shouldAutorotate: Bool {
        return true
    }
    
    override func viewDidLoad() {
        super.viewDidLoad()
        
        let vc = PTFuncNameViewController()
        let mainNav = PTBaseNavControl(rootViewController: vc)
                
        let home = PTTabBarItemConfig(title: "", content: PTTabBarImageContent(normal: "https://assets8.lottiefiles.com/packages/lf20_hp09atmh.json", selected: UIImage(named: "DemoImage")!),viewController: mainNav)
        
        let yoVC = PTTabBarTestOneViewController()
        let yoNav = PTBaseNavControl(rootViewController: yoVC)
        let yo = PTTabBarItemConfig(title: "11111111", content: PTTabBarImageContent(normal: "https://assets8.lottiefiles.com/packages/lf20_hp09atmh.json", selected: "https://assets8.lottiefiles.com/packages/lf20_hp09atmh.json"), viewController: yoNav)

        let yoVC1 = PTTabBarTestOneViewController()
        let yoNav1 = PTBaseNavControl(rootViewController: yoVC1)
        let yo1 = PTTabBarItemConfig(title: "2222", content: PTTabBarImageContent(normal: "https://assets8.lottiefiles.com/packages/lf20_hp09atmh.json", selected: "https://assets8.lottiefiles.com/packages/lf20_hp09atmh.json"), viewController: yoNav1)

        // G0 device probe: seven real business controllers plus the existing center action.
        // Keep the original three items and their login/accessory behavior.
        let additionalTabs: [(title: String, symbol: String)] = [
            ("收藏", "heart"),
            ("订单", "list.bullet.rectangle"),
            ("消息", "envelope"),
            ("设置", "gearshape")
        ]
        let probes = additionalTabs.enumerated().map { offset, entry in
            let index = offset + 3
            let root = PTTabBarOverflowProbeViewController(realIndex: index, tabTitle: entry.title)
            let navigation = PTBaseNavControl(rootViewController: root)
            navigation.tabBarItem.title = entry.title
            let icon = UIImage(systemName: entry.symbol) ?? UIImage()
            return PTTabBarItemConfig(identifier: "demo-tab-\(index)",
                                      title: entry.title,
                                      content: PTTabBarImageContent(normal: icon),
                                      viewController: navigation)
        }
        let itemsss = [home, yo, yo1] + probes
        configure(items: itemsss)

        ptCustomBar.willSelectIndex = { index in
            PTNSLogConsole("\(index)")
        }
        ptCustomBar.shouldSelectIndex = { index in
            if index == 1,!PTTestGlobalFunction.shared.isLogin {
                // 🌟 启动 Task，利用我们完美的路由去触发登录流程
                Task {
                    // 触发登录页（自带 NavigationController 且 Modal 出来）
                    // 享受底层 LoginInterceptor 的全套保护机制
                    let _ = try? await PTTypedBuilder<PTTestLoginViewController>(path: "ptools://login")
                        .jumpType(.modal, wrapInNav: true, presentationStyle: .fullScreen, transitionStyle: .coverVertical)
                        .navigation()
                }
                return false
            }
            PTNSLogConsole("should\(index)")
            return true
        }
        ptCustomBar.didTapCenter = {
            PTNSLogConsole("123123123123123123123123")
        }
        ptCustomBar.didSelectIndex = { [weak self] index in
            guard let self, itemsss.indices.contains(index) else { return }
            self.selectedIndex = index
            self.selectedViewController = itemsss[index].viewController
            #if DEBUG
            let expected = itemsss[index].viewController
            let matches = self.selectedViewController === expected
            let usesMore = self.selectedViewController === self.moreNavigationController
            PTNSLogConsole("[TabBarProbe] requested=\(index) actual=\(self.selectedIndex) identityMatches=\(matches) usesMore=\(usesMore)")
            #endif
        }

        
        ptCustomBar.didDoubleTapIndex = { index in
            PTNSLogConsole("222222222")
        }
        ptCustomBar.select(0)
    }

    #if DEBUG
    // English: Log local scene geometry only when the adaptive-bar layout changes.
    // Español: Registra la geometría local de la escena solo cuando cambia el layout adaptativo.
    // 中文：仅在自适应 Bar 布局变化时记录当前场景的本地几何信息。
    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        guard let geometry = adaptiveBarGeometry,
              let window = viewIfLoaded?.window else { return }

        let windowSceneID = window.windowScene?.session.persistentIdentifier ?? "nil"
        let summary = "scene=\(windowSceneID) bounds=\(view.bounds.integral) safe=\(view.safeAreaInsets) "
            + "tabBar=\(tabBar.frame.integral) customBar=\(ptCustomBar.frame.integral) "
            + geometry.debugSummary
        guard summary != lastAdaptiveDebugSummary else { return }
        lastAdaptiveDebugSummary = summary
        PTNSLogConsole("[PTAdaptiveBar][DEBUG] \(summary)")
    }
    #endif
        
    // MARK: 设置UITab
    @available(iOS 18.0, *)
    func configTab(_ viewController:UIViewController,
                   title:String,
                   normalTitleColor:DynamicColor = .black,
                   selectedTitleColor:DynamicColor = .systemBlue,
                   imageName:UIImage,
                   selectedImage:UIImage,
                   identifier:String,
                   badgeValue:String? = nil) -> UITab {
        let tab = UITab(title: title, image:imageName, identifier: identifier) { tab in
            tab.badgeValue = badgeValue
            tab.userInfo = identifier
            let vc = self.configViewController(viewController: viewController, title: title)
            // 设置图片
            vc.tabBarItem.image = imageName.withRenderingMode(.alwaysOriginal)
            vc.tabBarItem.selectedImage = selectedImage.withRenderingMode(.alwaysOriginal)

            return vc
        }
        return tab
    }
    
    override func configure(items: [PTTabBarItemConfig]) {
        // Explicitly exercise the new horizontal overflow renderer on device.
        adaptiveBarPresentationPolicy = .legacyClassic
        var configuration = PTTabBarDynamicConfiguration()
        configuration.overflowPolicy = .automatic
        configuration.overflowPresentation = .morphingGlass
        configuration.actionPlacement = .trailing
        ptCustomBar.dynamicConfiguration = configuration
        // Example: change the arrow independently of overflow capacity.
        ptCustomBar.overflowIndicatorAppearance.offsetX = -2
        ptCustomBar.overflowIndicatorAppearance.offsetY = 2
        super.configure(items: items)
        let aaaaaa = PTTabBarImageContent(normal: "https://assets8.lottiefiles.com/packages/lf20_hp09atmh.json")//PTTabBarBigImageContent(normal: UIImage(named: "image_aircondition_gray")!)//PTTabBarBigLottieContent(normal: "camera")
        ptCustomBar.setup(configs: items,layoutStyle: .centerRaised,centerContent: aaaaaa)
        ptCustomBar.badge(index: 0,badgeValue: "10",badgeCanDrag: true)
        ptCustomBar.badge(index: 1,badgeValue: "10",badgeStyle: .redDot)
        if items.indices.contains(4) {
            ptCustomBar.badge(index: 4, badgeValue: 8)
        }
        if items.indices.contains(6) {
            ptCustomBar.badge(index: 6, badgeValue: 12)
        }
        self.centerRaisedSet = false // The independent action is trailing, not raised.
    }
}

// Existing Example source membership: no new project file registration required.
// A distinct root and detail per real tab make navigation-stack regressions visible.
private final class PTTabBarOverflowProbeViewController: PTBaseViewController {
    private let realIndex: Int
    private let tabTitle: String
    private let depth: Int

    init(realIndex: Int, tabTitle: String, depth: Int = 0) {
        self.realIndex = realIndex
        self.tabTitle = tabTitle
        self.depth = depth
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { nil }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        pt_Title = "\(tabTitle) · \(realIndex + 1)"

        let label = UILabel()
        label.text = "Tab \(realIndex + 1) · \(tabTitle)\n真实索引：\(realIndex)\n导航深度：\(depth)"
        label.numberOfLines = 0
        label.textAlignment = .center
        label.font = .preferredFont(forTextStyle: .title2)
        label.adjustsFontForContentSizeCategory = true

        let push = UIButton(type: .system)
        push.setTitle("Push 下一层", for: .normal)
        push.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            let detail = PTTabBarOverflowProbeViewController(realIndex: self.realIndex,
                                                            tabTitle: self.tabTitle,
                                                            depth: self.depth + 1)
            self.navigationController?.pushViewController(detail, animated: true)
        }, for: .touchUpInside)

        let stack = UIStackView(arrangedSubviews: [label, push])
        stack.axis = .vertical
        stack.spacing = 20
        stack.alignment = .fill
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: view.safeAreaLayoutGuide.centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: view.safeAreaLayoutGuide.centerYAnchor),
            stack.leadingAnchor.constraint(greaterThanOrEqualTo: view.safeAreaLayoutGuide.leadingAnchor, constant: 20),
            stack.trailingAnchor.constraint(lessThanOrEqualTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -20),
            push.heightAnchor.constraint(greaterThanOrEqualToConstant: 44)
        ])
    }
}
