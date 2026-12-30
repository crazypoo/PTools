// English: PTInstruments provides an opt-in, app-local diagnostics timeline for the Debug product.
// Español: PTInstruments proporciona una línea de tiempo de diagnóstico local y opcional para el producto Debug.
// 中文：PTInstruments 为 Debug 产品提供可选启用的应用内诊断时间线。

import Foundation
#if SWIFT_PACKAGE
import PToolsDebugCore
import PToolsDebugMetricsCore
#endif
import UIKit
import QuartzCore
import Darwin
#if canImport(PToolsLogging)
import PToolsLogging
#endif

// English: Tracks are value types so recorded data can cross actor boundaries without UIKit or Foundation mutable state.
// Español: Las pistas son tipos de valor para cruzar actores sin estado mutable de UIKit o Foundation.
// 中文：轨道使用值类型，跨 actor 时不携带 UIKit 或 Foundation 可变状态。
public enum PTInstrumentKind: String, Codable, CaseIterable, Sendable {
    case fps
    case frameTime
    case hitch
    case cpu
    case memory
    case mainThreadStall
    case network
    case lifecycle
    case logs
    case leak
    case crash
    case appLifecycle
    case sceneLifecycle
    case disk
    case launch
    case viewControllerLifecycle
    case threads
    case tasks
    case signposts
    case custom
}

public protocol PTInstrument: Sendable {
    var kind: PTInstrumentKind { get }
}

public struct PTBuiltInInstrument: PTInstrument, Codable, Sendable, Equatable {
    public let kind: PTInstrumentKind

    public init(kind: PTInstrumentKind) {
        self.kind = kind
    }
}

// English: Sampling limits are intentionally configurable and conservative to keep diagnostics from becoming the workload.
// Español: Los límites de muestreo son configurables y conservadores para que el diagnóstico no se convierta en la carga principal.
// 中文：采样限制可配置且默认保守，避免诊断工具本身成为主要负载。
public struct PTInstrumentSamplingPolicy: Codable, Sendable, Equatable {
    public var cpuMemoryInterval: TimeInterval
    public var fpsSampleInterval: TimeInterval
    public var mainThreadStallInterval: TimeInterval
    public var mainThreadStallThreshold: TimeInterval
    public var maxEventCount: Int
    public var maxSampleCount: Int
    public var maxSessionDuration: TimeInterval
    public var maxTraceSizeBytes: Int
    public var captureNetworkBodies: Bool
    public var logRetention: Int

    private enum CodingKeys: String, CodingKey {
        case cpuMemoryInterval
        case fpsSampleInterval
        case mainThreadStallInterval
        case mainThreadStallThreshold
        case maxEventCount
        case maxSampleCount
        case maxSessionDuration
        case maxTraceSizeBytes
        case captureNetworkBodies
        case logRetention
    }

    public var profile: String {
        if fpsSampleInterval < 0.1 || cpuMemoryInterval < 0.25 || mainThreadStallInterval < 0.1 {
            return "high"
        }
        if fpsSampleInterval <= 0.25 || cpuMemoryInterval <= 1 {
            return "balanced"
        }
        return "low"
    }

    public init(cpuMemoryInterval: TimeInterval = 1,
                fpsSampleInterval: TimeInterval = 0.25,
                mainThreadStallInterval: TimeInterval = 0.25,
                mainThreadStallThreshold: TimeInterval = 0.1,
                maxEventCount: Int = 10_000,
                maxSampleCount: Int = 10_000,
                maxSessionDuration: TimeInterval = 300,
                maxTraceSizeBytes: Int = 10 * 1024 * 1024,
                captureNetworkBodies: Bool = false,
                logRetention: Int = 1_000) {
        self.cpuMemoryInterval = min(86_400, max(0.1, cpuMemoryInterval.isFinite ? cpuMemoryInterval : 1))
        self.fpsSampleInterval = min(60, max(0.05, fpsSampleInterval.isFinite ? fpsSampleInterval : 0.25))
        self.mainThreadStallInterval = min(86_400, max(0.1, mainThreadStallInterval.isFinite ? mainThreadStallInterval : 0.25))
        self.mainThreadStallThreshold = min(60, max(0.01, mainThreadStallThreshold.isFinite ? mainThreadStallThreshold : 0.1))
        self.maxEventCount = min(100_000, max(1, maxEventCount))
        self.maxSampleCount = min(100_000, max(1, maxSampleCount))
        self.maxSessionDuration = min(86_400, max(1, maxSessionDuration.isFinite ? maxSessionDuration : 300))
        self.maxTraceSizeBytes = min(50 * 1024 * 1024, max(1_024, maxTraceSizeBytes))
        self.captureNetworkBodies = captureNetworkBodies
        self.logRetention = min(50_000, max(1, logRetention))
    }

    /// Decoding is an input boundary. Never let a persisted or remote policy
    /// bypass the same clamps used by the public initializer.
    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            cpuMemoryInterval: try values.decodeIfPresent(TimeInterval.self, forKey: .cpuMemoryInterval) ?? 1,
            fpsSampleInterval: try values.decodeIfPresent(TimeInterval.self, forKey: .fpsSampleInterval) ?? 0.25,
            mainThreadStallInterval: try values.decodeIfPresent(TimeInterval.self, forKey: .mainThreadStallInterval) ?? 0.25,
            mainThreadStallThreshold: try values.decodeIfPresent(TimeInterval.self, forKey: .mainThreadStallThreshold) ?? 0.1,
            maxEventCount: try values.decodeIfPresent(Int.self, forKey: .maxEventCount) ?? 10_000,
            maxSampleCount: try values.decodeIfPresent(Int.self, forKey: .maxSampleCount) ?? 10_000,
            maxSessionDuration: try values.decodeIfPresent(TimeInterval.self, forKey: .maxSessionDuration) ?? 300,
            maxTraceSizeBytes: try values.decodeIfPresent(Int.self, forKey: .maxTraceSizeBytes) ?? 10 * 1024 * 1024,
            captureNetworkBodies: try values.decodeIfPresent(Bool.self, forKey: .captureNetworkBodies) ?? false,
            logRetention: try values.decodeIfPresent(Int.self, forKey: .logRetention) ?? 1_000)
    }

    /// Public mutable properties are retained for source compatibility, but
    /// every runtime consumer calls this before allocating or sleeping.
    public func normalized() -> PTInstrumentSamplingPolicy {
        PTInstrumentSamplingPolicy(
            cpuMemoryInterval: cpuMemoryInterval,
            fpsSampleInterval: fpsSampleInterval,
            mainThreadStallInterval: mainThreadStallInterval,
            mainThreadStallThreshold: mainThreadStallThreshold,
            maxEventCount: maxEventCount,
            maxSampleCount: maxSampleCount,
            maxSessionDuration: maxSessionDuration,
            maxTraceSizeBytes: maxTraceSizeBytes,
            captureNetworkBodies: captureNetworkBodies,
            logRetention: logRetention)
    }

    /// Converts a seconds value without rounding sub-second intervals up to a
    /// whole second. The result is bounded before conversion to avoid traps.
    public static func nanoseconds(for interval: TimeInterval,
                                  fallback: TimeInterval = 1,
                                  minimum: TimeInterval = 0.001,
                                  maximum: TimeInterval = 86_400) -> UInt64 {
        let safeFallback = fallback.isFinite ? fallback : 1
        let safeInterval = interval.isFinite ? interval : safeFallback
        let seconds = min(maximum, max(minimum, safeInterval))
        let nanoseconds = seconds * 1_000_000_000
        return UInt64(max(1, min(nanoseconds, Double(UInt64.max))))
    }
}

public struct PTInstrumentSessionMetadata: Codable, Sendable, Equatable {
    public let bundleIdentifier: String
    public let appVersion: String
    public let operatingSystem: String
    public let deviceModel: String
    public let screenRefreshRate: Double

    public init(bundleIdentifier: String,
                appVersion: String,
                operatingSystem: String,
                deviceModel: String,
                screenRefreshRate: Double) {
        self.bundleIdentifier = bundleIdentifier
        self.appVersion = appVersion
        self.operatingSystem = operatingSystem
        self.deviceModel = deviceModel
        self.screenRefreshRate = screenRefreshRate
    }

    @MainActor
    public static func current(window: UIWindow? = nil) -> PTInstrumentSessionMetadata {
        let bundle = Bundle.main
        let version = bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "unknown"
        let screen = window?.windowScene?.screen ?? UIScreen.main
        return PTInstrumentSessionMetadata(
            bundleIdentifier: bundle.bundleIdentifier ?? "unknown",
            appVersion: version,
            operatingSystem: ProcessInfo.processInfo.operatingSystemVersionString,
            deviceModel: UIDevice.current.model,
            screenRefreshRate: Double(screen.maximumFramesPerSecond)
        )
    }
}

public struct PTInstrumentSample: Codable, Sendable, Equatable, Identifiable {
    public let id: UUID
    public let kind: PTInstrumentKind
    public let timestamp: Date
    /// Monotonic sample time used for duration and ordering calculations. It is
    /// optional so traces written before PT602 remain importable.
    public let monotonicNanoseconds: UInt64?
    public let sessionID: UUID?
    public let sceneID: String?
    public let spanID: UUID?
    public let value: Double
    public let unit: String
    public let duration: TimeInterval?
    public let metadata: [String: String]

    public init(id: UUID = UUID(),
                kind: PTInstrumentKind,
                timestamp: Date = Date(),
                monotonicNanoseconds: UInt64? = nil,
                sessionID: UUID? = nil,
                sceneID: String? = nil,
                spanID: UUID? = nil,
                value: Double,
                unit: String,
                duration: TimeInterval? = nil,
                metadata: [String: String] = [:]) {
        self.id = id
        self.kind = kind
        self.timestamp = timestamp
        self.monotonicNanoseconds = monotonicNanoseconds
        self.sessionID = sessionID
        self.sceneID = sceneID
        self.spanID = spanID
        self.value = value
        self.unit = unit
        self.duration = duration
        self.metadata = metadata
    }
}

