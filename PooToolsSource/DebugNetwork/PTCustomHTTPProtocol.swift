// English: URLProtocol forwards traffic and emits immutable observations only.
// Español: URLProtocol solo reenvía el tráfico y emite observaciones inmutables.
// 中文：URLProtocol 只转发流量并发布不可变观测结果。

import Foundation
#if SWIFT_PACKAGE
import PToolsDebugCore
import PToolsDebugNetworkCore
import ptools
#endif
import os.lock

private enum PTURLProtocolCaptureState: Equatable {
    case idle
    case running
    case finalized
}

private struct PTURLProtocolFinalizationSnapshot {
    let request: URLRequest
    let captureGeneration: UInt64?
    let startedAt: Date
    let responseDate: Date?
    let endedAt: Date
    let response: HTTPURLResponse?
    let responseData: Data
    let capturedBytes: Int64
    let metrics: PTNetworkTaskMetricsSnapshot?
    let redirects: [PTNetworkRedirectSnapshot]
}

// English: URLProtocol is an SDK callback boundary; its mutable state stays on one serial delegate queue.
// Español: URLProtocol es un límite de callbacks del SDK; su estado mutable vive en una cola serial del delegado.
// 中文：URLProtocol 属于 SDK 回调边界；其可变状态只在一个串行代理队列中访问。
final class PTCustomHTTPProtocol: URLProtocol, @unchecked Sendable {
    private static let requestProperty = "com.custom.http.protocol"
    private let bodyPolicy = PTNetworkBodyCapturePolicy()
    private let captureID = UUID()
    /// URLProtocol does not expose the session configuration that admitted a
    /// request.  Capturing the generation at instance creation gives an
    /// admitted A request a stable identity, so an A request that starts after
    /// a stop/restart cannot accidentally bind to generation B.
    private let admittedGeneration: UInt64?

    private var session: URLSession?
    private var dataTask: URLSessionDataTask?
    private var response: HTTPURLResponse?
    private var responseDate: Date?
    private var responseData = Data()
    private var capturedBytes: Int64 = 0
    private var startedAt = Date()
    private var endedAt: Date?
    private var metrics: PTNetworkTaskMetricsSnapshot?
    private var redirects: [PTNetworkRedirectSnapshot] = []
    private var captureState: PTURLProtocolCaptureState = .idle
    private var captureGeneration: UInt64?
    private let lifecycleLock = NSLock()

    override init(request: URLRequest,
                  cachedResponse: CachedURLResponse?,
                  client: URLProtocolClient?) {
        admittedGeneration = PTNetworkCaptureGenerationRegistry.currentGeneration
        super.init(request: request, cachedResponse: cachedResponse, client: client)
    }

    class func start() {
        _ = PTNetworkCaptureGenerationRegistry.start()
    }

    class func stop() {
        PTNetworkCaptureGenerationRegistry.stop()
    }

    class var isCaptureEnabled: Bool {
        PTNetworkCaptureGenerationRegistry.isEnabled
    }

    private class func canServeRequest(_ request: URLRequest) -> Bool {
        guard PTNetworkCaptureGenerationRegistry.isEnabled else { return false }
        // Studio batches are diagnostic transport, not business requests.
        // Ignore them even when URLSessionConfiguration was runtime-swizzled.
        guard request.value(forHTTPHeaderField: "X-PTStudio-Internal") != "1" else { return false }
        guard property(forKey: requestProperty, in: request) == nil else { return false }
        // Consuming or replaying an HTTP body stream would change the host's
        // upload semantics.  Leave stream-backed requests on Foundation's
        // native path instead of trying to observe them here.
        guard request.httpBodyStream == nil else { return false }
        guard let scheme = request.url?.scheme?.lowercased() else { return false }
        return scheme == "http" || scheme == "https"
    }

    override class func canInit(with request: URLRequest) -> Bool {
        canServeRequest(request)
    }

