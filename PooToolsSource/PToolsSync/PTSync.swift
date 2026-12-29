// English: Offline mutation queue with actor isolation, retries, and conflict policy.
// Español: Cola de mutaciones offline con aislamiento por actor, reintentos y política de conflictos.
// 中文：使用 actor 隔离、重试和冲突策略的离线变更队列。

import Foundation
#if SWIFT_PACKAGE
import PToolsSyncCore
import PToolsDatabase
import PToolsDatabaseCore
import PToolsConnectivity
#endif

public actor PTSyncMemoryStore: PTSyncCheckpointStore, PTSyncAtomicMutationStore {
    private var values: [UUID: PTSyncMutation] = [:]
    private var storedCheckpoint: PTSyncCheckpoint?
    public init() {}
    public func append(_ mutation: PTSyncMutation) throws {
        if let existing = values.values.first(where: {
            $0.accountID == mutation.accountID && $0.idempotencyKey == mutation.idempotencyKey
        }), existing.id != mutation.id {
            throw PTSyncError.storageFailed
        }
        values[mutation.id] = mutation
    }
    public func pending() -> [PTSyncMutation] {
        values.values.filter { mutation in
            if case .pending = mutation.state { return true }
            if case .syncing = mutation.state { return true }
            return false
        }.sorted { $0.createdAt < $1.createdAt }
    }
    public func remove(_ id: UUID) { values[id] = nil }

    public func replace(_ id: UUID, with mutation: PTSyncMutation) throws {
        if let existing = values.values.first(where: {
            $0.accountID == mutation.accountID && $0.idempotencyKey == mutation.idempotencyKey
        }), existing.id != mutation.id {
            throw PTSyncError.storageFailed
        }
        if mutation.id == id {
            values[id] = mutation
        } else {
            values[mutation.id] = mutation
            values[id] = nil
        }
    }

    public func append(contentsOf mutations: [PTSyncMutation]) throws {
        var staged = values
        for mutation in mutations {
            if let existing = staged.values.first(where: {
                $0.accountID == mutation.accountID && $0.idempotencyKey == mutation.idempotencyKey
            }), existing.id != mutation.id {
                throw PTSyncError.storageFailed
            }
            staged[mutation.id] = mutation
        }
        values = staged
    }

    public func loadCheckpoint() -> PTSyncCheckpoint? {
        storedCheckpoint
    }

    public func saveCheckpoint(_ checkpoint: PTSyncCheckpoint) {
        storedCheckpoint = checkpoint
    }

    public func append(contentsOf mutations: [PTSyncMutation],
                      checkpoint: PTSyncCheckpoint) throws {
        var staged = values
        for mutation in mutations {
            if let existing = staged.values.first(where: {
                $0.accountID == mutation.accountID && $0.idempotencyKey == mutation.idempotencyKey
            }), existing.id != mutation.id {
                throw PTSyncError.storageFailed
            }
            staged[mutation.id] = mutation
        }
        values = staged
        storedCheckpoint = checkpoint
    }
}

