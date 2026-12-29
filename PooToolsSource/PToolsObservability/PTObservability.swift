// English: Actor-isolated observability recorder with redaction, sampling, and bounded memory.
// Español: Registrador de observabilidad aislado por actor con redacción, muestreo y memoria limitada.
// 中文：基于 actor 的可观测性记录器，支持脱敏、采样和有界内存。

import Foundation
#if canImport(OSLog)
import OSLog
#endif
#if SWIFT_PACKAGE
import PToolsObservabilityCore
#if canImport(PToolsLogging)
import PToolsLogging
#endif
#endif

public actor PTObservabilityRecorder {
    public let configuration: PTObservabilityConfiguration
    private let persistentBuffer: PTPersistentObservabilityBuffer?
    private var records: [PTObservabilityRecord] = []
    private var sinks: [any PTObservabilitySink] = []
    private var continuations: [UUID: AsyncStream<PTObservabilityRecord>.Continuation] = [:]
    private var sampleCounter: UInt64 = 0

    public init(configuration: PTObservabilityConfiguration = .init(),
                persistentBuffer: PTPersistentObservabilityBuffer? = nil) {
        self.configuration = configuration
        self.persistentBuffer = persistentBuffer
    }

    public func addSink(_ sink: any PTObservabilitySink) { sinks.append(sink) }

    public func record(_ record: PTObservabilityRecord) async {
        guard shouldSample(record) else { return }
        let redacted = redact(record)
        if let encoded = try? JSONEncoder().encode(redacted),
           encoded.count > configuration.maximumPayloadBytes {
            return
        }
        records.append(redacted)
        if records.count > configuration.bufferLimit { records.removeFirst(records.count - configuration.bufferLimit) }
        continuations.values.forEach { $0.yield(redacted) }
        if sinks.isEmpty {
            await persistentBuffer?.append(redacted)
        } else {
            for sink in sinks { await sink.receive(redacted) }
        }
    }

    public func record(event: PTObservabilityEvent) async { await record(.event(event)) }
    public func record(metric: PTObservabilityMetric) async { await record(.metric(metric)) }
    public func record(breadcrumb: PTObservabilityBreadcrumb) async { await record(.breadcrumb(breadcrumb)) }
    public func record(span: PTObservabilitySpan) async { await record(.span(span)) }

    public func beginSpan(name: String,
                          parent: PTSpanContext? = nil) -> PTSpanContext {
        PTSpanContext(traceID: parent?.traceID ?? .init(),
                      spanID: .init(),
                      parentSpanID: parent?.spanID)
    }

    public func endSpan(name: String,
                        context: PTSpanContext,
                        startedAt: Date,
                        attributes: [String: String] = [:],
                        endedAt: Date = .now) async {
        let duration = max(0, endedAt.timeIntervalSince(startedAt))
        await record(span: PTObservabilitySpan(name: name,
                                               duration: duration,
                                               attributes: attributes,
                                               context: context))
    }

    public func record(error: Error,
                       context: PTObservabilityContext = .init()) async {
        let nsError = error as NSError
        await record(.error(PTObservabilityErrorSnapshot(domain: nsError.domain,
                                                          code: nsError.code,
                                                          message: nsError.localizedDescription,
                                                          context: context)))
    }

    public func snapshot() -> [PTObservabilityRecord] { records }

    public func stream() -> AsyncStream<PTObservabilityRecord> {
        let id = UUID()
        return AsyncStream(bufferingPolicy: .bufferingNewest(256)) { continuation in
            continuations[id] = continuation
            continuation.onTermination = { @Sendable [weak self] _ in
                Task { await self?.removeContinuation(id) }
            }
        }
    }

    public func flushPersistentBuffer() async -> Int {
        guard let persistentBuffer else { return 0 }
        return await persistentBuffer.flush(to: sinks)
    }

    // English: Return an actor-backed span handle so duration and end state cannot be forgotten by callers.
    // Español: Devuelve un handle de span aislado por actor para no olvidar duración ni cierre.
    // 中文：返回 actor 隔离的 Span Handle，避免调用方遗漏时长和结束状态。
    public func startSpan(name: String, parent: PTSpanContext? = nil) -> PTSpanHandle {
        PTSpanHandle(name: name, parent: parent, recorder: self)
    }

    private func shouldSample(_ record: PTObservabilityRecord) -> Bool {
        let rate = configuration.samplingPolicy.rate(for: record.kind,
                                                     fallback: configuration.sampleRate)
        guard rate > 0 else { return false }
        guard rate < 1 else { return true }
        if configuration.samplingPolicy.deterministic {
            sampleCounter &+= 1
            let bucket = Double(sampleCounter % 10_000) / 10_000
            return bucket < rate
        }
        return Double.random(in: 0...1) < rate
    }

    private func redact(_ record: PTObservabilityRecord) -> PTObservabilityRecord {
        func redact(_ attributes: [String: String]) -> [String: String] {
            attributes.reduce(into: [String: String]()) { result, item in
                result[item.key] = isSensitiveKey(item.key)
                    ? "[REDACTED]"
                    : redactText(item.value)
            }
        }
        switch record {
        case .event(let event):
            return .event(PTObservabilityEvent(name: redactText(event.name),
                                               attributes: redact(event.attributes),
                                               context: PTObservabilityContext(values: redact(event.context.values)),
                                               spanContext: event.spanContext,
                                               timestamp: event.timestamp))
        case .metric(let metric):
            return .metric(PTObservabilityMetric(name: redactText(metric.name),
                                                 value: metric.value,
                                                 unit: redactText(metric.unit)))
        case .breadcrumb(let breadcrumb):
            return .breadcrumb(PTObservabilityBreadcrumb(message: redactText(breadcrumb.message),
                                                         category: redactText(breadcrumb.category)))
        case .span(let span):
            return .span(PTObservabilitySpan(name: redactText(span.name),
                                             duration: span.duration,
                                             attributes: redact(span.attributes),
                                             context: span.context))
        case .error(let error):
            return .error(PTObservabilityErrorSnapshot(domain: redactText(error.domain),
                                                       code: error.code,
                                                       message: redactText(error.message),
                                                       context: PTObservabilityContext(values: redact(error.context.values))))
        }
    }

    private func isSensitiveKey(_ value: String) -> Bool {
        let normalized = value.lowercased().filter { $0.isLetter || $0.isNumber }
        let configured = configuration.redactedKeys.map {
            $0.lowercased().filter { $0.isLetter || $0.isNumber }
        }
        let builtIn = ["authorization", "cookie", "token", "password", "secret",
                       "apikey", "accesskey", "privatekey", "sessionid", "userid",
                       "email", "phone", "mobile", "credential"]
        return configured.contains(normalized)
            || builtIn.contains { normalized == $0 || normalized.contains($0) }
    }

    private func redactText(_ value: String) -> String {
        var result = value
        let keys = Set(configuration.redactedKeys)
            .union(["authorization", "cookie", "token", "password", "secret",
                    "api[_-]?key", "access[_-]?key", "private[_-]?key",
                    "session[_-]?id", "user[_-]?id", "email", "phone", "mobile", "credential"])
        for key in keys {
            let escaped = key.contains("\\") || key.contains("[")
                ? key
                : NSRegularExpression.escapedPattern(for: key)
            let pattern = "(?i)(\\b(?:\(escaped))\\b\\s*[=:]\\s*)[^&\\s,;]+"
            if let expression = try? NSRegularExpression(pattern: pattern) {
                let range = NSRange(result.startIndex..<result.endIndex, in: result)
                result = expression.stringByReplacingMatches(in: result,
                                                              options: [],
                                                              range: range,
                                                              withTemplate: "$1[REDACTED]")
            }
        }
        return result
    }

    private func removeContinuation(_ id: UUID) { continuations[id] = nil }
}