public struct PTInstrumentEvent: Codable, Sendable, Equatable, Identifiable {
    public let id: UUID
    public let kind: PTInstrumentKind
    public let timestamp: Date
    public let monotonicNanoseconds: UInt64?
    public let sessionID: UUID?
    public let sceneID: String?
    public let spanID: UUID?
    public let name: String
    public let duration: TimeInterval?
    public let severity: String?
    public let metadata: [String: String]
    public let parentID: UUID?

    public init(id: UUID = UUID(),
                kind: PTInstrumentKind,
                timestamp: Date = Date(),
                monotonicNanoseconds: UInt64? = nil,
                sessionID: UUID? = nil,
                sceneID: String? = nil,
                spanID: UUID? = nil,
                name: String,
                duration: TimeInterval? = nil,
                severity: String? = nil,
                metadata: [String: String] = [:],
                parentID: UUID? = nil) {
        self.id = id
        self.kind = kind
        self.timestamp = timestamp
        self.monotonicNanoseconds = monotonicNanoseconds
        self.sessionID = sessionID
        self.sceneID = sceneID
        self.spanID = spanID
        self.name = name
        self.duration = duration
        self.severity = severity
        self.metadata = metadata
        self.parentID = parentID
    }
}

public struct PTInstrumentTrack: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let kind: PTInstrumentKind
    public var isVisible: Bool
    public var samples: [PTInstrumentSample]
    public var events: [PTInstrumentEvent]

    public init(kind: PTInstrumentKind,
                isVisible: Bool = true,
                samples: [PTInstrumentSample] = [],
                events: [PTInstrumentEvent] = []) {
        self.id = kind.rawValue
        self.kind = kind
        self.isVisible = isVisible
        self.samples = samples
        self.events = events
    }
}

public struct PTInstrumentCorrelation: Codable, Sendable, Equatable {
    public let event: PTInstrumentEvent
    public let relatedEvents: [PTInstrumentEvent]
    public let relatedSamples: [PTInstrumentSample]

    public init(event: PTInstrumentEvent,
                relatedEvents: [PTInstrumentEvent],
                relatedSamples: [PTInstrumentSample]) {
        self.event = event
        self.relatedEvents = relatedEvents
        self.relatedSamples = relatedSamples
    }
}

public struct PTInstrumentTimeline: Codable, Sendable, Equatable {
    public let startDate: Date
    public let endDate: Date
    public let tracks: [PTInstrumentTrack]

    public init(startDate: Date, endDate: Date, tracks: [PTInstrumentTrack]) {
        self.startDate = startDate
        self.endDate = max(startDate, endDate)
        self.tracks = tracks.sorted { $0.kind.rawValue < $1.kind.rawValue }
    }

    public var duration: TimeInterval {
        max(0, endDate.timeIntervalSince(startDate))
    }

    public func events(in range: DateInterval? = nil,
                      kinds: Set<PTInstrumentKind>? = nil,
                      query: String? = nil) -> [PTInstrumentEvent] {
        let normalizedQuery = query?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return tracks
            .filter { kinds?.contains($0.kind) ?? true }
            .flatMap(\.events)
            .filter { event in
                let matchesRange = range.map { $0.contains(event.timestamp) } ?? true
                let matchesQuery = normalizedQuery.map {
                    let query = $0
                    return event.name.lowercased().contains(query)
                        || event.metadata.values.contains { $0.lowercased().contains(query) }
                } ?? true
                return matchesRange && matchesQuery
            }
            .sorted { $0.timestamp < $1.timestamp }
    }

    public func samples(in range: DateInterval? = nil,
                       kinds: Set<PTInstrumentKind>? = nil) -> [PTInstrumentSample] {
        tracks
            .filter { kinds?.contains($0.kind) ?? true }
            .flatMap(\.samples)
            .filter { range?.contains($0.timestamp) ?? true }
            .sorted { $0.timestamp < $1.timestamp }
    }

    public func correlation(for eventID: UUID,
                            tolerance: TimeInterval = 0.25) -> PTInstrumentCorrelation? {
        guard let event = tracks.flatMap(\.events).first(where: { $0.id == eventID }) else { return nil }
        let distance = max(0, tolerance)
        let isNear: (UInt64?, UInt64?) -> Bool = { lhs, rhs in
            if let lhs, let rhs {
                let delta = lhs >= rhs ? lhs - rhs : rhs - lhs
                return Double(delta) / 1_000_000_000 <= distance
            }
            return false
        }
        let relatedEvents = tracks
            .flatMap(\.events)
            .filter {
                $0.id != event.id
                    && (isNear($0.monotonicNanoseconds, event.monotonicNanoseconds)
                        || ($0.monotonicNanoseconds == nil || event.monotonicNanoseconds == nil)
                        && abs($0.timestamp.timeIntervalSince(event.timestamp)) <= distance)
            }
            .sorted { $0.timestamp < $1.timestamp }
        let relatedSamples = tracks
            .flatMap(\.samples)
            .filter {
                isNear($0.monotonicNanoseconds, event.monotonicNanoseconds)
                    || ($0.monotonicNanoseconds == nil || event.monotonicNanoseconds == nil)
                    && abs($0.timestamp.timeIntervalSince(event.timestamp)) <= distance
            }
            .sorted { $0.timestamp < $1.timestamp }
        return PTInstrumentCorrelation(event: event,
                                       relatedEvents: relatedEvents,
                                       relatedSamples: relatedSamples)
    }
}

public struct PTInstrumentSessionSnapshot: Codable, Sendable, Equatable {
    public let formatVersion: Int
    public let id: UUID
    public let startDate: Date
    public let endDate: Date
    public let metadata: PTInstrumentSessionMetadata
    public let selectedInstruments: [PTInstrumentKind]
    public let timeline: PTInstrumentTimeline
    public let summary: [String: Double]
    /// The policy is optional for backward compatibility with 6.0.1 traces.
    public let samplingPolicy: PTInstrumentSamplingPolicy?

    public init(formatVersion: Int = 1,
                id: UUID,
                startDate: Date,
                endDate: Date,
                metadata: PTInstrumentSessionMetadata,
                selectedInstruments: [PTInstrumentKind],
                timeline: PTInstrumentTimeline,
                summary: [String: Double],
                samplingPolicy: PTInstrumentSamplingPolicy? = nil) {
        self.formatVersion = formatVersion
        self.id = id
        self.startDate = startDate
        self.endDate = max(startDate, endDate)
        self.metadata = metadata
        self.selectedInstruments = selectedInstruments
        self.timeline = timeline
        self.summary = summary
        self.samplingPolicy = samplingPolicy
    }
}

// English: Trace comparison is a value snapshot so analysis never shares mutable recorder state.
// Español: La comparación de trazas es un snapshot de valor y nunca comparte estado mutable del recorder.
// 中文：轨迹对比使用值类型快照，不共享 Recorder 的可变状态。
public struct PTInstrumentTraceComparison: Codable, Sendable, Equatable {
    public let leftID: UUID
    public let rightID: UUID
    public let durationDelta: TimeInterval
    public let eventCountDelta: Int
    public let sampleCountDelta: Int
    public let droppedCountDelta: Int
    public let configurationChanged: Bool

    public init(leftID: UUID,
                rightID: UUID,
                durationDelta: TimeInterval,
                eventCountDelta: Int,
                sampleCountDelta: Int,
                droppedCountDelta: Int,
                configurationChanged: Bool = false) {
        self.leftID = leftID
        self.rightID = rightID
        self.durationDelta = durationDelta
        self.eventCountDelta = eventCountDelta
        self.sampleCountDelta = sampleCountDelta
        self.droppedCountDelta = droppedCountDelta
        self.configurationChanged = configurationChanged
    }
}

// English: Network records are immutable summaries, so the Network module does not depend on the Debug module.
// Español: Los registros de red son resúmenes inmutables para que Network no dependa del módulo Debug.
// 中文：网络记录是不可变摘要，因此 Network 模块不需要依赖 Debug 模块。
public struct PTInstrumentNetworkRecord: Codable, Sendable, Equatable {
    public let requestID: String?
    public let method: String
    public let url: String
    public let statusCode: Int?
    public let requestBytes: Int64?
    public let responseBytes: Int64?
    public let duration: TimeInterval
    public let startedAtMonotonicNanoseconds: UInt64?
    public let endedAtMonotonicNanoseconds: UInt64?
    public let dnsDuration: TimeInterval?
    public let connectDuration: TimeInterval?
    public let tlsDuration: TimeInterval?
    public let timeToFirstByte: TimeInterval?
    public let retryCount: Int
    public let fromCache: Bool
    public let cancelled: Bool

    public init(requestID: String? = nil,
                method: String = "GET",
                url: String,
                statusCode: Int? = nil,
                requestBytes: Int64? = nil,
                responseBytes: Int64? = nil,
                duration: TimeInterval,
                startedAtMonotonicNanoseconds: UInt64? = nil,
                endedAtMonotonicNanoseconds: UInt64? = nil,
                dnsDuration: TimeInterval? = nil,
                connectDuration: TimeInterval? = nil,
                tlsDuration: TimeInterval? = nil,
                timeToFirstByte: TimeInterval? = nil,
                retryCount: Int = 0,
                fromCache: Bool = false,
                cancelled: Bool = false) {
        self.requestID = requestID
        self.method = method
        self.url = url
        self.statusCode = statusCode
        self.requestBytes = requestBytes
        self.responseBytes = responseBytes
        self.duration = max(0, duration)
        self.startedAtMonotonicNanoseconds = startedAtMonotonicNanoseconds
        self.endedAtMonotonicNanoseconds = endedAtMonotonicNanoseconds
        self.dnsDuration = dnsDuration
        self.connectDuration = connectDuration
        self.tlsDuration = tlsDuration
        self.timeToFirstByte = timeToFirstByte
        self.retryCount = max(0, retryCount)
        self.fromCache = fromCache
        self.cancelled = cancelled
    }
}

public enum PTInstrumentSessionError: LocalizedError, Sendable {
    case invalidDestination
    case archiveTooLarge
    case invalidArchive

    public var errorDescription: String? {
        switch self {
        case .invalidDestination:
            return "诊断归档目标路径无效"
        case .archiveTooLarge:
            return "诊断归档超过采样策略限制"
        case .invalidArchive:
            return "诊断归档格式无效"
        }
    }
}

