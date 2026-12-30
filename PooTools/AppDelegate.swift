//
//  AppDelegate.swift
//  PooTools_Example
//
//  Created by 邓杰豪 on 1/11/23.
//  Copyright © 2023 crazypoo. All rights reserved.
//

import Foundation
import ptools
import PooToolsDEBUG
import PooToolsLaunchTimeProfiler
import PooToolsNetwork
import PooToolsRouter
import PToolsDebugStudioBridge
import PToolsPermissionCore
import PTMediaPermission
import PooToolsCheckDirtyWord
import PooToolsiOS17Tips
import PToolsInspectorFontRuntime
import IQKeyboardToolbarManager
import OSLog
#if DEBUG && canImport(YCSymbolTracker)
import YCSymbolTracker
#endif
#if DEBUG
import SwiftUI
#endif
#if canImport(InAppViewDebugger)
import InAppViewDebugger
#endif
#if canImport(Bugly)
// English: Keep crash reporting optional so the example app does not hard-link an obsolete simulator framework.
// Español: Mantén el informe de fallos opcional para que el ejemplo no enlace un framework de simulador obsoleto.
// 中文：崩溃上报保持可选，避免示例工程硬链接不支持新模拟器架构的旧 framework。
import Bugly
#endif
import TipKit
import MediaPlayer
//import Alamofire
import FamilyControls

//find . -type f | grep -e ".a" -e ".framework" | xargs grep -s UIWebView
enum RequestManager {
    static func mockRequest(url: String) {
        let url = URL(string: url)!

        let session = URLSession.shared

        let task = session.dataTask(with: url) { data, _, error in
            if let error {
                PTNSLogConsole("Error: \(error)")
                return
            }

            guard let data else {
                PTNSLogConsole("Error: Missing data for mocking request.")
                return
            }

            do {
                let json = try JSONSerialization.jsonObject(with: data, options: [])
                PTNSLogConsole("JSON Response: \(json)")
            } catch {
                PTNSLogConsole("Error parsing JSON: \(error)")
            }
        }

        task.resume()
    }
}

// English: Keep the font collector hidden behind launch arguments so normal example launches are unchanged.
// Español: Mantiene el recolector de fuentes oculto mediante argumentos de lanzamiento para no cambiar el arranque normal.
// 中文：通过启动参数隐藏字体采集器，保证普通示例启动流程不变。
private struct PTFontCollectorRequest {
    let outputFileName: String
    let runtime: String

    init?(arguments: [String]) {
        guard arguments.contains("--pt-font-collector"),
              let outputArgument = arguments.first(where: { $0.hasPrefix("--pt-font-collector-output=") }) else {
            return nil
        }

        let rawOutput = String(outputArgument.dropFirst("--pt-font-collector-output=".count))
        let fileName = URL(fileURLWithPath: rawOutput).lastPathComponent
        guard !fileName.isEmpty, fileName != ".", fileName != ".." else { return nil }

        let runtimeArgument = arguments.first(where: { $0.hasPrefix("--pt-font-collector-runtime=") })
        let runtime = runtimeArgument.map {
            String($0.dropFirst("--pt-font-collector-runtime=".count))
        } ?? ProcessInfo.processInfo.operatingSystemVersionString
        self.outputFileName = fileName
        self.runtime = runtime.isEmpty ? ProcessInfo.processInfo.operatingSystemVersionString : runtime
    }
}

@main
class AppDelegate: PTAppWindowsDelegate {
    
    override init() {
        super.init()
        PTLaunchProfiler.shared.markMainStart()
    }
    
    var permissionStatic = PTPermissionStatic.share

