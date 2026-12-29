// English: Actor-backed HTTP/1.1 server and Network.framework transport.
// Español: Servidor HTTP/1.1 respaldado por actores y transporte Network.framework.
// 中文：基于 Actor 和 Network.framework 的 HTTP/1.1 服务器。

import Foundation
import UniformTypeIdentifiers
import Security
@preconcurrency import Network

private struct PTHTTPRoute: Sendable {
    let method: PTHTTPMethod
    let path: String
    let priority: Int
    let order: UInt64
    let handler: PTHTTPHandler

    var segments: [Substring] { path.split(separator: "/", omittingEmptySubsequences: true) }

    func match(_ requestPath: String) -> (score: Int, parameters: [String: String])? {
        let routeSegments = segments
        let requestSegments = requestPath.split(separator: "/", omittingEmptySubsequences: true)
        var parameters: [String: String] = [:]
        var index = 0
        while index < routeSegments.count {
            let routeSegment = routeSegments[index]
            if routeSegment.first == "*" {
                let name = String(routeSegment.dropFirst())
                parameters[name] = requestSegments.dropFirst(index).map(String.init).joined(separator: "/")
                return (score: 100 + priority, parameters: parameters)
            }
            guard index < requestSegments.count else { return nil }
            let requestSegment = String(requestSegments[index])
            if routeSegment.first == ":" {
                parameters[String(routeSegment.dropFirst())] = requestSegment
            } else if routeSegment != Substring(requestSegment) {
                return nil
            }
            index += 1
        }
        guard index == requestSegments.count else { return nil }
        let exactness = routeSegments.reduce(0) { score, segment in score + (segment.first == ":" ? 10 : 20) }
        return (score: exactness + priority, parameters: parameters)
    }
}

private struct PTHTTPRouterSnapshot: Sendable {
    let routes: [PTHTTPRoute]

    func resolve(_ request: PTHTTPRequest) -> (PTHTTPRoute, [String: String])? {
        let candidates = routes.compactMap { route -> (PTHTTPRoute, [String: String], Int)? in
            guard route.method == request.method || (request.method == .head && route.method == .get) else { return nil }
            guard let match = route.match(request.path) else { return nil }
            return (route, match.parameters, match.score)
        }
        return candidates.sorted {
            if $0.2 != $1.2 { return $0.2 > $1.2 }
            return $0.0.order < $1.0.order
        }.first.map { ($0.0, $0.1) }
    }

    func allowedMethods(for path: String) -> [PTHTTPMethod] {
        routes.filter { $0.match(path) != nil }.map(\.method).reduce(into: []) { result, method in
            if !result.contains(method) { result.append(method) }
        }
    }
}

private final class PTHTTPNetworkConnectionTransport: @unchecked Sendable {
    let connection: NWConnection
    let queue: DispatchQueue
    let remoteEndpoint: String?
    let isLoopback: Bool

    init(connection: NWConnection) {
        self.connection = connection
        queue = DispatchQueue(label: "com.pootools.http.connection.\(UUID().uuidString)", qos: .userInitiated)
        remoteEndpoint = Self.endpointDescription(connection.endpoint)
        isLoopback = Self.isLoopbackEndpoint(connection.endpoint)
    }

    func start(onState: @escaping @Sendable (Bool, String?) -> Void) {
        connection.stateUpdateHandler = { state in
            switch state {
            case .ready: onState(true, nil)
            case .failed(let error): onState(false, error.localizedDescription)
            case .cancelled: onState(false, "cancelled")
            default: break
            }
        }
        connection.start(queue: queue)
    }

    func receive(_ handler: @escaping @Sendable (Data?, Bool, String?) -> Void) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 64 * 1024) { content, _, complete, error in
            handler(content, complete, error?.localizedDescription)
        }
    }

    func send(_ data: Data) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            connection.send(content: data, completion: .contentProcessed { error in
                if let error { continuation.resume(throwing: PTHTTPServerError.listenerFailed(error.localizedDescription)) }
                else { continuation.resume(returning: ()) }
            })
        }
    }

    func cancel() { connection.cancel() }

    private static func endpointDescription(_ endpoint: NWEndpoint) -> String? {
        switch endpoint {
        case .hostPort(let host, let port): return "\(host):\(port)"
        default: return nil
        }
    }

    private static func isLoopbackEndpoint(_ endpoint: NWEndpoint) -> Bool {
        switch endpoint {
        case .hostPort(let host, _):
            let value = host.debugDescription.lowercased()
            return value == "127.0.0.1" || value == "localhost" || value == "::1" || value.contains("::1")
        default: return false
        }
    }
}

private enum PTHTTPListenerEvent: Sendable {
    case ready
    case failed(String)
    case cancelled
}