// English: Export always redacts credentials and URL query values, even when the in-memory recording captured them.
// Español: La exportación siempre oculta credenciales y consultas URL, aunque la grabación en memoria las haya capturado.
// 中文：导出时始终脱敏凭据和 URL 查询参数，即使内存录制暂时捕获了这些内容。
public enum PTInstrumentRedactor {
    private static let sensitiveKeys = [
        "authorization", "proxy-authorization", "cookie", "set-cookie", "token",
        "access-token", "refresh-token", "password", "secret", "credential", "body"
    ]

    public static func redactURL(_ value: String) -> String {
        guard var components = URLComponents(string: value), components.host != nil else {
            return value
        }
        components.query = nil
        components.fragment = nil
        return components.string ?? "[REDACTED_URL]"
    }

    public static func redactText(_ value: String) -> String {
        var result = value
        let markers = ["Bearer ", "bearer ", "token=", "access_token=", "refresh_token=", "Authorization:"]
        for marker in markers {
            guard let range = result.range(of: marker, options: .caseInsensitive) else { continue }
            let valueStart = range.upperBound
            let end = result[valueStart...].firstIndex(where: { $0 == " " || $0 == "\n" || $0 == "&" }) ?? result.endIndex
            result.replaceSubrange(valueStart..<end, with: "[REDACTED]")
        }
        return result
    }

    public static func redactMetadata(_ metadata: [String: String]) -> [String: String] {
        metadata.reduce(into: [String: String]()) { result, pair in
            let key = pair.key
            let normalized = key.lowercased().replacingOccurrences(of: "_", with: "-")
            if sensitiveKeys.contains(where: { normalized.contains($0) }) {
                result[key] = "[REDACTED]"
            } else if normalized.contains("url") || normalized.contains("endpoint") {
                result[key] = redactURL(pair.value)
            } else {
                result[key] = redactText(pair.value)
            }
        }
    }

    public static func redact(_ snapshot: PTInstrumentSessionSnapshot) -> PTInstrumentSessionSnapshot {
        let tracks = snapshot.timeline.tracks.map { track in
            PTInstrumentTrack(
                kind: track.kind,
                isVisible: track.isVisible,
                samples: track.samples.map {
                    PTInstrumentSample(id: $0.id,
                                       kind: $0.kind,
                                       timestamp: $0.timestamp,
                                       monotonicNanoseconds: $0.monotonicNanoseconds,
                                       sessionID: $0.sessionID,
                                       sceneID: $0.sceneID,
                                       spanID: $0.spanID,
                                       value: $0.value,
                                       unit: $0.unit,
                                       duration: $0.duration,
                                       metadata: redactMetadata($0.metadata))
                },
                events: track.events.map {
                    PTInstrumentEvent(id: $0.id,
                                      kind: $0.kind,
                                      timestamp: $0.timestamp,
                                      monotonicNanoseconds: $0.monotonicNanoseconds,
                                      sessionID: $0.sessionID,
                                      sceneID: $0.sceneID,
                                      spanID: $0.spanID,
                                      name: redactText($0.name),
                                      duration: $0.duration,
                                      severity: $0.severity,
                                      metadata: redactMetadata($0.metadata),
                                      parentID: $0.parentID)
                }
            )
        }
        return PTInstrumentSessionSnapshot(
            formatVersion: snapshot.formatVersion,
            id: snapshot.id,
            startDate: snapshot.startDate,
            endDate: snapshot.endDate,
            metadata: snapshot.metadata,
            selectedInstruments: snapshot.selectedInstruments,
            timeline: PTInstrumentTimeline(startDate: snapshot.timeline.startDate,
                                           endDate: snapshot.timeline.endDate,
                                           tracks: tracks),
            summary: snapshot.summary,
            samplingPolicy: snapshot.samplingPolicy
        )
    }
}

public struct PTInstrumentTraceDocument: Codable, Sendable, Equatable {
    public let schemaVersion: Int
    public let exportedAt: Date
    public let session: PTInstrumentSessionSnapshot

    public init(schemaVersion: Int = 2,
                exportedAt: Date = Date(),
                session: PTInstrumentSessionSnapshot) {
        self.schemaVersion = schemaVersion
        self.exportedAt = exportedAt
        self.session = session
    }
}

public enum PTInstrumentTraceStore {
    public static func directoryURL(fileManager: FileManager = .default) -> URL? {
        guard let base = fileManager.urls(for: .cachesDirectory, in: .userDomainMask).first else { return nil }
        return base.appendingPathComponent("PTools/PTTraces", isDirectory: true)
    }