public enum PTObservabilityPersistenceError: Error, Equatable, Sendable {
    case recordTooLarge
    case unreadableFile
    case invalidRecord
    case diskFailure(String)
}

/// Optional result-aware delivery contract.  The original sink protocol stays
/// source-compatible; persistent flushing uses this contract when available
/// so a failed sink never acknowledges the corresponding durable record.
public protocol PTObservabilityDeliverySink: PTObservabilitySink {
    func receiveResult(_ record: PTObservabilityRecord) async -> Bool
}

public extension PTObservabilityDeliverySink {
    func receive(_ record: PTObservabilityRecord) async {
        _ = await receiveResult(record)
    }
}

/// Sinks that can deduplicate a retry using the stable buffer record/sink key.
/// Older custom sinks remain source-compatible and still receive per-sink
/// durable acknowledgements; they simply do not get a transport idempotency
/// header.
public protocol PTObservabilityIdempotentSink: PTObservabilityDeliverySink {
    func receiveResult(_ record: PTObservabilityRecord, idempotencyKey: String) async -> Bool
}

public protocol PTObservabilityIdentifiedSink: PTObservabilitySink {
    var identifier: String { get }
}

private struct PTStoredObservabilityRecord: Codable, Hashable, Sendable {
    let id: UUID
    let createdAt: Date
    let record: PTObservabilityRecord
    var acknowledgedSinkIDs: Set<String>