public actor PTHTTPServer {
    public private(set) var state: PTHTTPServerState = .stopped

    private let configuration: PTHTTPServerConfiguration
    private var listener: NWListener?
    private var startContinuation: CheckedContinuation<PTHTTPServerEndpoint, Error>?
    private var routes: [PTHTTPRoute] = []
    private var middlewares: [any PTHTTPMiddleware] = []
    private var nextRouteOrder: UInt64 = 0
    private var connections: [UUID: PTHTTPConnection] = [:]
    private var metrics = PTHTTPServerMetrics()
    private var endpoint: PTHTTPServerEndpoint?
    private var isStopping = false
    // Every listener attempt owns a generation.  Network.framework may deliver
    // a late state callback after cancel; that callback must never mutate the
    // state of a newer listener attempt.
    private var listenerGeneration: UInt64 = 0
    private var startContinuationGeneration: UInt64?

    public init(configuration: PTHTTPServerConfiguration = PTHTTPServerConfiguration()) {
        self.configuration = configuration
    }

    public func get(_ path: String, priority: Int = 0, handler: @escaping PTHTTPHandler) {
        register(method: .get, path: path, priority: priority, handler: handler)
    }

    public func head(_ path: String, priority: Int = 0, handler: @escaping PTHTTPHandler) {
        register(method: .head, path: path, priority: priority, handler: handler)
    }

    public func post(_ path: String, priority: Int = 0, handler: @escaping PTHTTPHandler) {
        register(method: .post, path: path, priority: priority, handler: handler)
    }

    public func put(_ path: String, priority: Int = 0, handler: @escaping PTHTTPHandler) {
        register(method: .put, path: path, priority: priority, handler: handler)
    }

    public func patch(_ path: String, priority: Int = 0, handler: @escaping PTHTTPHandler) {
        register(method: .patch, path: path, priority: priority, handler: handler)
    }

    public func delete(_ path: String, priority: Int = 0, handler: @escaping PTHTTPHandler) {
        register(method: .delete, path: path, priority: priority, handler: handler)
    }

    public func options(_ path: String, priority: Int = 0, handler: @escaping PTHTTPHandler) {
        register(method: .options, path: path, priority: priority, handler: handler)
    }

    public func sse(_ path: String, priority: Int = 0,
                    handler: @escaping @Sendable (PTHTTPRequest) async throws -> PTHTTPSSEStream) {
        get(path, priority: priority) { request in
            PTHTTPResponse.sse(try await handler(request))
        }
    }

    public func use(_ middleware: any PTHTTPMiddleware) { middlewares.append(middleware) }

    public func serveDirectory(_ path: String = "/*path", directory: URL, index: String? = "index.html",
                               symlinkPolicy: PTHTTPSymlinkPolicy = .deny) {
        let handler = PTHTTPStaticFileHandler(root: directory, indexFile: index, symlinkPolicy: symlinkPolicy)
        get(path) { request in try await handler.handle(request: request) }
        if path != "/" {
            get("/") { request in try await handler.handle(request: request) }
        }
    }

    public func start() async throws -> PTHTTPServerEndpoint {
        guard listener == nil else { throw PTHTTPServerError.alreadyRunning }
        guard configuration.port <= 65_535 else { throw PTHTTPServerError.invalidConfiguration("端口无效 / Invalid port / Puerto inválido") }
        listenerGeneration &+= 1
        let generation = listenerGeneration
        let parameters = try makeParameters()
        let listener: NWListener
        if configuration.port == 0 {
            listener = try NWListener(using: parameters)
        } else {
            guard let requestedPort = NWEndpoint.Port(rawValue: configuration.port) else {
                throw PTHTTPServerError.invalidConfiguration("端口无效 / Invalid port / Puerto inválido")
            }
            listener = try NWListener(using: parameters, on: requestedPort)
        }
        if let serviceName = configuration.serviceName {
            listener.service = NWListener.Service(name: serviceName, type: configuration.serviceType ?? "_ptools-http._tcp")
        }
        self.listener = listener
        isStopping = false
        state = .starting
        listener.stateUpdateHandler = { [weak self] (value: NWListener.State) in
            let event: PTHTTPListenerEvent
            switch value {
            case .ready: event = .ready
            case .failed(let error): event = .failed(error.localizedDescription)
            case .cancelled: event = .cancelled
            default: return
            }
            Task { await self?.handleListenerEvent(event, generation: generation) }
        }
        listener.newConnectionHandler = { [weak self] (connection: NWConnection) in
            let transport = PTHTTPNetworkConnectionTransport(connection: connection)
            Task { await self?.accept(transport, generation: generation) }
        }
        return try await withTaskCancellationHandler(operation: {
            try await withCheckedThrowingContinuation { continuation in
                guard generation == listenerGeneration, self.listener != nil else {
                    continuation.resume(throwing: PTHTTPServerError.cancelled)
                    return
                }
                startContinuation = continuation
                startContinuationGeneration = generation
                listener.start(queue: DispatchQueue(label: "com.pootools.http.listener", qos: .userInitiated))
            }
        }, onCancel: {
            Task { await self.cancelStart(generation: generation) }
        })
    }

    public func stop() async {
        guard listener != nil else { return }
        state = .stopping
        isStopping = true
        listener?.cancel()
        if !connections.isEmpty {
            try? await ContinuousClock().sleep(for: configuration.shutdownGracePeriod)
        }
        await forceStop()
    }

    public func forceStop() async {
        listenerGeneration &+= 1
        let oldConnections = Array(connections.values)
        let oldListener = listener
        let oldContinuation = startContinuation
        connections.removeAll()
        startContinuation = nil
        startContinuationGeneration = nil
        if let oldContinuation {
            oldContinuation.resume(throwing: PTHTTPServerError.cancelled)
        }
        oldListener?.cancel()
        for connection in oldConnections { await connection.stop() }
        listener = nil
        endpoint = nil
        state = .stopped
        isStopping = false
    }

    public func currentMetrics() -> PTHTTPServerMetrics { metrics }

    fileprivate func process(_ request: PTHTTPRequest) async -> PTHTTPResponse {
        metrics = PTHTTPServerMetrics(activeConnections: metrics.activeConnections, totalConnections: metrics.totalConnections,
                                      totalRequests: metrics.totalRequests + 1, bytesReceived: metrics.bytesReceived + UInt64(request.body.byteCount),
                                      bytesSent: metrics.bytesSent, parseErrors: metrics.parseErrors, activeSSEClients: metrics.activeSSEClients)
        let snapshot = PTHTTPRouterSnapshot(routes: routes)
        guard let resolution = snapshot.resolve(request) else {
            let methods = snapshot.allowedMethods(for: request.path)
            if !methods.isEmpty {
                return PTHTTPResponse.error(.methodNotAllowed).withHeader("Allow", methods.map(\.rawValue).joined(separator: ", "))
            }
            return .error(.notFound)
        }
        let enriched = PTHTTPRequest(id: request.id, method: request.method, scheme: request.scheme,
                                     authority: request.authority, path: request.path, query: request.query,
                                     headers: request.headers, body: request.body, httpVersion: request.httpVersion,
                                     remoteEndpoint: request.remoteEndpoint, parameters: resolution.1, trailers: request.trailers)
        var next: PTHTTPNext = { request in try await resolution.0.handler(request) }
        for middleware in middlewares.reversed() {
            let current = next
            next = { request in try await middleware.handle(request: request, next: current) }
        }
        do {
            return try await next(enriched)
        } catch let error as PTHTTPParserError {
            return .error(error.status, message: error.message)
        } catch let error as PTHTTPServerError {
            return .error(.serviceUnavailable, message: error.localizedDescription)
        } catch {
            return .error(.internalServerError)
        }
    }

    private func register(method: PTHTTPMethod, path: String, priority: Int, handler: @escaping PTHTTPHandler) {
        let normalized = path.isEmpty ? "/" : (path.hasPrefix("/") ? path : "/" + path)
        routes.append(PTHTTPRoute(method: method, path: normalized, priority: priority, order: nextRouteOrder, handler: handler))
        nextRouteOrder += 1
    }

    private func makeParameters() throws -> NWParameters {
        switch configuration.tls {
        case .disabled:
            return NWParameters.tcp
        case .identity(let identity):
            let tls = NWProtocolTLS.Options()
            guard let secIdentity = sec_identity_create(identity.value) else {
                throw PTHTTPServerError.invalidConfiguration("TLS 身份无效 / Invalid TLS identity / Identidad TLS inválida")
            }
            sec_protocol_options_set_local_identity(tls.securityProtocolOptions, secIdentity)
            return NWParameters(tls: tls, tcp: NWProtocolTCP.Options())
        }
    }

    private func cancelStart(generation: UInt64) {
        guard generation == listenerGeneration,
              startContinuationGeneration == generation else { return }
        listenerGeneration &+= 1
        listener?.cancel()
        startContinuation?.resume(throwing: PTHTTPServerError.cancelled)
        startContinuation = nil
        startContinuationGeneration = nil
        listener = nil
        endpoint = nil
        state = .stopped
        isStopping = false
    }

    private func handleListenerEvent(_ event: PTHTTPListenerEvent, generation: UInt64) {
        guard generation == listenerGeneration else { return }
        switch event {
        case .ready:
            let port = listener?.port?.rawValue ?? configuration.port
            let scheme = configuration.tls.isEnabled ? "https" : "http"
            let urls = ["\(scheme)://127.0.0.1:\(port)", "\(scheme)://localhost:\(port)"].compactMap(URL.init(string:))
            let endpoint = PTHTTPServerEndpoint(port: port, urls: urls, bonjourName: configuration.serviceName)
            self.endpoint = endpoint
            state = .ready(endpoint)
            startContinuation?.resume(returning: endpoint)
            startContinuation = nil
            startContinuationGeneration = nil
        case .failed(let message):
            listener = nil
            state = .failed(message)
            startContinuation?.resume(throwing: PTHTTPServerError.listenerFailed(message))
            startContinuation = nil
            startContinuationGeneration = nil
        case .cancelled:
            if state == .starting, startContinuationGeneration == generation {
                state = .failed("监听器被取消 / Listener cancelled / El listener fue cancelado")
                startContinuation?.resume(throwing: PTHTTPServerError.cancelled)
                startContinuation = nil
                startContinuationGeneration = nil
            }
        }
    }

    private func accept(_ transport: PTHTTPNetworkConnectionTransport, generation: UInt64) async {
        guard generation == listenerGeneration, !isStopping, listener != nil,
              connections.count < configuration.maxConnections else {
            transport.cancel()
            return
        }
        if configuration.bindScope == .loopback, !transport.isLoopback {
            transport.cancel()
            return
        }
        let id = UUID()
        let connection = PTHTTPConnection(id: id, transport: transport, server: self, configuration: configuration)
        connections[id] = connection
        metrics = PTHTTPServerMetrics(activeConnections: connections.count, totalConnections: metrics.totalConnections + 1,
                                      totalRequests: metrics.totalRequests, bytesReceived: metrics.bytesReceived,
                                      bytesSent: metrics.bytesSent, parseErrors: metrics.parseErrors, activeSSEClients: metrics.activeSSEClients)
        await connection.start()
    }

    fileprivate func removeConnection(_ id: UUID, bytesSent: UInt64 = 0, parseError: Bool = false) {
        connections[id] = nil
        metrics = PTHTTPServerMetrics(activeConnections: connections.count, totalConnections: metrics.totalConnections,
                                      totalRequests: metrics.totalRequests, bytesReceived: metrics.bytesReceived,
                                      bytesSent: metrics.bytesSent + bytesSent, parseErrors: metrics.parseErrors + (parseError ? 1 : 0),
                                      activeSSEClients: metrics.activeSSEClients)
    }

    fileprivate func startSSEClient() {
        metrics = PTHTTPServerMetrics(activeConnections: metrics.activeConnections, totalConnections: metrics.totalConnections,
                                      totalRequests: metrics.totalRequests, bytesReceived: metrics.bytesReceived,
                                      bytesSent: metrics.bytesSent, parseErrors: metrics.parseErrors,
                                      activeSSEClients: metrics.activeSSEClients + 1)
    }

    fileprivate func finishSSEClient() {
        metrics = PTHTTPServerMetrics(activeConnections: metrics.activeConnections, totalConnections: metrics.totalConnections,
                                      totalRequests: metrics.totalRequests, bytesReceived: metrics.bytesReceived,
                                      bytesSent: metrics.bytesSent, parseErrors: metrics.parseErrors,
                                      activeSSEClients: max(0, metrics.activeSSEClients - 1))
    }
}

