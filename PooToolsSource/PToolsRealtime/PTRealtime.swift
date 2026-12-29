// English: SSE parser and reconnecting realtime client; WebSocket remains delegated to SocketKit.
// Español: Parser SSE y cliente realtime con reconexión; WebSocket sigue delegado a SocketKit.
// 中文：SSE 解析器与可重连实时客户端，WebSocket 继续复用 SocketKit。

import Foundation
#if SWIFT_PACKAGE
import PToolsRealtimeCore
import PooToolsSocketKit
#endif

public actor PTRealtimeClient {
    private let configuration: PTRealtimeConfiguration
    private var task: Task<Void, Never>?
    private var continuation: AsyncStream<PTRealtimeEvent>.Continuation?
    private var statusContinuation: AsyncStream<PTRealtimeStatus>.Continuation?
    private var eventStreamID: UUID?
    private var statusStreamID: UUID?
    private var lastEventID: String?
    private var serverReconnectDelay: Duration?
    private var reconnectAttempt = 0
    private var connectionGeneration: UInt64 = 0
    private var currentStatus: PTRealtimeStatus = .idle
    private var subscriptions: [PTRealtimeSubscriptionID: PTRealtimeSubscription] = [:]

    public init(configuration: PTRealtimeConfiguration) {
        self.configuration = configuration
        self.lastEventID = configuration.lastEventID
    }

    public func events() -> AsyncStream<PTRealtimeEvent> {
        continuation?.finish()
        let id = UUID()
        // Ordered SSE messages are not progress snapshots. A full stream is
        // terminated and surfaced through the independent status owner below.
        let pair = AsyncStream<PTRealtimeEvent>.makeStream(bufferingPolicy: .bufferingOldest(256))
        continuation = pair.continuation
        eventStreamID = id
        pair.continuation.onTermination = { @Sendable [weak self] _ in
            Task { await self?.clearEventStream(id: id) }
        }
        return pair.stream
    }

    public func statuses() -> AsyncStream<PTRealtimeStatus> {
        statusContinuation?.finish()
        let id = UUID()
        let pair = AsyncStream<PTRealtimeStatus>.makeStream(bufferingPolicy: .bufferingNewest(1))
        statusContinuation = pair.continuation
        statusStreamID = id
        pair.continuation.yield(currentStatus)
        pair.continuation.onTermination = { @Sendable [weak self] _ in
            Task { await self?.clearStatusStream(id: id) }
        }
        return pair.stream
    }

    public func start() {
        guard task == nil else { return }
        guard configuration.transport == .serverSentEvents else { return }
        connectionGeneration &+= 1
        let generation = connectionGeneration
        emitStatus(.connecting)
        task = Task { [weak self] in await self?.runSSE(generation: generation) }
    }

    public func stop() {
        connectionGeneration &+= 1
        task?.cancel()
        task = nil
        continuation?.finish()
        continuation = nil
        eventStreamID = nil
        emitStatus(.stopped)
        statusContinuation?.finish()
        statusContinuation = nil
        statusStreamID = nil
    }

    public func reconnectNow() {
        guard configuration.transport == .serverSentEvents else { return }
        task?.cancel()
        task = nil
        start()
    }

    public func notifyConnectivityRestored() {
        reconnectNow()
    }

    public func notifyAppDidBecomeActive() {
        reconnectNow()
    }

    public func lastReceivedEventID() -> String? {
        lastEventID
    }

    /// The terminal/reconnect state is queryable even when a status stream was
    /// not attached in time. Event delivery and lifecycle status intentionally
    /// have separate owners.
    public func status() -> PTRealtimeStatus {
        currentStatus
    }

    public func subscribe(_ subscription: PTRealtimeSubscription) throws {
        guard !subscription.topic.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw PTRealtimeError.invalidSubscription
        }
        subscriptions[subscription.id] = subscription
    }

    public func unsubscribe(_ id: PTRealtimeSubscriptionID) {
        subscriptions[id] = nil
    }

    public func activeSubscriptions() -> [PTRealtimeSubscription] {
        Array(subscriptions.values).sorted { $0.id.rawValue < $1.id.rawValue }
    }

    private func clearEventStream(id: UUID) {
        guard eventStreamID == id else { return }
        continuation = nil
        eventStreamID = nil
    }

    private func clearStatusStream(id: UUID) {
        guard statusStreamID == id else { return }
        statusContinuation = nil
        statusStreamID = nil
    }

    private func runSSE(generation: UInt64) async {
        while !Task.isCancelled && generation == connectionGeneration {
            do {
                var request = URLRequest(url: configuration.url)
                request.setValue("text/event-stream", forHTTPHeaderField: "Accept")
                if let lastEventID { request.setValue(lastEventID, forHTTPHeaderField: "Last-Event-ID") }
                let (bytes, response) = try await URLSession.shared.bytes(for: request)
                guard let httpResponse = response as? HTTPURLResponse,
                      (200..<300).contains(httpResponse.statusCode) else {
                    let httpResponse = response as? HTTPURLResponse
                    throw PTRealtimeError.invalidResponse(statusCode: httpResponse?.statusCode ?? 0,
                                                          contentType: httpResponse?.value(forHTTPHeaderField: "Content-Type"))
                }
                let contentType = httpResponse.value(forHTTPHeaderField: "Content-Type")?.lowercased()
                guard contentType?.contains("text/event-stream") == true else {
                    throw PTRealtimeError.invalidResponse(statusCode: httpResponse.statusCode,
                                                          contentType: contentType)
                }
                guard generation == connectionGeneration, !Task.isCancelled else { return }
                emitStatus(.connected)
                var parser = PTSSEParser()
                for try await byte in bytes {
                    guard generation == connectionGeneration, !Task.isCancelled else { return }
                    if let event = parser.consume(byte: byte) {
                        publish(event)
                        reconnectAttempt = 0
                    }
                    if parser.didExceedBudget {
                        throw PTRealtimeError.parseFailed
                    }
                }
                guard generation == connectionGeneration, !Task.isCancelled else { return }
                if let retryAfter = parser.reconnectDelay { serverReconnectDelay = retryAfter }
                if let event = parser.finish() {
                    publish(event)
                    reconnectAttempt = 0
                }
                guard await waitForReconnect(generation: generation) else { return }
            } catch is CancellationError {
                return
            } catch {
                guard generation == connectionGeneration, !Task.isCancelled else { return }
                guard await waitForReconnect(generation: generation) else { return }
            }
        }
    }

    private func publish(_ event: PTRealtimeEvent) {
        lastEventID = event.id ?? lastEventID
        if let retryAfter = event.retryAfter { serverReconnectDelay = retryAfter }
        guard let continuation else { return }
        if case .dropped = continuation.yield(event) {
            // SSE events are ordered business messages. A gap cannot be repaired
            // by keeping the newest value; finish the stream and let the caller
            // reconnect using lastEventID/resync semantics.
            continuation.finish()
            self.continuation = nil
            eventStreamID = nil
            emitStatus(.failed(.streamOverflow))
        }
    }

    private func waitForReconnect(generation: UInt64) async -> Bool {
        guard generation == connectionGeneration, !Task.isCancelled else { return false }
        reconnectAttempt += 1
        if configuration.maxReconnectAttempts > 0,
           reconnectAttempt > configuration.maxReconnectAttempts {
            emitStatus(.failed(.retryLimitReached))
            return false
        }
        let delay = nextReconnectDelay(for: reconnectAttempt)
        emitStatus(.reconnecting(attempt: reconnectAttempt, delay: delay))
        do {
            try await Task.sleep(for: delay)
            return generation == connectionGeneration && !Task.isCancelled
        } catch {
            return false
        }
    }

    private func nextReconnectDelay(for attempt: Int) -> Duration {
        let maximum = max(0, Self.seconds(configuration.maxReconnectDelay))
        if let serverReconnectDelay {
            let serverSeconds = Self.seconds(serverReconnectDelay)
            return .seconds(min(maximum, max(0, serverSeconds.isFinite ? serverSeconds : maximum)))
        }
        let base = max(0.05, Self.seconds(configuration.reconnectDelay))
        let exponent = min(max(0, attempt > 1 ? attempt - 1 : 0), 30)
        let raw = base * pow(2, Double(exponent))
        let seconds = min(maximum, raw.isFinite ? raw : maximum)
        return .seconds(max(0, seconds))
    }

    private func emitStatus(_ status: PTRealtimeStatus) {
        currentStatus = status
        statusContinuation?.yield(status)
    }

    private static func seconds(_ duration: Duration) -> Double {
        Double(duration.components.seconds)
            + Double(duration.components.attoseconds) / 1_000_000_000_000_000_000
    }
}