    init(id: UUID = UUID(),
         createdAt: Date = .now,
         record: PTObservabilityRecord,
         acknowledgedSinkIDs: Set<String> = []) {
        self.id = id
        self.createdAt = createdAt
        self.record = record
        self.acknowledgedSinkIDs = acknowledgedSinkIDs
    }

    private enum CodingKeys: String, CodingKey {
        case id, createdAt, record, acknowledgedSinkIDs
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        createdAt = try container.decode(Date.self, forKey: .createdAt)
        record = try container.decode(PTObservabilityRecord.self, forKey: .record)
        acknowledgedSinkIDs = try container.decodeIfPresent(Set<String>.self,
                                                            forKey: .acknowledgedSinkIDs) ?? []
    }
}

public actor PTPersistentObservabilityBuffer {
    public let fileURL: URL
    public let maximumBytes: Int
    public let maximumRecords: Int
    public let maximumAge: Duration?

    private var inFlightFlush: (id: UUID, sinkSignature: String, task: Task<Int, Never>)?
    private var mutationGeneration: UInt64 = 0

    public init(fileURL: URL,
                maximumBytes: Int = 2 * 1024 * 1024,
                maximumRecords: Int = 1_000,
                maximumAge: Duration? = .seconds(7 * 24 * 60 * 60)) {
        self.fileURL = fileURL
        self.maximumBytes = max(1, maximumBytes)
        self.maximumRecords = max(1, maximumRecords)
        self.maximumAge = maximumAge
    }

    /// Compatibility entry point. Use appendChecked when the caller needs the
    /// typed disk/size error instead of the historical best-effort behavior.
    public func append(_ record: PTObservabilityRecord) {
        try? appendChecked(record)
    }

    public func appendChecked(_ record: PTObservabilityRecord) throws {
        let stored = PTStoredObservabilityRecord(id: UUID(), createdAt: .now, record: record)
        let encoded = try JSONEncoder().encode(stored)
        guard encoded.count + 1 <= maximumBytes else {
            throw PTObservabilityPersistenceError.recordTooLarge
        }
        var records = try currentRecords()
        records.append(stored)
        try writeRecords(Array(records.suffix(maximumRecords)))
        mutationGeneration &+= 1
    }

    public func pending() -> [PTObservabilityRecord] {
        (try? pendingChecked()) ?? []
    }

    public func pendingChecked() throws -> [PTObservabilityRecord] {
        try currentRecords().map(\.record)
    }

    public func removeAll() {
        try? FileManager.default.removeItem(at: fileURL)
        mutationGeneration &+= 1
    }

    /// Flushes one immutable ID batch at a time. New appends can interleave
    /// while sinks await, but acknowledge removes only the snapshotted IDs.
    public func flush(to sinks: [any PTObservabilitySink]) async -> Int {
        let sinkSignature = sinkSetSignature(sinks)
        // A flush is shared only by the exact sink set that created it. A
        // caller replacing/reconfiguring sinks waits for the old owner and
        // starts a new flush instead of receiving its result.
        while let inFlightFlush {
            if inFlightFlush.sinkSignature == sinkSignature {
                return await inFlightFlush.task.value
            }
            _ = await inFlightFlush.task.value
        }
        let flushGeneration = mutationGeneration
        let id = UUID()
        let task = Task { [weak self] in
            guard let self else { return 0 }
            return await self.performFlush(to: sinks, generation: flushGeneration)
        }
        inFlightFlush = (id: id, sinkSignature: sinkSignature, task: task)
        let result = await task.value
        if inFlightFlush?.id == id { inFlightFlush = nil }
        return result
    }

    private func performFlush(to sinks: [any PTObservabilitySink], generation: UInt64) async -> Int {
        // New records may append while sinks await. Acknowledgements remain
        // scoped to the immutable IDs captured by this flush generation.
        _ = generation
        guard !sinks.isEmpty, let snapshot = try? currentRecords(), !snapshot.isEmpty else { return 0 }
        let batch = Array(snapshot.prefix(maximumRecords))
        // Identified sinks own their durable identity. Legacy sinks do not,
        // so include their position in this flush to keep two instances of
        // the same concrete type independent instead of sharing one ack bit.
        var usedSinkIDs = Set<String>()
        let sinkIDs = sinks.enumerated().map { index, sink -> String in
            let base = sinkIdentifier(sink, index: index)
            guard usedSinkIDs.insert(base).inserted else {
                let disambiguated = "\(base)#\(index)"
                usedSinkIDs.insert(disambiguated)
                return disambiguated
            }
            return base
        }
        var acknowledgements: [UUID: Set<String>] = [:]
        acknowledgements.reserveCapacity(batch.count)
        for stored in batch {
            // A duplicate durable record ID would make per-record acknowledgements
            // ambiguous. Stop the flush and leave the persisted batch untouched so
            // the caller can repair/retry instead of silently merging two records.
            guard acknowledgements[stored.id] == nil else { return 0 }
            acknowledgements[stored.id] = stored.acknowledgedSinkIDs
        }
        for stored in batch {
            for (index, sink) in sinks.enumerated() {
                guard !Task.isCancelled else { return 0 }
                let sinkID = sinkIDs[index]
                if stored.acknowledgedSinkIDs.contains(sinkID) { continue }
                let delivered: Bool
                if let idempotentSink = sink as? any PTObservabilityIdempotentSink {
                    delivered = await idempotentSink.receiveResult(stored.record,
                                                                    idempotencyKey: "\(stored.id.uuidString):\(sinkID)")
                } else if let resultSink = sink as? any PTObservabilityDeliverySink {
                    delivered = await resultSink.receiveResult(stored.record)
                } else {
                    await sink.receive(stored.record)
                    delivered = true
                }
                guard delivered else { return 0 }
                guard acknowledge(recordID: stored.id, sinkID: sinkID) else { return 0 }
                acknowledgements[stored.id, default: []].insert(sinkID)
                guard !Task.isCancelled else { return 0 }
            }
        }
        let completed = batch.filter { record in
            Set(sinkIDs).isSubset(of: acknowledgements[record.id, default: []])
        }
        let completedIDs = Set(completed.map(\.id))
        return acknowledge(completedIDs) ? completedIDs.count : 0
    }

    private func sinkIdentifier(_ sink: any PTObservabilitySink, index: Int) -> String {
        if let identified = sink as? any PTObservabilityIdentifiedSink {
            return identified.identifier
        }
        return "legacy:\(String(reflecting: type(of: sink))):\(index)"
    }

    private func sinkSetSignature(_ sinks: [any PTObservabilitySink]) -> String {
        sinks.enumerated()
            .map { sinkIdentifier($1, index: $0) }
            .joined(separator: "\u{1F}")
    }

    private func acknowledge(recordID: UUID, sinkID: String) -> Bool {
        do {
            var records = try readStoredRecords()
            guard let index = records.firstIndex(where: { $0.id == recordID }) else { return false }
            records[index].acknowledgedSinkIDs.insert(sinkID)
            try writeRecords(records)
            mutationGeneration &+= 1
            return true
        } catch {
            return false
        }
    }

    private func acknowledge(_ ids: Set<UUID>) -> Bool {
        do {
            let remaining = try readStoredRecords().filter { !ids.contains($0.id) }
            try writeRecords(remaining)
            mutationGeneration &+= 1
            return true
        } catch {
            return false
        }
    }

    private func currentRecords() throws -> [PTStoredObservabilityRecord] {
        let records = try readStoredRecords()
        guard let maximumAge else { return records }
        let cutoff = Date.now.addingTimeInterval(-Self.seconds(maximumAge))
        return records.filter { $0.createdAt >= cutoff }
    }

    private func readStoredRecords() throws -> [PTStoredObservabilityRecord] {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return [] }
        let attributes: [FileAttributeKey: Any]
        do {
            attributes = try FileManager.default.attributesOfItem(atPath: fileURL.path)
        } catch {
            throw PTObservabilityPersistenceError.diskFailure(String(describing: error))
        }
        let modificationDate = attributes[.modificationDate] as? Date ?? .distantPast
        let data: Data
        do {
            data = try readDataWithinBudget()
        } catch let error as PTObservabilityPersistenceError {
            throw error
        } catch {
            throw PTObservabilityPersistenceError.unreadableFile
        }

        let newline: UInt8 = 0x0A
        var records: [PTStoredObservabilityRecord] = []
        for rawLine in data.split(separator: newline, omittingEmptySubsequences: true) {
            var line = Data(rawLine)
            if line.last == 0x0D { line.removeLast() }
            if let stored = try? JSONDecoder().decode(PTStoredObservabilityRecord.self, from: line) {
                records.append(stored)
                continue
            }
            if let legacy = try? JSONDecoder().decode(PTObservabilityRecord.self, from: line) {
                let createdAt: Date
                if case .event(let event) = legacy {
                    createdAt = event.timestamp
                } else {
                    createdAt = modificationDate
                }
                records.append(PTStoredObservabilityRecord(id: UUID(),
                                                           createdAt: createdAt,
                                                           record: legacy))
                continue
            }
            throw PTObservabilityPersistenceError.invalidRecord
        }
        return records
    }

    private func readDataWithinBudget() throws -> Data {
        let attributes = try FileManager.default.attributesOfItem(atPath: fileURL.path)
        let fileSize = (attributes[.size] as? NSNumber)?.uint64Value ?? 0
        let budget = UInt64(maximumBytes)
        let handle = try FileHandle(forReadingFrom: fileURL)
        defer { try? handle.close() }
        if fileSize <= budget {
            return try handle.readToEnd() ?? Data()
        }

        try handle.seek(toOffset: fileSize - budget)
        let tail = try handle.readToEnd() ?? Data()
        guard let newline = tail.firstIndex(of: 0x0A) else { return Data() }
        return Data(tail[tail.index(after: newline)...])
    }

    private func writeRecords(_ records: [PTStoredObservabilityRecord]) throws {
        var encodedLines: [Data] = []
        for record in records.suffix(maximumRecords) {
            let encoded = try JSONEncoder().encode(record)
            guard encoded.count + 1 <= maximumBytes else {
                throw PTObservabilityPersistenceError.recordTooLarge
            }
            encodedLines.append(encoded)
        }

        var selected: [Data] = []
        var byteCount = 0
        for line in encodedLines.reversed() {
            let cost = line.count + 1
            guard byteCount + cost <= maximumBytes else { break }
            selected.append(line)
            byteCount += cost
        }
        selected.reverse()
        var output = Data()
        for line in selected {
            output.append(line)
            output.append(0x0A)
        }
        do {
            try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(),
                                                     withIntermediateDirectories: true)
            try output.write(to: fileURL, options: [.atomic])
        } catch {
            throw PTObservabilityPersistenceError.diskFailure(String(describing: error))
        }
    }

    private static func seconds(_ duration: Duration) -> TimeInterval {
        TimeInterval(duration.components.seconds)
            + TimeInterval(duration.components.attoseconds) / 1_000_000_000_000_000_000
    }
}