    public static func save(_ snapshot: PTInstrumentSessionSnapshot,
                            policy: PTInstrumentSamplingPolicy = PTInstrumentSamplingPolicy(),
                            to destination: URL? = nil) throws -> URL {
        let document = PTInstrumentTraceDocument(session: PTInstrumentRedactor.redact(snapshot))
        let normalizedPolicy = policy.normalized()
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        let data = try encoder.encode(document)
        guard data.count <= normalizedPolicy.maxTraceSizeBytes else { throw PTInstrumentSessionError.archiveTooLarge }

        let fileManager = FileManager.default
        let target: URL
        if let destination {
            guard !destination.path.isEmpty else { throw PTInstrumentSessionError.invalidDestination }
            target = destination.pathExtension.isEmpty ? destination.appendingPathExtension("pttrace") : destination
        } else {
            guard let directory = directoryURL(fileManager: fileManager) else {
                throw PTInstrumentSessionError.invalidDestination
            }
            try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
            target = directory.appendingPathComponent("\(snapshot.id.uuidString).pttrace")
        }
        try fileManager.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: target, options: .atomic)
        return target
    }

    public static func load(from url: URL) throws -> PTInstrumentSessionSnapshot {
        let data = try Data(contentsOf: url)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let document = try? decoder.decode(PTInstrumentTraceDocument.self, from: data),
              document.schemaVersion == 1 || document.schemaVersion == 2 else {
            throw PTInstrumentSessionError.invalidArchive
        }
        return PTInstrumentRedactor.redact(document.session)
    }

    // English: This named import entry makes the .pttrace workflow explicit without breaking load(from:).
    // Español: Esta entrada de importación con nombre hace explícito el flujo .pttrace sin romper load(from:).
    // 中文：这个明确命名的导入入口让 .pttrace 流程更清晰，同时保留 load(from:) 兼容性。
    public static func importTrace(from url: URL,
                                  maxBytes: Int = 10 * 1024 * 1024) throws -> PTInstrumentSessionSnapshot {
        guard maxBytes > 0,
              let values = try? url.resourceValues(forKeys: [.fileSizeKey]),
              let fileSize = values.fileSize,
              fileSize <= maxBytes else {
            throw PTInstrumentSessionError.archiveTooLarge
        }
        return try load(from: url)
    }

    // English: Replay returns a filtered value timeline and never executes application code from an archive.
    // Español: Replay devuelve una línea de tiempo filtrada y nunca ejecuta código de la aplicación desde un archivo.
    // 中文：回放只返回过滤后的值类型时间线，不会执行归档中的任何业务代码。
    public static func replay(_ snapshot: PTInstrumentSessionSnapshot,
                              through elapsed: TimeInterval? = nil) -> PTInstrumentTimeline {
        let endDate: Date
        if let elapsed {
            endDate = min(snapshot.endDate,
                          snapshot.startDate.addingTimeInterval(max(0, elapsed)))
        } else {
            endDate = snapshot.endDate
        }
        let tracks = snapshot.timeline.tracks.map { track in
            PTInstrumentTrack(kind: track.kind,
                              isVisible: track.isVisible,
                              samples: track.samples.filter { $0.timestamp <= endDate },
                              events: track.events.filter { $0.timestamp <= endDate })
        }
        return PTInstrumentTimeline(startDate: snapshot.startDate,
                                    endDate: endDate,
                                    tracks: tracks)
    }

    public static func compare(_ left: PTInstrumentSessionSnapshot,
                               _ right: PTInstrumentSessionSnapshot) -> PTInstrumentTraceComparison {
        PTInstrumentTraceComparison(leftID: left.id,
                                    rightID: right.id,
                                    durationDelta: right.timeline.duration - left.timeline.duration,
                                    eventCountDelta: Int(right.summary["eventCount"] ?? 0)
                                        - Int(left.summary["eventCount"] ?? 0),
                                    sampleCountDelta: Int(right.summary["sampleCount"] ?? 0)
                                        - Int(left.summary["sampleCount"] ?? 0),
                                    droppedCountDelta: Int(right.summary["droppedCount"] ?? 0)
                                        - Int(left.summary["droppedCount"] ?? 0),
                                    configurationChanged: left.samplingPolicy != right.samplingPolicy)
    }

    public static func history() -> [URL] {
        guard let directory = directoryURL() else { return [] }
        return (try? FileManager.default.contentsOfDirectory(at: directory,
                                                               includingPropertiesForKeys: [.contentModificationDateKey],
                                                               options: [.skipsHiddenFiles]))?
            .filter { $0.pathExtension == "pttrace" }
            .sorted { lhs, rhs in
                let leftDate = (try? lhs.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? nil
                let rightDate = (try? rhs.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? nil
                return (leftDate ?? .distantPast) > (rightDate ?? .distantPast)
            } ?? []
    }
}

// English: The bounded ring buffer overwrites the oldest diagnostics entry instead of growing without limit.
// Español: El buffer circular limitado sobrescribe la entrada más antigua en lugar de crecer sin límite.
// 中文：有界环形缓冲覆盖最旧的诊断记录，避免内存随录制时间无限增长。
private typealias PTInstrumentRingBuffer<Element> = PTDebugRingBuffer<Element>

// English: The session actor is the single mutable owner for samples, events, limits, and export snapshots.
// Español: El actor de sesión es el único propietario mutable de muestras, eventos, límites y snapshots exportables.
// 中文：Session actor 是采样、事件、限制和导出快照的唯一可变所有者。
public actor PTInstrumentSession {
    public enum State: String, Sendable {
        case recording
        case stopped
    }

    public let id: UUID
    public let selectedInstruments: [PTInstrumentKind]
    public let metadata: PTInstrumentSessionMetadata
    public let policy: PTInstrumentSamplingPolicy

    private let startDate: Date
    private let startMonotonicNanoseconds: UInt64
    private var endDate: Date?
    private var endMonotonicNanoseconds: UInt64?
    private var state: State = .recording
    private var sampleBuffers: [PTInstrumentKind: PTInstrumentRingBuffer<PTInstrumentSample>] = [:]
    private var eventBuffers: [PTInstrumentKind: PTInstrumentRingBuffer<PTInstrumentEvent>] = [:]
    private var eventCount = 0
    private var sampleCount = 0
    private var droppedCount = 0
    private var droppedByKind: [PTInstrumentKind: Int] = [:]
    private var overflowKinds: Set<PTInstrumentKind> = []
    private var samplerTickCount = 0
    private var samplerOverheadNanoseconds: UInt64 = 0

    public init(id: UUID = UUID(),
                selectedInstruments: [PTInstrumentKind] = PTInstrumentKind.allCases,
                metadata: PTInstrumentSessionMetadata,
                policy: PTInstrumentSamplingPolicy = PTInstrumentSamplingPolicy()) {
        self.id = id
        self.selectedInstruments = Array(Set(selectedInstruments)).sorted { $0.rawValue < $1.rawValue }
        self.metadata = metadata
        self.policy = policy.normalized()
        self.startDate = Date()
        self.startMonotonicNanoseconds = DispatchTime.now().uptimeNanoseconds
    }

    public func start() {
        // A stopped session is terminal; create a new session for a new
        // generation instead of reusing buffers with an old clock origin.
        guard state == .recording else { return }
    }

    @discardableResult
    public func stop() -> PTInstrumentSessionSnapshot {
        state = .stopped
        endDate = endDate ?? Date()
        endMonotonicNanoseconds = endMonotonicNanoseconds ?? DispatchTime.now().uptimeNanoseconds
        return makeSnapshot()
    }

    public func currentState() -> State {
        state
    }

    public func recordSample(_ sample: PTInstrumentSample) {
        guard shouldRecord(kind: sample.kind) else { return }
        var buffer = sampleBuffers[sample.kind]
            ?? PTInstrumentRingBuffer(capacity: capacity(for: sample.kind,
                                                         totalLimit: policy.maxSampleCount),
                                          maxBytes: byteBudget(for: sample.kind))
        let normalized = sample.monotonicNanoseconds == nil || sample.sessionID == nil
            ? PTInstrumentSample(id: sample.id,
                                 kind: sample.kind,
                                 timestamp: sample.timestamp,
                                 monotonicNanoseconds: sample.monotonicNanoseconds ?? DispatchTime.now().uptimeNanoseconds,
                                 sessionID: id,
                                 sceneID: sample.sceneID,
                                 spanID: sample.spanID,
                                 value: sample.value,
                                 unit: sample.unit,
                                 duration: sample.duration,
                                 metadata: sample.metadata)
            : sample
        if buffer.append(normalized, estimatedBytes: estimatedBytes(for: normalized)) {
            droppedCount += 1
            droppedByKind[sample.kind, default: 0] += 1
            overflowKinds.insert(sample.kind)
        }
        sampleBuffers[sample.kind] = buffer
        sampleCount += 1
    }

    public func recordEvent(_ event: PTInstrumentEvent) {
        guard shouldRecord(kind: event.kind) else { return }
        let totalLimit = event.kind == .logs ? policy.logRetention : policy.maxEventCount
        var buffer = eventBuffers[event.kind]
            ?? PTInstrumentRingBuffer(capacity: capacity(for: event.kind,
                                                         totalLimit: totalLimit),
                                          maxBytes: byteBudget(for: event.kind))
        let normalized = event.monotonicNanoseconds == nil
            ? PTInstrumentEvent(id: event.id,
                                kind: event.kind,
                                timestamp: event.timestamp,
                                monotonicNanoseconds: DispatchTime.now().uptimeNanoseconds,
                                sessionID: id,
                                sceneID: event.sceneID,
                                spanID: event.spanID,
                                name: event.name,
                                duration: event.duration,
                                severity: event.severity,
                                metadata: event.metadata,
                                parentID: event.parentID)
            : (event.sessionID == nil
                ? PTInstrumentEvent(id: event.id,
                                    kind: event.kind,
                                    timestamp: event.timestamp,
                                    monotonicNanoseconds: event.monotonicNanoseconds,
                                    sessionID: id,
                                    sceneID: event.sceneID,
                                    spanID: event.spanID,
                                    name: event.name,
                                    duration: event.duration,
                                    severity: event.severity,
                                    metadata: event.metadata,
                                    parentID: event.parentID)
                : event)
        if buffer.append(normalized, estimatedBytes: estimatedBytes(for: normalized)) {
            droppedCount += 1
            droppedByKind[event.kind, default: 0] += 1
            overflowKinds.insert(event.kind)
        }
        eventBuffers[event.kind] = buffer
        eventCount += 1
    }

    /// Records sampler self-cost without creating a second high-frequency track.
    public func recordSamplerCost(nanoseconds: UInt64) {
        guard state == .recording else { return }
        samplerTickCount += 1
        samplerOverheadNanoseconds += nanoseconds
    }

    /// Cheap point-in-time read for remote Debug consumers.
    /// Unlike snapshot(), this does not construct every track and timeline.
    public func latestSamples(for kinds: Set<PTInstrumentKind>) -> [PTInstrumentKind: PTInstrumentSample] {
        var output: [PTInstrumentKind: PTInstrumentSample] = [:]
        for kind in kinds {
            if let sample = sampleBuffers[kind]?.latestValue {
                output[kind] = sample
            }
        }
        return output
    }

    public func snapshot() -> PTInstrumentSessionSnapshot {
        makeSnapshot()
    }

    public func timeline() -> PTInstrumentTimeline {
        makeSnapshot().timeline
    }

    public func export(to destination: URL? = nil) throws -> URL {
        try PTInstrumentTraceStore.save(makeSnapshot(), policy: policy, to: destination)
    }

    private func shouldRecord(kind: PTInstrumentKind) -> Bool {
        guard state == .recording, selectedInstruments.contains(kind) else { return false }
        let now = DispatchTime.now().uptimeNanoseconds
        let elapsed = Double(now >= startMonotonicNanoseconds
                             ? now - startMonotonicNanoseconds
                             : 0) / 1_000_000_000
        guard elapsed <= policy.maxSessionDuration else {
            state = .stopped
            endDate = Date()
            endMonotonicNanoseconds = now
            return false
        }
        return true
    }

    private func makeSnapshot() -> PTInstrumentSessionSnapshot {
        let end = endDate ?? Date()
        let kinds = Set(sampleBuffers.keys).union(eventBuffers.keys)
        let tracks = kinds.map { kind in
            PTInstrumentTrack(kind: kind,
                              samples: sampleBuffers[kind]?.orderedValues ?? [],
                              events: eventBuffers[kind]?.orderedValues ?? [])
        }
        let timeline = PTInstrumentTimeline(startDate: startDate, endDate: end, tracks: tracks)
        let cpuSamples = timeline.samples(kinds: [.cpu])
        let memorySamples = timeline.samples(kinds: [.memory])
        let fpsSamples = timeline.samples(kinds: [.fps])
        let frameTimeSamples = timeline.samples(kinds: [.frameTime])
        var summary: [String: Double] = [
            "duration": timeline.duration,
            "eventCount": Double(eventCount),
            "sampleCount": Double(sampleCount),
            "droppedCount": Double(droppedCount)
        ]
        if let cpuPeak = cpuSamples.map(\.value).max() {
            summary["cpuPeakPercent"] = cpuPeak
        }
        if let memoryPeak = memorySamples.map(\.value).max() {
            summary["memoryPeakMB"] = memoryPeak
        }
        if let firstMemory = memorySamples.first?.value,
           let lastMemory = memorySamples.last?.value {
            summary["memoryGrowthMB"] = lastMemory - firstMemory
        }
        if !fpsSamples.isEmpty {
            summary["fpsAverage"] = fpsSamples.map(\.value).reduce(0, +) / Double(fpsSamples.count)
        }
        if !frameTimeSamples.isEmpty {
            summary["frameTimeAverageMs"] = frameTimeSamples.map(\.value).reduce(0, +) / Double(frameTimeSamples.count)
        }
        summary["hitchCount"] = Double(timeline.events(kinds: [.hitch]).count)
        summary["mainThreadStallCount"] = Double(timeline.events(kinds: [.mainThreadStall]).count)
        summary["bufferBytes"] = Double(sampleBuffers.values.reduce(0) { $0 + $1.estimatedByteCount }
            + eventBuffers.values.reduce(0) { $0 + $1.estimatedByteCount })
        summary["samplerTickCount"] = Double(samplerTickCount)
        summary["samplerOverheadMs"] = Double(samplerOverheadNanoseconds) / 1_000_000
        summary["samplingProfileCode"] = policy.profile == "high" ? 2 : (policy.profile == "balanced" ? 1 : 0)
        if timeline.duration > 0 {
            summary["samplerOverheadPercent"] = min(100,
                Double(samplerOverheadNanoseconds) / 1_000_000_000 / timeline.duration * 100)
        }
        for (kind, count) in droppedByKind {
            summary["dropped.\(kind.rawValue)"] = Double(count)
        }
        summary["overflowKindCount"] = Double(overflowKinds.count)
        return PTInstrumentSessionSnapshot(
            id: id,
            startDate: startDate,
            endDate: end,
            metadata: metadata,
            selectedInstruments: selectedInstruments,
            timeline: timeline,
            summary: summary,
            samplingPolicy: policy
        )
    }

    private func capacity(for kind: PTInstrumentKind, totalLimit: Int) -> Int {
        max(1, totalLimit / max(1, selectedInstruments.count))
    }

    private func byteBudget(for _: PTInstrumentKind) -> Int {
        max(64 * 1024, 4 * 1024 * 1024 / max(1, selectedInstruments.count))
    }

    private func estimatedBytes(for sample: PTInstrumentSample) -> Int {
        sample.unit.utf8.count
            + sample.metadata.reduce(0) { $0 + $1.key.utf8.count + $1.value.utf8.count }
            + 64
    }

    private func estimatedBytes(for event: PTInstrumentEvent) -> Int {
        event.name.utf8.count
            + event.metadata.reduce(0) { $0 + $1.key.utf8.count + $1.value.utf8.count }
            + 96
    }
}

// English: The active session lookup is actor-isolated so PTTrace can be called from any task safely.
// Español: La sesión activa se consulta dentro de un actor para que PTTrace pueda llamarse desde cualquier tarea con seguridad.
// 中文：活动 Session 通过 actor 隔离，PTTrace 可以从任意任务安全调用。
private actor PTTraceRuntime {
    static let shared = PTTraceRuntime()
    private var session: PTInstrumentSession?
    private var generation: UUID?
    private var order: UInt64 = 0

    func install(_ session: PTInstrumentSession?, generation: UUID, order: UInt64) {
        guard order >= self.order else { return }
        self.order = order
        self.generation = generation
        self.session = session
    }

    func clear(generation: UUID, order: UInt64) {
        guard order >= self.order, self.generation == generation else { return }
        self.order = order
        self.generation = nil
        self.session = nil
    }

    func current() -> PTInstrumentSession? {
        session
    }
}

private actor PTTraceEndState {
    private var didEnd = false

    func markEnded() -> Bool {
        guard !didEnd else { return false }
        didEnd = true
        return true
    }
}

private enum PTTraceTaskContext {
    @TaskLocal static var parentID: UUID?
}

public struct PTTraceToken: Sendable {
    public let id: UUID
    public let name: String

    private let startedAt: UInt64
    private let startedDate: Date
    private let initialMetadata: [String: String]
    private let parentID: UUID?
    private let explicitSession: PTInstrumentSession?
    private let lookupTask: Task<PTInstrumentSession?, Never>?
    private let endState: PTTraceEndState

    fileprivate init(name: String,
                     session: PTInstrumentSession?,
                     metadata: [String: String]) {
        self.id = UUID()
        self.name = name
        self.startedAt = DispatchTime.now().uptimeNanoseconds
        self.startedDate = Date()
        self.initialMetadata = metadata
        self.parentID = PTTraceTaskContext.parentID
        self.explicitSession = session
        self.lookupTask = session == nil ? Task { await PTTraceRuntime.shared.current() } : nil
        self.endState = PTTraceEndState()
    }

    public func end(metadata: [String: String] = [:]) {
        let endDate = Date()
        let endNanos = DispatchTime.now().uptimeNanoseconds
        let elapsed = Double(endNanos >= startedAt ? endNanos - startedAt : 0) / 1_000_000_000
        let mergedMetadata = initialMetadata.merging(metadata) { _, new in new }
        let state = endState
        let explicitSession = explicitSession
        let lookupTask = lookupTask
        let event = PTInstrumentEvent(id: id,
                                      kind: .custom,
                                      timestamp: endDate,
                                      monotonicNanoseconds: endNanos,
                                      spanID: id,
                                      name: name,
                                      duration: elapsed,
                                      metadata: PTInstrumentRedactor.redactMetadata(mergedMetadata),
                                      parentID: parentID)
        Task {
            guard await state.markEnded() else { return }
            let session: PTInstrumentSession?
            if let explicitSession {
                session = explicitSession
            } else if let lookupTask {
                session = await lookupTask.value
            } else {
                session = await PTTraceRuntime.shared.current()
            }
            await session?.recordEvent(event)
        }
    }
}

public enum PTTrace {
    public static func begin(_ name: String,
                             session: PTInstrumentSession? = nil,
                             metadata: [String: String] = [:]) -> PTTraceToken {
        PTTraceToken(name: name, session: session, metadata: metadata)
    }

    @discardableResult
    public static func measure<T>(_ name: String,
                                 session: PTInstrumentSession? = nil,
                                 metadata: [String: String] = [:],
                                 _ operation: () throws -> T) rethrows -> T {
        let token = begin(name, session: session, metadata: metadata)
        defer { token.end() }
        return try operation()
    }

    @discardableResult
    public static func measure<T>(_ name: String,
                                 session: PTInstrumentSession? = nil,
                                 metadata: [String: String] = [:],
                                 _ operation: () async throws -> T) async rethrows -> T {
        let token = begin(name, session: session, metadata: metadata)
        defer { token.end() }
        return try await PTTraceTaskContext.$parentID.withValue(token.id) {
            try await operation()
        }
    }
}

// English: The display link uses the active screen refresh rate and never assumes a 60 Hz frame budget.
// Español: El display link usa la frecuencia real de la pantalla activa y nunca supone un presupuesto de 60 Hz.
// 中文：DisplayLink 使用当前屏幕真实刷新率，不假定 60 Hz 的帧预算。
@MainActor
private final class PTInstrumentDisplayLinkSampler: NSObject {
    private let session: PTInstrumentSession
    private let policy: PTInstrumentSamplingPolicy
    private let refreshRate: Double
    private var displayLink: CADisplayLink?
    private var windowStart: CFTimeInterval?
    private var frameCount = 0
    private var isPausedForLifecycle = false

    init(session: PTInstrumentSession, policy: PTInstrumentSamplingPolicy, window: UIWindow?) {
        self.session = session
        self.policy = policy
        // FPS is a scene-owned measurement. If the caller has no window, do
        // not silently sample the main display, which may belong to another
        // scene or an external display. The session metadata may still use its
        // documented hardware fallback; this sampler simply remains stopped.
        self.refreshRate = Double((window?.windowScene?.screen ?? window?.screen)?.maximumFramesPerSecond ?? 0)
        super.init()
        let center = NotificationCenter.default
        center.addObserver(self,
                           selector: #selector(applicationDidEnterBackground),
                           name: UIApplication.didEnterBackgroundNotification,
                           object: nil)
        center.addObserver(self,
                           selector: #selector(applicationWillEnterForeground),
                           name: UIApplication.willEnterForegroundNotification,
                           object: nil)
        if let scene = window?.windowScene {
            center.addObserver(self,
                               selector: #selector(sceneWillDeactivate(_:)),
                               name: UIScene.willDeactivateNotification,
                               object: scene)
            center.addObserver(self,
                               selector: #selector(sceneDidActivate(_:)),
                               name: UIScene.didActivateNotification,
                               object: scene)
        }
    }

    func start() {
        guard displayLink == nil, refreshRate > 0 else { return }
        let link = CADisplayLink(target: self, selector: #selector(tick(_:)))
        link.preferredFramesPerSecond = Int(refreshRate)
        link.add(to: .main, forMode: .common)
        displayLink = link
    }

    func stop() {
        displayLink?.invalidate()
        displayLink = nil
        windowStart = nil
        frameCount = 0
        isPausedForLifecycle = false
        NotificationCenter.default.removeObserver(self)
    }

    @objc private func applicationDidEnterBackground() {
        pauseForLifecycle()
    }

    @objc private func applicationWillEnterForeground() {
        resumeForLifecycle()
    }

    @objc private func sceneWillDeactivate(_ notification: Notification) {
        pauseForLifecycle()
    }

    @objc private func sceneDidActivate(_ notification: Notification) {
        resumeForLifecycle()
    }

    private func pauseForLifecycle() {
        isPausedForLifecycle = true
        displayLink?.isPaused = true
        windowStart = nil
        frameCount = 0
    }

    private func resumeForLifecycle() {
        isPausedForLifecycle = false
        windowStart = nil
        frameCount = 0
        displayLink?.isPaused = false
    }

    @objc private func tick(_ link: CADisplayLink) {
        guard !isPausedForLifecycle else { return }
        guard let start = windowStart else {
            windowStart = link.timestamp
            return
        }
        frameCount += 1
        let elapsed = link.timestamp - start
        guard elapsed >= policy.fpsSampleInterval else { return }
        let fps = Double(frameCount) / elapsed
        let frameTime = elapsed / Double(max(1, frameCount))
        let frameBudget = 1 / refreshRate
        let date = Date()
        let monotonicNanoseconds = UInt64(max(0, link.timestamp) * 1_000_000_000)
        let session = session
        Task {
            await session.recordSample(PTInstrumentSample(kind: .fps,
                                                          timestamp: date,
                                                          monotonicNanoseconds: monotonicNanoseconds,
                                                          value: fps,
                                                          unit: "frames/s",
                                                          metadata: ["refreshRate": String(refreshRate)]))
            await session.recordSample(PTInstrumentSample(kind: .frameTime,
                                                          timestamp: date,
                                                          monotonicNanoseconds: monotonicNanoseconds,
                                                          value: frameTime * 1_000,
                                                          unit: "ms",
                                                          metadata: ["refreshRate": String(refreshRate)]))
            if frameTime > frameBudget * 2 {
                let severity = frameTime > frameBudget * 4 ? "severe" : "hitch"
                await session.recordEvent(PTInstrumentEvent(kind: .hitch,
                                                            timestamp: date,
                                                            monotonicNanoseconds: monotonicNanoseconds,
                                                            name: severity,
                                                            duration: frameTime,
                                                            metadata: ["refreshRate": String(refreshRate)]))
            }
        }
        windowStart = link.timestamp
        frameCount = 0
    }
}

// English: Resource sampling runs off the main actor and records only cheap process snapshots.
// Español: El muestreo de recursos se ejecuta fuera de MainActor y solo registra snapshots baratos del proceso.
// 中文：资源采样在 MainActor 之外执行，只记录低成本的进程快照。
private enum PTInstrumentResourceReader {
    static func memoryMB() -> Double? {
        var info = mach_task_basic_info()
        var count = mach_msg_type_number_t(MemoryLayout<mach_task_basic_info>.size / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(MACH_TASK_BASIC_INFO), $0, &count)
            }
        }
        return result == KERN_SUCCESS ? Double(info.resident_size) / 1_048_576 : nil
    }

    static func footprintMB() -> Double? {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }
        return result == KERN_SUCCESS ? Double(info.phys_footprint) / 1_048_576 : nil
    }

    static func cpuPercent() -> Double? {
        guard let threads = withThreadPorts({ $0 }) else { return nil }
        var total = 0.0
        for thread in threads {
            var info = thread_basic_info()
            var infoCount = mach_msg_type_number_t(THREAD_INFO_MAX)
            let result = withUnsafeMutablePointer(to: &info) {
                $0.withMemoryRebound(to: integer_t.self, capacity: 1) {
                    thread_info(thread, thread_flavor_t(THREAD_BASIC_INFO), $0, &infoCount)
                }
            }
            guard result == KERN_SUCCESS else { continue }
            guard info.flags & TH_FLAGS_IDLE == 0 else { continue }
            total += Double(info.cpu_usage) / Double(TH_USAGE_SCALE) * 100
        }
        return total / Double(max(1, ProcessInfo.processInfo.activeProcessorCount))
    }

    static func freeDiskMB() -> Double? {
        guard let attributes = try? FileManager.default.attributesOfFileSystem(forPath: NSHomeDirectory()),
              let bytes = attributes[.systemFreeSize] as? NSNumber else { return nil }
        return bytes.doubleValue / 1_048_576
    }

    static func threadCount() -> Double? {
        guard let threads = withThreadPorts({ $0 }) else { return nil }
        return Double(threads.count)
    }

    private static func withThreadPorts<T>(_ body: ([thread_t]) -> T) -> T? {
        var threads: thread_act_array_t?
        var count = mach_msg_type_number_t(0)
        guard task_threads(mach_task_self_, &threads, &count) == KERN_SUCCESS,
              let threads else { return nil }
        let ports = Array(UnsafeBufferPointer(start: threads, count: Int(count)))
        defer {
            for port in ports {
                mach_port_deallocate(mach_task_self_, port)
            }
            vm_deallocate(mach_task_self_,
                          vm_address_t(UInt(bitPattern: threads)),
                          vm_size_t(Int(count) * MemoryLayout<thread_t>.stride))
        }
        return body(ports)
    }
}

