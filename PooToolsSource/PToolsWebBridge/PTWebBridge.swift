// English: Main-actor WebKit bridge using reply handlers, content worlds, and origin checks.
// Español: Puente WebKit en MainActor con respuestas, mundos de contenido y comprobación de origen.
// 中文：基于 MainActor 的 WebKit Bridge，支持 reply、Content World 和来源校验。

import Foundation
import WebKit
#if SWIFT_PACKAGE
import PToolsWebCore
#endif

private final class PTWebBridgeContinuationGate<Value: Sendable>: @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<Value, Error>?
    private var timeoutTask: Task<Void, Never>?
    private var ownedTask: Task<Void, Never>?
    private var didFinish = false

    init(_ continuation: CheckedContinuation<Value, Error>) {
        self.continuation = continuation
    }

    func setTimeoutTask(_ task: Task<Void, Never>) {
        let shouldCancel = withLock { () -> Bool in
            if didFinish { return true }
            timeoutTask = task
            return false
        }
        if shouldCancel { task.cancel() }
    }

    func setOwnedTask(_ task: Task<Void, Never>) {
        let shouldCancel = withLock { () -> Bool in
            if didFinish { return true }
            ownedTask = task
            return false
        }
        if shouldCancel { task.cancel() }
    }

    func finishSuccess(_ value: Value) {
        let values = withLock { () -> (CheckedContinuation<Value, Error>?, Task<Void, Never>?, Task<Void, Never>?) in
            guard !didFinish else { return (nil, nil, nil) }
            didFinish = true
            let values = (continuation, timeoutTask, ownedTask)
            continuation = nil
            timeoutTask = nil
            ownedTask = nil
            return values
        }
        values.1?.cancel()
        values.2?.cancel()
        values.0?.resume(returning: value)
    }

    func finishFailure(_ error: PTWebBridgeError) {
        let values = withLock { () -> (CheckedContinuation<Value, Error>?, Task<Void, Never>?, Task<Void, Never>?) in
            guard !didFinish else { return (nil, nil, nil) }
            didFinish = true
            let values = (continuation, timeoutTask, ownedTask)
            continuation = nil
            timeoutTask = nil
            ownedTask = nil
            return values
        }
        values.1?.cancel()
        values.2?.cancel()
        values.0?.resume(throwing: error)
    }

    private func withLock<T>(_ operation: () -> T) -> T {
        lock.lock()
        defer { lock.unlock() }
        return operation()
    }
}

private final class PTWebBridgeCancellationBox<Value: Sendable>: @unchecked Sendable {
    private let lock = NSLock()
    private var gate: PTWebBridgeContinuationGate<Value>?
    private var isCancelled = false

    func set(_ gate: PTWebBridgeContinuationGate<Value>) {
        let shouldCancel = withLock { () -> Bool in
            if isCancelled { return true }
            self.gate = gate
            return false
        }
        if shouldCancel { gate.finishFailure(.unavailable) }
    }

    func cancel() {
        let gate = withLock { () -> PTWebBridgeContinuationGate<Value>? in
            isCancelled = true
            let gate = self.gate
            self.gate = nil
            return gate
        }
        gate?.finishFailure(.unavailable)
    }

    private func withLock<T>(_ operation: () -> T) -> T {
        lock.lock()
        defer { lock.unlock() }
        return operation()
    }
}

@MainActor
public final class PTWebBridge: NSObject, WKScriptMessageHandlerWithReply {
    public static let messageName = "PToolsBridge"
    private weak var webView: WKWebView?
    private let policy: PTWebSecurityPolicy
    private var handlers: [String: PTWebHandler] = [:]
    private var isInvalidated = false
    private var bootstrapInstalled = false
    private var generation: UInt64 = 0
    private let maximumOutstandingRequests = 32
    private var outstandingRequests: [UUID: PTWebBridgeCancellationBox<PTWebResponse>] = [:]
    private var outstandingScriptRequests: [UUID: PTWebBridgeCancellationBox<Data>] = [:]

    public init(webView: WKWebView,
                policy: PTWebSecurityPolicy = .init()) {
        self.policy = policy
        super.init()
        attach(to: webView)
    }

    /// Attaches the bridge to exactly one WebView configuration. A bridge can
    /// be moved before invalidation; the old handler is detached first.
    public func attach(to webView: WKWebView) {
        guard !isInvalidated else { return }
        if self.webView === webView { return }
        if let oldWebView = self.webView, oldWebView !== webView {
            oldWebView.configuration.userContentController
                .removeScriptMessageHandler(forName: Self.messageName, contentWorld: .page)
        }
        self.webView = webView
        webView.configuration.userContentController.addScriptMessageHandler(self,
                                                                             contentWorld: .page,
                                                                             name: Self.messageName)
    }