public actor PTSpanHandle {
    private let name: String
    private let context: PTSpanContext
    private let startedAt: Date
    private let recorder: PTObservabilityRecorder
    private var attributes: [String: String] = [:]
    private var ended = false

    public init(name: String,
                parent: PTSpanContext? = nil,
                startedAt: Date = .now,
                recorder: PTObservabilityRecorder) {
        self.name = name
        self.context = PTSpanContext(traceID: parent?.traceID ?? .init(),
                                     spanID: .init(),
                                     parentSpanID: parent?.spanID)
        self.startedAt = startedAt
        self.recorder = recorder
    }

    public func addEvent(_ name: String, attributes: [String: String] = [:]) async {
        guard !ended else { return }
        await recorder.record(event: PTObservabilityEvent(name: name,
                                                          attributes: attributes,
                                                          spanContext: context))
    }

    public func setAttribute(_ value: String, for key: String) {
        guard !ended else { return }
        attributes[key] = value
    }

    public func end(at date: Date = .now) async {
        guard !ended else { return }
        ended = true
        await recorder.endSpan(name: name,
                               context: context,
                               startedAt: startedAt,
                               attributes: attributes,
                               endedAt: date)
    }
}

// English: Forward typed observability records to the existing PTools logging pipeline.
// Español: Reenvía registros tipados de observabilidad al pipeline de logging existente de PTools.
// 中文：将类型化可观测性记录转发到现有 PTools 日志管线。
public struct PTLoggingObservabilitySink: PTObservabilityDeliverySink, PTObservabilityIdentifiedSink {
    public let identifier: String
    public init(identifier: String = "ptools.observability.logging") {
        self.identifier = identifier
    }