private extension PTHTTPTLSConfiguration {
    var isEnabled: Bool {
        if case .identity = self { return true }
        return false
    }
}

private extension PTHTTPResponse {
    func withHeader(_ name: String, _ value: String) -> Self {
        var result = self
        result.headers = result.headers.setting(value, for: name)
        return result
    }
}

private enum PTHTTPResponseWriteError: Error {
    case fileShortRead
    case fileChanged
    case invalidHeader
}

private final class PTHTTPBodyLease: @unchecked Sendable {
    private let lock = NSLock()
    private let body: PTHTTPRequestBody
    private var didCleanup = false

    init(_ body: PTHTTPRequestBody) {
        self.body = body
    }

    func cleanup() {
        let shouldCleanup = lock.withLock {
            guard !didCleanup else { return false }
            didCleanup = true
            return true
        }
        guard shouldCleanup else { return }
        if case .file(let url) = body {
            try? FileManager.default.removeItem(at: url)
        }
    }

    deinit { cleanup() }
}

private actor PTHTTPConnection {
    private let id: UUID
    private let transport: PTHTTPNetworkConnectionTransport
    private let server: PTHTTPServer
    private let configuration: PTHTTPServerConfiguration
    private var parser: PTHTTPParser
    private var requestCount = 0
    private var closed = false
    private var sentBytes: UInt64 = 0
    private var idleTask: Task<Void, Never>?

    init(id: UUID, transport: PTHTTPNetworkConnectionTransport, server: PTHTTPServer, configuration: PTHTTPServerConfiguration) {
        self.id = id
        self.transport = transport
        self.server = server
        self.configuration = configuration
        parser = PTHTTPParser(limits: configuration.parserLimits, maximumBodyBytes: configuration.maxBodyBytes,
                              bodyFileThreshold: configuration.bodyFileThreshold, remoteEndpoint: transport.remoteEndpoint)
    }

    func start() {
        transport.start { [weak self] ready, error in
            Task { await self?.transportStateChanged(ready: ready, error: error) }
        }
    }

    func stop() {
        close()
    }

    private func transportStateChanged(ready: Bool, error: String?) async {
        guard !closed else { return }
        if ready {
            receiveNext()
        } else if error != nil {
            close()
        }
    }

    private func receiveNext() {
        guard !closed else { return }
        armIdleTimeout()
        transport.receive { [weak self] data, complete, error in
            Task { await self?.received(data: data, complete: complete, error: error) }
        }
    }

    private func received(data: Data?, complete: Bool, error: String?) async {
        guard !closed else { return }
        idleTask?.cancel()
        idleTask = nil
        if let data, !data.isEmpty {
            do {
                let requests = try parser.append(data)
                for request in requests {
                    requestCount += 1
                    let keepAlive = shouldKeepAlive(request)
                    let response = await process(request)
                    do {
                        let responseKeepAlive = try await write(response,
                                                                headOnly: request.method == .head,
                                                                keepAlive: keepAlive,
                                                                httpVersion: request.httpVersion)
                        if !responseKeepAlive {
                            close()
                            return
                        }
                    } catch {
                        close()
                        return
                    }
                    if !keepAlive || requestCount >= configuration.maxRequestsPerConnection {
                        close()
                        return
                    }
                }
            } catch let parserError as PTHTTPParserError {
                let response = PTHTTPResponse.error(parserError.status, message: parserError.message)
                _ = try? await write(response, headOnly: false, keepAlive: false)
                cleanupParserFiles()
                await server.removeConnection(id, bytesSent: sentBytes, parseError: true)
                closeTransportOnly()
                return
            } catch {
                cleanupParserFiles()
                close()
                return
            }
        }
        if complete || error != nil {
            close()
        } else {
            receiveNext()
        }
    }

    private func process(_ request: PTHTTPRequest) async -> PTHTTPResponse {
        guard let timeout = configuration.handlerTimeout else {
            let lease = PTHTTPBodyLease(request.body)
            defer { lease.cleanup() }
            return await server.process(request)
        }

        let race = PTHTTPResponseRace()
        let lease = PTHTTPBodyLease(request.body)
        let handlerTask = Task { [server, request, lease] in
            defer { lease.cleanup() }
            let response = await server.process(request)
            await race.resolve(response)
        }
        let timeoutTask = Task {
            do {
                try await ContinuousClock().sleep(for: timeout)
                await race.resolve(.error(.requestTimeout))
            } catch {
                // English: Cancellation is expected when the handler finishes first.
                // Español: La cancelación es esperada cuando el manejador termina primero.
                // 中文：处理器先完成时，取消超时任务是正常路径。
            }
        }
        let response = await race.wait()
        handlerTask.cancel()
        timeoutTask.cancel()
        return response
    }

    private func shouldKeepAlive(_ request: PTHTTPRequest) -> Bool {
        let connection = request.headers.firstValue(for: "Connection")?.lowercased()
        if request.httpVersion == "HTTP/1.0" { return connection?.contains("keep-alive") == true }
        return connection?.contains("close") != true
    }

    @discardableResult
    private func write(_ response: PTHTTPResponse,
                       headOnly: Bool,
                       keepAlive: Bool,
                       httpVersion: String = "HTTP/1.1") async throws -> Bool {
        guard Self.isValidReasonPhrase(response.status.reasonPhrase) else {
            throw PTHTTPResponseWriteError.invalidHeader
        }
        try Self.validateResponseHeaders(response.headers)
        var headers = response.headers
        let bodyLength: UInt64?
        switch response.body {
        case .empty: bodyLength = 0
        case .data(let data): bodyLength = UInt64(data.count)
        case .text(let text, let encoding): bodyLength = UInt64(text.data(using: encoding)?.count ?? 0)
        case .file(let file): bodyLength = file.length
        case .stream, .sse: bodyLength = nil
        }

        let statusForbidsBody = (100...199).contains(response.status.rawValue) ||
            response.status.rawValue == 204 || response.status.rawValue == 304
        let isStreamBody: Bool = {
            guard !statusForbidsBody else { return false }
            switch response.body {
            case .stream, .sse: return true
            default: return false
            }
        }()
        let canUseChunkedFraming = httpVersion != "HTTP/1.0"
        let effectiveKeepAlive = keepAlive && !(isStreamBody && !canUseChunkedFraming)
        if statusForbidsBody {
            // RFC 9110 forbids a message body, Content-Length, and framing for
            // 1xx/204/304 responses. The writer, not individual handlers, owns this.
            headers = headers.removing("Content-Length").removing("Transfer-Encoding")
        } else if let bodyLength {
            // A known-length body always wins over handler-supplied framing.
            headers = headers.removing("Transfer-Encoding")
                .setting(String(bodyLength), for: "Content-Length")
        } else if headOnly {
            // HEAD has the metadata of the selected representation but never
            // carries a body.  Unknown-length streams cannot safely advertise
            // chunk framing for a body that will not be sent.
            headers = headers.removing("Content-Length").removing("Transfer-Encoding")
        } else {
            // HTTP/1.1 streams are emitted as chunks. HTTP/1.0 has no chunked
            // framing, so the connection is closed after the raw stream ends.
            headers = headers.removing("Content-Length")
            if canUseChunkedFraming {
                headers = headers.setting("chunked", for: "Transfer-Encoding")
            } else {
                headers = headers.removing("Transfer-Encoding")
            }
        }
        if !effectiveKeepAlive { headers = headers.setting("close", for: "Connection") }
        if !headers.contains("Date") { headers = headers.setting(Self.httpDate(Date()), for: "Date") }
        if !headers.contains("Server") { headers = headers.setting("PToolsHTTPServer", for: "Server") }
        let statusLine = "\(httpVersion) \(response.status.rawValue) \(response.status.reasonPhrase)\r\n"
        let headerData = Data((statusLine + headers.serialized() + "\r\n").utf8)
        try await transport.send(headerData)
        sentBytes += UInt64(headerData.count)
        guard !headOnly, !statusForbidsBody else { return effectiveKeepAlive }
        switch response.body {
        case .empty: break
        case .data(let data): try await sendData(data)
        case .text(let text, let encoding): try await sendData(text.data(using: encoding) ?? Data())
        case .file(let file): try await sendFile(file)
        case .stream(let stream):
            for try await chunk in stream {
                guard !chunk.isEmpty else { continue }
                if canUseChunkedFraming {
                    try await sendChunk(chunk)
                } else {
                    try await sendData(chunk)
                }
            }
            if canUseChunkedFraming { try await sendData(Data("0\r\n\r\n".utf8)) }
        case .sse(let stream):
            await server.startSSEClient()
            defer { Task { await server.finishSSEClient() } }
            do {
                try await withTaskCancellationHandler(operation: {
                    for try await chunk in stream.stream {
                        guard !chunk.isEmpty else { continue }
                        if canUseChunkedFraming {
                            try await sendChunk(chunk)
                        } else {
                            try await sendData(chunk)
                        }
                    }
                }, onCancel: {
                    stream.finish()
                })
                if canUseChunkedFraming { try await sendData(Data("0\r\n\r\n".utf8)) }
            } catch { throw error }
        }
        return effectiveKeepAlive
    }

    private func sendData(_ data: Data) async throws {
        guard !data.isEmpty else { return }
        try await transport.send(data)
        sentBytes += UInt64(data.count)
    }

    private func sendChunk(_ data: Data) async throws {
        try await sendData(Data(String(data.count, radix: 16).appending("\r\n").utf8))
        try await sendData(data)
        try await sendData(Data("\r\n".utf8))
    }

    private func sendFile(_ file: PTHTTPFileBody) async throws {
        guard let handle = try? FileHandle(forReadingFrom: file.url) else { throw PTHTTPServerError.listenerFailed("文件无法读取 / File cannot be read / No se puede leer el archivo") }
        defer { try? handle.close() }
        let attributes = try FileManager.default.attributesOfItem(atPath: file.url.path)
        guard let number = attributes[.size] as? NSNumber else { throw PTHTTPResponseWriteError.fileShortRead }
        let actualLength = number.uint64Value
        if let expectedIdentifier = file.fileIdentifier {
            guard let actualIdentifier = (attributes[.systemFileNumber] as? NSNumber)?.uint64Value,
                  actualIdentifier == expectedIdentifier else {
                throw PTHTTPResponseWriteError.fileChanged
            }
        }
        if let expectedDate = file.modificationDate {
            guard let actualDate = attributes[.modificationDate] as? Date,
                  actualDate == expectedDate else {
                throw PTHTTPResponseWriteError.fileChanged
            }
        }
        guard file.offset <= actualLength,
              file.length <= actualLength - file.offset else {
            throw PTHTTPResponseWriteError.fileShortRead
        }
        try handle.seek(toOffset: file.offset)
        var remaining = file.length
        while remaining > 0 {
            let count = min(UInt64(64 * 1024), remaining)
            guard let data = try handle.read(upToCount: Int(count)), !data.isEmpty else {
                throw PTHTTPResponseWriteError.fileShortRead
            }
            guard UInt64(data.count) <= remaining else { throw PTHTTPResponseWriteError.fileShortRead }
            try await sendData(data)
            remaining -= UInt64(data.count)
        }
        guard remaining == 0 else { throw PTHTTPResponseWriteError.fileShortRead }
    }

    private func cleanupParserFiles() {
        parser.cleanup()
    }

    private func armIdleTimeout() {
        idleTask?.cancel()
        let timeout = parser.isAwaitingHeaders ? configuration.headerTimeout : configuration.idleTimeout
        idleTask = Task { [weak self] in
            do {
                try await ContinuousClock().sleep(for: timeout)
                guard !Task.isCancelled else { return }
                await self?.idleTimeoutReached()
            } catch {
                // English: Cancellation is the normal path when a connection receives data.
                // Español: La cancelación es normal cuando la conexión recibe datos.
                // 中文：连接收到数据时取消计时任务是正常路径。
            }
        }
    }

    private func idleTimeoutReached() {
        guard !closed else { return }
        close()
    }

    private func close() {
        guard !closed else { return }
        closed = true
        idleTask?.cancel()
        idleTask = nil
        transport.cancel()
        Task { await server.removeConnection(id, bytesSent: sentBytes) }
    }

    private func closeTransportOnly() {
        guard !closed else { return }
        closed = true
        transport.cancel()
    }

    private static func httpDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "EEE, dd MMM yyyy HH:mm:ss 'GMT'"
        return formatter.string(from: date)
    }

    private static func isTokenByte(_ byte: UInt8) -> Bool {
        switch byte {
        case 33, 35...39, 42...43, 45...46, 48...57, 65...90, 94...122, 124, 126:
            return true
        default:
            return false
        }
    }

    private static func isValidReasonPhrase(_ value: String) -> Bool {
        value.unicodeScalars.allSatisfy { scalar in
            scalar.value >= 0x20 && scalar.value != 0x7F && scalar.value != 0x0A && scalar.value != 0x0D
        }
    }

    private static func validateResponseHeaders(_ headers: PTHTTPHeaders) throws {
        let contentLengths = headers.values(for: "Content-Length")
        let transferEncodings = headers.values(for: "Transfer-Encoding")
        guard contentLengths.count <= 1, transferEncodings.count <= 1,
              !(contentLengths.isEmpty == false && transferEncodings.isEmpty == false) else {
            throw PTHTTPResponseWriteError.invalidHeader
        }
        for (name, value) in headers.all {
            guard !name.isEmpty, name.utf8.allSatisfy(isTokenByte),
                  !value.contains("\r"), !value.contains("\n"),
                  value.unicodeScalars.allSatisfy({ scalar in
                      scalar.value == 0x09 || scalar.value >= 0x20 && scalar.value != 0x7F
                  }) else {
                throw PTHTTPResponseWriteError.invalidHeader
            }
        }
        if let contentLength = contentLengths.first,
           (Int64(contentLength.trimmingCharacters(in: .whitespacesAndNewlines)) ?? -1) < 0 {
            throw PTHTTPResponseWriteError.invalidHeader
        }
        if let transferEncoding = transferEncodings.first,
           transferEncoding.trimmingCharacters(in: .whitespacesAndNewlines).caseInsensitiveCompare("chunked") != .orderedSame {
            throw PTHTTPResponseWriteError.invalidHeader
        }
    }
}

