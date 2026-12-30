// English: The actor owns capture identity, eviction, body lifetime, and change delivery.
// Español: El actor posee la identidad, la expulsión, la vida del cuerpo y la entrega de cambios.
// 中文：Actor 统一负责抓包身份、淘汰、正文生命周期和变更投递。

import Foundation

public actor PTNetworkCaptureStore {
    public static let shared = PTNetworkCaptureStore()

    public private(set) var maxRecords: Int
    public let bodyMemoryBudget: Int
    public let diskBudget: Int64

    private var nextSequence: UInt64 = 0
    private var recordsByID: [UUID: PTNetworkCaptureRecord] = [:]
    private var order: [UUID] = []
    private var continuations: [UUID: AsyncStream<PTNetworkCaptureChange>.Continuation] = [:]
    private var bodyMemoryCost = 0
    private var diskCost: Int64 = 0
    private var ownedFilesByRecordID: [UUID: Set<URL>] = [:]
    private var droppedRecordCount: UInt64 = 0
    private var maximumRecordsRevision: UInt64 = 0

    public init(maxRecords: Int = 512,
                bodyMemoryBudget: Int = 64 * 1024 * 1024,
                diskBudget: Int64 = 256 * 1024 * 1024) {
        self.maxRecords = max(1, maxRecords)
        self.bodyMemoryBudget = max(0, bodyMemoryBudget)
        self.diskBudget = max(0, diskBudget)
    }

    @discardableResult
    public func insert(_ record: PTNetworkCaptureRecord) -> PTNetworkCaptureRecord {
        if let existing = recordsByID[record.id] { return existing }
        let assigned = record.withSequence(nextSequence)
        nextSequence &+= 1
        recordsByID[assigned.id] = assigned
        order.append(assigned.id)
        claimOwnedFiles(for: assigned)
        addCost(for: assigned)
        evictIfNeeded()
        if recordsByID[assigned.id] == nil {
            emit(.resyncRequired)
        } else {
            emit(.inserted(assigned.id))
        }
        return assigned
    }

    /// Inserts only when the caller still owns the active URLProtocol
    /// generation. The actor is the commit owner: the generation check and
    /// the first store mutation happen in one actor-isolated turn. There is no
    /// post-commit compensation, because a compensating remove could delete a
    /// newer record that reused the same ID and would expose a transient
    /// inserted/removed pair to observers.
    @discardableResult
    public func insertIfCurrent(_ record: PTNetworkCaptureRecord,
                                generation: UInt64) -> PTNetworkCaptureRecord? {
        guard PTNetworkCaptureGenerationRegistry.isCurrent(generation) else {
            return nil
        }
        guard record.captureGeneration == nil || record.captureGeneration == generation else {
            return nil
        }
        return insert(record)
    }

    public func setMaximumRecords(_ value: Int) {
        maximumRecordsRevision &+= 1
        maxRecords = max(1, value)
        evictIfNeeded()
    }

    /// Budget commands carry the environment revision that issued them. A
    /// delayed task from an older settings profile cannot restore an obsolete
    /// network budget after a newer profile has been applied.
    public func setMaximumRecords(_ value: Int, revision: UInt64) {
        guard revision >= maximumRecordsRevision else { return }
        maximumRecordsRevision = revision
        maxRecords = max(1, value)
        evictIfNeeded()
    }

    @discardableResult
    public func finalize(id: UUID,
                         response: PTNetworkCaptureResponseSnapshot?,
                         timing: PTNetworkTiming,
                         metrics: PTNetworkTaskMetricsSnapshot?,
                         error: PTNetworkCaptureError?,
                         completion: PTNetworkCaptureCompletion,
                         redirects: [PTNetworkRedirectSnapshot] = [],
                         fetchSource: PTNetworkFetchSource? = nil,
                         retryCount: Int = 0) -> Bool {
        guard let current = recordsByID[id], current.phase != .finalized else { return false }
        let finalized = current.replacing(response: response,
                                          timing: timing,
                                          metrics: metrics,
                                          error: error,
                                          completion: completion,
                                          phase: .finalized,
                                          redirects: redirects,
                                          fetchSource: fetchSource,
                                          retryCount: retryCount)
        replace(finalized, change: .updated(id))
        return true
    }

    public func record(id: UUID) -> PTNetworkCaptureRecord? {
        recordsByID[id]
    }

    public func summaries(filter: PTNetworkCaptureFilter? = nil) -> [PTNetworkCaptureSummary] {
        order.compactMap { id in
            guard let record = recordsByID[id] else { return nil }
            let summary = PTNetworkCaptureSummary(record: record)
            return filter?.matches(summary) == false ? nil : summary
        }
    }

    public func records(filter: PTNetworkCaptureFilter? = nil) -> [PTNetworkCaptureRecord] {
        order.compactMap { id in
            guard let record = recordsByID[id] else { return nil }
            let summary = PTNetworkCaptureSummary(record: record)
            return filter?.matches(summary) == false ? nil : record
        }
    }

    @discardableResult
    public func remove(id: UUID) -> Bool {
        guard let record = recordsByID.removeValue(forKey: id) else { return false }
        order.removeAll { $0 == id }
        removeCost(for: record)
        cleanupFile(for: record)
        emit(.removed(id))
        return true
    }

    public func clear() {
        recordsByID.values.forEach {
            removeCost(for: $0)
            cleanupFile(for: $0)
        }
        recordsByID.removeAll(keepingCapacity: true)
        order.removeAll(keepingCapacity: true)
        bodyMemoryCost = 0
        diskCost = 0
        droppedRecordCount = 0
        ownedFilesByRecordID.removeAll(keepingCapacity: true)
        emit(.reset)
    }

    public func changes() -> AsyncStream<PTNetworkCaptureChange> {
        let token = UUID()
        // The compatibility/default stream remains lossless. UI and Studio
        // callers should use the bounded overload below and reload snapshots.
        return AsyncStream { continuation in
            continuations[token] = continuation
            continuation.onTermination = { [weak self] _ in
                Task { await self?.removeContinuation(token) }
            }
        }
    }

    /// A bounded subscription for independent diagnostic consumers such as Studio.
    /// Existing changes() behavior remains unchanged for legacy UI observers.
    public func changes(bufferingNewest limit: Int) -> AsyncStream<PTNetworkCaptureChange> {
        let token = UUID()
        let boundedLimit = min(max(1, limit), 4_096)
        return AsyncStream(bufferingPolicy: .bufferingNewest(boundedLimit)) { continuation in
            continuations[token] = continuation
            continuation.onTermination = { [weak self] _ in
                Task { await self?.removeContinuation(token) }
            }
        }
    }

    public func activeChangeSubscriberCount() -> Int { continuations.count }

    public func currentBodyMemoryCost() -> Int { bodyMemoryCost }
    public func currentDiskCost() -> Int64 { diskCost }
    public func currentDroppedRecordCount() -> UInt64 { droppedRecordCount }

    private func removeContinuation(_ token: UUID) {
        continuations.removeValue(forKey: token)
    }

    private func emit(_ change: PTNetworkCaptureChange) {
        for continuation in continuations.values {
            // The bounded stream intentionally uses newest semantics. The new
            // notification remains queued after an old delta is replaced, and
            // snapshot-driven consumers reload the authoritative actor state.
            // `resyncRequired` remains available for a future transport that
            // cannot guarantee a newest notification after overflow.
            if case .dropped = continuation.yield(change) {
                _ = continuation.yield(.resyncRequired)
            }
        }
    }

    private func replace(_ record: PTNetworkCaptureRecord, change: PTNetworkCaptureChange) {
        if let old = recordsByID[record.id] {
            removeCost(for: old)
            releaseOwnedFiles(for: old, retaining: record)
        }
        claimOwnedFiles(for: record)
        recordsByID[record.id] = record
        addCost(for: record)
        evictIfNeeded()
        emit(change)
    }

    private func evictIfNeeded() {
        while order.count > maxRecords || bodyMemoryCost > bodyMemoryBudget || diskCost > diskBudget {
            guard let candidateID = order.first else { return }
            guard let candidate = recordsByID.removeValue(forKey: candidateID) else {
                order.removeAll { $0 == candidateID }
                continue
            }
            order.removeAll { $0 == candidateID }
            removeCost(for: candidate)
            cleanupFile(for: candidate)
            droppedRecordCount &+= 1
            emit(.removed(candidateID))
        }
    }

    private func addCost(for record: PTNetworkCaptureRecord) {
        bodyMemoryCost += record.request.body.memoryCost
        bodyMemoryCost += record.response?.body.memoryCost ?? 0
        diskCost += fileSize(record.request.body.diskURL)
        diskCost += fileSize(record.response?.body.diskURL)
    }

    private func removeCost(for record: PTNetworkCaptureRecord) {
        bodyMemoryCost = max(0, bodyMemoryCost - record.request.body.memoryCost - (record.response?.body.memoryCost ?? 0))
        diskCost = max(0, diskCost - fileSize(record.request.body.diskURL) - fileSize(record.response?.body.diskURL))
    }

    private func fileSize(_ url: URL?) -> Int64 {
        guard let url, PTNetworkCaptureOwnedFileRegistry.isClaimed(url) else { return 0 }
        return PTNetworkCaptureOwnedFileRegistry.byteCount(url)
    }

    private func cleanupFile(for record: PTNetworkCaptureRecord) {
        guard var ownedFiles = ownedFilesByRecordID[record.id] else { return }
        for url in Array(ownedFiles) {
            guard PTNetworkCaptureOwnedFileRegistry.isClaimed(url) else {
                ownedFiles.remove(url)
                continue
            }
            do {
                try FileManager.default.removeItem(at: url)
                PTNetworkCaptureOwnedFileRegistry.unregister(url)
                ownedFiles.remove(url)
            } catch {
                // Keep the registry entry if removal failed; a later bounded
                // cleanup can retry without losing ownership information.
            }
        }
        if ownedFiles.isEmpty {
            ownedFilesByRecordID.removeValue(forKey: record.id)
        } else {
            ownedFilesByRecordID[record.id] = ownedFiles
        }
    }

    private func claimOwnedFiles(for record: PTNetworkCaptureRecord) {
        let urls = [record.request.body.diskURL, record.response?.body.diskURL].compactMap { $0 }
        for url in urls where PTNetworkCaptureOwnedFileRegistry.claim(url) {
            ownedFilesByRecordID[record.id, default: []].insert(url.standardizedFileURL)
        }
    }

    private func releaseOwnedFiles(for old: PTNetworkCaptureRecord,
                                   retaining new: PTNetworkCaptureRecord) {
        let retained = Set([new.request.body.diskURL, new.response?.body.diskURL]
            .compactMap { $0?.standardizedFileURL })
        guard var owned = ownedFilesByRecordID[old.id] else { return }
        let stale = owned.filter { !retained.contains($0) }
        for url in stale {
            do {
                try FileManager.default.removeItem(at: url)
                PTNetworkCaptureOwnedFileRegistry.unregister(url)
                owned.remove(url)
            } catch {
                // Keep failed removals owned so the next eviction can retry.
            }
        }
        ownedFilesByRecordID[old.id] = owned
    }
}