private actor PTInstrumentResourceSampler {
    private var task: Task<Void, Never>?
    private var generation: UUID?
    private var order: UInt64 = 0

    func start(session: PTInstrumentSession,
               policy: PTInstrumentSamplingPolicy,
               instruments: Set<PTInstrumentKind>,
               generation: UUID,
               order: UInt64) {
        guard order >= self.order else { return }
        self.order = order
        task?.cancel()
        self.generation = generation
        let generationMarker = generation.uuidString
        task = Task {
            while !Task.isCancelled {
                guard self.isCurrent(generation) else { break }
                let tickStart = DispatchTime.now().uptimeNanoseconds
                let timestamp = Date()
                let monotonicNanoseconds = DispatchTime.now().uptimeNanoseconds
                if instruments.contains(.cpu) {
                    let value = PTInstrumentResourceReader.cpuPercent()
                    await session.recordSample(PTInstrumentSample(kind: .cpu,
                                                                   timestamp: timestamp,
                                                                   monotonicNanoseconds: monotonicNanoseconds,
                                                                   value: value ?? 0,
                                                                   unit: value == nil ? "unavailable" : "%",
                                                                   metadata: (value == nil ? ["availability": "unavailable"] : [:])
                                                                       .merging(["generation": generationMarker]) { _, new in new }))
                }
                if instruments.contains(.memory) {
                    let value = PTInstrumentResourceReader.memoryMB()
                    await session.recordSample(PTInstrumentSample(kind: .memory,
                                                                   timestamp: timestamp,
                                                                   monotonicNanoseconds: monotonicNanoseconds,
                                                                   value: value ?? 0,
                                                                   unit: value == nil ? "unavailable" : "MB",
                                                                   metadata: (value == nil ? ["availability": "unavailable"] : [:])
                                                                       .merging(["generation": generationMarker]) { _, new in new }))
                    let footprint = PTInstrumentResourceReader.footprintMB()
                    await session.recordSample(PTInstrumentSample(kind: .memory,
                                                                   timestamp: timestamp,
                                                                   monotonicNanoseconds: monotonicNanoseconds,
                                                                   value: footprint ?? 0,
                                                                   unit: footprint == nil ? "unavailable" : "footprintMB",
                                                                   metadata: ["metric": "phys_footprint", "generation": generationMarker]
                                                                       .merging(footprint == nil ? ["availability": "unavailable"] : [:]) { _, new in new }))
                }
                if instruments.contains(.disk) {
                    let value = PTInstrumentResourceReader.freeDiskMB()
                    await session.recordSample(PTInstrumentSample(kind: .disk,
                                                                   timestamp: timestamp,
                                                                   monotonicNanoseconds: monotonicNanoseconds,
                                                                   value: value ?? 0,
                                                                   unit: value == nil ? "unavailable" : "MB",
                                                                   metadata: ["scope": "filesystem-free", "generation": generationMarker]
                                                                       .merging(value == nil ? ["availability": "unavailable"] : [:]) { _, new in new }))
                }
                if instruments.contains(.threads) {
                    let value = PTInstrumentResourceReader.threadCount()
                    await session.recordSample(PTInstrumentSample(kind: .threads,
                                                                   timestamp: timestamp,
                                                                   monotonicNanoseconds: monotonicNanoseconds,
                                                                   value: value ?? 0,
                                                                   unit: value == nil ? "unavailable" : "threads",
                                                                   metadata: (value == nil ? ["availability": "unavailable"] : [:])
                                                                       .merging(["generation": generationMarker]) { _, new in new }))
                }
                let tickEnd = DispatchTime.now().uptimeNanoseconds
                await session.recordSamplerCost(nanoseconds: tickEnd >= tickStart ? tickEnd - tickStart : 0)
                do {
                    try await Task.sleep(nanoseconds: PTInstrumentSamplingPolicy.nanoseconds(for: policy.cpuMemoryInterval))
                } catch {
                    break
                }
            }
        }
    }

    func stop(generation expectedGeneration: UUID? = nil, order: UInt64) {
        guard order >= self.order else { return }
        self.order = order
        if let expectedGeneration, generation != expectedGeneration { return }
        task?.cancel()
        task = nil
        generation = nil
    }

    private func isCurrent(_ expectedGeneration: UUID) -> Bool {
        generation == expectedGeneration
    }
}