// English: Reuse the existing PTools WebSocket actor instead of introducing a second socket implementation.
// Español: Reutiliza el actor WebSocket existente de PTools en lugar de introducir otra implementación de sockets.
// 中文：复用 PTools 现有 WebSocket actor，不再创建第二套 Socket 实现。
public actor PTWebSocketRealtimeAdapter {
    private let client: PTWebSocketClient
    private let heartbeatInterval: Duration?
    private let heartbeatTimeout: Duration
    private var heartbeatTask: Task<Void, Never>?
    private var clientEventsTask: Task<Void, Never>?
    private var subscriptions: [PTRealtimeSubscriptionID: PTRealtimeSubscription] = [:]
    private var wireSubscriptions: [PTRealtimeSubscriptionID: PTRealtimeSubscription] = [:]
    private var subscriptionRevisions: [PTRealtimeSubscriptionID: UInt64] = [:]
    private var connectionGeneration: UInt64 = 0
    private var wireConnectionEpoch: UInt64 = 0

    public init(client: PTWebSocketClient,
                heartbeatInterval: Duration? = nil,
                heartbeatTimeout: Duration = .seconds(15)) {
        self.client = client
        self.heartbeatInterval = heartbeatInterval
        self.heartbeatTimeout = heartbeatTimeout
    }

    deinit {
        heartbeatTask?.cancel()
        clientEventsTask?.cancel()
    }

    public func start() async throws {
        connectionGeneration &+= 1
        let generation = connectionGeneration
        startClientEventMonitor()
        let alreadyConnected = await client.state == .connected
        if !alreadyConnected { try await client.connect() }
        guard generation == connectionGeneration else { return }
        startHeartbeatIfNeeded(generation: generation)
        // A fresh connection is reconciled by the single client-event
        // monitor.  Only an already-connected client needs an explicit pass;
        // this avoids sending every subscription twice on initial connect.
        if alreadyConnected {
            await reconcileAllSubscriptions(epoch: wireConnectionEpoch)
        }
    }

    public func stop() async {
        connectionGeneration &+= 1
        heartbeatTask?.cancel()
        heartbeatTask = nil
        clientEventsTask?.cancel()
        clientEventsTask = nil
        wireConnectionEpoch &+= 1
        wireSubscriptions.removeAll()
        await client.disconnect(clearQueue: true)
    }

    public func send(_ event: PTRealtimeEvent) async throws {
        try await client.send(.text(event.data))
    }

    public func subscribe(_ subscription: PTRealtimeSubscription) async throws {
        guard !subscription.topic.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw PTRealtimeError.invalidSubscription
        }
        subscriptions[subscription.id] = subscription
        let revision = nextSubscriptionRevision(for: subscription.id)
        try await reconcileSubscription(subscription.id,
                                        expectedRevision: revision,
                                        epoch: wireConnectionEpoch)
    }

    public func unsubscribe(_ id: PTRealtimeSubscriptionID) async throws {
        guard subscriptions[id] != nil || wireSubscriptions[id] != nil else { return }
        subscriptions.removeValue(forKey: id)
        let revision = nextSubscriptionRevision(for: id)
        try await reconcileSubscription(id,
                                        expectedRevision: revision,
                                        epoch: wireConnectionEpoch)
    }

    public func activeSubscriptions() -> [PTRealtimeSubscription] {
        Array(subscriptions.values).sorted { $0.id.rawValue < $1.id.rawValue }
    }

    public func events() -> AsyncStream<PTRealtimeEvent> {
        let messages = client.messages
        return AsyncStream(bufferingPolicy: .bufferingOldest(256)) { continuation in
            let relayTask = Task {
                for await message in messages {
                    guard !Task.isCancelled else { return }
                    switch message {
                    case .text(let value):
                        if case .dropped = continuation.yield(PTRealtimeEvent(data: value)) {
                            continuation.finish()
                            return
                        }
                    case .data(let value):
                        if case .dropped = continuation.yield(PTRealtimeEvent(data: String(decoding: value, as: UTF8.self))) {
                            continuation.finish()
                            return
                        }
                    }
                }
                continuation.finish()
            }
            continuation.onTermination = { @Sendable _ in relayTask.cancel() }
        }
    }

    private func startHeartbeatIfNeeded(generation: UInt64) {
        guard heartbeatTask == nil, let heartbeatInterval else { return }
        let timeout = heartbeatTimeout
        heartbeatTask = Task { [weak self, client] in
            while !Task.isCancelled {
                do {
                    try await Task.sleep(for: heartbeatInterval)
                    _ = try await client.ping(timeout: timeout)
                } catch is CancellationError {
                    return
                } catch {
                    await self?.heartbeatFailed(generation: generation)
                    return
                }
            }
        }
    }

    private func startClientEventMonitor() {
        guard clientEventsTask == nil else { return }
        let stream = client.events
        clientEventsTask = Task { [weak self] in
            for await event in stream {
                guard !Task.isCancelled else { return }
                await self?.handleClientEvent(event)
            }
        }
    }

    private func handleClientEvent(_ event: PTWebSocketEvent) async {
        switch event {
        case .connected:
            wireConnectionEpoch &+= 1
            wireSubscriptions.removeAll()
            await reconcileAllSubscriptions(epoch: wireConnectionEpoch)
        case .disconnected, .failed:
            wireConnectionEpoch &+= 1
            wireSubscriptions.removeAll()
        default:
            break
        }
    }

    private func reconcileAllSubscriptions(epoch: UInt64) async {
        guard await client.state == .connected else { return }
        let ids = subscriptions.keys.sorted { $0.rawValue < $1.rawValue }
        for id in ids {
            guard epoch == wireConnectionEpoch else { return }
            let revision = nextSubscriptionRevision(for: id)
            try? await reconcileSubscription(id,
                                             expectedRevision: revision,
                                             epoch: epoch)
        }
    }

    private func heartbeatFailed(generation: UInt64) async {
        guard generation == connectionGeneration else { return }
        await stop()
    }

    private func jsonLiteral(_ value: String) -> String {
        let data = (try? JSONEncoder().encode(value)) ?? Data("\"\"".utf8)
        return String(data: data, encoding: .utf8) ?? "\"\""
    }

    private func nextSubscriptionRevision(for id: PTRealtimeSubscriptionID) -> UInt64 {
        let revision = subscriptionRevisions[id, default: 0] &+ 1
        subscriptionRevisions[id] = revision
        return revision
    }

    private func reconcileSubscription(_ id: PTRealtimeSubscriptionID,
                                       expectedRevision: UInt64,
                                       epoch: UInt64) async throws {
        guard epoch == wireConnectionEpoch,
              await client.state == .connected else { return }
        let desired = subscriptions[id]
        let sent = wireSubscriptions[id]
        if let sent, sent != desired {
            // Mark the wire state before awaiting so a re-entrant subscribe or
            // unsubscribe sees the in-flight owner and cannot be overwritten by
            // a late completion.
            wireSubscriptions[id] = nil
            let payload = "{\"type\":\"unsubscribe\",\"topic\":\(jsonLiteral(sent.topic))}"
            do {
                try await client.send(.text(payload))
            } catch {
                if subscriptionRevisions[id] == expectedRevision,
                   epoch == wireConnectionEpoch { wireSubscriptions[id] = sent }
                throw error
            }
        }

        guard epoch == wireConnectionEpoch else { return }
        if let desired, wireSubscriptions[id] != desired {
            wireSubscriptions[id] = desired
            let payload = "{\"type\":\"subscribe\",\"topic\":\(jsonLiteral(desired.topic))}"
            do {
                try await client.send(.text(payload))
            } catch {
                if subscriptionRevisions[id] == expectedRevision,
                   epoch == wireConnectionEpoch { wireSubscriptions[id] = sent }
                throw error
            }
        }

        guard let currentRevision = subscriptionRevisions[id],
              currentRevision != expectedRevision else { return }
        try await reconcileSubscription(id,
                                        expectedRevision: currentRevision,
                                        epoch: epoch)
    }
}