public actor PTNetworkCaptureCenter {
    public static let shared = PTNetworkCaptureCenter()

    private let store: PTNetworkCaptureStore

    public init(store: PTNetworkCaptureStore = .shared) {
        self.store = store
    }

    @discardableResult
    public func record(_ record: PTNetworkCaptureRecord) async -> PTNetworkCaptureRecord {
        await store.insert(record)
    }

    @discardableResult
    public func recordIfCurrent(_ record: PTNetworkCaptureRecord,
                                generation: UInt64) async -> PTNetworkCaptureRecord? {
        await store.insertIfCurrent(record, generation: generation)
    }

    public func setMaximumRecords(_ value: Int) async {
        await store.setMaximumRecords(value)
    }

    public func setMaximumRecords(_ value: Int, revision: UInt64) async {
        await store.setMaximumRecords(value, revision: revision)
    }

    public func finalize(id: UUID,
                         response: PTNetworkCaptureResponseSnapshot?,
                         timing: PTNetworkTiming,
                         metrics: PTNetworkTaskMetricsSnapshot?,
                         error: PTNetworkCaptureError?,
                         completion: PTNetworkCaptureCompletion,
                         redirects: [PTNetworkRedirectSnapshot] = [],
                         fetchSource: PTNetworkFetchSource? = nil,
                         retryCount: Int = 0) async -> Bool {
        await store.finalize(id: id,
                             response: response,
                             timing: timing,
                             metrics: metrics,
                             error: error,
                             completion: completion,
                             redirects: redirects,
                             fetchSource: fetchSource,
                             retryCount: retryCount)
    }
}