private actor PTHTTPResponseRace {
    private var response: PTHTTPResponse?
    private var continuation: CheckedContinuation<PTHTTPResponse, Never>?

    func wait() async -> PTHTTPResponse {
        if let response { return response }
        return await withCheckedContinuation { continuation in
            self.continuation = continuation
        }
    }

    func resolve(_ response: PTHTTPResponse) {
        guard self.response == nil else { return }
        self.response = response
        continuation?.resume(returning: response)
        continuation = nil
    }
}

public enum PTHTTPSymlinkPolicy: Sendable, Equatable {
    case deny
    case allowWithinRoot
}

public struct PTHTTPRange: Sendable, Equatable {
    public let offset: UInt64
    public let length: UInt64

    public init(offset: UInt64, length: UInt64) {
        self.offset = offset
        self.length = length
    }

    public static func parse(_ value: String, size: UInt64) -> Self? {
        guard value.count >= 7,
              value.prefix(6).lowercased() == "bytes=",
              !value.contains(","),
              size > 0 else { return nil }
        let part = value.dropFirst(6)
        let pieces = part.split(separator: "-", maxSplits: 1, omittingEmptySubsequences: false)
        guard pieces.count == 2 else { return nil }
        if pieces[0].isEmpty {
            guard let suffix = parseASCIIDecimal(pieces[1]), suffix > 0 else { return nil }
            let length = min(suffix, size)
            return Self(offset: size - length, length: length)
        }
        guard let start = parseASCIIDecimal(pieces[0]), start < size else { return nil }
        let end: UInt64
        if pieces[1].isEmpty {
            end = size - 1
        } else {
            guard let parsedEnd = parseASCIIDecimal(pieces[1]), parsedEnd >= start else { return nil }
            end = min(parsedEnd, size - 1)
        }
        return Self(offset: start, length: end - start + 1)
    }

