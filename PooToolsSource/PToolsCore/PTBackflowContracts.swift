//
//  PTBackflowContracts.swift
//  PToolsCore
//
// English: Small Foundation-only contracts shared by refresh, storage, media and list hosts.
// Español: Contratos pequeños basados solo en Foundation compartidos por refresh, storage, media y listas.
// 中文：为刷新、存储、媒体和列表宿主提供共享的 Foundation-only 小型契约。
//

import Foundation

// MARK: - Short-window event batching

/// English: Coalesces a burst without blocking the actor while the host handles a batch.
/// Español: Agrupa una ráfaga sin bloquear el actor mientras el host procesa el lote.
/// 中文：在宿主处理批次时不阻塞 actor，同时把突发事件合并为短窗口批次。
public actor PTEventCoalescer<Event: Hashable & Sendable> {
    public struct Configuration: Sendable, Equatable {
        public let window: TimeInterval
        public let maximumBatchSize: Int

        public init(window: TimeInterval = 0.05, maximumBatchSize: Int = 128) {
            self.window = window.isFinite ? max(0, window) : 0
            self.maximumBatchSize = max(1, maximumBatchSize)
        }
    }

    private let clock: any PTClock
    private let configuration: Configuration
    private let handler: @Sendable ([Event]) async -> Void
    private var pending: [Event] = []
    private var flushTask: Task<Void, Never>?

    public init(configuration: Configuration = .init(),
                clock: any PTClock = PTSystemClock(),
                handler: @escaping @Sendable ([Event]) async -> Void) {
        self.configuration = configuration
        self.clock = clock
        self.handler = handler
    }

    public func submit(_ event: Event) {
        pending.append(event)
        guard pending.count < configuration.maximumBatchSize else {
            dispatchPending()
            return
        }
        guard flushTask == nil else { return }
        let delay = Self.nanoseconds(for: configuration.window)
        let clock = self.clock
        flushTask = Task { [weak self] in
            do { try await clock.sleep(nanoseconds: delay) } catch { return }
            guard !Task.isCancelled else { return }
            await self?.flushAndDispatch()
        }
    }

    @discardableResult
    public func flush() -> [Event] {
        flushTask?.cancel()
        flushTask = nil
        let values = pending
        pending.removeAll(keepingCapacity: true)
        return values
    }

    public func cancel(discardPending: Bool = true) -> [Event] {
        flushTask?.cancel()
        flushTask = nil
        let values = pending
        pending.removeAll(keepingCapacity: false)
        return discardPending ? [] : values
    }

    public var pendingCount: Int { pending.count }

    private func flushAndDispatch() {
        let values = flush()
        guard !values.isEmpty else { return }
        let handler = self.handler
        Task { await handler(values) }
    }

    private func dispatchPending() {
        let values = flush()
        guard !values.isEmpty else { return }
        let handler = self.handler
        // The handler deliberately runs outside the actor so submissions and cancellation remain responsive.
        Task { await handler(values) }
    }

    private static func nanoseconds(for interval: TimeInterval) -> UInt64 {
        guard interval.isFinite, interval > 0 else { return 0 }
        let maximum = Double(UInt64.max) / 1_000_000_000
        guard interval < maximum else { return UInt64.max }
        let raw = interval * 1_000_000_000
        guard raw.isFinite, raw < Double(UInt64.max) else { return UInt64.max }
        return UInt64(raw.rounded(.down))
    }

    deinit {
        flushTask?.cancel()
    }
}

// MARK: - Resource ownership diagnostics

public struct PTResourceUsageRecord: Sendable, Equatable, Hashable {
    public let ownerID: UUID
    public let resource: String
    public let cost: Int64
    public let activeTaskCount: Int

    public init(ownerID: UUID,
                resource: String,
                cost: Int64 = 0,
                activeTaskCount: Int = 0) {
        self.ownerID = ownerID
        self.resource = resource
        self.cost = max(0, cost)
        self.activeTaskCount = max(0, activeTaskCount)
    }
}

public struct PTResourceDiagnosticsSnapshot: Sendable, Equatable {
    public let activeOwners: Int
    public let activeResources: Int
    public let activeTasks: Int
    public let totalCost: Int64

    public init(activeOwners: Int = 0,
                activeResources: Int = 0,
                activeTasks: Int = 0,
                totalCost: Int64 = 0) {
        self.activeOwners = max(0, activeOwners)
        self.activeResources = max(0, activeResources)
        self.activeTasks = max(0, activeTasks)
        self.totalCost = max(0, totalCost)
    }
}

/// English: Tracks resource ownership without retaining media objects or business payloads.
/// Español: Rastrea la propiedad de recursos sin retener objetos multimedia ni payloads de negocio.
/// 中文：只记录资源所有权，不持有媒体对象或业务正文。
public actor PTResourceDiagnostics {
    private var records: [UUID: [String: PTResourceUsageRecord]] = [:]

    public init() {}

    @discardableResult
    public func register(_ record: PTResourceUsageRecord) -> UUID {
        records[record.ownerID, default: [:]][record.resource] = record
        return record.ownerID
    }

    public func update(_ record: PTResourceUsageRecord) {
        records[record.ownerID, default: [:]][record.resource] = record
    }

    public func release(ownerID: UUID) {
        records.removeValue(forKey: ownerID)
    }

    public func release(ownerID: UUID, resource: String) {
        guard var ownerRecords = records[ownerID] else { return }
        ownerRecords.removeValue(forKey: resource)
        if ownerRecords.isEmpty {
            records.removeValue(forKey: ownerID)
        } else {
            records[ownerID] = ownerRecords
        }
    }

    public func snapshot() -> PTResourceDiagnosticsSnapshot {
        let values = records.values.flatMap(\.values)
        return PTResourceDiagnosticsSnapshot(activeOwners: records.count,
                                             activeResources: values.filter { !$0.resource.isEmpty }.count,
                                             activeTasks: values.reduce(0) { $0 + $1.activeTaskCount },
                                             totalCost: values.reduce(0) { $0 &+ $1.cost })
    }

    public func recordsSnapshot() -> [PTResourceUsageRecord] {
        records.values
            .flatMap(\.values)
            .sorted {
                if $0.ownerID != $1.ownerID { return $0.ownerID.uuidString < $1.ownerID.uuidString }
                return $0.resource < $1.resource
            }
    }
}