    public func receiveResult(_ record: PTObservabilityRecord) async -> Bool {
        PTLogger.log(String(describing: record), level: .info, category: .general)
        return true
    }
}

#if canImport(OSLog)
// English: Use Apple's native Logger without recreating a second logging configuration.
// Español: Usa el Logger nativo de Apple sin recrear una segunda configuración de logging.
// 中文：使用 Apple 原生 Logger，不重复创建第二套日志配置。
public struct PTOSLogObservabilitySink: PTObservabilityDeliverySink, PTObservabilityIdentifiedSink {
    public let identifier: String
    private let logger: Logger

    public init(subsystem: String = Bundle.main.bundleIdentifier ?? "PooTools",
                category: String = "Observability",
                identifier: String = "ptools.observability.oslog") {
        self.identifier = identifier
        self.logger = Logger(subsystem: subsystem, category: category)
    }

    public func receiveResult(_ record: PTObservabilityRecord) async -> Bool {
        logger.info("\(String(describing: record), privacy: .public)")
        return true
    }
}
#endif

// English: Bounded JSON-lines persistence keeps observability useful after a relaunch without unbounded disk growth.
// Español: La persistencia JSONL acotada conserva la observabilidad tras un relanzamiento sin crecimiento ilimitado del disco.
// 中文：有界 JSON Lines 持久化让重启后仍可查看观测记录，同时避免磁盘无限增长。
public actor PTFileObservabilitySink: PTObservabilityDeliverySink, PTObservabilityIdentifiedSink {
    public let identifier: String
    private let fileURL: URL
    private let maximumBytes: Int

    public init(fileURL: URL,
                maximumBytes: Int = 2 * 1024 * 1024,
                identifier: String = "ptools.observability.file") {
        self.fileURL = fileURL
        self.maximumBytes = max(1, maximumBytes)
        self.identifier = identifier
    }

    public func receiveResult(_ record: PTObservabilityRecord) async -> Bool {
        guard let data = try? JSONEncoder().encode(record),
              data.count + 1 <= maximumBytes else { return false }
        do {
            try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(),
                                                     withIntermediateDirectories: true)
            var existing = (try? Data(contentsOf: fileURL)) ?? Data()
            existing.append(data)
            existing.append(0x0A)
            if existing.count > maximumBytes {
                let tail = Data(existing.suffix(maximumBytes))
                if let newline = tail.firstIndex(of: 0x0A) {
                    existing = Data(tail[tail.index(after: newline)...])
                } else {
                    existing = Data()
                }
            }
            try existing.write(to: fileURL, options: [.atomic])
            return true
        } catch {
            return false
        }
    }
}