    // English: Write the runtime snapshot only to the app container; reviewed FontCatalog files remain untouched.
    // Español: Escribe la instantánea solo en el contenedor de la aplicación; los catálogos revisados no se modifican.
    // 中文：只把 Runtime 快照写入应用容器，不修改人工审核的正式字体目录。
    private func runFontCollectorIfRequested() {
        guard let request = PTFontCollectorRequest(arguments: CommandLine.arguments) else { return }

        Task { @MainActor in
            do {
                let data = try PTFontRuntime.snapshotJSON(runtime: request.runtime)
                guard let documentsURL = FileManager.default.urls(for: .documentDirectory,
                                                                  in: .userDomainMask).first else {
                    return
                }
                let outputURL = documentsURL.appendingPathComponent(request.outputFileName,
                                                                     isDirectory: false)
                try data.write(to: outputURL, options: .atomic)
                PTNSLogConsole("PTFontCollector snapshot written: \(outputURL.lastPathComponent)")
            } catch {
                PTNSLogConsole("PTFontCollector failed: \(error.localizedDescription)")
            }
        }
    }
    
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        runFontCollectorIfRequested()
        
        // Discovery only resumes after the developer has explicitly opted in
        // and previously paired this Debug app with a Mac. No embedded secrets.
        Task { @MainActor in
            AppMacNetworkDebugManager.shared.startAutomaticDiscoveryIfEnabled()
        }
    
        PTFullscreenPopGesture.configure()
        
        let locationAlways = PTPermissionModel()
        locationAlways.type = .location(access: .always)
        locationAlways.desc = "我们有需要长时间使用你的定位信息,来在网络测速的时候在地图上大概显示你IP所属位置"
        
        let locationWhen = PTPermissionModel()
        locationWhen.type = .location(access: .whenInUse)
        locationWhen.desc = "我们有需要的时候使用你的定位信息,来在网络测速的时候在地图上大概显示你IP所属位置"

        let camera = PTPermissionModel()
        camera.type = .camera
        camera.desc = "我们需要使用你的照相机,来实现拍照后图片编辑功能"

        let mic = PTPermissionModel()
        mic.type = .microphone
        mic.desc = "我们需要访问你的麦克风,来实现视频拍摄和编辑功能"

        let photo = PTPermissionModel()
        photo.type = .photoLibrary
        photo.desc = "我们需要访问你的相册和照片,来使用图片的编辑功能"
        
        permissionStatic.permissionModels = [locationAlways,locationWhen,camera,mic,photo]
        
        PTTip.shared.appdelegateTipSet()
        // English: Start Bugly only when the host supplies a compatible XCFramework.
        // Español: Inicia Bugly solo cuando el host proporcione un XCFramework compatible.
        // 中文：只有宿主提供兼容的 XCFramework 时才启动 Bugly。
#if canImport(Bugly)
        var debugDevice = false
        let buglyConfig = BuglyConfig()
        debugDevice = true
        buglyConfig.debugMode = true
        buglyConfig.channel = "iOS"
        buglyConfig.blockMonitorEnable = true
        buglyConfig.blockMonitorTimeout = 2
        buglyConfig.consolelogEnable = false
        buglyConfig.viewControllerTrackingEnable = false
        Bugly.start(withAppId: "32b6206a5d",
                    developmentDevice: debugDevice,
                    config: buglyConfig)
#endif
                
        createSettingBundle()

        IQKeyboardToolbarManager.shared.isEnabled = true
        
        PTAppBaseConfig.share.tabTopSpacing = deviceInfo.isFaceIDCapable ? 5 : 0
        PTAppBaseConfig.share.tab26BottomSpacing = deviceInfo.isFaceIDCapable ? 15 : 0
        PTAppBaseConfig.share.tab26Mode = true
        PTAppBaseConfig.share.tabbarMetailMode = true
        PTAppBaseConfig.share.tabSelectedMetail = true
        PTAppBaseConfig.share.tabSelectedMetailColor = DynamicColor.randomColor
        PTAppBaseConfig.share.navTitleFont = .appfont(size: 18)
        PTAppBaseConfig.share.navTitleTextColor = DynamicColor.randomColor
        PTAppBaseConfig.share.viewControllerBackItemImage = UIImage(named: "DemoImage")!
//        PTAppBaseConfig.share.viewControllerBaseBackgroundColor = .random
        registerRotation()

#if POOTOOLS_ROUTER
        registerRouter()
#endif
        PTAppBaseConfig.share.defaultPlaceholderImage = "🖼️".emojiToImage(emojiFont: .appfont(size: 44))
        