// English: SQLite-backed mutation storage survives process termination without coupling SyncCore to SQLite.
// Español: El almacenamiento SQLite de mutaciones sobrevive al proceso sin acoplar SyncCore a SQLite.
// 中文：SQLite 变更存储可跨进程重启保留数据，同时不让 SyncCore 依赖 SQLite。
public actor PTSyncDatabaseStore: PTSyncCheckpointStore, PTSyncAtomicMutationStore {
    private let database: PTDatabase

    public init(database: PTDatabase) async throws {
        self.database = database
        try await database.execute("CREATE TABLE IF NOT EXISTS ptools_sync_mutations (id TEXT PRIMARY KEY, account_id TEXT NOT NULL DEFAULT '', key TEXT NOT NULL, payload BLOB NOT NULL, idempotency_key TEXT NOT NULL, created_at REAL NOT NULL, retry_count INTEGER NOT NULL DEFAULT 0, next_retry_at REAL, last_error TEXT, state TEXT NOT NULL DEFAULT 'pending')")
        // English: Add new queue columns without breaking databases created by the first 5.62 release.
        // Español: Añade columnas nuevas sin romper bases creadas por la primera versión 5.62.
        // 中文：补充新队列字段，同时兼容 5.62 首版已创建的数据库。
        let columns = try await database.query("PRAGMA table_info(ptools_sync_mutations)")
            .compactMap { row -> String? in
                guard case .text(let name) = row["name"] else { return nil }
                return name
            }
        let existingColumns = Set(columns)
        let missingColumns: [(name: String, definition: String)] = [
            ("account_id", "account_id TEXT NOT NULL DEFAULT ''"),
            ("retry_count", "retry_count INTEGER NOT NULL DEFAULT 0"),
            ("next_retry_at", "next_retry_at REAL"),
            ("last_error", "last_error TEXT"),
            ("state", "state TEXT NOT NULL DEFAULT 'pending'")
        ]
        for column in missingColumns where !existingColumns.contains(column.name) {
            try await database.execute("ALTER TABLE ptools_sync_mutations ADD COLUMN \(column.definition)")
        }
        let duplicateRows = try await database.query("SELECT account_id, idempotency_key, COUNT(*) AS duplicate_count FROM ptools_sync_mutations GROUP BY account_id, idempotency_key HAVING COUNT(*) > 1")
        guard duplicateRows.isEmpty else {
            throw PTSyncError.storageFailed
        }
        try await database.execute("CREATE UNIQUE INDEX IF NOT EXISTS ptools_sync_mutations_account_idempotency_uq ON ptools_sync_mutations(account_id, idempotency_key)")
        try await database.execute("CREATE TABLE IF NOT EXISTS ptools_sync_checkpoint (id INTEGER PRIMARY KEY CHECK (id = 1), cursor TEXT, page_token TEXT, etag TEXT, delta_token TEXT, updated_at REAL NOT NULL)")
    }

    public func append(_ mutation: PTSyncMutation) async throws {
        try await append(contentsOf: [mutation])
    }

    public func append(contentsOf mutations: [PTSyncMutation]) async throws {
        guard !mutations.isEmpty else { return }
        let values = try mutations.map(Self.databaseValues)
        try await database.transaction { database in
            for value in values {
                guard try await Self.insert(value, into: database) else {
                    throw PTSyncError.storageFailed
                }
            }
        }
    }

    public func loadCheckpoint() async throws -> PTSyncCheckpoint? {
        guard let row = try await database.query("SELECT cursor, page_token, etag, delta_token, updated_at FROM ptools_sync_checkpoint WHERE id = 1").first else {
            return nil
        }
        let cursor = Self.text(row["cursor"])
        let pageToken = Self.text(row["page_token"])
        let etag = Self.text(row["etag"])
        let deltaToken = Self.text(row["delta_token"])
        guard case .real(let updatedAt) = row["updated_at"] else { throw PTSyncError.storageFailed }
        return PTSyncCheckpoint(cursor: cursor,
                                pageToken: pageToken,
                                etag: etag,
                                deltaToken: deltaToken,
                                updatedAt: Date(timeIntervalSince1970: updatedAt))
    }

    public func saveCheckpoint(_ checkpoint: PTSyncCheckpoint) async throws {
        try await Self.saveCheckpoint(checkpoint, into: database)
    }

    public func append(contentsOf mutations: [PTSyncMutation],
                      checkpoint: PTSyncCheckpoint) async throws {
        let values = try mutations.map(Self.databaseValues)
        try await database.transaction { database in
            for value in values {
                guard try await Self.insert(value, into: database) else {
                    throw PTSyncError.storageFailed
                }
            }
            try await Self.saveCheckpoint(checkpoint, into: database)
        }
    }

    public func replace(_ id: UUID, with mutation: PTSyncMutation) async throws {
        let value = try Self.databaseValues(mutation)
        let inserted = try await database.transaction { database in
            if mutation.id == id {
                return try await Self.insert(value, into: database)
            }
            guard try await Self.insert(value, into: database) else { return false }
            try await database.execute(PTDatabaseQuery("DELETE FROM ptools_sync_mutations WHERE id = ?",
                                                       arguments: [.text(id.uuidString)]))
            return true
        }
        guard inserted else { throw PTSyncError.storageFailed }
    }

    public func pending() async throws -> [PTSyncMutation] {
        let rows = try await database.query("SELECT id, account_id, key, payload, idempotency_key, created_at, retry_count, next_retry_at, last_error, state FROM ptools_sync_mutations WHERE state IN ('pending', 'syncing') ORDER BY created_at ASC")
        return try rows.compactMap { row in
            guard case .text(let idString) = row["id"],
                  let id = UUID(uuidString: idString),
                  case .text(let accountID) = row["account_id"],
                  case .text(let key) = row["key"],
                  case .blob(let payload) = row["payload"],
                  case .text(let idempotencyKey) = row["idempotency_key"],
                  case .real(let createdAt) = row["created_at"] else { return nil }
            let retryCount: Int
            if case .integer(let value) = row["retry_count"] { retryCount = Int(value) } else { retryCount = 0 }
            let nextRetryAt: Date?
            if case .real(let value) = row["next_retry_at"] { nextRetryAt = Date(timeIntervalSince1970: value) } else { nextRetryAt = nil }
            let lastError: String?
            if case .text(let value) = row["last_error"] { lastError = value } else { lastError = nil }
            let state = Self.state(from: row["state"])
            return PTSyncMutation(id: id,
                                  accountID: accountID.isEmpty ? nil : accountID,
                                  key: key,
                                  payload: try JSONDecoder().decode(Data.self, from: payload),
                                  idempotencyKey: idempotencyKey,
                                  createdAt: Date(timeIntervalSince1970: createdAt),
                                  retryCount: retryCount,
                                  nextRetryAt: nextRetryAt,
                                  lastError: lastError,
                                  state: state)
        }
    }

    public func remove(_ id: UUID) async throws {
        try await database.execute(PTDatabaseQuery("DELETE FROM ptools_sync_mutations WHERE id = ?",
                                                   arguments: [.text(id.uuidString)]))
    }

    private struct DatabaseMutationValues: Sendable {
        let id: String
        let accountID: String
        let key: String
        let payload: Data
        let idempotencyKey: String
        let createdAt: Double
        let retryCount: Int
        let nextRetryAt: Double?
        let lastError: String?
        let state: String
    }

    private static func databaseValues(_ mutation: PTSyncMutation) throws -> DatabaseMutationValues {
        DatabaseMutationValues(id: mutation.id.uuidString,
                               accountID: mutation.accountID ?? "",
                               key: mutation.key,
                               payload: try JSONEncoder().encode(mutation.payload),
                               idempotencyKey: mutation.idempotencyKey,
                               createdAt: mutation.createdAt.timeIntervalSince1970,
                               retryCount: mutation.retryCount,
                               nextRetryAt: mutation.nextRetryAt?.timeIntervalSince1970,
                               lastError: mutation.lastError,
                               state: stateValue(mutation.state))
    }

    private static func insert(_ value: DatabaseMutationValues, into database: PTDatabase) async throws -> Bool {
        let existing = try await database.query(PTDatabaseQuery(
            "SELECT id FROM ptools_sync_mutations WHERE account_id = ? AND idempotency_key = ? LIMIT 1",
            arguments: [.text(value.accountID), .text(value.idempotencyKey)]))
        if let row = existing.first,
           case .text(let existingID) = row["id"],
           existingID != value.id {
            // Same idempotency key in one account is one logical mutation.
            return false
        }
        try await database.execute(PTDatabaseQuery(
            "INSERT INTO ptools_sync_mutations (id, account_id, key, payload, idempotency_key, created_at, retry_count, next_retry_at, last_error, state) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?) ON CONFLICT(id) DO UPDATE SET account_id = excluded.account_id, key = excluded.key, payload = excluded.payload, idempotency_key = excluded.idempotency_key, created_at = excluded.created_at, retry_count = excluded.retry_count, next_retry_at = excluded.next_retry_at, last_error = excluded.last_error, state = excluded.state",
            arguments: [.text(value.id),
                        .text(value.accountID),
                        .text(value.key),
                        .blob(value.payload),
                        .text(value.idempotencyKey),
                        .real(value.createdAt),
                        .integer(Int64(value.retryCount)),
                        value.nextRetryAt.map { .real($0) } ?? .null,
                        value.lastError.map(PTDatabaseValue.text) ?? .null,
                        .text(value.state)]))
        return true
    }

    private static func saveCheckpoint(_ checkpoint: PTSyncCheckpoint,
                                       into database: PTDatabase) async throws {
        try await database.execute(PTDatabaseQuery(
            "INSERT INTO ptools_sync_checkpoint (id, cursor, page_token, etag, delta_token, updated_at) VALUES (1, ?, ?, ?, ?, ?) ON CONFLICT(id) DO UPDATE SET cursor = excluded.cursor, page_token = excluded.page_token, etag = excluded.etag, delta_token = excluded.delta_token, updated_at = excluded.updated_at",
            arguments: [checkpoint.cursor.map(PTDatabaseValue.text) ?? .null,
                        checkpoint.pageToken.map(PTDatabaseValue.text) ?? .null,
                        checkpoint.etag.map(PTDatabaseValue.text) ?? .null,
                        checkpoint.deltaToken.map(PTDatabaseValue.text) ?? .null,
                        .real(checkpoint.updatedAt.timeIntervalSince1970)]))
    }

    private static func text(_ value: PTDatabaseValue?) -> String? {
        guard case .text(let value) = value else { return nil }
        return value
    }

    private static func stateValue(_ state: PTSyncMutationState) -> String {
        switch state {
        case .pending: return "pending"
        case .syncing: return "syncing"
        case .completed: return "completed"
        case .failed: return "failed"
        }
    }

    private static func state(from value: PTDatabaseValue?) -> PTSyncMutationState {
        guard case .text(let value) = value else { return .pending }
        switch value {
        case "syncing": return .syncing
        case "completed": return .completed
        case "failed": return .failed("Persisted failure")
        default: return .pending
        }
    }
}