    override class func canInit(with task: URLSessionTask) -> Bool {
        guard let request = task.currentRequest else { return false }
        return canServeRequest(request)
    }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let mutableRequest = (request as NSURLRequest).mutableCopy() as? NSMutableURLRequest else {
            client?.urlProtocol(self, didFailWithError: URLError(.badURL))
            return
        }

        URLProtocol.setProperty(true, forKey: Self.requestProperty, in: mutableRequest)
        let requestToLaunch = mutableRequest as URLRequest
        lifecycleLock.lock()
        guard captureState == .idle else {
            lifecycleLock.unlock()
            client?.urlProtocol(self, didFailWithError: URLError(.cancelled))
            return
        }
        startedAt = Date()
        captureGeneration = admittedGeneration.flatMap {
            PTNetworkCaptureGenerationRegistry.isCurrent($0) ? $0 : nil
        }
        captureState = .running
        lifecycleLock.unlock()

        // The forwarding session is deliberately default rather than
        // ephemeral: the capture layer must not silently change the host's
        // cookie/cache behavior.  The custom protocol is removed from this
        // private session to avoid recursion.
        let configuration = URLSessionConfiguration.default
        configuration.protocolClasses = (configuration.protocolClasses ?? []).filter { $0 != Self.self }
        let delegateQueue = OperationQueue()
        delegateQueue.maxConcurrentOperationCount = 1
        let session = URLSession(configuration: configuration, delegate: self, delegateQueue: delegateQueue)
        let dataTask = session.dataTask(with: requestToLaunch)
        lifecycleLock.lock()
        guard captureState == .running else {
            lifecycleLock.unlock()
            session.invalidateAndCancel()
            return
        }
        self.session = session
        self.dataTask = dataTask
        lifecycleLock.unlock()
        dataTask.resume()
    }

    override func stopLoading() {
        let task = lifecycleLock.withLock { dataTask }
        task?.cancel()
        finalize(error: URLError(.cancelled), completion: .cancelled)
    }

    private func append(_ data: Data) {
        lifecycleLock.lock()
        guard captureState == .running,
              let generation = captureGeneration,
              PTNetworkCaptureGenerationRegistry.isCurrent(generation) else {
            lifecycleLock.unlock()
            return
        }
        capturedBytes += Int64(data.count)
        let remaining = bodyPolicy.absoluteCaptureLimit - responseData.count
        if remaining > 0 {
            responseData.append(contentsOf: data.prefix(remaining))
        }
        lifecycleLock.unlock()
    }

    private func finalize(error: Error?, completion: PTNetworkCaptureCompletion) {
        let finalization: PTURLProtocolFinalizationSnapshot? = lifecycleLock.withLock {
            guard captureState != .finalized else { return nil }
            captureState = .finalized
            let endedAt = Date()
            return PTURLProtocolFinalizationSnapshot(request: request,
                                                     captureGeneration: captureGeneration,
                                                     startedAt: startedAt,
                                                     responseDate: responseDate,
                                                     endedAt: endedAt,
                                                     response: response,
                                                     responseData: responseData,
                                                     capturedBytes: capturedBytes,
                                                     metrics: metrics,
                                                     redirects: redirects)
        }
        guard let finalization else { return }

        // URLProtocol has exactly one terminal owner. stopLoading and the
        // delegate completion callback may race, but only the first caller can
        // notify the client and publish a capture.
        if let error {
            client?.urlProtocol(self, didFailWithError: error)
        } else {
            client?.urlProtocolDidFinishLoading(self)
        }

        // Invalidate even when the global capture switch was turned off while
        // this request was finishing.  Capture policy must not decide whether
        // the private forwarding session is released.
        let sessionToInvalidate = lifecycleLock.withLock { () -> URLSession? in
            let value = session
            session = nil
            dataTask = nil
            return value
        }
        sessionToInvalidate?.finishTasksAndInvalidate()

        guard let captureGeneration = finalization.captureGeneration,
              PTNetworkCaptureGenerationRegistry.isCurrent(captureGeneration) else {
            return
        }

        let requestSnapshot = PTNetworkRequestSnapshot(request: finalization.request,
                                                       startedAt: finalization.startedAt,
                                                       bodyPolicy: bodyPolicy,
                                                       fileNamespace: UUID().uuidString)
        let responseSnapshot = finalization.response.map { value in
            let body = PTNetworkBodyCapture.make(data: finalization.responseData,
                                                 totalBytes: finalization.capturedBytes,
                                                 policy: bodyPolicy,
                                                 fileNamespace: UUID().uuidString)
            return PTNetworkCaptureResponseSnapshot(statusCode: value.statusCode,
                                             headers: value.allHeaderFields.reduce(into: [:]) { result, pair in
                                                 result[String(describing: pair.key)] = String(describing: pair.value)
                                             },
                                             mimeType: value.mimeType,
                                             body: body)
        }
        let captureError = error.map(PTNetworkCaptureError.init)
        let record = PTNetworkCaptureRecord(id: captureID,
                                            request: requestSnapshot,
                                            response: responseSnapshot,
                                            timing: PTNetworkTiming(startedAt: finalization.startedAt,
                                                                   responseAt: finalization.responseDate,
                                                                   endedAt: finalization.endedAt),
                                            metrics: finalization.metrics,
                                            error: captureError,
                                            source: .urlProtocol,
                                            completion: completion,
                                            phase: .finalized,
                                            redirects: finalization.redirects,
                                            captureGeneration: captureGeneration)
        let redacted = record.redacted()
        let payload: [String: String] = [
            "requestID": record.id.uuidString,
            "method": record.request.method,
            "url": redacted.request.url.absoluteString,
            "statusCode": String(record.response?.statusCode ?? 0),
            "responseBytes": String(record.response?.body.totalBytes ?? 0),
            "duration": String(record.timing.duration ?? 0),
            "source": record.source.rawValue,
            "completion": completion.rawValue
        ]

        Task {
            guard await PTNetworkCaptureCenter.shared.recordIfCurrent(
                record,
                generation: captureGeneration) != nil else { return }
            await MainActor.run {
                var payload = payload
                payload["captureGeneration"] = String(captureGeneration)
                PTDebugEventCenter.shared.publish(
                    PTDebugEvent(name: "network.request", source: "urlprotocol", payload: payload)
                )
            }
        }
    }
}

