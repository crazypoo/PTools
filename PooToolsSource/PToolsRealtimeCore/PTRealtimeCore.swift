// English: Foundation-only realtime contracts for WebSocket and Server-Sent Events.
// Español: Contratos solo de Foundation para WebSocket y Server-Sent Events.
// 中文：WebSocket 与 Server-Sent Events 的 Foundation-only 实时通信契约。

import Foundation

public enum PTRealtimeTransport: Sendable, Equatable {
    case webSocket
    case serverSentEvents
}

public struct PTRealtimeEvent: Sendable, Codable, Equatable {
    public let event: String?
    public let data: String
    public let id: String?
    public let retryAfter: Duration?
    public init(event: String? = nil,
                data: String,
                id: String? = nil,
                retryAfter: Duration? = nil) {
        self.event = event
        self.data = data
        self.id = id
        self.retryAfter = retryAfter
    }
}

public struct PTRealtimeConfiguration: Sendable, Equatable {
    public let url: URL
    public let transport: PTRealtimeTransport
    public let reconnectDelay: Duration
    public let maxReconnectDelay: Duration
    public let maxReconnectAttempts: Int
    public let heartbeatInterval: Duration?
    public let heartbeatTimeout: Duration
    public let lastEventID: String?
    public init(url: URL,
                transport: PTRealtimeTransport,
                reconnectDelay: Duration = .seconds(1),
                lastEventID: String? = nil,
                maxReconnectDelay: Duration = .seconds(60),
                maxReconnectAttempts: Int = 0,
                heartbeatInterval: Duration? = nil,
                heartbeatTimeout: Duration = .seconds(15)) {
        self.url = url
        self.transport = transport
        self.reconnectDelay = Self.normalized(reconnectDelay, minimum: 0)
        self.lastEventID = lastEventID
        self.maxReconnectDelay = max(Self.normalized(reconnectDelay, minimum: 0),
                                     Self.normalized(maxReconnectDelay, minimum: 0))
        self.maxReconnectAttempts = max(0, maxReconnectAttempts)
        self.heartbeatInterval = heartbeatInterval.map { Self.normalized($0, minimum: 1) }
        self.heartbeatTimeout = Self.normalized(heartbeatTimeout, minimum: 1)
    }

    private static func normalized(_ duration: Duration, minimum: Double) -> Duration {
        let seconds = Double(duration.components.seconds)
            + Double(duration.components.attoseconds) / 1_000_000_000_000_000_000
        guard seconds.isFinite else { return .seconds(minimum) }
        return .seconds(max(minimum, min(seconds, 7 * 24 * 60 * 60)))
    }
}

public struct PTRealtimeSubscriptionID: Codable, Hashable, Sendable, CustomStringConvertible {
    public let rawValue: String
    public init(_ rawValue: String) { self.rawValue = rawValue }
    public var description: String { rawValue }
}

public struct PTRealtimeSubscription: Codable, Hashable, Sendable {
    public let id: PTRealtimeSubscriptionID
    public let topic: String

    public init(topic: String, id: PTRealtimeSubscriptionID? = nil) {
        self.topic = topic
        self.id = id ?? PTRealtimeSubscriptionID(topic)
    }
}

public enum PTRealtimeError: Error, Sendable, Equatable {
    case invalidURL
    case disconnected
    case parseFailed
    case retryLimitReached
    case streamOverflow
    case invalidResponse(statusCode: Int, contentType: String?)
    case heartbeatTimeout
    case invalidSubscription
    case failed(String)
}

public enum PTRealtimeStatus: Sendable, Equatable {
    case idle
    case connecting
    case connected
    case reconnecting(attempt: Int, delay: Duration)
    case stopped
    case failed(PTRealtimeError)
}

// English: Keep SSE framing in the Foundation-only core so parsing can be tested without UIKit or SocketKit.
// Español: Mantiene el framing SSE en el core solo de Foundation para probarlo sin UIKit ni SocketKit.
// 中文：将 SSE 帧解析放在 Foundation-only Core，避免测试依赖 UIKit 或 SocketKit。
public struct PTSSEParser: Sendable {
    private var event: String?
    private var id: String?
    private var dataLines: [String] = []
    private var eventRetryAfter: Duration?
    private var persistentReconnectDelay: Duration?
    private var eventBytes = 0
    private var discardedEvent = false
    private var lineBuffer: [UInt8] = []
    private var discardedLine = false
    private let maximumEventBytes: Int
    private let maximumDataLines: Int
    private let maximumLineBytes: Int