public actor PTSyncEngine {
    private let store: any PTSyncMutationStore
    private let remote: any PTSyncRemoteAdapter
    private let policy: PTSyncConflictPolicy
    private let retryPolicy: PTSyncRetryPolicy
    private let conflictResolver: (any PTSyncConflictResolver)?
    private let connectivity: (any PTConnectivityProviding)?
    private let accountID: String?
    private var retryCounts: [UUID: Int] = [:]
    private var cursor: String?
    private var checkpoint = PTSyncCheckpoint()
    private var continuations: [UUID: AsyncStream<PTSyncEvent>.Continuation] = [:]
    private var syncInFlight = false
    private var checkpointLoaded = false
    private var pullTask: Task<PTSyncPullPage, Error>?
    private var pullTaskID: UUID?
    private var lastEventStreamError: PTSyncEventStreamError?

    public init(store: any PTSyncMutationStore = PTSyncMemoryStore(),
                remote: any PTSyncRemoteAdapter,
                policy: PTSyncConflictPolicy = .serverWins,
                retryLimit: Int = 3,
                retryPolicy: PTSyncRetryPolicy? = nil,
                conflictResolver: (any PTSyncConflictResolver)? = nil,
                connectivity: (any PTConnectivityProviding)? = nil,
                accountID: String? = nil) {
        self.store = store
        self.remote = remote
        self.policy = policy
        self.retryPolicy = retryPolicy ?? PTSyncRetryPolicy(maxAttempts: max(1, retryLimit))
        self.conflictResolver = conflictResolver
        self.connectivity = connectivity
        let normalizedAccountID = accountID?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.accountID = normalizedAccountID?.isEmpty == false ? normalizedAccountID : nil
    }

    public func enqueue(_ mutation: PTSyncMutation) async throws {
        let scoped = scopedMutation(mutation)
        try await store.append(scoped)
        publish(.enqueued(scoped))
        publish(.stateChanged(scoped.id, .pending))
        do {
            let queueCount = try await store.pending().count
            publish(.queueChanged(queueCount))
        } catch {
            publish(.storageFailed("queue count: \(error)"))
        }
    }

    public func sync() async -> [PTSyncResult] {
        guard !syncInFlight else { return [] }
        syncInFlight = true
        defer { syncInFlight = false }
        if let connectivity, !(await connectivity.current().isReachable) { return [] }
        publish(.syncStarted)
        let pending: [PTSyncMutation]
        do {
            let loaded = try await store.pending()
            pending = loaded.filter { mutation in
                guard mutation.accountID == accountID else { return false }
                guard let nextRetryAt = mutation.nextRetryAt else { return true }
                return nextRetryAt <= .now
            }
        } catch {
            publish(.storageFailed("pending mutations: \(error)"))
            return []
        }
        var results: [PTSyncResult] = []
        for mutation in pending {
            publish(.stateChanged(mutation.id, .syncing))
            do {
                try await pushWithRetry(mutation)
                do {
                    try await store.remove(mutation.id)
                } catch {
                    let message = "remote acknowledged; local removal failed: \(error)"
                    publish(.storageFailed(message))
                    let result = PTSyncResult(mutationID: mutation.id, state: .failed(message))
                    results.append(result)
                    publish(.failed(mutation.id, message))
                    publish(.completed(result))
                    continue
                }
                retryCounts[mutation.id] = nil
                let result = PTSyncResult(mutationID: mutation.id, state: .completed)
                results.append(result)
                publish(.completed(result))
            } catch let error as PTSyncError where error == .conflict {
                let conflict = PTSyncConflict(local: mutation)
                publish(.conflict(conflict))
                if let conflictResolver {
                    do {
                        if let resolved = try await conflictResolver.resolve(conflict) {
                            try await replaceConflictMutation(mutation, with: resolved)
                            publish(.stateChanged(mutation.id, .pending))
                            continue
                        }
                    } catch {
                        // Keep the original record when resolution or storage
                        // fails; reporting a completed conflict here would
                        // otherwise lose the local mutation silently.
                        let result = PTSyncResult(mutationID: mutation.id,
                                                 state: .failed(String(describing: error)))
                        results.append(result)
                        publish(.failed(mutation.id, String(describing: error)))
                        publish(.completed(result))
                        continue
                    }
                }
                switch policy {
                case .serverWins:
                    do {
                        try await store.remove(mutation.id)
                        let result = PTSyncResult(mutationID: mutation.id, state: .completed)
                        results.append(result)
                        publish(.completed(result))
                    } catch {
                        publish(.storageFailed("server-wins removal: \(error)"))
                        let result = PTSyncResult(mutationID: mutation.id,
                                                 state: .failed(String(describing: error)))
                        results.append(result)
                        publish(.failed(mutation.id, String(describing: error)))
                        publish(.completed(result))
                    }
                case .clientWins:
                    let result = PTSyncResult(mutationID: mutation.id, state: .failed("Conflict requires client-wins remote support"))
                    results.append(result)
                    publish(.completed(result))
                case .latestWins:
                    let result = PTSyncResult(mutationID: mutation.id, state: .failed("Latest-wins requires a server revision"))
                    results.append(result)
                    publish(.completed(result))
                case .fail:
                    let result = PTSyncResult(mutationID: mutation.id, state: .failed(String(describing: error)))
                    results.append(result)
                    publish(.completed(result))
                }
            } catch is CancellationError {
                // Cancellation is a control-flow outcome, not a failed remote
                // mutation. Leave the queue record untouched and stop this pass.
                return results
            } catch {
                let count = max(mutation.retryCount, retryCounts[mutation.id, default: 0]) + 1
                retryCounts[mutation.id] = count
                let state: PTSyncMutationState = count >= retryPolicy.maxAttempts ? .failed(String(describing: error)) : .pending
                let nextRetryAt = count >= retryPolicy.maxAttempts ? nil : Date.now.addingTimeInterval(retryDelay(attempt: count, error: error))
                let updated = PTSyncMutation(id: mutation.id,
                                             accountID: mutation.accountID,
                                             key: mutation.key,
                                             payload: mutation.payload,
                                             idempotencyKey: mutation.idempotencyKey,
                                             createdAt: mutation.createdAt,
                                             retryCount: count,
                                             nextRetryAt: nextRetryAt,
                                             lastError: String(describing: error),
                                             state: state)
                do {
                    try await store.append(updated)
                } catch {
                    retryCounts[mutation.id] = nil
                    let message = "retry state persistence failed: \(error)"
                    publish(.storageFailed(message))
                    let result = PTSyncResult(mutationID: mutation.id,
                                             state: .failed(message))
                    results.append(result)
                    publish(.failed(mutation.id, message))
                    publish(.completed(result))
                    continue
                }
                let result = PTSyncResult(mutationID: mutation.id, state: state)
                results.append(result)
                publish(.stateChanged(mutation.id, state))
                if let nextRetryAt { publish(.retryScheduled(mutation.id, nextRetryAt)) }
                else { publish(.failed(mutation.id, String(describing: error))) }
                publish(.completed(result))
            }
        }
        return results
    }

    public func pull() async throws -> PTSyncPullPage {
        if let pullTask {
            return try await pullTask.value
        }
        let taskID = UUID()
        let task = Task { [weak self] in
            guard let self else { throw PTSyncError.storageFailed }
            return try await self.performPull()
        }
        pullTask = task
        pullTaskID = taskID
        defer {
            if pullTaskID == taskID {
                pullTaskID = nil
                pullTask = nil
            }
        }
        return try await task.value
    }

    private func performPull() async throws -> PTSyncPullPage {
        if !checkpointLoaded {
            if let checkpointStore = store as? any PTSyncCheckpointStore {
                checkpoint = try await checkpointStore.loadCheckpoint() ?? PTSyncCheckpoint()
                cursor = checkpoint.cursor
            }
            checkpointLoaded = true
        }
        let page = try await remote.pull(cursor: cursor)
        var seen = Set<String>()
        let scopedMutations = page.mutations.compactMap { mutation -> PTSyncMutation? in
            guard mutation.accountID == nil || mutation.accountID == accountID else { return nil }
            let scoped = scopedMutation(mutation)
            let key = "\(scoped.accountID ?? "")|\(scoped.idempotencyKey)"
            guard seen.insert(key).inserted else { return nil }
            return scoped
        }
        let nextCheckpoint = PTSyncCheckpoint(cursor: page.nextCursor ?? cursor,
                                              pageToken: page.pageToken,
                                              etag: page.etag,
                                              deltaToken: page.deltaToken,
                                              updatedAt: page.receivedAt)
        if let checkpointStore = store as? any PTSyncCheckpointStore {
            try await checkpointStore.append(contentsOf: scopedMutations,
                                             checkpoint: nextCheckpoint)
        } else if let batchStore = store as? any PTSyncBatchMutationStore {
            try await batchStore.append(contentsOf: scopedMutations)
        } else {
            for mutation in scopedMutations { try await store.append(mutation) }
        }
        cursor = nextCheckpoint.cursor
        checkpoint = nextCheckpoint
        let storedPage = PTSyncPullPage(mutations: scopedMutations,
                                        nextCursor: page.nextCursor,
                                        hasMore: page.hasMore,
                                        pageToken: page.pageToken,
                                        etag: page.etag,
                                        deltaToken: page.deltaToken,
                                        receivedAt: page.receivedAt)
        publish(.pulled(storedPage))
        publish(.checkpointUpdated(checkpoint))
        return storedPage
    }

    public func syncAndPull() async throws -> [PTSyncResult] {
        _ = try await pull()
        return await sync()
    }

    public func events() -> AsyncStream<PTSyncEvent> {
        let id = UUID()
        lastEventStreamError = nil
        // Mutation events are authoritative, while the checkpoint/queue can be
        // queried after a gap. Newest-wins guarantees the terminal EOF is not
        // lost behind a full bufferingOldest queue.
        return AsyncStream(bufferingPolicy: .bufferingNewest(256)) { continuation in
            continuations[id] = continuation
            continuation.onTermination = { @Sendable [weak self] _ in
                Task { await self?.removeContinuation(id) }
            }
        }
    }

    public func eventStreamError() -> PTSyncEventStreamError? {
        lastEventStreamError
    }

    public func currentCursor() -> String? { cursor }

    public func currentCheckpoint() -> PTSyncCheckpoint { checkpoint }

    public func syncWhenReachable() async -> [PTSyncResult] {
        guard let connectivity else { return await sync() }
        let snapshots = await connectivity.snapshots()
        for await snapshot in snapshots {
            guard !Task.isCancelled else { return [] }
            if snapshot.isReachable { return await sync() }
        }
        return []
    }

    private func pushWithRetry(_ mutation: PTSyncMutation) async throws {
        var attempt = 0
        while true {
            do {
                try await remote.push(mutation)
                return
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                attempt += 1
                guard attempt < retryPolicy.maxAttempts else { throw error }
                let delay = retryDelay(attempt: attempt, error: error)
                try await Task.sleep(for: .seconds(delay))
            }
        }
    }

    private func scopedMutation(_ mutation: PTSyncMutation) -> PTSyncMutation {
        guard mutation.accountID != accountID else { return mutation }
        return PTSyncMutation(id: mutation.id,
                              accountID: accountID,
                              key: mutation.key,
                              payload: mutation.payload,
                              idempotencyKey: mutation.idempotencyKey,
                              createdAt: mutation.createdAt,
                              retryCount: mutation.retryCount,
                              nextRetryAt: mutation.nextRetryAt,
                              lastError: mutation.lastError,
                              state: mutation.state)
    }

    private func replaceConflictMutation(_ original: PTSyncMutation,
                                         with resolved: PTSyncMutation) async throws {
        let scoped = scopedMutation(resolved)
        if let atomicStore = store as? any PTSyncAtomicMutationStore {
            try await atomicStore.replace(original.id, with: scoped)
        } else {
            // Append first, then remove. If the removal fails, the original
            // remains durable and the sync pass reports failure instead of
            // claiming a successful replacement.
            try await store.append(scoped)
            if scoped.id != original.id {
                try await store.remove(original.id)
            }
        }
    }

    private func publish(_ event: PTSyncEvent) {
        var terminated: [UUID] = []
        for (id, continuation) in continuations {
            if case .dropped = continuation.yield(event) {
                // Sync events carry ordered mutation/terminal information. A
                // dropped event requires the persisted queue/checkpoint to be
                // re-read rather than pretending the stream is complete.
                lastEventStreamError = .gap
                continuation.finish()
                terminated.append(id)
            }
        }
        terminated.forEach { continuations[$0] = nil }
    }

    private func removeContinuation(_ id: UUID) { continuations[id] = nil }

    private func retryDelay(attempt: Int, error: Error) -> Double {
        if case let PTSyncError.retryAfter(duration) = error {
            let serverDelay = seconds(duration)
            guard serverDelay.isFinite, serverDelay >= 0 else { return 0 }
            return min(serverDelay, seconds(retryPolicy.maxDelay))
        }
        let exponent = min(max(0, attempt > 1 ? attempt - 1 : 0), 30)
        let multiplier = pow(2, Double(exponent))
        let initial = seconds(retryPolicy.baseDelay)
        let maximum = seconds(retryPolicy.maxDelay)
        guard initial.isFinite, maximum.isFinite, maximum >= 0 else { return 0 }
        let rawBase = initial * multiplier
        let base = min(rawBase.isFinite ? max(0, rawBase) : maximum, maximum)
        let jitter = base * retryPolicy.jitterRatio
        guard jitter.isFinite else { return base }
        return max(0, base + Double.random(in: -jitter...jitter))
    }

    private func seconds(_ duration: Duration) -> Double {
        Double(duration.components.seconds) + Double(duration.components.attoseconds) / 1_000_000_000_000_000_000
    }
}
