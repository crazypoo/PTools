//
//  PTBaseWebViewController.swift
//  PooTools_Example
//
//  Created by 邓杰豪 on 9/21/24.
//  Copyright © 2024 crazypoo. All rights reserved.
//

import UIKit
import WebKit
import SnapKit

public extension String {
    func joinHtml(lang:String = "zh-CN") -> String {
        return "<!DOCTYPE html><html lang=\"\(lang)\"><head><meta name=\"viewport\" content=\"width=device-width,initial-scale=1,minimum-scale=1,maximum-scale=1,user-scalable=no\"><style>body{padding:0;margin:0;}img{display:block;width:100%;}</style></head><body>\(self)</body></html>"
    }
}

open class PTBaseWebViewController: PTBaseViewController {

    public var vcDismiss:PTActionTask?
    
    public var webHeight: ((CGFloat) -> Void)?
    public var backImage:UIImage = UIColor.randomColor.createImageWithColor().transformImage(size: CGSizeMake(24, 24))
    
    public var hiddenNav = false {
        didSet {
            navigationController?.navigationBar.isHidden = hiddenNav
            updateWebViewTopConstraint()
        }
    }
    
    fileprivate var showString:String = ""
    private var webViewTopConstraint: Constraint?

    // English: Measure the navigation boundary in the web view's coordinate space.
    // Español: Mide el límite de navegación en el sistema de coordenadas de la vista web.
    // 中文：在 WebView 所属坐标系中测量导航边界，避免把全局总高度当作局部偏移。
    private var webViewTopInset: CGFloat {
        guard !hiddenNav else { return 0 }
        return PTNavigationBarManager.shared.currentNavigationTopInset(in: view,
                                                                        navigationController: navigationController)
    }

    private func updateWebViewTopConstraint() {
        guard isViewLoaded else { return }
        webViewTopConstraint?.update(offset: webViewTopInset)
    }
    
    fileprivate lazy var webView: WKWebView = {
        let config = WKWebViewConfiguration()
        //允许视频播放
        config.allowsAirPlayForMediaPlayback = true
        // 允许在线播放
        config.allowsInlineMediaPlayback = true
#if DEBUG
        config.websiteDataStore = WKWebsiteDataStore.nonPersistent()
#else
        config.websiteDataStore = WKWebsiteDataStore.default()
#endif
        //自定义配置,一般用于 js调用oc方法(OC拦截URL中的数据做自定义操作)
        let userContentController = WKUserContentController()
        // 是否支持记忆读取
        config.suppressesIncrementalRendering = true
        // 允许用户更改网页的设置
        config.userContentController = userContentController
        let preferences = WKPreferences()
        preferences.javaScriptCanOpenWindowsAutomatically = true
        config.preferences = preferences
        
        let view = WKWebView(frame: .zero, configuration: config)
        view.navigationDelegate = self
        view.uiDelegate = self
        view.scrollView.delegate = self
        view.backgroundColor = .white
        view.scrollView.showsHorizontalScrollIndicator = false
        view.scrollView.bounces = false
        
        return view
    }()
    
    lazy var backButton:UIButton = {
        let view = UIButton(type: .custom)
        view.setImage(backImage, for: .normal)
        view.addActionHandlers { _ in
            if self.checkVCIsPresenting() {
                self.dismissAnimated()
            } else {
                self.navigationController?.popViewController(animated: true)
            }
        }
        return view
    }()
    
    open override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        setCustomBackButtonView(backButton)
    }
    
    public init(showString:String = "") {
        self.showString = showString
        super.init(nibName: nil, bundle: nil)
    }
    
    @MainActor required public init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    open override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        vcDismiss?()
    }

    // English: Stop an in-flight navigation when the controller is leaving the screen.
    // Español: Detiene una navegación en curso cuando el controlador abandona la pantalla.
    // 中文：控制器离开页面时停止正在进行的导航。
    open override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        if isMovingFromParent || isBeingDismissed {
            webView.stopLoading()
        }
    }

    open override func viewDidLoad() {
        super.viewDidLoad()
        
        navigationController?.navigationBar.isHidden = hiddenNav
        navigationItem.largeTitleDisplayMode = .never
        view.addSubviews([webView])
        webView.snp.makeConstraints { make in
            make.left.right.bottom.equalToSuperview()
            webViewTopConstraint = make.top.equalToSuperview().offset(webViewTopInset).constraint
        }
        self.loadWeb()
    }

    open override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        updateWebViewTopConstraint()
    }

    open override func viewSafeAreaInsetsDidChange() {
        super.viewSafeAreaInsetsDidChange()
        updateWebViewTopConstraint()
    }

    func loadWeb() {
        if !showString.stringIsEmpty(),let url = URL(string: showString) {
            let request = URLRequest(url: url)
            self.webView.load(request)
        } else if !showString.stringIsEmpty(),showString.containsHTMLTags() {
            self.webView.loadHTMLString(self.showString.joinHtml(), baseURL: nil)
        } else {
            PTNSLogConsole("未提供可加载的 URL 或 HTML 内容", levelType: .error, loggerType: .web)
        }
    }
}

extension PTBaseWebViewController: WKNavigationDelegate,WKUIDelegate {
    
    public func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction) async -> WKNavigationActionPolicy {
        guard let url = navigationAction.request.url,
              let scheme = url.scheme?.lowercased(),
              url.user == nil,
              url.password == nil else {
            return .cancel
        }

        switch scheme {
        case "http", "https", "file", "about", "data":
            return .allow
        default:
            if UIApplication.shared.canOpenURL(url) {
                await UIApplication.shared.open(url)
            }
            return .cancel
        }
    }
    
    public func webView(_ webView: WKWebView, decidePolicyFor navigationResponse: WKNavigationResponse) async -> WKNavigationResponsePolicy {
        return .allow
    }
    
    /// 页面开始加载
    public func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        PTNSLogConsole("页面开始加载")
    }
    /// 页面内容返回
    public func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
        PTNSLogConsole("页面内容返回")
    }
    
    /// 页面加载完成
    public func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        PTNSLogConsole("页面加载完成>>>>>>\(webView)")
        self.pt_Title = webView.title ?? ""
    }
    
    /// 提交发生错误
    public func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        PTNSLogConsole("提交发生错误  \(error)")
    }
    
    /// 页面加载失败
    public func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        PTNSLogConsole("页面加载失败  \(error)")
    }

    public func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        guard webView.url != nil else { return }
        webView.reload()
    }
}