        sideMenuConfig()
        
        UIViewController.swizzlePresentOnce
        
//        makeKeyAndVisible(createViewControllerHandler: {
////            let vc = PTFuncNameViewController()
////            let mainNav = PTBaseNavControl(rootViewController: vc)
////            
////            let sideContent = PTSideController()
////            let sideMeniController = PTSideMenuControl(contentViewController: mainNav, menuViewController: sideContent)
////            return sideMeniController
//            let tab = PTTestTabbarViewController()
//            return tab
//        }, tint: .white)
        PTDarkModeOption.defaultDark()
        StatusBarManager.shared.style = PTDarkModeOption.isLight ? .darkContent : .lightContent
#if DEBUG && canImport(YCSymbolTracker)
        let filePath = NSTemporaryDirectory().appending("/demo.order")
        YCSymbolTracker.exportSymbols(filePath: filePath)
#endif
                
//#if DEBUG
//        PTCoreUserDefaultsWrapper.AppDebugMode = true
//        lcm.isVisiable = PTCoreUserDefaultsWrapper.shared.AppDebugMode
//        if !lcm.terminal?.systemIsVisible
//        lcm.isVisible = PTCoreUserDefaultsWrapper.shared.AppDebugMode
//        lcm.flex = {
//#if canImport(FLEX)
//            if FLEXManager.shared.isHidden {
//                FLEXManager.shared.showExplorer()
//            } else {
//                FLEXManager.shared.hideExplorer()
//            }
//#endif
//        }
//        lcm.watchViews = {
//#if canImport(InAppViewDebugger)
//            InAppViewDebugger.present()
//#endif
//        }
//        lcm.closeAllOutsideFunction = {
//#if canImport(netfox)
//            if NFX.sharedInstance().isStarted() {
//                NFX.sharedInstance().hide()
//            }
//#endif
//#if canImport(FLEX)
//            if !FLEXManager.shared.isHidden {
//                FLEXManager.shared.hideExplorer()
//            }
//#endif
//        }
//        #endif
                
        PTNSLogConsole("我有料>>>>>:\(PTCheckFWords.share.haveFWord(str:"半刺刀"))")
        PTGCDManager.shared.runOnMain {
            Task {
                // 只要 Task 存活，这个 for 循环就会一直等待最新的网络状态
                for await currentStatus in PTNetWorkStatus.shared.statusStream {
                    PTNSLogConsole(">>>>>>>>>>>>>>>>>>>>>>>>>>\(currentStatus)")
                }
            }
        }
        
//        let url = Bundle.podBundle(bundleName: "PTHeartRateResource")?.url(forResource: "heartbeat", withExtension: "svga")
        
//        let filePath = PTUtils.cgBaseBundle().path(forResource: "AuthKey_B9Q98BMSBQ", ofType: "p8")
//        PTNSLogConsole(">>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>\(String(describing: filePath))")
//        
//        let token = PTAMJWT.generateToken(teamId: "77J8946934", keyId: "B9Q98BMSBQ", keyFileUrl: URL(string: filePath)!)
//        PTNSLogConsole(">>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>\(String(describing: token))")
        switch PTPermission.mediaLibrary.status {
        case .notDetermined:
            PTPermission.mediaLibrary.request { [weak self] in
                DispatchQueue.main.async { [weak self] in
                    guard let self else { return }
                    switch PTPermission.mediaLibrary.status {
                    case .authorized:
                        self.sharePlaylist()
                    default:
                        PTAlertTipsViewController.tipsAlertShow(title: "用戶拒絕了", icon: .Error)
                    }
                }
            }
        case .authorized:
            self.sharePlaylist()
        default:
            break
        }
//        let keyID = "B9Q98BMSBQ" // Get from https://developer.apple.com/account/ios/authkey/
//        let teamID = "77J8946934" // Get from https://developer.apple.com/account/#/membership/
//        createToken(keyID: keyID, teamID: teamID)
                
//        let dateString = "你好吗"
//        PTNSLogConsole(">>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>\(dateString.uppercasePinYinFirstLetter())")
        