// English: The stall sampler measures the time required to execute a no-op on MainActor and is fully cancellable.
// Español: El muestreador de bloqueos mide el tiempo de ejecutar una operación vacía en MainActor y se puede cancelar por completo.
// 中文：卡顿采样器测量 MainActor 执行空操作所需的时间，并支持完整取消。
private actor PTMainThreadStallSampler {
    private var task: Task<Void, Never>?
    private var generation: UUID?
    private var order: UInt64 = 0

    func start(session: PTInstrumentSession,
               policy: PTInstrumentSamplingPolicy,
               generation: UUID,
               order: UInt64) {
        guard order >= self.order else { return }
        self.order = order
        task?.cancel()
        self.generation = generation
        let generationMarker = generation.uuidString
        task = Task {
            while !Task.isCancelled {
                guard self.isCurrent(generation) else { break }
                do {
                    try await Task.sleep(nanoseconds: PTInstrumentSamplingPolicy.nanoseconds(for: policy.mainThreadStallInterval))
                } catch {
                    break
                }
                let begin = DispatchTime.now().uptimeNanoseconds
                await MainActor.run { () }
                let end = DispatchTime.now().uptimeNanoseconds
                let duration = Double(end >= begin ? end - begin : 0) / 1_000_000_000
                guard duration >= policy.mainThreadStallThreshold else { continue }
                let date = Date()
                await session.recordSample(PTInstrumentSample(kind: .mainThreadStall,
                                                              timestamp: date,
                                                              monotonicNanoseconds: begin,
                                                              value: duration * 1_000,
                                                              unit: "ms",
                                                              duration: duration,
                                                              metadata: ["generation": generationMarker]))
                await session.recordEvent(PTInstrumentEvent(kind: .mainThreadStall,
                                                            timestamp: date,
                                                            monotonicNanoseconds: end,
                                                            name: "main-thread-stall",
                                                            duration: duration,
                                                            metadata: ["generation": generationMarker]))
            }
        }
    }

    func stop(generation expectedGeneration: UUID? = nil, order: UInt64) {
        guard order >= self.order else { return }
        self.order = order
        if let expectedGeneration, generation != expectedGeneration { return }
        task?.cancel()
        task = nil
        generation = nil
    }

    private func isCurrent(_ expectedGeneration: UUID) -> Bool {
        generation == expectedGeneration
    }
}

// English: Recorder consumes Debug events and the shared PTLogger memory stream; it never installs another swizzle or collector.
// Español: Recorder consume eventos de Debug y el flujo de memoria compartido de PTLogger; nunca instala otro swizzle ni collector.
// 中文：Recorder 消费 Debug 事件和共享的 PTLogger 内存流，不重复安装 swizzle 或 Collector。
@MainActor
public final class PTInstrumentRecorder: NSObject {
    public static let shared = PTInstrumentRecorder()

    public private(set) var session: PTInstrumentSession?
    public private(set) var isRecording = false
    public private(set) var generation = UUID()
    public var currentProfile: String { policy.profile }

    public enum LeaseError: Error, Equatable, Sendable {
        case invalidOwner
        case staleLease
    }

    /// Exact owner handle for a recorder session. The handle is intentionally
    /// not reconstructible from an owner string, so a stopped/restarted
    /// generation cannot be released by an old caller.
    public struct Lease: Sendable, Identifiable {
        public let id: UUID
        public let owner: String
        public let generation: UUID
        public let sessionID: UUID
        public let session: PTInstrumentSession

        fileprivate init(id: UUID = UUID(),
                         owner: String,
                         generation: UUID,
                         session: PTInstrumentSession) {
            self.id = id
            self.owner = owner
            self.generation = generation
            self.sessionID = session.id
            self.session = session
        }
    }

    private var selectedInstruments: Set<PTInstrumentKind> = []
    private var policy = PTInstrumentSamplingPolicy()
    private var displayLinkSampler: PTInstrumentDisplayLinkSampler?
    private let resourceSampler = PTInstrumentResourceSampler()
    private let stallSampler = PTMainThreadStallSampler()
    private var eventObserverToken: UUID?
#if canImport(PToolsLogging) || POOTOOLS_LOGGING
    private var logSubscriptionTask: Task<Void, Never>?
    private var memoryLogDestination: PTMemoryLogDestination?
#endif
    private var durationTask: Task<Void, Never>?
    private var samplerStartTasks: [Task<Void, Never>] = []
    private var transactionOrder: UInt64 = 0
    private var leases: [UUID: Lease] = [:]
    private var leaseIDsByOwner: [String: UUID] = [:]
    private var bridgeGeneration: UUID?
    private enum State {
        case idle
        case recording
        case stopping
    }
    private var state: State = .idle
    // A remote Studio session can lazily start instruments, but another local
    // consumer taking over must not be stopped when the Studio disconnects.
    private var studioOwnsSession = false
    private var studioLease: Lease?

