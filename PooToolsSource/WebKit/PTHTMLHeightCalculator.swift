//
//  PTHTMLHeightCalculator.swift
//  PooTools_Example
//
//  Created by 邓杰豪 on 1/29/25.
//  Copyright © 2025 crazypoo. All rights reserved.
//

import UIKit
import WebKit

// ✅ Swift 6 优化：标记 @MainActor 确保所有 WKWebView 的操作严格在 UI 线程执行
@MainActor
public final class PTHTMLHeightCalculator: NSObject {
    
    // 放弃有状态的全局单例共享回调，改为每次实例化独立的计算任务，彻底解决并发列表计算冲突
    private let webView: WKWebView
    // 使用 Continuation 桥接传统 Delegate 到 async/await 体系
    private var activeContinuation: CheckedContinuation<CGFloat, Never>?
    private var activeNavigation: WKNavigation?
    private var timeoutTask: Task<Void, Never>?
    private var calculationGeneration: UInt64 = 0

    // English: Ignore callbacks from a navigation that was replaced by a newer calculation.
    // Español: Ignora callbacks de una navegación reemplazada por un cálculo más reciente.
    // 中文：忽略已被新计算替换的旧导航回调。

    // ✅ 在初始化时直接构建 WebView，消除 initWebView() 样板代码和强制解包(!)
    public override init() {
        let configuration = WKWebViewConfiguration()
        // English: Start without a guessed screen width; callers can provide their container width.
        // Español: Empieza sin adivinar el ancho de la pantalla; el llamador puede aportar el ancho del contenedor.
        // 中文：初始化时不猜测屏幕宽度，由调用方提供实际容器宽度。
        self.webView = WKWebView(frame: .zero, configuration: configuration)
        self.webView.scrollView.isScrollEnabled = false
        super.init()
        // 设置代理
        self.webView.navigationDelegate = self
    }

    // English: Finish a suspended calculation safely before releasing the WebKit view.
    // Español: Finaliza de forma segura un cálculo suspendido antes de liberar la vista WebKit.
    // 中文：释放 WebKit 视图前安全结束挂起的计算。
    deinit {
        // English: Continuations are safe to finish during teardown, but UIKit/WebKit cleanup is actor-isolated.
        // Español: Las continuaciones pueden finalizarse durante la destrucción, pero la limpieza UIKit/WebKit requiere su actor.
        // 中文：销毁时可以安全结束 continuation，但 UIKit/WebKit 清理必须遵守对应 actor 隔离。
        timeoutTask?.cancel()
        let continuation = activeContinuation
        activeContinuation = nil
        continuation?.resume(returning: 0)
        webView.stopLoading()
        activeNavigation = nil
    }

    /// 现代化的 Swift 6 异步计算接口
    /// - Parameter html: 原始 HTML 字符串
    /// - Returns: 计算出的实际渲染高度
    public func calculateHeight(for html: String, containerWidth: CGFloat? = nil) async -> CGFloat {
        try? Task.checkCancellation()
        if let containerWidth, containerWidth.isFinite, containerWidth > 0 {
            webView.frame.size.width = containerWidth
        }
        webView.stopLoading()
        cancelActiveCalculation()
        calculationGeneration &+= 1
        let generation = calculationGeneration
        
        let processedHTML = Self.resetHtmlTag(rawHTML: html)
        
        return await withTaskCancellationHandler(operation: {
            await withCheckedContinuation { continuation in
                guard !Task.isCancelled, self.calculationGeneration == generation else {
                    continuation.resume(returning: 0)
                    return
                }
                self.activeContinuation = continuation
                self.activeNavigation = self.webView.loadHTMLString(processedHTML, baseURL: nil)
                self.timeoutTask = Task { @MainActor [weak self] in
                    do {
                        try await Task.sleep(for: .seconds(15))
                        guard let self,
                              self.calculationGeneration == generation,
                              self.activeContinuation != nil else { return }
                        self.finishCalculation(for: self.activeNavigation, with: 0)
                    } catch {
                        // Cancellation is expected when navigation completes or is replaced.
                    }
                }
            }
        }, onCancel: { [weak self] in
            Task { @MainActor in
                self?.cancelCalculation(generation: generation)
            }
        })
    }
    