        PTAPIFunctionCheck.swiftApiRequest(apiUrl: "https://www.drinks912.com/api/advertisement/getAdvertisementList",method:.post, modelType: YDSHomeBannerMainModel.self) { resultObject in
            if let aaaaaa = resultObject as? YDSHomeBannerMainModel {
                PTNSLogConsole("??????????????????????????????????\(String(describing: aaaaaa.result?.data.first?.id))")
            }
        } fail: { error in
            
        }
    
    
        PTLocationManager.shared.requestLocation()
            
//        networkSpeedMonitor.startMonitoring()
//        Timer.scheduledTimer(timeInterval: 1.0, target: self, selector: #selector(updateSpeedLabels), userInfo: nil, repeats: true)
//        if #available(iOS 16.0, *) {
//            Task {
//                do {
//                    try await AuthorizationCenter.shared.requestAuthorization(for: .individual)
//                } catch {
//                    PTNSLogConsole("123123123123123123123123123123123")
//                }
//            }
//        }
        
//        let publicKeyString = """
//        -----BEGIN PUBLIC KEY-----
//        -----END PUBLIC KEY-----
//        """
//        
//        let mc_id = ""
//        let postDic = ["mc_id":mc_id,"tran_id":"ACO97461025","refund_amount":"0.01"].toJSON()?.jsonToTrueJsonString() ?? ""
//        
//        let merchantAuth = try? PTSecurity.encrypt(Data(postDic.utf8), key: Data("demo-key".utf8))
//        PTNSLogConsole("reaKey>>>>>>>>>>>>>>>>>>>>>>>\(String(describing: reaKey))")
//        let merchant_auth = merchantAuth?.base64EncodedString() ?? ""
//        
//        let requestTime = Date(timeIntervalSince1970: Date()!.timeIntervalSince1970).getTimeStr(dateFormat: "yyyyMMddHHmmss")
//        PTNSLogConsole("Time>>>>>>>>>>>>>>>>>>>>>>>\(requestTime)")
//
//        let sha512 = (requestTime + mc_id + merchant_auth).pt.shaCrypt(cryptType: .SHA512, key: "", lower: false)
//        
//        let abaPostDic = ["request_time":requestTime,"merchant_id":mc_id,"merchant_auth":merchant_auth,"hash":sha512]
//        
//        PTNSLogConsole("RSA>>>>>>>>>>>>>>>>>>>>>>>\(String(describing: merchant_auth))")
//        Task.init {
//            do {
//                let model = try await Network.requestCodableApi(needGlobal: false, urlStr: "https://checkout.payway.com.kh/api/merchant-portal/merchant-access/online-transaction/refund",method: .post,parameters:abaPostDic)
//                PTNSLogConsole("成功\(model)")
//            } catch {
//                PTNSLogConsole("請求報錯\(error.localizedDescription)")
//            }
//        }

        PTRouter.shareInstance.customNavClass = PTBaseNavControl.self
        PTRouter.shareInstance.webPath = "scheme://webview/home"
        var valuePaths = [String]()
        let loginInterceptor = PTLoginInterceptor()
        PTRouteViewController.patternString.forEach { value in
            PTRouter.addRouterItem(value, classString: NSStringFromClass(PTRouteViewController.self))
            valuePaths.append(value)
        }
        
        PTTestLoginViewController.patternString.forEach { value in
            PTRouter.addRouterItem(value, classString: NSStringFromClass(PTTestLoginViewController.self))
            valuePaths.append(value)
        }
        valuePaths.removeDuplicates()
        loginInterceptor.addWhiteListPaths(valuePaths)
        PTRouter.addAsyncInterceptor(loginInterceptor)
        