    public func startStudioSamplerIfNeeded() {
        guard studioLease == nil else { return }
        guard let lease = acquire(owner: "studio",
                                  instruments: [.fps, .cpu, .memory]) else { return }
        studioLease = lease
        studioOwnsSession = true
    }

    public func releaseStudioSamplerIfOwned() async {
        guard studioOwnsSession, let studioLease else { return }
        studioOwnsSession = false
        self.studioLease = nil
        _ = await release(studioLease)
    }

    public override init() {
        super.init()
    }

    /// Acquires a stable owner lease over the shared recorder transaction.
    /// Re-acquiring the same owner in the same generation is idempotent.
    @discardableResult
    public func acquire(owner rawOwner: String,
                        instruments: [PTInstrumentKind] = PTInstrumentKind.allCases,
                        policy: PTInstrumentSamplingPolicy = PTInstrumentSamplingPolicy(),
                        window: UIWindow? = nil) -> Lease? {
        let owner = rawOwner.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !owner.isEmpty else { return nil }
        if let existingID = leaseIDsByOwner[owner], let existing = leases[existingID],
           isRecording, existing.generation == generation,
           existing.sessionID == session?.id {
            return existing
        }
        if let staleID = leaseIDsByOwner.removeValue(forKey: owner) {
            leases.removeValue(forKey: staleID)
        }
        if !isRecording {
            _ = start(instruments: instruments, policy: policy, window: window)
        }
        guard let session, isRecording else { return nil }
        let lease = Lease(owner: owner, generation: generation, session: session)
        leases[lease.id] = lease
        leaseIDsByOwner[owner] = lease.id
        return lease
    }

    /// Releases exactly the issued lease. The shared transaction is stopped
    /// only after its final owner leaves.
    @discardableResult
    public func release(_ lease: Lease) async -> Bool {
        guard let current = leases[lease.id], current.id == lease.id,
              current.generation == lease.generation,
              current.sessionID == lease.sessionID else { return false }
        leases.removeValue(forKey: lease.id)
        if leaseIDsByOwner[lease.owner] == lease.id {
            leaseIDsByOwner.removeValue(forKey: lease.owner)
        }
        guard leases.isEmpty else { return true }
        _ = await stop()
        return true
    }

    @discardableResult
    public func start(instruments: [PTInstrumentKind] = PTInstrumentKind.allCases,
                     policy: PTInstrumentSamplingPolicy = PTInstrumentSamplingPolicy(),
                     window: UIWindow? = nil) -> PTInstrumentSession {
        if isRecording, let session {
            // A normal recorder start is an explicit local consumer takeover.
            if let studioLease {
                leases.removeValue(forKey: studioLease.id)
                if leaseIDsByOwner[studioLease.owner] == studioLease.id {
                    leaseIDsByOwner.removeValue(forKey: studioLease.owner)
                }
                self.studioLease = nil
            }
            studioOwnsSession = false
            return session
        }
        studioOwnsSession = false
        studioLease = nil
        transactionOrder &+= 1
        let generation = UUID()
        self.generation = generation
        state = .recording
        let instrumentSet = Set(instruments)
        let metadata = PTInstrumentSessionMetadata.current(window: window)
        let normalizedPolicy = policy.normalized()
        let session = PTInstrumentSession(selectedInstruments: instruments,
                                          metadata: metadata,
                                          policy: normalizedPolicy)
        self.session = session
        self.selectedInstruments = instrumentSet
        self.policy = normalizedPolicy
        self.isRecording = true

        let transactionOrder = self.transactionOrder
        Task { await PTTraceRuntime.shared.install(session, generation: generation, order: transactionOrder) }
        retireBridgesForNewGeneration()
        bridgeGeneration = generation
        installEventBridgeIfNeeded(generation: generation)
        installLogBridgeIfNeeded(generation: generation)

        if instrumentSet.contains(.fps) || instrumentSet.contains(.frameTime) || instrumentSet.contains(.hitch) {
            let sampler = PTInstrumentDisplayLinkSampler(session: session, policy: normalizedPolicy, window: window)
            sampler.start()
            displayLinkSampler = sampler
        }
        if instrumentSet.contains(.cpu)
            || instrumentSet.contains(.memory)
            || instrumentSet.contains(.disk)
            || instrumentSet.contains(.threads) {
            samplerStartTasks.append(Task {
                await resourceSampler.start(session: session,
                                             policy: normalizedPolicy,
                                             instruments: instrumentSet,
                                             generation: generation,
                                             order: transactionOrder)
            })
        }
        if instrumentSet.contains(.mainThreadStall) {
            samplerStartTasks.append(Task {
                await stallSampler.start(session: session,
                                         policy: normalizedPolicy,
                                         generation: generation,
                                         order: transactionOrder)
            })
        }
        installLifecycleBridgeIfNeeded(generation: generation)
        if instrumentSet.contains(.launch) {
            recordEvent(kind: .launch, name: "instrument-session-start")
        }
        durationTask = Task { @MainActor [weak self, generation] in
            do {
                try await Task.sleep(nanoseconds: PTInstrumentSamplingPolicy.nanoseconds(for: normalizedPolicy.maxSessionDuration))
            } catch {
                return
            }
            guard let self, self.isRecording, self.generation == generation else { return }
            _ = await self.stop()
        }
        return session
    }

    public func stop() async -> PTInstrumentSessionSnapshot? {
        guard let session else { return nil }
        let stoppingGeneration = generation
        let stoppingOrder = transactionOrder
        let stoppingDisplayLinkSampler = displayLinkSampler
        // Detach A's ownership before the first await. Main-actor
        // re-entrancy may allow a new start (B) to install a new sampler
        // while the old start tasks are draining; the tail of this stop must
        // only stop the captured A reference and never clear B's property.
        displayLinkSampler = nil
        state = .stopping
        isRecording = false
        self.session = nil
        leases.removeAll(keepingCapacity: true)
        leaseIDsByOwner.removeAll(keepingCapacity: true)
        studioLease = nil
        studioOwnsSession = false
        durationTask?.cancel()
        durationTask = nil
        let pendingSamplerStarts = samplerStartTasks
        samplerStartTasks.removeAll(keepingCapacity: true)
        for task in pendingSamplerStarts {
            await task.value
        }
        stoppingDisplayLinkSampler?.stop()
        await resourceSampler.stop(generation: stoppingGeneration, order: stoppingOrder)
        await stallSampler.stop(generation: stoppingGeneration, order: stoppingOrder)
        removeBridges(generation: stoppingGeneration)
        if generation == stoppingGeneration {
            await PTTraceRuntime.shared.clear(generation: stoppingGeneration, order: stoppingOrder)
        }
        let snapshot = await session.stop()
        if generation == stoppingGeneration {
            state = .idle
        }
        return snapshot
    }

    private func installEventBridgeIfNeeded(generation: UUID) {
        guard eventObserverToken == nil,
              selectedInstruments.contains(where: {
                  [.network, .lifecycle, .viewControllerLifecycle, .leak, .crash,
                   .appLifecycle, .sceneLifecycle, .custom].contains($0)
              }) else { return }
        eventObserverToken = PTDebugEventCenter.shared.addObserver { [weak self, generation] event in
            self?.record(event: event, generation: generation)
        }
    }

    private func installLogBridgeIfNeeded(generation: UUID) {
        guard selectedInstruments.contains(.logs) else { return }
#if canImport(PToolsLogging) || POOTOOLS_LOGGING
        guard logSubscriptionTask == nil else { return }
        let destination = PTLogger.memoryDestination() ?? PTLogger.installMemoryDestination()
        memoryLogDestination = destination
        logSubscriptionTask = Task { @MainActor [weak self, destination, generation] in
            let stream = await destination.subscribe()
            for await record in stream {
                guard !Task.isCancelled else { return }
                self?.record(log: record, generation: generation)
            }
        }
#endif
    }

    private func installLifecycleBridgeIfNeeded(generation: UUID) {
        guard selectedInstruments.contains(.appLifecycle) || selectedInstruments.contains(.sceneLifecycle) else { return }
        guard bridgeGeneration == generation else { return }
        removeLifecycleObservers()
        let center = NotificationCenter.default
        if selectedInstruments.contains(.appLifecycle) {
            center.addObserver(self,
                               selector: #selector(applicationDidBecomeActive(_:)),
                               name: UIApplication.didBecomeActiveNotification,
                               object: nil)
            center.addObserver(self,
                               selector: #selector(applicationWillResignActive(_:)),
                               name: UIApplication.willResignActiveNotification,
                               object: nil)
        }
        if selectedInstruments.contains(.sceneLifecycle) {
            center.addObserver(self,
                               selector: #selector(sceneDidActivate(_:)),
                               name: UIScene.didActivateNotification,
                               object: nil)
            center.addObserver(self,
                               selector: #selector(sceneWillDeactivate(_:)),
                               name: UIScene.willDeactivateNotification,
                               object: nil)
            center.addObserver(self,
                               selector: #selector(sceneDidDisconnect(_:)),
                               name: UIScene.didDisconnectNotification,
                               object: nil)
        }
    }

    private func retireBridgesForNewGeneration() {
        if let eventObserverToken {
            PTDebugEventCenter.shared.removeObserver(eventObserverToken)
            self.eventObserverToken = nil
        }
#if canImport(PToolsLogging) || POOTOOLS_LOGGING
        logSubscriptionTask?.cancel()
        logSubscriptionTask = nil
        memoryLogDestination = nil
#endif
        removeLifecycleObservers()
        bridgeGeneration = nil
    }

    private func removeLifecycleObservers() {
        let center = NotificationCenter.default
        [UIApplication.didBecomeActiveNotification,
         UIApplication.willResignActiveNotification,
         UIScene.didActivateNotification,
         UIScene.willDeactivateNotification,
         UIScene.didDisconnectNotification].forEach { name in
            center.removeObserver(self, name: name, object: nil)
        }
    }