    /// Explicit lifecycle spelling for hosts that own WebView reuse.
    public func detach() {
        invalidate()
    }

    public func installBootstrap(methods: Set<String> = []) {
        guard !isInvalidated, !bootstrapInstalled else { return }
        let approvedMethods = Set(methods.filter { policy.allows(method: PTWebMethod($0)) })
        let script = PTWebScriptBootstrap(methods: approvedMethods).source()
        webView?.configuration.userContentController.addUserScript(
            WKUserScript(source: script, injectionTime: .atDocumentStart, forMainFrameOnly: policy.mainFrameOnly)
        )
        bootstrapInstalled = true
    }

    public func register(method: PTWebMethod, handler: @escaping PTWebHandler) {
        guard !isInvalidated else { return }
        handlers[method.name] = handler
    }

    public func unregister(method: PTWebMethod) { handlers[method.name] = nil }

    public func allowsNavigation(to url: URL) -> Bool {
        policy.allows(navigation: url)
    }

    public func invalidate() {
        guard !isInvalidated else { return }
        isInvalidated = true
        generation &+= 1
        handlers.removeAll()
        cancelOutstandingRequests()
        guard let webView else {
            self.webView = nil
            return
        }
        let controller = webView.configuration.userContentController
        controller.removeScriptMessageHandler(forName: Self.messageName, contentWorld: .page)
        // Do not call removeAllUserScripts(): the configuration may be shared
        // with host-owned scripts. Our bootstrap is intentionally harmless
        // after detachment because all native calls are generation-gated.
        self.webView = nil
    }

    /// Advances the document epoch without destroying the bridge.  A top-level
    /// navigation invalidates replies belonging to the previous document while
    /// keeping the native handler available for the next document bootstrap.
    public func beginDocumentNavigation() {
        guard !isInvalidated else { return }
        generation &+= 1
        cancelOutstandingRequests()
    }

    private func cancelOutstandingRequests() {
        let outstandingRequests = Array(self.outstandingRequests.values)
        self.outstandingRequests.removeAll()
        outstandingRequests.forEach { $0.cancel() }
        let outstandingScriptRequests = Array(self.outstandingScriptRequests.values)
        self.outstandingScriptRequests.removeAll()
        outstandingScriptRequests.forEach { $0.cancel() }
    }