extension PTCustomHTTPProtocol: URLSessionDataDelegate {
    func urlSession(_ session: URLSession,
                    task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest,
                    completionHandler: @escaping (URLRequest?) -> Void) {
        guard isActive else {
            completionHandler(nil)
            return
        }
        if let from = task.currentRequest?.url, let to = request.url {
            lifecycleLock.withLock {
                guard captureState == .running else { return }
                redirects.append(PTNetworkRedirectSnapshot(from: from,
                                                           to: to,
                                                           statusCode: response.statusCode))
            }
        }
        client?.urlProtocol(self, wasRedirectedTo: request, redirectResponse: response)
        // The URLProtocol client is the single redirect owner. Passing the
        // request to URLSession as well would replay the redirect and produce
        // duplicate callbacks/records (especially for POST 307/308).
        completionHandler(nil)
    }

    func urlSession(_ session: URLSession,
                    dataTask: URLSessionDataTask,
                    didReceive response: URLResponse,
                    completionHandler: @escaping (URLSession.ResponseDisposition) -> Void) {
        guard isActive else {
            completionHandler(.cancel)
            return
        }
        lifecycleLock.withLock {
            guard captureState == .running else { return }
            self.response = response as? HTTPURLResponse
            responseDate = Date()
        }
        // Let the host URLSession apply its normal cache policy.  The
        // forwarding session is observational and must not force every
        // response out of the URL cache.
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .allowed)
        completionHandler(.allow)
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        guard isActive else { return }
        client?.urlProtocol(self, didLoad: data)
        append(data)
        if let startedAt = responseDate {
            let elapsed = Date().timeIntervalSince(startedAt)
            if elapsed > 0 {
                Task { await PTNetworkThroughputMeter.shared.addDownloadSpeed(Double(data.count) / elapsed) }
            }
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didFinishCollecting metrics: URLSessionTaskMetrics) {
        guard isActive else { return }
        lifecycleLock.withLock {
            guard captureState == .running else { return }
            self.metrics = PTNetworkTaskMetricsSnapshot(metrics: metrics)
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        let completion: PTNetworkCaptureCompletion
        if let error {
            completion = (error as NSError).code == NSURLErrorCancelled ? .cancelled : .failed
        } else {
            completion = .completed
        }
        finalize(error: error, completion: completion)
    }
}

private extension PTCustomHTTPProtocol {
    var isActive: Bool {
        lifecycleLock.withLock { captureState == .running }
    }
}

private extension NSLock {
    func withLock<T>(_ body: () throws -> T) rethrows -> T {
        lock()
        defer { unlock() }
        return try body()
    }
}

private extension PTNetworkTaskMetricsSnapshot {
    init(metrics: URLSessionTaskMetrics) {
        let transaction = metrics.transactionMetrics.last
        func duration(_ start: Date?, _ end: Date?) -> Duration? {
            guard let start, let end else { return nil }
            return .seconds(max(0, end.timeIntervalSince(start)))
        }

        let requestStart = transaction?.requestStartDate
        let requestEnd = transaction?.requestEndDate
        let responseStart = transaction?.responseStartDate
        let responseEnd = transaction?.responseEndDate
        self.init(dnsDuration: duration(transaction?.domainLookupStartDate, transaction?.domainLookupEndDate),
                  connectDuration: duration(transaction?.connectStartDate, transaction?.connectEndDate),
                  secureConnectionDuration: duration(transaction?.secureConnectionStartDate, transaction?.secureConnectionEndDate),
                  requestDuration: duration(requestStart, requestEnd),
                  ttfb: duration(requestEnd, responseStart),
                  responseDuration: duration(responseStart, responseEnd),
                  redirectCount: max(0, metrics.transactionMetrics.count - 1),
                  protocolName: transaction?.networkProtocolName,
                  isReusedConnection: transaction?.isReusedConnection ?? false,
                  isProxyConnection: transaction?.isProxyConnection ?? false)
    }
}

// English: Keep the historical actor as the storage owner; the correctly named API below is a source-compatible alias.
// Español: Conserva el actor histórico como dueño del almacenamiento; la API con nombre correcto es un alias compatible.
// 中文：保留历史 Actor 作为存储所有者，规范命名 API 通过类型别名保持源码兼容。
public actor PTNetworkSpeedMonitor {
    public static let shared = PTNetworkSpeedMonitor()

    private var downloadSpeeds: [Double] = [0]
    private var uploadSpeeds: [Double] = [0]

    private init() {}

    public func getDownloadSpeeds() -> [Double] { downloadSpeeds }
    public func getUploadSpeeds() -> [Double] { uploadSpeeds }

    public func addDownloadSpeed(_ speed: Double) {
        downloadSpeeds.append(speed)
        if downloadSpeeds.count > 60 { downloadSpeeds.removeFirst(downloadSpeeds.count - 60) }
    }

    public func addUploadSpeed(_ speed: Double) {
        uploadSpeeds.append(speed)
        if uploadSpeeds.count > 60 { uploadSpeeds.removeFirst(uploadSpeeds.count - 60) }
    }

    public func averageDownloadSpeed() -> Double {
        guard !downloadSpeeds.isEmpty else { return 0 }
        return downloadSpeeds.reduce(0, +) / Double(downloadSpeeds.count)
    }

    public func averageUploadSpeed() -> Double {
        guard !uploadSpeeds.isEmpty else { return 0 }
        return uploadSpeeds.reduce(0, +) / Double(uploadSpeeds.count)
    }

    public func clearSpeeds() {
        downloadSpeeds = [0]
        uploadSpeeds = [0]
    }
}

// English: Canonical name for new code without duplicating the actor or its state.
// Español: Nombre canónico para el código nuevo sin duplicar el actor ni su estado.
// 中文：新代码使用的规范名称，不复制 Actor 和状态。
public typealias PTNetworkThroughputMeter = PTNetworkSpeedMonitor