    public var reconnectDelay: Duration? { persistentReconnectDelay }
    public private(set) var didExceedBudget = false

    public init() {
        self.init(maximumEventBytes: 1 * 1024 * 1024, maximumDataLines: 10_000)
    }

    public init(maximumEventBytes: Int,
                maximumDataLines: Int) {
        self.maximumEventBytes = min(max(1, maximumEventBytes), 4 * 1024 * 1024)
        self.maximumDataLines = min(max(1, maximumDataLines), 100_000)
        self.maximumLineBytes = min(self.maximumEventBytes, 4 * 1024 * 1024)
    }

    public mutating func consume(_ line: String) -> PTRealtimeEvent? {
        didExceedBudget = false
        if line.isEmpty || line == "\r" {
            if discardedEvent {
                reset()
                return nil
            }
            guard !dataLines.isEmpty else { reset(); return nil }
            let result = PTRealtimeEvent(event: event,
                                         data: dataLines.joined(separator: "\n"),
                                         id: id,
                                         retryAfter: eventRetryAfter)
            reset()
            return result
        }
        let value = line.hasPrefix("data:") ? String(line.dropFirst(5)).trimmingCharacters(in: .whitespaces) : nil
        if let value {
            let additionalBytes = value.utf8.count + (dataLines.isEmpty ? 0 : 1)
            guard !discardedEvent,
                  dataLines.count < maximumDataLines,
                  eventBytes + additionalBytes <= maximumEventBytes else {
                discardedEvent = true
                didExceedBudget = true
                return nil
            }
            dataLines.append(value)
            eventBytes += additionalBytes
            return nil
        }
        if line.hasPrefix("event:") { event = String(line.dropFirst(6)).trimmingCharacters(in: .whitespaces); return nil }
        if line.hasPrefix("id:") { id = String(line.dropFirst(3)).trimmingCharacters(in: .whitespaces); return nil }
        if line.hasPrefix("retry:") {
            let milliseconds = Int(String(line.dropFirst(6)).trimmingCharacters(in: .whitespaces)) ?? 0
            let boundedMilliseconds = min(max(0, milliseconds), 7 * 24 * 60 * 60 * 1_000)
            let delay = boundedMilliseconds > 0 ? Duration.milliseconds(boundedMilliseconds) : nil
            eventRetryAfter = delay
            persistentReconnectDelay = delay
            return nil
        }
        return nil
    }

    /// Incrementally consumes a network byte before materializing a String.
    /// This keeps an unterminated SSE line bounded even when the peer never
    /// sends a newline.
    public mutating func consume(byte: UInt8) -> PTRealtimeEvent? {
        if byte == 0x0A {
            let bytes = lineBuffer.last == 0x0D ? Array(lineBuffer.dropLast()) : lineBuffer
            lineBuffer.removeAll(keepingCapacity: true)
            let wasDiscarded = discardedLine
            discardedLine = false
            guard !wasDiscarded else { return nil }
            guard let line = String(bytes: bytes, encoding: .utf8) else {
                didExceedBudget = true
                return nil
            }
            return consume(line)
        }
        guard !discardedLine else { return nil }
        guard lineBuffer.count < maximumLineBytes else {
            discardedLine = true
            didExceedBudget = true
            return nil
        }
        lineBuffer.append(byte)
        return nil
    }

    public mutating func finish() -> PTRealtimeEvent? {
        if !lineBuffer.isEmpty || discardedLine {
            _ = consume(byte: 0x0A)
            if didExceedBudget { return nil }
        }
        return consume("")
    }

    private mutating func reset() {
        event = nil
        id = nil
        dataLines.removeAll(keepingCapacity: true)
        eventRetryAfter = nil
        eventBytes = 0
        discardedEvent = false
        didExceedBudget = false
    }
}
