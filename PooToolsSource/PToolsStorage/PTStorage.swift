// English: Native storage implementations with one typed actor boundary.
// Español: Implementaciones de almacenamiento nativas con un único límite de actor tipado.
// 中文：基于原生能力并通过单一类型化 actor 边界实现的存储后端。

import Foundation
#if SWIFT_PACKAGE
import PToolsStorageCore
import PooToolsKeyChain
#endif

public actor PTMemoryStorage: PTStorageBackend {
    private var values: [String: Data] = [:]

    public init() {}

    public func data(for key: String) async throws -> Data? { values[key] }

    public func set(_ data: Data, for key: String) async throws {
        guard !key.isEmpty else { throw PTStorageError.invalidKey }
        values[key] = data
    }

    public func removeValue(for key: String) async throws {
        guard !key.isEmpty else { throw PTStorageError.invalidKey }
        values[key] = nil
    }
}

public actor PTUserDefaultsStorage: PTStorageBackend {
    private let suiteName: String?

    public init(suiteName: String? = nil) {
        self.suiteName = suiteName
    }

    public func data(for key: String) async throws -> Data? {
        defaults.data(forKey: key)
    }

    public func set(_ data: Data, for key: String) async throws {
        guard !key.isEmpty else { throw PTStorageError.invalidKey }
        defaults.set(data, forKey: key)
    }

    public func removeValue(for key: String) async throws {
        guard !key.isEmpty else { throw PTStorageError.invalidKey }
        defaults.removeObject(forKey: key)
    }

    private var defaults: UserDefaults {
        if let suiteName, let suite = UserDefaults(suiteName: suiteName) {
            return suite
        }
        return .standard
    }
}