private extension PTNetworkCaptureRecord {
    func withSequence(_ sequence: UInt64) -> PTNetworkCaptureRecord {
        PTNetworkCaptureRecord(id: id,
                               sequence: sequence,
                               request: request,
                               response: response,
                               timing: timing,
                               metrics: metrics,
                               error: error,
                               source: source,
                               completion: completion,
                               phase: phase,
                               redirects: redirects,
                               fetchSource: fetchSource,
                               retryCount: retryCount,
                               captureGeneration: captureGeneration)
    }

    func replacing(response: PTNetworkCaptureResponseSnapshot?,
                   timing: PTNetworkTiming,
                   metrics: PTNetworkTaskMetricsSnapshot?,
                   error: PTNetworkCaptureError?,
                   completion: PTNetworkCaptureCompletion,
                   phase: PTNetworkCapturePhase,
                   redirects: [PTNetworkRedirectSnapshot],
                   fetchSource: PTNetworkFetchSource?,
                   retryCount: Int) -> PTNetworkCaptureRecord {
        PTNetworkCaptureRecord(id: id,
                               sequence: sequence,
                               request: request,
                               response: response,
                               timing: timing,
                               metrics: metrics,
                               error: error,
                               source: source,
                               completion: completion,
                               phase: phase,
                               redirects: redirects,
                               fetchSource: fetchSource,
                               retryCount: retryCount,
                               captureGeneration: captureGeneration)
    }
}