// English: Sends redacted observability batches through URLSession and never blocks the recorder actor.
// Español: Envía lotes de observabilidad redactados mediante URLSession sin bloquear el actor registrador.
// 中文：通过 URLSession 发送已脱敏的观测批次，不阻塞 recorder actor。
public struct PTHTTPObservabilitySink: PTObservabilityIdempotentSink, PTObservabilityIdentifiedSink {
    public let identifier: String
    public let endpoint: URL
    public let session: URLSession

    public init(endpoint: URL,
                session: URLSession = .shared,
                identifier: String = "ptools.observability.http") {
        self.endpoint = endpoint
        self.session = session
        self.identifier = identifier
    }

    public func receiveResult(_ record: PTObservabilityRecord) async -> Bool {
        await receiveResult(record, idempotencyKey: "")
    }

    public func receiveResult(_ record: PTObservabilityRecord,
                              idempotencyKey: String) async -> Bool {
        guard let body = try? JSONEncoder().encode(record) else { return false }
        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.httpBody = body
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if !idempotencyKey.isEmpty {
            request.setValue(idempotencyKey, forHTTPHeaderField: "Idempotency-Key")
        }
        guard let (_, response) = try? await session.data(for: request),
              let httpResponse = response as? HTTPURLResponse else { return false }
        return (200..<300).contains(httpResponse.statusCode)
    }
}