        PTLaunchProfiler.shared.markDidFinishLaunching()
        return true
    }
    
    func sideMenuConfig() {
        PTSideMenuControl.preferences.basic.direction = .right
        PTSideMenuControl.preferences.basic.menuWidth = 240
        PTSideMenuControl.preferences.basic.defaultCacheKey = "0"
    }
    
    func minCount(@PTClampedPropertyWrapper(range:1...10) counts:Int) ->Int {
        counts
    }
    
//    func findPlaylist() {
//        let query = MPMediaQuery.playlists()
//        if let playLists = query.collections {
//            for playList in playLists {
//                if let playlistName = playList.value(forKey: MPMediaPlaylistPropertyName) as? String {
//                    PTNSLogConsole("Playlist Name: \(playlistName)")
//                    let songs = playList.items
//                    for song in songs {
//                        if let songTitle = song.title {
//                            PTNSLogConsole("Song Title: \(songTitle)")
//                        }
//                    }
//                }
//            }
//        }
//    }
//    
    func sharePlaylist() {
        // 获取用户的播放列表
        let query = MPMediaQuery.playlists()
        if let playlists = query.collections {
            // 这里假设你想分享第一个播放列表
            if let playlist = playlists.first as? MPMediaPlaylist {
                // 获取播放列表的 persistentID
                _ = playlist.persistentID
//                self.fetchPlaylistLink(gotID: "\(persistentID)")
                // 创建分享链接
//                let playlistLink = "https://music.apple.com/playlist/\(persistentID)"
//                
//                // 创建分享内容
//                let shareText = "Check out this playlist: \(playlistLink)"
//                let activityViewController = UIActivityViewController(activityItems: [shareText], applicationActivities: nil)
//
//                let currentVC = PTUtils.getCurrentVC()
//                // 在iPad上配置弹出框的位置
//                if let popoverController = activityViewController.popoverPresentationController {
//                    popoverController.sourceView = currentVC.view
//                    popoverController.sourceRect = CGRect(x: currentVC.view.bounds.midX, y: currentVC.view.bounds.midY, width: 0, height: 0)
//                    popoverController.permittedArrowDirections = []
//                }
//
//                // 显示分享视图控制器
//                currentVC.present(activityViewController, animated: true, completion: nil)
            }
        }
    }

    @objc func updateSpeedLabels() {
//        PTNSLogConsole("\(String(format: "Download Speed: %.2f KB/s", networkSpeedMonitor.downloadSpeed / 1024))")
//        PTNSLogConsole("\(String(format: "Upload Speed: %.2f KB/s", networkSpeedMonitor.uploadSpeed / 1024))")
        
        Task { @MainActor in
            let downloadSpeed = await PTNetworkThroughputMeter.shared.averageDownloadSpeed() / 1024
            let uploadSpeed = await PTNetworkThroughputMeter.shared.averageUploadSpeed() / 1024
            
            PTNSLogConsole("\(String(format: "Download Speed: %.2f KB/s", downloadSpeed))")
            PTNSLogConsole("\(String(format: "Upload Speed: %.2f KB/s", uploadSpeed))")
        }
    }