// MARK: - Non-idempotent admission

public struct PTAdmissionToken: Sendable, Hashable {
    public let id: UUID
    public let issuedAt: Date

    public init(id: UUID = UUID(), issuedAt: Date = .now) {
        self.id = id
        self.issuedAt = issuedAt
    }
}

public enum PTAdmissionDecision: Sendable {
    case admitted(PTAdmissionToken)
    case rejectedInFlight
    case rejectedUnknownResult
    case rejectedCompleted
}

public enum PTAdmissionResult: Sendable, Equatable {
    case success
    case failure
    case unknown
    case cancelled
}

public enum PTAdmissionStatus: Sendable, Equatable {
    case inFlight
    case completed
    case unknown
}

/// English: Admission protects non-idempotent work; it never retries or declares server success.
/// Español: Admission protege operaciones no idempotentes; nunca reintenta ni declara éxito del servidor.
/// 中文：Admission 只保护非幂等操作，不自动重试，也不伪造服务端成功。
public actor PTNonIdempotentAdmission<Key: Hashable & Sendable> {
    private struct Entry: Sendable {
        let token: PTAdmissionToken
        var status: PTAdmissionStatus
    }

    private var entries: [Key: Entry] = [:]

    public init() {}

    public func admit(_ key: Key, now: Date = .now) -> PTAdmissionDecision {
        if let entry = entries[key] {
            switch entry.status {
            case .inFlight: return .rejectedInFlight
            case .unknown: return .rejectedUnknownResult
            case .completed: return .rejectedCompleted
            }
        }
        let token = PTAdmissionToken(issuedAt: now)
        entries[key] = Entry(token: token, status: .inFlight)
        return .admitted(token)
    }

    @discardableResult
    public func resolve(_ key: Key, token: PTAdmissionToken, result: PTAdmissionResult) -> Bool {
        guard let entry = entries[key], entry.token == token, entry.status == .inFlight else { return false }
        switch result {
        case .success, .failure:
            entries[key] = Entry(token: token, status: .completed)
        case .unknown:
            entries[key] = Entry(token: token, status: .unknown)
        case .cancelled:
            entries.removeValue(forKey: key)
        }
        return true
    }

    public func status(for key: Key) -> PTAdmissionStatus? {
        entries[key]?.status
    }

    /// Explicit host confirmation is the only way to clear an unknown result.
    @discardableResult
    public func confirmUnknown(_ key: Key, token: PTAdmissionToken) -> Bool {
        guard let entry = entries[key], entry.token == token, entry.status == .unknown else { return false }
        entries[key] = Entry(token: token, status: .completed)
        return true
    }

    public func reset(_ key: Key) {
        entries.removeValue(forKey: key)
    }
}

// MARK: - Field-level merge

public enum PTFieldValue<Value: Sendable>: Sendable {
    case missing
    case null
    case value(Value)
}

public struct PTFieldCandidate<Value: Sendable>: Sendable {
    public let value: PTFieldValue<Value>
    public let version: UInt64
    public let isPending: Bool

    public init(value: PTFieldValue<Value>, version: UInt64 = 0, isPending: Bool = false) {
        self.value = value
        self.version = version
        self.isPending = isPending
    }
}

public enum PTFieldMergeOrigin: Sendable {
    case local
    case remote
}

public struct PTFieldMergeResult<Value: Sendable>: Sendable {
    public let value: PTFieldValue<Value>
    public let origin: PTFieldMergeOrigin

    public init(value: PTFieldValue<Value>, origin: PTFieldMergeOrigin) {
        self.value = value
        self.origin = origin
    }
}

public struct PTFieldMergePolicy: Sendable, Equatable {
    public let remoteNullClears: Bool
    public let preservePendingLocal: Bool
    public let remoteWinsOnEqualVersion: Bool

    public init(remoteNullClears: Bool = true,
                preservePendingLocal: Bool = true,
                remoteWinsOnEqualVersion: Bool = true) {
        self.remoteNullClears = remoteNullClears
        self.preservePendingLocal = preservePendingLocal
        self.remoteWinsOnEqualVersion = remoteWinsOnEqualVersion
    }

    public func resolve<Value: Sendable>(local: PTFieldCandidate<Value>,
                                         remote: PTFieldCandidate<Value>) -> PTFieldMergeResult<Value> {
        if case .missing = remote.value { return PTFieldMergeResult(value: local.value, origin: .local) }
        if preservePendingLocal && local.isPending { return PTFieldMergeResult(value: local.value, origin: .local) }
        if remote.version > local.version || (remote.version == local.version && remoteWinsOnEqualVersion) {
            if case .null = remote.value, !remoteNullClears {
                return PTFieldMergeResult(value: local.value, origin: .local)
            }
            return PTFieldMergeResult(value: remote.value, origin: .remote)
        }
        return PTFieldMergeResult(value: local.value, origin: .local)
    }
}