    private func removeBridges(generation: UUID) {
        guard bridgeGeneration == nil || bridgeGeneration == generation else { return }
        if let eventObserverToken {
            PTDebugEventCenter.shared.removeObserver(eventObserverToken)
            self.eventObserverToken = nil
        }
#if canImport(PToolsLogging) || POOTOOLS_LOGGING
        logSubscriptionTask?.cancel()
        logSubscriptionTask = nil
        memoryLogDestination = nil
#endif
        removeLifecycleObservers()
        bridgeGeneration = nil
    }

    private func record(event: PTDebugEvent, generation: UUID) {
        guard self.generation == generation else { return }
        guard let session else { return }
        let kind = Self.instrumentKind(for: event.name)
        guard selectedInstruments.contains(kind) else { return }
        Task {
            await session.recordEvent(PTInstrumentEvent(id: event.id,
                                                        kind: kind,
                                                        timestamp: event.date,
                                                        name: event.name,
                                                        metadata: PTInstrumentRedactor.redactMetadata(event.payload)))
        }
    }

#if canImport(PToolsLogging) || POOTOOLS_LOGGING
    // English: Record the immutable PTLogger snapshot so Instruments receives source, category and level metadata.
    // Español: Registra el snapshot inmutable de PTLogger para que Instruments reciba origen, categoría y nivel.
    // 中文：记录 PTLogger 的不可变快照，让 Instruments 保留来源、分类和等级信息。
    private func record(log: PTLogRecord, generation: UUID) {
        guard self.generation == generation else { return }
        guard let session, selectedInstruments.contains(.logs) else { return }
        let message = PTInstrumentRedactor.redactText(log.message)
        var metadata = PTInstrumentRedactor.redactMetadata(log.metadata)
        metadata["subsystem"] = PTInstrumentRedactor.redactText(log.subsystem)
        metadata["category"] = PTInstrumentRedactor.redactText(log.category.rawValue)
        metadata["file"] = PTInstrumentRedactor.redactText(log.file)
        metadata["function"] = PTInstrumentRedactor.redactText(log.function)
        metadata["line"] = String(log.line)
        Task {
            await session.recordEvent(PTInstrumentEvent(kind: .logs,
                                                        timestamp: log.timestamp,
                                                        name: message,
                                                        severity: log.level.rawValue.description,
                                                        metadata: metadata))
        }
    }
#endif

    public func record(network: PTInstrumentNetworkRecord) {
        guard let session, selectedInstruments.contains(.network) else { return }
        var metadata: [String: String] = [
            "method": network.method,
            "url": network.url,
            "fromCache": String(network.fromCache),
            "cancelled": String(network.cancelled),
            "retryCount": String(network.retryCount)
        ]
        if let requestID = network.requestID { metadata["requestID"] = requestID }
        if let statusCode = network.statusCode { metadata["statusCode"] = String(statusCode) }
        if let requestBytes = network.requestBytes { metadata["requestBytes"] = String(requestBytes) }
        if let responseBytes = network.responseBytes { metadata["responseBytes"] = String(responseBytes) }
        if let dnsDuration = network.dnsDuration { metadata["dnsDuration"] = String(dnsDuration) }
        if let connectDuration = network.connectDuration { metadata["connectDuration"] = String(connectDuration) }
        if let tlsDuration = network.tlsDuration { metadata["tlsDuration"] = String(tlsDuration) }
        if let timeToFirstByte = network.timeToFirstByte { metadata["timeToFirstByte"] = String(timeToFirstByte) }
        if let started = network.startedAtMonotonicNanoseconds { metadata["startedAtMonotonicNanoseconds"] = String(started) }
        if let ended = network.endedAtMonotonicNanoseconds { metadata["endedAtMonotonicNanoseconds"] = String(ended) }
        let endedAt = network.endedAtMonotonicNanoseconds ?? DispatchTime.now().uptimeNanoseconds
        Task {
            await session.recordEvent(PTInstrumentEvent(kind: .network,
                                                        timestamp: Date(),
                                                        monotonicNanoseconds: endedAt,
                                                        name: "network.request",
                                                        duration: network.duration,
                                                        metadata: PTInstrumentRedactor.redactMetadata(metadata)))
        }
    }

    // English: Crash markers are explicit, safe snapshots; signal handlers never call the recorder.
    // Español: Los marcadores de crash son snapshots explícitos y seguros; los handlers de señales nunca llaman al recorder.
    // 中文：崩溃标记是显式且安全的快照；信号处理器不会调用 Recorder。
    public func recordCrashMarker(_ name: String = "crash-marker",
                                  metadata: [String: String] = [:]) {
        guard let session, selectedInstruments.contains(.crash) else { return }
        let safeName = PTInstrumentRedactor.redactText(name)
        let safeMetadata = PTInstrumentRedactor.redactMetadata(metadata)
        Task {
            await session.recordEvent(PTInstrumentEvent(kind: .crash,
                                                        timestamp: Date(),
                                                        name: safeName,
                                                        metadata: safeMetadata))
        }
    }

    // English: Launch markers are explicit opt-in events and do not install another application lifecycle observer.
    // Español: Los marcadores de lanzamiento son eventos explícitos y no instalan otro observer del ciclo de vida.
    // 中文：启动标记是显式可选事件，不会重复安装应用生命周期观察者。
    public func recordLaunch(_ name: String = "launch",
                             metadata: [String: String] = [:]) {
        recordEvent(kind: .launch, name: name, metadata: metadata)
    }

    // English: View-controller lifecycle data is recorded from existing Core hooks as immutable text snapshots.
    // Español: El ciclo de vida de view controller usa snapshots de texto inmutables provenientes de hooks existentes de Core.
    // 中文：ViewController 生命周期复用现有 Core Hook 的不可变文本快照，不新增 swizzle。
    public func recordViewControllerLifecycle(_ name: String,
                                              metadata: [String: String] = [:]) {
        recordEvent(kind: .viewControllerLifecycle, name: name, metadata: metadata)
    }

    // English: Task and signpost APIs are lightweight explicit markers for callers that already own those scopes.
    // Español: Las APIs de Task y signpost son marcadores ligeros para los callers que ya poseen esos ámbitos.
    // 中文：Task 和 Signpost API 是轻量显式标记，调用方继续拥有对应作用域。
    public func recordTask(_ name: String,
                           duration: TimeInterval? = nil,
                           metadata: [String: String] = [:]) {
        recordEvent(kind: .tasks, name: name, duration: duration, metadata: metadata)
    }

    public func recordSignpost(_ name: String,
                               duration: TimeInterval? = nil,
                               metadata: [String: String] = [:]) {
        recordEvent(kind: .signposts, name: name, duration: duration, metadata: metadata)
    }

    public func liveSnapshot() async -> PTInstrumentSessionSnapshot? {
        guard let session else { return nil }
        return await session.snapshot()
    }

    /// Cheap shared-sampler read used by the legacy performance screen. It
    /// avoids starting a second CPU/memory/FPS collector for that screen.
    public func latestSamples(for kinds: Set<PTInstrumentKind>) async -> [PTInstrumentKind: PTInstrumentSample] {
        guard let session else { return [:] }
        return await session.latestSamples(for: kinds)
    }

    public func importTrace(from url: URL,
                            maxBytes: Int = 10 * 1024 * 1024) throws -> PTInstrumentSessionSnapshot {
        try PTInstrumentTraceStore.importTrace(from: url, maxBytes: maxBytes)
    }

    public func replay(_ snapshot: PTInstrumentSessionSnapshot,
                       through elapsed: TimeInterval? = nil) -> PTInstrumentTimeline {
        PTInstrumentTraceStore.replay(snapshot, through: elapsed)
    }

    public func compare(_ left: PTInstrumentSessionSnapshot,
                        _ right: PTInstrumentSessionSnapshot) -> PTInstrumentTraceComparison {
        PTInstrumentTraceStore.compare(left, right)
    }

    @objc private func applicationDidBecomeActive(_ notification: Notification) {
        recordLifecycle(name: "application-did-become-active", kind: .appLifecycle, notification: notification)
    }

    @objc private func applicationWillResignActive(_ notification: Notification) {
        recordLifecycle(name: "application-will-resign-active", kind: .appLifecycle, notification: notification)
    }

    @objc private func sceneDidActivate(_ notification: Notification) {
        recordLifecycle(name: "scene-did-activate", kind: .sceneLifecycle, notification: notification)
    }

    @objc private func sceneWillDeactivate(_ notification: Notification) {
        recordLifecycle(name: "scene-will-deactivate", kind: .sceneLifecycle, notification: notification)
    }

    @objc private func sceneDidDisconnect(_ notification: Notification) {
        recordLifecycle(name: "scene-did-disconnect", kind: .sceneLifecycle, notification: notification)
    }

    private func recordLifecycle(name: String, kind: PTInstrumentKind, notification: Notification) {
        guard let session, selectedInstruments.contains(kind) else { return }
        var metadata: [String: String] = [:]
        if let scene = notification.object as? UIScene {
            metadata["sceneID"] = scene.session.persistentIdentifier
            metadata["sceneActivationState"] = String(scene.activationState.rawValue)
        }
        Task {
            await session.recordEvent(PTInstrumentEvent(kind: kind,
                                                        timestamp: Date(),
                                                        name: name,
                                                        metadata: metadata))
        }
    }

    private func recordEvent(kind: PTInstrumentKind,
                             name: String,
                             duration: TimeInterval? = nil,
                             metadata: [String: String] = [:]) {
        guard let session, selectedInstruments.contains(kind) else { return }
        let safeName = PTInstrumentRedactor.redactText(name)
        let safeMetadata = PTInstrumentRedactor.redactMetadata(metadata)
        Task {
            await session.recordEvent(PTInstrumentEvent(kind: kind,
                                                        timestamp: Date(),
                                                        name: safeName,
                                                        duration: duration,
                                                        metadata: safeMetadata))
        }
    }

    private static func instrumentKind(for eventName: String) -> PTInstrumentKind {
        let name = eventName.lowercased()
        if name.hasPrefix("network") { return .network }
        if name.contains("viewdid") || name.contains("viewwill") {
            return .viewControllerLifecycle
        }
        if name.hasPrefix("lifecycle") { return .lifecycle }
        if name.hasPrefix("leak") { return .leak }
        if name.hasPrefix("crash") { return .crash }
        return .custom
    }

}