//    func fetchPlaylistLink(gotID:String) {
//        let persistentID = gotID
//
//        // Get content of the .p8 file
//        let p8 = """
//"""
//
//        // Assign developer information and token expiration setting
//        let jwt = JWT(keyID: "", teamID: "", issueDate: Date(), expireDuration: 60 * 60)
//
//        do {
//            let token = try jwt.sign(with: p8)
//            // Use the token in the authorization header in your requests connecting to Apple’s API server.
//            // e.g. urlRequest.addValue(_ value: "bearer \(token)", forHTTPHeaderField field: "authorization")
//            PTNSLogConsole("Generated JWT: \(token)")
//            PTNSLogConsole("準備請求")
//
////            // 设置 Apple Music API 的请求URL
////            let baseURL = "https://api.music.apple.com/v1/me/library/playlists/"
////            let urlString = baseURL + persistentID
////
////            // 设置API请求的头部信息
////            var request = URLRequest(url: URL(string: urlString)!)
////            request.httpMethod = "GET"
////            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
////            PTNSLogConsole("請求中")
////            // 发起API请求
////            let task = URLSession.shared.dataTask(with: request) { (data, response, error) in
////                if let data = data {
////                    do {
////                        let json = try JSONSerialization.jsonObject(with: data, options: []) as? [String: Any]
////                        if let urlString = json?["url"] as? String {
////                            // 这个urlString就是可以直接访问播放列表的链接
////                            PTNSLogConsole("Playlist Link: \(urlString)")
////                        }
////                    } catch {
////                        PTNSLogConsole("Error parsing JSON: \(error.localizedDescription)")
////                    }
////                } else if let error = error {
////                    PTNSLogConsole("Error fetching playlist link: \(error.localizedDescription)")
////                } else {
////                    PTNSLogConsole("哦?")
////                }
////            }
////            task.resume()
//            let baseURL = "https://api.music.apple.com/v1/me/library/playlists/"
//
//            let headers: HTTPHeaders = [
//                "Authorization": "Bearer \(token)",
//                "Accept": "application/json"
//            ]
//
//            let urlString = baseURL + persistentID
//            
//            Task.init {
//                do {
//                    let model = try await Network.requestCodableApi(needGlobal: false, urlStr: urlString,method: .get,header: headers)
//                    PTNSLogConsole("成功\(model)")
//                } catch {
//                    PTNSLogConsole("請求報錯\(error.localizedDescription)")
//                }
//            }
//        } catch {
//            // Handle error
//            PTNSLogConsole(error.localizedDescription)
//        }
//    }
    // MARK: UISceneSession Lifecycle

    func application(_ application: UIApplication, configurationForConnecting connectingSceneSession: UISceneSession, options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        // Called when a new scene session is being created.
        // Use this method to select a configuration to create the new scene with.
        return UISceneConfiguration(name: "Default Configuration", sessionRole: connectingSceneSession.role)
    }

    func application(_ application: UIApplication, didDiscardSceneSessions sceneSessions: Set<UISceneSession>) {
        // Called when the user discards a scene session.
        // If any sessions were discarded while the application was not running, this will be called shortly after application:didFinishLaunchingWithOptions.
        // Use this method to release any resources that were specific to the discarded scenes, as they will not return.
    }
}

extension AppDelegate {
        
    func applicationWillEnterForeground(_ application: UIApplication) {
        PSecurityStrategy.addBlurEffect()
    }
    
    func applicationDidBecomeActive(_ application: UIApplication) {
        PSecurityStrategy.removeBlurEffect()
        Task { @MainActor in
            AppMacNetworkDebugManager.shared.refreshAutomaticDiscovery()
        }
    }
        
    override class func appDelegate() -> AppDelegate? {
        UIApplication.shared.delegate as? AppDelegate
    }
}

@MainActor
final class AppMacNetworkDebugManager {

    static let shared = AppMacNetworkDebugManager()
    private let debugSessionOwner = "AppMacNetworkDebugManager"

    private init() {
        PTStudioAutoConnectionManager.shared.onBridgeStarted = {
            _ = PTDebugManager.shared.startSession(owner: self.debugSessionOwner,
                                                   capabilities: [.network, .studio],
                                                   automatic: false)
            #if DEBUG
            PTStudioDiagnosticAgent.shared.recordLog("PTools Demo: secure Studio Bridge configured")
            Task { await PTStudioDiagnosticAgent.shared.startIfAuthorized() }
            #endif
        }
        PTStudioAutoConnectionManager.shared.onBridgeStopped = {
            PTDebugManager.shared.stopSession(owner: self.debugSessionOwner)
            #if DEBUG
            Task { await PTStudioDiagnosticAgent.shared.stop() }
            #endif
        }
    }

    private let automaticConnectionSetting = "PTStudio.autoConnectEnabled"

