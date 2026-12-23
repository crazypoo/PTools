//
//  SceneDelegate.swift
//  PooTools_Example
//
//  Created by 邓杰豪 on 23/2/2026.
//  Copyright © 2026 crazypoo. All rights reserved.
//

import UIKit
import ptools
import PooToolsDEBUG
import PooToolsGuide

class SceneDelegate: PTWindowSceneDelegate {
    
    var guideHud:PTGuidePageHUD?

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
        // Use this method to optionally configure and attach the UIWindow `window` to the provided UIWindowScene `scene`.
        // If using a storyboard, the `window` property will automatically be initialized and attached to the scene.
        // This delegate does not imply the connecting scene or session are new (see `application:configurationForConnectingSceneSession` instead).
        guard let scene = (scene as? UIWindowScene) else { return }
        PTSideMenuControl.preferences.basic.shouldUseContentSupportedOrientations = true
        PTSideMenuControl.preferences.basic.supportedOrientations = .all
        let sideContent = PTSideController()
        let tabVC = PTSideMenuControl(contentViewController: PTTestTabbarViewController(), menuViewController: sideContent)

        makeKeyAndVisible(in: scene, viewController: tabVC, tint: .white)
//        let _ = LocalConsole.shared
        
//        PTGCDManager.gcdGroupUtility(label: "com.1.1.1", semaphoreCount: 4, threadCount: 4) { dispatchSemaphore, dispatchGroup, currentIndex in
//            switch currentIndex {
//                case 0:
//                PTNSLogConsole(">>>>>>>>>>>>>>>>>>>>>>>>>>>>\(currentIndex)")
//                dispatchSemaphore.signal()
//                dispatchGroup.leave()
//            case 1:
//                PTNSLogConsole(">>>>>>>>>>>>>>>>>>>>>>>>>>>>\(currentIndex)")
//                dispatchSemaphore.signal()
//                dispatchGroup.leave()
//            default:
//                PTNSLogConsole(">>>>>>>>>>>>>>>>>>>>>>>>>>>>\(currentIndex)")
//                dispatchSemaphore.signal()
//                dispatchGroup.leave()
//            }
//        } allRequestsFinished: {
//            PTNSLogConsole("111111111111111111111111111111111111111")
//        } cancelCompletion: {
//            
//        }
    }
    
    func sceneDidBecomeActive(_ scene: UIScene) {
        PSecurityStrategy.removeBlurEffect()
        //"http://p3.music.126.net/VDn1p3j4g2z4p16Gux969w==/2544269907756816.jpg"
        
        if let window = AppWindows {
            let adModel = PTLaunchADModel()
            adModel.image = "http://img.t.sinajs.cn/t35/style/images/common/face/ext/normal/7a/shenshou_thumb.gif"
            adModel.time = 10
            adModel.tapURL = ["123":"https://www.qq.com"]
            
            PTLaunchAdMonitor.share.showAd(adModels: [adModel], onView: window,skipFont: .appfont(size: 14), ltdString: "Copyright (c) \(Date().zoned(in: .autoupdatingCurrent).year) 111111.\n All rights reserved.",comNameFont: .appfont(size: 10), timeUp:  {
                Task { @MainActor in
                    let guideModel = PTGuidePageModel()
                    guideModel.mainView = window
                    guideModel.imageArrays = ["DemoImage","http://img.t.sinajs.cn/t35/style/images/common/face/ext/normal/7a/shenshou_thumb.gif","image_aircondition_gray","DemoImage","DemoImage","DemoImage","http://p3.music.126.net/VDn1p3j4g2z4p16Gux969w==/2544269907756816.jpg"]
                    guideModel.tapHidden = false
                    guideModel.forwardImage = "DemoImage"
                    guideModel.backImage = "DemoImage"
                    guideModel.pageControlTintColor = .gray
                    guideModel.pageControl = .pageControl(type: .pill)
                    guideModel.skipShow = true
                    
                    if self.guideHud == nil {
                        self.guideHud = PTGuidePageHUD(viewModel: guideModel)
                        self.guideHud!.animationTime = 1.5
                        self.guideHud!.adHadRemove = {
                            
                        }
                        self.guideHud!.guideShow()
                    }
                }
            })
        }
    }
    
    func sceneDidEnterBackground(_ scene: UIScene) {
        PSecurityStrategy.addBlurEffect()
    }
}