    // ✅ 遵循 Sendable 的静态纯函数，安全且无副作用
    public static func resetHtmlTag(rawHTML: String) -> String {
        // Step 1: 替换懒加载图片的 src
        let processedHTML = rawHTML
            .replacingOccurrences(of: #"(?i)<img([^>]+)(?:data-src|data-lazy|data-original)=["']([^"']+)["']([^>]*)>"#,
                                  with: "<img$1src=\"$2\"$3>",
                                  options: .regularExpression)

        // Step 2: 构造完整 HTML 页面 (加入 CSS 样式，宽度设为 100% 避免撑爆屏幕)
        let completeHTML = """
        <!DOCTYPE html>
        <html>
        <head>
            <meta name="viewport" content="width=device-width, initial-scale=1.0, maximum-scale=1.0, user-scalable=no">
            <style>
                body {
                    margin: 0;
                    padding: 0;
                }
                img {
                    width: 100%;
                    max-width: 100%;
                    height: auto;
                    display: block;
                }
                div {
                    width: 100%;
                    max-width: 100%;
                }
            </style>
        </head>
        <body>
        \(processedHTML)
        </body>
        </html>
        """
        return completeHTML
    }
}

// MARK: - WKNavigationDelegate
extension PTHTMLHeightCalculator: WKNavigationDelegate {
    
    public func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        guard isCurrentNavigation(navigation) else { return }
        // English: Make the task result type explicit so the Swift 6 compiler does not infer a throwing overload.
        // Español: Hace explícito el tipo de resultado para que el compilador Swift 6 no infiera una sobrecarga con throws.
        // 中文：显式声明任务结果类型，避免 Swift 6 编译器误选 throwing 重载。
        Task<Void, Never> { @MainActor [weak self, weak webView] in
            guard let self, let webView, self.isCurrentNavigation(navigation) else { return }
            do {
                // 推荐获取 document.documentElement.scrollHeight 往往比 body 更加精准
                let result = try await webView.evaluateJavaScript("document.documentElement.scrollHeight")
                guard self.isCurrentNavigation(navigation) else { return }
                let height = (result as? NSNumber).map { CGFloat(truncating: $0) } ?? 0
                guard height.isFinite, height >= 0 else {
                    finishCalculation(for: navigation, with: 0)
                    return
                }
                finishCalculation(for: navigation, with: height)
            } catch {
                guard isCurrentNavigation(navigation) else { return }
                finishCalculation(for: navigation, with: 0)
            }
        }
    }
    
    public func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        guard isCurrentNavigation(navigation) else { return }
        finishCalculation(for: navigation, with: 0)
    }

    public func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        guard activeContinuation != nil else { return }
        activeNavigation = webView.reload()
    }
    
    private func finishCalculation(for navigation: WKNavigation?, with height: CGFloat) {
        guard isCurrentNavigation(navigation) else { return }
        timeoutTask?.cancel()
        timeoutTask = nil
        let safeHeight = height.isFinite && height >= 0 ? height : 0
        activeContinuation?.resume(returning: safeHeight)
        activeContinuation = nil
        activeNavigation = nil
    }

    private func cancelCalculation(generation: UInt64) {
        guard calculationGeneration == generation, activeContinuation != nil else { return }
        cancelActiveCalculation()
    }

    private func cancelActiveCalculation() {
        timeoutTask?.cancel()
        timeoutTask = nil
        webView.stopLoading()
        activeContinuation?.resume(returning: 0)
        activeContinuation = nil
        activeNavigation = nil
    }

    private func isCurrentNavigation(_ navigation: WKNavigation?) -> Bool {
        guard let navigation, let activeNavigation else { return false }
        return navigation === activeNavigation
    }
}