    public func callJavaScript(method: PTWebMethod, payload: Data = Data()) async throws -> Data {
        guard !isInvalidated else { throw PTWebBridgeError.unavailable }
        guard policy.allows(method: method) else { throw PTWebBridgeError.methodNotAllowed }
        guard let webView else { throw PTWebBridgeError.unavailable }
        guard payload.count <= policy.maxPayloadBytes else { throw PTWebBridgeError.payloadTooLarge }
        guard outstandingRequests.count + outstandingScriptRequests.count < maximumOutstandingRequests else {
            throw PTWebBridgeError.unavailable
        }
        let requestGeneration = generation
        let timeout = policy.timeout
        let script = "window.PToolsBridge && window.PToolsBridge[\(jsonLiteral(method.name))](\(jsonLiteral(payload.base64EncodedString())))"
        let requestID = UUID()
        let cancellationBox = PTWebBridgeCancellationBox<Data>()
        outstandingScriptRequests[requestID] = cancellationBox
        defer { outstandingScriptRequests.removeValue(forKey: requestID) }
        let data = try await withTaskCancellationHandler(operation: {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Data, Error>) in
                let gate = PTWebBridgeContinuationGate(continuation)
                cancellationBox.set(gate)
                guard !Task.isCancelled else {
                    cancellationBox.cancel()
                    return
                }
                let evaluationTask = Task { @MainActor [weak self, weak webView] in
                    guard let self, let webView else {
                        gate.finishFailure(.unavailable)
                        return
                    }
                    do {
                        let value = try await webView.evaluateJavaScript(script, in: nil, contentWorld: .page)
                        gate.finishSuccess(try self.data(fromJavaScriptValue: value))
                    } catch {
                        gate.finishFailure(.executionFailed)
                    }
                }
                gate.setOwnedTask(evaluationTask)
                let timeoutTask = Task { @MainActor in
                    do {
                        try await Task.sleep(for: timeout)
                        gate.finishFailure(.timedOut)
                    } catch {
                        // The gate cancels this task after the WebKit call completes.
                    }
                }
                gate.setTimeoutTask(timeoutTask)
            }
        }, onCancel: {
            cancellationBox.cancel()
        })
        guard !isInvalidated, requestGeneration == generation else { throw PTWebBridgeError.unavailable }
        return data
    }

    // English: Codable JavaScript calls avoid leaking dynamic dictionaries across the WebKit boundary.
    // Español: Las llamadas JavaScript Codable evitan pasar diccionarios dinámicos por el límite de WebKit.
    // 中文：Codable JavaScript 调用避免动态字典跨越 WebKit 边界。
    public func callAsyncJavaScript<Arguments: Encodable & Sendable,
                                    Response: Decodable & Sendable>(function: String,
                                                                      arguments: Arguments,
                                                                      as type: Response.Type) async throws -> Response {
        guard !isInvalidated else { throw PTWebBridgeError.unavailable }
        guard let webView else { throw PTWebBridgeError.unavailable }
        let encodedArguments = try JSONEncoder().encode(arguments)
        guard encodedArguments.count <= policy.maxPayloadBytes else { throw PTWebBridgeError.payloadTooLarge }
        guard outstandingRequests.count + outstandingScriptRequests.count < maximumOutstandingRequests else {
            throw PTWebBridgeError.unavailable
        }
        let object = try JSONSerialization.jsonObject(with: encodedArguments)
        let requestGeneration = generation
        let timeout = policy.timeout
        let requestID = UUID()
        let cancellationBox = PTWebBridgeCancellationBox<Data>()
        outstandingScriptRequests[requestID] = cancellationBox
        defer { outstandingScriptRequests.removeValue(forKey: requestID) }
        let data = try await withTaskCancellationHandler(operation: {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Data, Error>) in
                let gate = PTWebBridgeContinuationGate(continuation)
                cancellationBox.set(gate)
                guard !Task.isCancelled else {
                    cancellationBox.cancel()
                    return
                }
                let evaluationTask = Task { @MainActor [weak self, weak webView] in
                    guard let self, let webView else {
                        gate.finishFailure(.unavailable)
                        return
                    }
                    do {
                        let value = try await webView.callAsyncJavaScript("return (\(function))(argumentsValue);",
                                                                           arguments: ["argumentsValue": object],
                                                                           in: nil,
                                                                           contentWorld: .page)
                        gate.finishSuccess(try self.data(fromJavaScriptValue: value))
                    } catch {
                        gate.finishFailure(.executionFailed)
                    }
                }
                gate.setOwnedTask(evaluationTask)
                let timeoutTask = Task { @MainActor in
                    do {
                        try await Task.sleep(for: timeout)
                        gate.finishFailure(.timedOut)
                    } catch {
                        // The gate cancels this task after the WebKit call completes.
                    }
                }
                gate.setTimeoutTask(timeoutTask)
            }
        }, onCancel: {
            cancellationBox.cancel()
        })
        guard !isInvalidated, requestGeneration == generation else { throw PTWebBridgeError.unavailable }
        return try JSONDecoder().decode(type, from: data)
    }

    public func userContentController(_ userContentController: WKUserContentController,
                                      didReceive message: WKScriptMessage,
                                      replyHandler: @escaping @MainActor @Sendable (Any?, String?) -> Void) {
        guard message.name == Self.messageName,
              !isInvalidated,
              let dictionary = message.body as? [String: Any],
              let methodName = dictionary["method"] as? String else {
            replyHandler(nil, String(describing: PTWebBridgeError.methodNotAllowed))
            return
        }
        let method = PTWebMethod(methodName)
        guard policy.allows(method: method), let handler = handlers[methodName] else {
            replyHandler(nil, String(describing: PTWebBridgeError.methodNotAllowed))
            return
        }
        if policy.mainFrameOnly, message.frameInfo.isMainFrame == false {
            replyHandler(nil, String(describing: PTWebBridgeError.originNotAllowed))
            return
        }
        let origin = message.frameInfo.securityOrigin
        let port = origin.port > 0 ? ":\(origin.port)" : ""
        let originValue = "\(origin.protocol)://\(origin.host)\(port)"
        if !policy.allows(origin: originValue) {
            replyHandler(nil, String(describing: PTWebBridgeError.originNotAllowed))
            return
        }
        let payload: Data
        if let base64 = dictionary["payload"] as? String {
            do {
                payload = try decodeBase64Payload(base64)
            } catch let error as PTWebBridgeError {
                replyHandler(nil, String(describing: error))
                return
            } catch {
                replyHandler(nil, String(describing: PTWebBridgeError.invalidPayload))
                return
            }
        } else if dictionary["payload"] == nil {
            payload = Data()
        } else {
            replyHandler(nil, String(describing: PTWebBridgeError.invalidPayload))
            return
        }
        guard payload.count <= policy.maxPayloadBytes else {
            replyHandler(nil, String(describing: PTWebBridgeError.payloadTooLarge))
            return
        }
        let request = PTWebRequest(method: PTWebMethod(methodName), payload: payload)
        let requestGeneration = generation
        Task { @MainActor in
            do {
                let response = try await perform(handler: handler, request: request, generation: requestGeneration)
                guard requestGeneration == generation, !isInvalidated else {
                    replyHandler(nil, String(describing: PTWebBridgeError.unavailable))
                    return
                }
                replyHandler(["requestID": response.requestID.uuidString,
                              "payload": response.payload.base64EncodedString()], nil)
            } catch {
                replyHandler(nil, String(describing: error))
            }
        }
    }

    private func perform(handler: @escaping PTWebHandler,
                         request: PTWebRequest,
                         generation: UInt64) async throws -> PTWebResponse {
        guard !isInvalidated, generation == self.generation else { throw PTWebBridgeError.unavailable }
        guard outstandingRequests.count < maximumOutstandingRequests else {
            throw PTWebBridgeError.unavailable
        }
        let timeout = policy.timeout
        let requestID = request.requestID
        let cancellationBox = PTWebBridgeCancellationBox<PTWebResponse>()
        outstandingRequests[requestID] = cancellationBox

        do {
            let response = try await withTaskCancellationHandler(operation: {
                try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<PTWebResponse, Error>) in
                    let gate = PTWebBridgeContinuationGate(continuation)
                    cancellationBox.set(gate)
                    guard !Task.isCancelled else {
                        cancellationBox.cancel()
                        releaseOutstanding(requestID)
                        return
                    }

                    let handlerTask = Task { @MainActor [weak self] in
                        defer { self?.releaseOutstanding(requestID) }
                        do {
                            let response = try await handler(request)
                            guard let self,
                                  !self.isInvalidated,
                                  generation == self.generation else {
                                gate.finishFailure(.unavailable)
                                return
                            }
                            gate.finishSuccess(response)
                        } catch is CancellationError {
                            gate.finishFailure(.unavailable)
                        } catch {
                            gate.finishFailure(.executionFailed)
                        }
                    }
                    gate.setOwnedTask(handlerTask)

                    let timeoutTask = Task { @MainActor in
                        do {
                            try await Task.sleep(for: timeout)
                            gate.finishFailure(.timedOut)
                        } catch {
                            // Cancellation is expected when the handler completes or is replaced.
                        }
                    }
                    gate.setTimeoutTask(timeoutTask)
                }
            }, onCancel: {
                cancellationBox.cancel()
                Task { @MainActor [weak self] in
                    self?.releaseOutstanding(requestID)
                }
            })
            guard !isInvalidated, generation == self.generation else { throw PTWebBridgeError.unavailable }
            return response
        } catch {
            releaseOutstanding(requestID)
            throw error
        }
    }

    private func releaseOutstanding(_ requestID: UUID) {
        outstandingRequests.removeValue(forKey: requestID)
    }

    private func jsonLiteral(_ string: String) -> String {
        let data = (try? JSONEncoder().encode(string)) ?? Data("\"\"".utf8)
        return String(data: data, encoding: .utf8) ?? "\"\""
    }

    private func data(fromJavaScriptValue value: Any?) throws -> Data {
        if let dictionary = value as? [String: Any],
           let encodedPayload = dictionary["payload"] as? String {
            return try decodeBase64Payload(encodedPayload)
        }
        if let value = value as? String {
            do {
                return try decodeBase64Payload(value)
            } catch PTWebBridgeError.payloadTooLarge {
                throw PTWebBridgeError.payloadTooLarge
            } catch {
                let data = try JSONEncoder().encode(value)
                guard data.count <= policy.maxPayloadBytes else { throw PTWebBridgeError.payloadTooLarge }
                return data
            }
        }
        if value == nil { return Data("null".utf8) }
        if let value, JSONSerialization.isValidJSONObject(value) {
            return try JSONSerialization.data(withJSONObject: value)
        }
        if let value = value as? NSNumber {
            return try JSONSerialization.data(withJSONObject: value)
        }
        throw PTWebBridgeError.invalidPayload
    }

    private func decodeBase64Payload(_ value: String) throws -> Data {
        let encodedByteCount = value.utf8.count
        let maximumEncodedByteCount = ((policy.maxPayloadBytes + 2) / 3) * 4 + 4
        guard encodedByteCount <= maximumEncodedByteCount else {
            throw PTWebBridgeError.payloadTooLarge
        }
        guard !value.unicodeScalars.contains(where: { scalar in
            scalar.value > 0x7F || scalar.value == 0x09 || scalar.value == 0x0A || scalar.value == 0x0D || scalar.value == 0x20
        }),
              let data = Data(base64Encoded: value),
              data.count <= policy.maxPayloadBytes else {
            throw PTWebBridgeError.invalidPayload
        }
        return data
    }
}