    /// Only resume Bonjour scanning when the user previously consented.
    func startAutomaticDiscoveryIfEnabled() {
        guard UserDefaults.standard.bool(forKey: automaticConnectionSetting) else { return }
        do {
            try PTStudioAutoConnectionManager.shared.start()
        } catch {
            PTNSLogConsole("PTStudio Bonjour discovery: \(error.localizedDescription)")
        }
    }

    /// A Debug-settings switch should call this after explicit opt-in.
    func setAutomaticDiscovery(enabled: Bool) throws {
        if enabled {
            try PTStudioAutoConnectionManager.shared.start()
            UserDefaults.standard.set(true, forKey: automaticConnectionSetting)
        } else {
            UserDefaults.standard.set(false, forKey: automaticConnectionSetting)
            PTStudioAutoConnectionManager.shared.stop()
        }
    }

    // English: Present the Studio pairing screen only in Debug builds; Release keeps a safe informational fallback.
    // Español: Presenta la pantalla de emparejamiento de Studio solo en Debug; Release conserva un fallback informativo seguro.
    // 中文：仅在 Debug 构建中展示 Studio 配对页面；Release 使用安全的提示页，避免引用调试专属视图。
    func presentStudioPairing(from presenter: UIViewController) {
        #if DEBUG
        let screen = UIHostingController(rootView:
            NavigationStack { PTStudioPairingView() })
        presenter.present(screen, animated: true)
        #else
        let alert = UIAlertController(
            title: "Studio Bridge",
            message: "This diagnostic screen is available in Debug builds only.",
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: "OK", style: .default))
        presenter.present(alert, animated: true)
        #endif
    }

    /// Pair only after the developer picks a discovered Mac and confirms the
    /// token/fingerprint visible in that Mac's Bridge setup screen.
    func approveStudio(peerID: String, token: String, fingerprint: String) throws {
        try PTStudioAutoConnectionManager.shared.approvePairing(
            peerID: peerID, token: token, fingerprintHex: fingerprint)
    }

    func refreshAutomaticDiscovery() {
        guard UserDefaults.standard.bool(forKey: automaticConnectionSetting) else { return }
        do { try PTStudioAutoConnectionManager.shared.refresh() }
        catch { PTNSLogConsole("PTStudio discovery refresh: \(error.localizedDescription)") }
    }

    /// 用户主动开启调试时调用
    func connect(
        host: String,
        token: String,
        fingerprint: String
    ) async throws {

        let host = host.trimmingCharacters(
            in: .whitespacesAndNewlines
        )

        guard !host.isEmpty,
              let endpoint = URL(
                string: "https://\(host):9453/v1/events"
              ) else {
            throw URLError(.badURL)
        }

        // 1. 准备配对信息
        let credentials = try PTStudioPairingCredentials(
            bearerToken: token,
            leafCertificateSHA256Hex: fingerprint
        )

        // 2. 建立安全传输
        let transport = try PTStudioHTTPSPushTransport(
            endpoint: endpoint,
            credentials: credentials
        )

        // Subscribe first, so a failed/already-running Bridge does not leave
        // the legacy network capture switched on unexpectedly.
        try await PTStudioBridge.shared.start(
            using: transport,
            configuration: PTStudioBridgeConfiguration(
                isEnabled: true,
                maximumQueuedEvents: 512,
                maximumPendingRequests: 512,
                maximumBatchCount: 24,
                batchInterval: .milliseconds(150)
            )
        )
        _ = PTDebugManager.shared.startSession(owner: debugSessionOwner,
                                               capabilities: [.network, .studio],
                                               automatic: false)
    }

    /// 查询 Bridge 运行和传输状态
    func status() async -> PTStudioBridgeStatus {
        await PTStudioBridge.shared.status()
    }

    /// 关闭 Mac 实时连接
    func disconnect() async {
        await PTStudioBridge.shared.stop()

        // 如果此网络采集器没有其他调试会话在使用，
        // 可以一起停止。
        PTDebugManager.shared.stopSession(owner: debugSessionOwner)
    }
}