    private static func parseASCIIDecimal(_ value: Substring) -> UInt64? {
        guard !value.isEmpty else { return nil }
        var result: UInt64 = 0
        for byte in value.utf8 {
            guard byte >= 48, byte <= 57 else { return nil }
            let digit = UInt64(byte - 48)
            guard result <= (UInt64.max - digit) / 10 else { return nil }
            result = result * 10 + digit
        }
        return result
    }
}

public struct PTHTTPStaticFileHandler: Sendable {
    public let root: URL
    public let indexFile: String?
    public let symlinkPolicy: PTHTTPSymlinkPolicy

    public init(root: URL, indexFile: String? = "index.html", symlinkPolicy: PTHTTPSymlinkPolicy = .deny) {
        self.root = root.standardizedFileURL
        self.indexFile = indexFile
        self.symlinkPolicy = symlinkPolicy
    }

    public func handle(request: PTHTTPRequest) async throws -> PTHTTPResponse {
        let relative = request.parameters["path"] ?? request.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let candidate = root.appendingPathComponent(relative, isDirectory: false).standardizedFileURL
        let target = candidate.path.isEmpty || candidate.path == root.path ? (indexFile.map { root.appendingPathComponent($0) } ?? root) : candidate
        let resolved = target.resolvingSymlinksInPath()
        guard isInsideRoot(resolved) else { return .error(.forbidden) }
        guard FileManager.default.fileExists(atPath: resolved.path) else { return .error(.notFound) }
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: resolved.path),
              let size = (attributes[.size] as? NSNumber)?.uint64Value else { return .error(.notFound) }
        if symlinkPolicy == .deny, resolved.path != target.standardizedFileURL.path { return .error(.forbidden) }
        let date = attributes[.modificationDate] as? Date
        let fileIdentifier = (attributes[.systemFileNumber] as? NSNumber)?.uint64Value
        let etag = "W/\"\(size)-\(Int(date?.timeIntervalSince1970 ?? 0))\""
        if request.headers.firstValue(for: "If-None-Match")?.split(separator: ",").map(String.init).contains(etag) == true {
            return PTHTTPResponse(status: .notModified, headers: PTHTTPHeaders(["ETag": etag]))
        }
        if let modified = date,
           let since = request.headers.firstValue(for: "If-Modified-Since"),
           let sinceDate = Self.httpDate(since),
           sinceDate >= modified {
            return PTHTTPResponse(status: .notModified, headers: PTHTTPHeaders(["ETag": etag]))
        }
        let contentType = UTType(filenameExtension: resolved.pathExtension)?.preferredMIMEType ?? "application/octet-stream"
        var headers = PTHTTPHeaders(["Content-Type": contentType, "Accept-Ranges": "bytes", "ETag": etag])
        if let date { headers = headers.setting(Self.httpDate(date), for: "Last-Modified") }
        if let rangeValue = request.headers.firstValue(for: "Range") {
            guard let range = PTHTTPRange.parse(rangeValue, size: size) else {
                return PTHTTPResponse(status: .rangeNotSatisfiable,
                                       headers: headers.setting("bytes */\(size)", for: "Content-Range"), body: .empty)
            }
            headers = headers.setting("bytes \(range.offset)-\(range.offset + range.length - 1)/\(size)", for: "Content-Range")
            return PTHTTPResponse(status: .partialContent, headers: headers,
                                  body: .file(PTHTTPFileBody(url: resolved, offset: range.offset, length: range.length,
                                                             contentType: contentType, etag: etag, modificationDate: date,
                                                             fileIdentifier: fileIdentifier)))
        }
        return PTHTTPResponse(headers: headers, body: .file(PTHTTPFileBody(url: resolved, length: size,
                                                                            contentType: contentType, etag: etag,
                                                                            modificationDate: date,
                                                                            fileIdentifier: fileIdentifier)))
    }

    private func isInsideRoot(_ url: URL) -> Bool {
        let rootPath = root.resolvingSymlinksInPath().path
        let path = url.path
        return path == rootPath || path.hasPrefix(rootPath + "/")
    }

    private static func httpDate(_ value: String) -> Date? {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "EEE, dd MMM yyyy HH:mm:ss 'GMT'"
        return formatter.date(from: value)
    }

    private static func httpDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "EEE, dd MMM yyyy HH:mm:ss 'GMT'"
        return formatter.string(from: date)
    }
}

