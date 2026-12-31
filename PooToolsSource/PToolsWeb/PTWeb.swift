// English: Optional UIKit WebView controller built on the reusable Web bridge.
// Español: Controlador WebView UIKit opcional construido sobre el puente reutilizable.
// 中文：基于可复用 Web Bridge 的可选 UIKit WebView 控制器。

#if canImport(UIKit)
import UIKit
import SnapKit
import WebKit
#if SWIFT_PACKAGE
import PToolsWebBridge
import PToolsWebCore
import ptools
#endif

@MainActor
public final class PTWebViewController: PTBaseViewController, WKNavigationDelegate {
    public let webView: WKWebView
    public let securityPolicy: PTWebSecurityPolicy
    public private(set) var bridge: PTWebBridge!

    public init(configuration: WKWebViewConfiguration = .init(),
                policy: PTWebSecurityPolicy = .init()) {
        webView = WKWebView(frame: .zero, configuration: configuration)
        securityPolicy = policy
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is unavailable") }

    public override func viewDidLoad() {
        super.viewDidLoad()
        view.addSubview(webView)
        webView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }
        webView.navigationDelegate = self
        bridge = PTWebBridge(webView: webView, policy: securityPolicy)
        bridge.installBootstrap()
    }

    public override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        if isMovingFromParent || isBeingDismissed { webView.stopLoading() }
    }

    public override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        if isMovingFromParent || isBeingDismissed {
            bridge.invalidate()
        }
    }

    public func webView(_ webView: WKWebView,
                        decidePolicyFor navigationAction: WKNavigationAction) async -> WKNavigationActionPolicy {
        guard let url = navigationAction.request.url else { return .cancel }
        let isMainFrame = navigationAction.targetFrame?.isMainFrame ?? true
        if isMainFrame { bridge?.beginDocumentNavigation() }
        if securityPolicy.allows(navigation: url) { return .allow }
        let hasUserGesture = navigationAction.navigationType == .linkActivated
        if securityPolicy.allows(externalNavigation: url,
                                 isMainFrame: isMainFrame,
                                 hasUserGesture: hasUserGesture),
           UIApplication.shared.canOpenURL(url) {
            await UIApplication.shared.open(url)
        }
        return .cancel
    }
}
#endif