public actor PTFileStorage: PTStorageBackend {
    public let directoryURL: URL
    private let ioQueue = DispatchQueue(label: "com.pootools.storage.file-io", qos: .utility)

    public init(directoryURL: URL) {
        self.directoryURL = directoryURL
    }

    public func data(for key: String) async throws -> Data? {
        let url = fileURL(for: key)
        return try await performIO { [directoryURL] in
            try FileManager.default.createDirectory(at: directoryURL,
                                                    withIntermediateDirectories: true)
            guard FileManager.default.fileExists(atPath: url.path) else { return nil }
            return try Data(contentsOf: url)
        }
    }

    public func set(_ data: Data, for key: String) async throws {
        guard !key.isEmpty else { throw PTStorageError.invalidKey }
        let url = fileURL(for: key)
        try await performIO { [directoryURL] in
            try FileManager.default.createDirectory(at: directoryURL,
                                                    withIntermediateDirectories: true)
            // English: Data.atomic replaces the destination after the temporary write completes.
            // Español: Data.atomic reemplaza el destino después de completar la escritura temporal.
            // 中文：Data.atomic 会在临时写入完成后替换目标文件。
            try data.write(to: url, options: [.atomic])
        }
    }

    public func removeValue(for key: String) async throws {
        guard !key.isEmpty else { throw PTStorageError.invalidKey }
        let url = fileURL(for: key)
        try await performIO {
            guard FileManager.default.fileExists(atPath: url.path) else { return }
            try FileManager.default.removeItem(at: url)
        }
    }

    private func performIO<Value: Sendable>(_ operation: @escaping @Sendable () throws -> Value) async throws -> Value {
        try await withCheckedThrowingContinuation { continuation in
            ioQueue.async {
                do {
                    continuation.resume(returning: try operation())
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    private func fileURL(for key: String) -> URL {
        let encoded = Data(key.utf8).base64EncodedString()
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "=", with: "")
        return directoryURL.appendingPathComponent(encoded)
    }
}

// English: Use the canonical PTKeychainService boundary. The encoded payload
// deliberately preserves PTKeyChain's historical storage format.
// Español: Usa el límite canónico PTKeychainService. La carga codificada
// conserva deliberadamente el formato histórico de PTKeyChain.
// 中文：统一通过 canonical PTKeychainService 访问 Keychain，同时保留 PTKeyChain 历史数据格式。
public actor PTKeychainStorage: PTStorageBackend {
    private let service: String
    private let accessGroup: String?

    public init(service: String, accessGroup: String? = nil) {
        self.service = service
        self.accessGroup = accessGroup
    }

    public func data(for key: String) async throws -> Data? {
        guard !service.isEmpty, !key.isEmpty else { throw PTStorageError.invalidKey }
        switch PTKeychainService.shared.data(for: keychainQuery(for: key)) {
        case .success(let stored?):
            guard let encoded = String(data: stored, encoding: .utf8),
                  let decoded = Data(base64Encoded: encoded) else {
                // Keep a defensive raw-data fallback for records written by a
                // future canonical backend instead of silently losing a value.
                return stored
            }
            return decoded
        case .success(nil):
            return nil
        case .failure:
            throw PTStorageError.unavailable
        }
    }

    public func set(_ data: Data, for key: String) async throws {
        guard !service.isEmpty, !key.isEmpty else { throw PTStorageError.invalidKey }
        let encoded = Data(data.base64EncodedString().utf8)
        if case .failure = PTKeychainService.shared.set(encoded, for: keychainQuery(for: key)) {
            throw PTStorageError.unavailable
        }
    }

    public func removeValue(for key: String) async throws {
        guard !service.isEmpty, !key.isEmpty else { throw PTStorageError.invalidKey }
        if case .failure = PTKeychainService.shared.remove(keychainQuery(for: key)) {
            throw PTStorageError.unavailable
        }
    }

    private func keychainQuery(for key: String) -> PTKeychainQuery {
        PTKeychainQuery(service: service,
                        account: key,
                        accessGroup: accessGroup)
    }
}

// English: Expose the canonical adapter spelling without creating a second Security implementation.
// Español: Expone el nombre canónico del adaptador sin crear una segunda implementación de Security.
// 中文：暴露规范的适配器名称，但不创建第二套 Security 实现。

public actor PTCompositeStorage: PTStorageBackend {
    private let primary: any PTStorageBackend
    private let fallback: (any PTStorageBackend)?
    private let allowsReadFallback: Bool

    public init(primary: any PTStorageBackend,
                fallback: (any PTStorageBackend)? = nil,
                allowsReadFallback: Bool = false) {
        self.primary = primary
        self.fallback = fallback
        self.allowsReadFallback = allowsReadFallback
    }

    public func data(for key: String) async throws -> Data? {
        if let value = try await primary.data(for: key) { return value }
        guard allowsReadFallback else { return nil }
        return try await fallback?.data(for: key)
    }

    public func set(_ data: Data, for key: String) async throws {
        try await primary.set(data, for: key)
    }

    public func removeValue(for key: String) async throws {
        try await primary.removeValue(for: key)
        try await fallback?.removeValue(for: key)
    }
}

private final class PTStorageUndoLog: @unchecked Sendable {
    private enum Entry {
        case missing
        case value(Data)
    }

    private let lock = NSLock()
    private var values: [String: Entry] = [:]

    func contains(_ key: String) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return values[key] != nil
    }

    func record(_ key: String, value: Data?) {
        lock.lock()
        defer { lock.unlock() }
        guard values[key] == nil else { return }
        values[key] = value.map(Entry.value) ?? .missing
    }

    func snapshot() -> [(String, Data?)] {
        lock.lock()
        defer { lock.unlock() }
        return values.map { item in
            switch item.value {
            case .missing: return (item.key, nil)
            case .value(let data): return (item.key, data)
            }
        }
    }
}

private final class PTStorageChangedKeyLog: @unchecked Sendable {
    private let lock = NSLock()
    private var keys: Set<String> = []

    func insert(_ key: String) {
        lock.lock()
        keys.insert(key)
        lock.unlock()
    }

    func snapshot() -> Set<String> {
        lock.lock()
        defer { lock.unlock() }
        return keys
    }
}

// English: One process-wide owner serializes a namespace across PTStorage
// instances.  A second instance is rejected instead of pretending that its
// per-actor tickets provide a cross-instance transaction.
// Español: Un único propietario por namespace serializa las instancias de
// PTStorage; una segunda instancia se rechaza en vez de fingir atomicidad.
// 中文：每个 namespace 只有一个进程内 owner；第二个实例会被类型化拒绝。
private struct PTStorageGateKey: Hashable, Sendable {
    let namespace: PTStorageNamespace
    let backendIdentity: ObjectIdentifier
}

private actor PTStorageNamespaceGate {
    static let shared = PTStorageNamespaceGate()
    private var owners: [PTStorageGateKey: UUID] = [:]

    func acquire(_ key: PTStorageGateKey, owner: UUID) throws {
        if let existing = owners[key], existing != owner {
            throw PTStorageError.namespaceAlreadyOwned
        }
        owners[key] = owner
    }

    func release(_ key: PTStorageGateKey, owner: UUID) {
        guard owners[key] == owner else { return }
        owners[key] = nil
    }
}

private enum PTStoragePublishedValue {
    case missing
    case data(Data)

    init(_ value: Data?) {
        if let value {
            self = .data(value)
        } else {
            self = .missing
        }
    }

    var optionalData: Data? {
        switch self {
        case .missing:
            return nil
        case .data(let value):
            return value
        }
    }
}

public actor PTStorage {
    private static let schemaVersionKey = "__ptools_storage_schema_version"
    private let backend: any PTStorageBackend
    private let backendIdentity: ObjectIdentifier
    public let namespace: PTStorageNamespace
    public let legacyKeyPolicy: PTStorageLegacyKeyPolicy
    private var observers: [String: [UUID: AsyncStream<Data?>.Continuation]] = [:]
    // Observation is a state stream, not an append-only event log. Retain one
    // committed value per key and keep each subscriber's buffer bounded so a
    // slow consumer cannot retain every Data payload ever written.
    private var lastPublishedValues: [String: PTStoragePublishedValue] = [:]
    // Per-key revisions keep an unrelated write from suppressing a key's
    // initial snapshot. Mutation tickets also keep notifications ordered when
    // the backend suspends and the actor is re-entered by another write.
    private var keyRevisions: [String: UInt64] = [:]
    private var nextMutationTicket: [String: UInt64] = [:]
    private var nextTicketToPublish: [String: UInt64] = [:]
    private var mutationTurnWaiters: [String: [UInt64: [UUID: CheckedContinuation<Void, Error>]]] = [:]
    // A cancelled waiter still owns a ticket in the per-key FIFO. Keep the
    // ticket as a tombstone so later mutations cannot remain blocked forever.
    private var skippedMutationTickets: [String: Set<UInt64>] = [:]
    private var mutationCompletionWaiters: [String: [UInt64: [UUID: CheckedContinuation<Void, Error>]]] = [:]
    private var activeOperations = 0
    private var migrationInFlight = false
    private var migrationRequested = false
    private var migrationAccessWaiters: [UUID: CheckedContinuation<Void, Error>] = [:]
    private var migrationDrainWaiters: [UUID: CheckedContinuation<Void, Error>] = [:]
    private let ownerID = UUID()
    private var ownsNamespace = false

    public init(namespace: PTStorageNamespace,
                backend: any PTStorageBackend = PTMemoryStorage(),
                legacyKeyPolicy: PTStorageLegacyKeyPolicy = .disabled) {
        self.namespace = namespace
        self.backend = backend
        self.backendIdentity = ObjectIdentifier(backend as AnyObject)
        self.legacyKeyPolicy = legacyKeyPolicy
    }

    deinit {
        let gateKey = PTStorageGateKey(namespace: self.namespace, backendIdentity: self.backendIdentity)
        let ownerID = self.ownerID
        Task { await PTStorageNamespaceGate.shared.release(gateKey, owner: ownerID) }
    }

    /// Release the namespace token deterministically when a host no longer
    /// owns this storage. Deinit remains a best-effort fallback.
    public func close() async {
        observers.values.forEach { $0.values.forEach { $0.finish() } }
        observers.removeAll()
        lastPublishedValues.removeAll(keepingCapacity: false)
        let gateKey = PTStorageGateKey(namespace: namespace, backendIdentity: backendIdentity)
        await PTStorageNamespaceGate.shared.release(gateKey, owner: ownerID)
        ownsNamespace = false
    }

    public func value<Value: Codable & Sendable>(for key: PTStorageKey<Value>) async throws -> Value? {
        guard let data = try await data(for: key.rawValue) else { return nil }
        do {
            return try JSONDecoder().decode(Value.self, from: data)
        } catch {
            throw PTStorageError.decodingFailed
        }
    }

    /// Migrate one known dotted key only when the caller has made the legacy
    /// collision decision. Automatic fallback is intentionally absent: two
    /// old namespaces can legally resolve to the same dotted key.
    @discardableResult
    public func migrateLegacyValue(for key: String) async throws -> Bool {
        guard legacyKeyPolicy == .explicitOnly else { return false }
        guard !key.isEmpty else { throw PTStorageError.invalidKey }
        try await ensureNamespaceOwnership()
        try await beginOperation()
        defer { endOperation() }
        let canonical = namespace.scopedKey(key)
        guard try await backend.data(for: canonical) == nil else {
            throw PTStorageError.legacyKeyCollision
        }
        let legacy = namespace.legacyScopedKey(key)
        guard legacy != canonical, let data = try await backend.data(for: legacy) else { return false }
        try await backend.set(data, for: canonical)
        try await backend.removeValue(for: legacy)
        commitMutation(key: key, value: data)
        return true
    }

    public func set<Value: Codable & Sendable>(_ value: Value,
                                               for key: PTStorageKey<Value>) async throws {
        do {
            try await set(try JSONEncoder().encode(value), for: key.rawValue)
        } catch let error as PTStorageError {
            throw error
        } catch {
            throw PTStorageError.encodingFailed
        }
    }

    public func remove<Value>(for key: PTStorageKey<Value>) async throws where Value: Codable & Sendable {
        try await remove(for: key.rawValue)
    }

    public func data(for key: String) async throws -> Data? {
        guard !key.isEmpty else { throw PTStorageError.invalidKey }
        try await ensureNamespaceOwnership()
        try await beginOperation()
        defer { endOperation() }
        try await waitForLatestMutation(key: key)
        try Task.checkCancellation()
        return try await backend.data(for: namespace.scopedKey(key))
    }

    public func set(_ data: Data, for key: String) async throws {
        guard !key.isEmpty else { throw PTStorageError.invalidKey }
        try await ensureNamespaceOwnership()
        try await beginOperation()
        let ticket = reserveMutation(for: key)
        var operationEnded = false
        var durable = false
        do {
            try await waitForMutationTurn(key: key, ticket: ticket)
            try Task.checkCancellation()
            try await backend.set(data, for: namespace.scopedKey(key))
            durable = true
            commitMutation(key: key, value: data)
            finishMutationTurn(key: key, ticket: ticket)
            endOperation()
            operationEnded = true
            // A cancellation observed after the backend write is reported to
            // the caller, but the durable value and its notification remain
            // committed.
            if Task.isCancelled { throw CancellationError() }
        } catch {
            // A failed backend call must still release its ticket so a later
            // same-key mutation cannot remain suspended forever.
            if !operationEnded {
                if !durable { try? await waitForMutationTurn(key: key, ticket: ticket) }
                if !durable { finishMutationTurn(key: key, ticket: ticket) }
                endOperation()
            }
            throw error
        }
    }

    public func remove(for key: String) async throws {
        guard !key.isEmpty else { throw PTStorageError.invalidKey }
        try await ensureNamespaceOwnership()
        try await beginOperation()
        let ticket = reserveMutation(for: key)
        var operationEnded = false
        var durable = false
        do {
            try await waitForMutationTurn(key: key, ticket: ticket)
            try Task.checkCancellation()
            try await backend.removeValue(for: namespace.scopedKey(key))
            durable = true
            commitMutation(key: key, value: nil)
            finishMutationTurn(key: key, ticket: ticket)
            endOperation()
            operationEnded = true
            if Task.isCancelled { throw CancellationError() }
        } catch {
            if !operationEnded {
                if !durable { try? await waitForMutationTurn(key: key, ticket: ticket) }
                if !durable { finishMutationTurn(key: key, ticket: ticket) }
                endOperation()
            }
            throw error
        }
    }

    public func values(for key: String) async throws -> AsyncStream<Data?> {
        try await ensureNamespaceOwnership()
        try await beginOperation()
        let id = UUID()
        var streamContinuation: AsyncStream<Data?>.Continuation?
        let stream = AsyncStream<Data?>(bufferingPolicy: .bufferingNewest(1)) { continuation in
            streamContinuation = continuation
        }
        guard let streamContinuation else {
            endOperation()
            return stream
        }
        observers[key, default: [:]][id] = streamContinuation
        streamContinuation.onTermination = { @Sendable [weak self] _ in
            Task { await self?.removeObserver(id, for: key) }
        }
        let revisionBeforeRead = keyRevisions[key, default: 0]
        do {
            try await waitForLatestMutation(key: key)
            try Task.checkCancellation()
            if let lastPublished = lastPublishedValues[key] {
                // If a mutation raced with subscription, its bounded stream
                // yield is already the newest value. Otherwise replay the
                // retained committed value as the initial state snapshot.
                if revisionBeforeRead == keyRevisions[key, default: 0] {
                    streamContinuation.yield(lastPublished.optionalData)
                }
                endOperation()
                return stream
            }
            let current = try await backend.data(for: namespace.scopedKey(key))
            lastPublishedValues[key] = PTStoragePublishedValue(current)
            if revisionBeforeRead == keyRevisions[key, default: 0] {
                streamContinuation.yield(current)
            }
            endOperation()
            return stream
        } catch {
            removeObserver(id, for: key)
            endOperation()
            throw error
        }
    }

    public func apply(_ migrations: [any PTStorageMigration], fromVersion: Int) async throws -> Int {
        try await ensureNamespaceOwnership()
        try await acquireMigrationSlot()
        do {
            try await waitForOperationsToDrain()
        } catch {
            migrationRequested = false
            throw error
        }
        migrationInFlight = true
        migrationRequested = false
        defer { finishMigration() }

        let storedVersion: Int?
        if let data = try await backend.data(for: namespace.scopedKey(Self.schemaVersionKey)),
           let value = String(data: data, encoding: .utf8),
           let parsed = Int(value), parsed >= 0 {
            storedVersion = parsed
        } else {
            storedVersion = nil
        }
        var version = storedVersion ?? max(0, fromVersion)
        let orderedMigrations = migrations.sorted {
            if $0.fromVersion == $1.fromVersion { return $0.toVersion < $1.toVersion }
            return $0.fromVersion < $1.fromVersion
        }
        var migrationBySource: [Int: any PTStorageMigration] = [:]
        for migration in orderedMigrations {
            guard migration.fromVersion < migration.toVersion,
                  migrationBySource[migration.fromVersion] == nil else {
                throw PTStorageError.migrationFailed(migration.identifier)
            }
            migrationBySource[migration.fromVersion] = migration
        }

        while let migration = migrationBySource[version] {
            let undo = PTStorageUndoLog()
            let changedKeys = PTStorageChangedKeyLog()
            let captureOriginal: @Sendable (String) async throws -> Void = { [self] key in
                guard !undo.contains(key) else { return }
                undo.record(key, value: try await backend.data(for: namespace.scopedKey(key)))
            }
            let context = PTStorageMigrationContext(
                namespace: namespace,
                fromVersion: migration.fromVersion,
                toVersion: migration.toVersion,
                read: { [self] key in
                    try await backend.data(for: namespace.scopedKey(key))
                },
                write: { [self] key, value in
                    try await captureOriginal(key)
                    try await backend.set(value, for: namespace.scopedKey(key))
                    changedKeys.insert(key)
                },
                remove: { [self] key in
                    try await captureOriginal(key)
                    try await backend.removeValue(for: namespace.scopedKey(key))
                    changedKeys.insert(key)
                }
            )
            do {
                try await captureOriginal(Self.schemaVersionKey)
                try await migration.migrate(using: context)
                try await backend.set(Data(String(migration.toVersion).utf8),
                                      for: namespace.scopedKey(Self.schemaVersionKey))
                changedKeys.insert(Self.schemaVersionKey)
            } catch {
                let originals = undo.snapshot()
                let rollbackKeys = Set(changedKeys.snapshot())
                    .union(originals.map { $0.0 })
                var rollbackErrors: [String] = []
                for (key, original) in originals {
                    do {
                        if let original {
                            try await backend.set(original, for: namespace.scopedKey(key))
                        } else {
                            try await backend.removeValue(for: namespace.scopedKey(key))
                        }
                    } catch {
                        rollbackErrors.append("\(key): \(error)")
                    }
                }
                // Rollback is itself a visible state transition. Refresh the
                // actor's retained snapshots and notify observers so a failed
                // migration cannot leave an in-memory value ahead of storage.
                for key in rollbackKeys {
                    keyRevisions[key, default: 0] &+= 1
                    if let value = try? await backend.data(for: namespace.scopedKey(key)) {
                        notify(key: key, value: value)
                    }
                }
                let suffix = rollbackErrors.isEmpty ? "" : "; rollback=\(rollbackErrors.joined(separator: ", "))"
                throw PTStorageError.migrationFailed("\(migration.identifier): \(error)\(suffix)")
            }
            for key in changedKeys.snapshot() {
                keyRevisions[key, default: 0] &+= 1
                do {
                    let value = try await backend.data(for: namespace.scopedKey(key))
                    notify(key: key, value: value)
                } catch {
                    // The migration is already committed. Do not turn a
                    // post-commit observation read failure into a false
                    // migration failure or attempt a second rollback.
                }
            }
            version = migration.toVersion
        }
        return version
    }

    private func ensureNamespaceOwnership() async throws {
        guard !ownsNamespace else { return }
        let gateKey = PTStorageGateKey(namespace: namespace, backendIdentity: backendIdentity)
        try await PTStorageNamespaceGate.shared.acquire(gateKey, owner: ownerID)
        ownsNamespace = true
    }

    private func beginOperation() async throws {
        while migrationInFlight || migrationRequested {
            try await waitForMigrationAccess()
        }
        try Task.checkCancellation()
        activeOperations += 1
    }

    private func endOperation() {
        activeOperations = max(0, activeOperations - 1)
        if activeOperations == 0 {
            let waiters = Array(migrationDrainWaiters.values)
            migrationDrainWaiters.removeAll()
            waiters.forEach { $0.resume() }
        }
    }

    private func waitForOperationsToDrain() async throws {
        while activeOperations > 0 {
            try await waitForMigrationDrain()
        }
        try Task.checkCancellation()
    }

    private func reserveMutation(for key: String) -> UInt64 {
        let ticket = nextMutationTicket[key, default: 0] &+ 1
        nextMutationTicket[key] = ticket
        if nextTicketToPublish[key] == nil {
            nextTicketToPublish[key] = 1
        }
        return ticket
    }

    private func waitForMutationTurn(key: String, ticket: UInt64) async throws {
        guard nextTicketToPublish[key, default: 1] != ticket else { return }
        let waiterID = UUID()
        try await withTaskCancellationHandler(operation: {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                if Task.isCancelled {
                    continuation.resume(throwing: CancellationError())
                    return
                }
                mutationTurnWaiters[key, default: [:]][ticket, default: [:]][waiterID] = continuation
            }
        }, onCancel: {
            Task { await self.cancelMutationWaiter(key: key, ticket: ticket, id: waiterID) }
        })
    }

    private func waitForLatestMutation(key: String) async throws {
        let latest = nextMutationTicket[key, default: 0]
        guard latest > 0, nextTicketToPublish[key, default: 1] <= latest else { return }
        // Waiting for a turn is not enough: the current ticket may have
        // entered the backend but not committed its revision/notification.
        try await waitForMutationCompletion(key: key, ticket: latest)
    }

    private func waitForMutationCompletion(key: String, ticket: UInt64) async throws {
        guard nextTicketToPublish[key, default: 1] <= ticket else { return }
        let waiterID = UUID()
        try await withTaskCancellationHandler(operation: {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                if Task.isCancelled {
                    continuation.resume(throwing: CancellationError())
                    return
                }
                if nextTicketToPublish[key, default: 1] > ticket {
                    continuation.resume()
                    return
                }
                mutationCompletionWaiters[key, default: [:]][ticket, default: [:]][waiterID] = continuation
            }
        }, onCancel: {
            Task { await self.cancelMutationCompletionWaiter(key: key, ticket: ticket, id: waiterID) }
        })
    }

    private func cancelMutationWaiter(key: String, ticket: UInt64, id: UUID) {
        guard let continuation = mutationTurnWaiters[key]?[ticket]?.removeValue(forKey: id) else { return }
        if mutationTurnWaiters[key]?[ticket]?.isEmpty == true { mutationTurnWaiters[key]?[ticket] = nil }
        if mutationTurnWaiters[key]?.isEmpty == true { mutationTurnWaiters[key] = nil }
        continuation.resume(throwing: CancellationError())
    }

    private func cancelMutationCompletionWaiter(key: String, ticket: UInt64, id: UUID) {
        guard let continuation = mutationCompletionWaiters[key]?[ticket]?.removeValue(forKey: id) else { return }
        if mutationCompletionWaiters[key]?[ticket]?.isEmpty == true { mutationCompletionWaiters[key]?[ticket] = nil }
        if mutationCompletionWaiters[key]?.isEmpty == true { mutationCompletionWaiters[key] = nil }
        continuation.resume(throwing: CancellationError())
    }

    private func finishMutationTurn(key: String, ticket: UInt64) {
        if nextTicketToPublish[key, default: 1] != ticket {
            skippedMutationTickets[key, default: []].insert(ticket)
            return
        }
        advanceMutationTurn(key: key)
    }

    private func advanceMutationTurn(key: String) {
        var next = nextTicketToPublish[key, default: 1] &+ 1
        while skippedMutationTickets[key]?.remove(next) != nil {
            next &+= 1
        }
        nextTicketToPublish[key] = next
        let waiters = mutationTurnWaiters[key]?[next].map { Array($0.values) } ?? []
        mutationTurnWaiters[key]?[next] = nil
        if mutationTurnWaiters[key]?.isEmpty == true {
            mutationTurnWaiters[key] = nil
        }
        if skippedMutationTickets[key]?.isEmpty == true {
            skippedMutationTickets[key] = nil
        }
        waiters.forEach { $0.resume() }

        let completed = mutationCompletionWaiters[key] ?? [:]
        var remaining: [UInt64: [UUID: CheckedContinuation<Void, Error>]] = [:]
        for (ticket, continuations) in completed {
            if ticket < next {
                continuations.values.forEach { $0.resume() }
            } else {
                remaining[ticket] = continuations
            }
        }
        mutationCompletionWaiters[key] = remaining.isEmpty ? nil : remaining
    }

    private func acquireMigrationSlot() async throws {
        while migrationInFlight || migrationRequested {
            try await waitForMigrationAccess()
        }
        try Task.checkCancellation()
        migrationRequested = true
    }

    private func finishMigration() {
        migrationInFlight = false
        migrationRequested = false
        let waiters = Array(migrationAccessWaiters.values)
        migrationAccessWaiters.removeAll()
        waiters.forEach { $0.resume() }
    }

    private func waitForMigrationAccess() async throws {
        let waiterID = UUID()
        try await withTaskCancellationHandler(operation: {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                if Task.isCancelled {
                    continuation.resume(throwing: CancellationError())
                    return
                }
                if !migrationInFlight && !migrationRequested {
                    continuation.resume()
                    return
                }
                migrationAccessWaiters[waiterID] = continuation
            }
        }, onCancel: {
            Task { await self.cancelMigrationAccessWaiter(waiterID) }
        })
    }

    private func cancelMigrationAccessWaiter(_ id: UUID) {
        guard let continuation = migrationAccessWaiters.removeValue(forKey: id) else { return }
        continuation.resume(throwing: CancellationError())
    }

    private func waitForMigrationDrain() async throws {
        let waiterID = UUID()
        try await withTaskCancellationHandler(operation: {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                if Task.isCancelled {
                    continuation.resume(throwing: CancellationError())
                    return
                }
                if activeOperations == 0 {
                    continuation.resume()
                    return
                }
                migrationDrainWaiters[waiterID] = continuation
            }
        }, onCancel: {
            Task { await self.cancelMigrationDrainWaiter(waiterID) }
        })
    }

    private func cancelMigrationDrainWaiter(_ id: UUID) {
        guard let continuation = migrationDrainWaiters.removeValue(forKey: id) else { return }
        continuation.resume(throwing: CancellationError())
    }

    private func commitMutation(key: String, value: Data?) {
        keyRevisions[key, default: 0] &+= 1
        notify(key: key, value: value)
    }

    private func notify(key: String, value: Data?) {
        lastPublishedValues[key] = PTStoragePublishedValue(value)
        if let continuations = observers[key]?.values {
            for continuation in continuations {
                continuation.yield(value)
            }
        }
    }

    private func removeObserver(_ id: UUID, for key: String) {
        observers[key]?[id] = nil
        if observers[key]?.isEmpty == true { observers[key] = nil }
    }
}