public struct PTHTTPURLEncodedForm: Sendable, Equatable {
    public let values: [String: [String]]

    public init(values: [String: [String]]) { self.values = values }

    public static func parse(_ body: PTHTTPRequestBody) -> Self? {
        guard case .data(let data) = body, let string = String(data: data, encoding: .utf8) else { return nil }
        return Self(values: PTHTTPQuery.parse(string).values)
    }
}

public struct PTHTTPMultipartPart: Sendable, Equatable {
    public let headers: PTHTTPHeaders
    public let body: Data

    public init(headers: PTHTTPHeaders, body: Data) {
        self.headers = headers
        self.body = body
    }
}

public enum PTHTTPMultipartParser {
    public static func parse(_ body: PTHTTPRequestBody,
                             boundary: String,
                             maximumParts: Int = 100,
                             maximumPartBytes: Int = 10 * 1024 * 1024) -> [PTHTTPMultipartPart] {
        guard case .data(let data) = body,
              !data.isEmpty,
              !boundary.isEmpty,
              maximumParts > 0,
              maximumPartBytes >= 0,
              boundary.unicodeScalars.allSatisfy({ $0.value < 128 }) else { return [] }

        let delimiter = Data("--\(boundary)".utf8)
        let headerSeparator = Data([13, 10, 13, 10])
        guard data.count >= delimiter.count,
              data.subdata(in: 0..<delimiter.count) == delimiter else { return [] }

        var cursor = delimiter.count
        if cursor + 2 <= data.count, data[cursor] == 45, data[cursor + 1] == 45 { return [] }
        guard cursor + 2 <= data.count, data[cursor] == 13, data[cursor + 1] == 10 else { return [] }
        cursor += 2

        func nextBoundary(from start: Int) -> Range<Data.Index>? {
            var searchStart = start
            while searchStart < data.count,
                  let range = data.range(of: delimiter, options: [], in: searchStart..<data.count) {
                guard range.lowerBound >= 2,
                      data[range.lowerBound - 2] == 13,
                      data[range.lowerBound - 1] == 10 else {
                    searchStart = range.upperBound
                    continue
                }
                return range
            }
            return nil
        }

        var parts: [PTHTTPMultipartPart] = []
        while cursor < data.count, parts.count < maximumParts {
            guard let separator = data.range(of: headerSeparator, options: [], in: cursor..<data.count),
                  let boundaryRange = nextBoundary(from: separator.upperBound),
                  boundaryRange.lowerBound >= separator.upperBound + 2 else { return [] }

            let headerData = data.subdata(in: cursor..<separator.lowerBound)
            guard let headerText = String(data: headerData, encoding: .utf8) else { return [] }
            let headerValues = headerText.components(separatedBy: "\r\n").compactMap { line -> (String, String)? in
                let pieces = line.split(separator: ":", maxSplits: 1, omittingEmptySubsequences: false)
                guard pieces.count == 2 else { return nil }
                return (String(pieces[0]), String(pieces[1]).trimmingCharacters(in: .whitespaces))
            }

            let bodyStart = separator.upperBound
            let bodyEnd = boundaryRange.lowerBound - 2
            guard bodyEnd >= bodyStart,
                  bodyEnd - bodyStart <= maximumPartBytes else { return [] }
            parts.append(PTHTTPMultipartPart(headers: PTHTTPHeaders(values: headerValues),
                                              body: data.subdata(in: bodyStart..<bodyEnd)))

            cursor = boundaryRange.upperBound
            if cursor + 2 <= data.count, data[cursor] == 45, data[cursor + 1] == 45 {
                cursor += 2
                break
            }
            guard cursor + 2 <= data.count, data[cursor] == 13, data[cursor + 1] == 10 else { return [] }
            cursor += 2
        }
        return parts
    }
}
