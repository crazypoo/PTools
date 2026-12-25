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

public actor PTStorage {
    private static let schemaVersionKey = "__ptools_storage_schema_version"
    private let backend: any PTStorageBackend
    public let namespace: PTStorageNamespace
    private var observers: [String: [UUID: AsyncStream<Data?>.Continuation]] = [:]
    // Per-key revisions keep an unrelated write from suppressing a key's
    // initial snapshot. Mutation tickets also keep notifications ordered when
    // the backend suspends and the actor is re-entered by another write.
    private var keyRevisions: [String: UInt64] = [:]
    private var nextMutationTicket: [String: UInt64] = [:]
    private var nextTicketToPublish: [String: UInt64] = [:]
    private var mutationTurnWaiters: [String: [UInt64: [CheckedContinuation<Void, Never>]]] = [:]
    private var activeOperations = 0
    private var migrationInFlight = false
    private var migrationRequested = false
    private var migrationWaiters: [CheckedContinuation<Void, Never>] = []
    private var migrationDrainWaiters: [CheckedContinuation<Void, Never>] = []
    private var migrationSlotWaiters: [CheckedContinuation<Void, Never>] = []

    public init(namespace: PTStorageNamespace,
                backend: any PTStorageBackend = PTMemoryStorage()) {
        self.namespace = namespace
        self.backend = backend
    }

    public func value<Value: Codable & Sendable>(for key: PTStorageKey<Value>) async throws -> Value? {
        guard let data = try await data(for: key.rawValue) else { return nil }
        do {
            return try JSONDecoder().decode(Value.self, from: data)
        } catch {
            throw PTStorageError.decodingFailed
        }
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
        await beginOperation()
        defer { endOperation() }
        return try await backend.data(for: namespace.scopedKey(key))
    }

    public func set(_ data: Data, for key: String) async throws {
        await beginOperation()
        let ticket = reserveMutation(for: key)
        do {
            try await backend.set(data, for: namespace.scopedKey(key))
            await waitForMutationTurn(key: key, ticket: ticket)
            keyRevisions[key, default: 0] &+= 1
            notify(key: key, value: data)
            finishMutationTurn(key: key, ticket: ticket)
            endOperation()
        } catch {
            // A failed backend call must still release its ticket so a later
            // same-key mutation cannot remain suspended forever.
            await waitForMutationTurn(key: key, ticket: ticket)
            finishMutationTurn(key: key, ticket: ticket)
            endOperation()
            throw error
        }
    }

    public func remove(for key: String) async throws {
        await beginOperation()
        let ticket = reserveMutation(for: key)
        do {
            try await backend.removeValue(for: namespace.scopedKey(key))
            await waitForMutationTurn(key: key, ticket: ticket)
            keyRevisions[key, default: 0] &+= 1
            notify(key: key, value: nil)
            finishMutationTurn(key: key, ticket: ticket)
            endOperation()
        } catch {
            await waitForMutationTurn(key: key, ticket: ticket)
            finishMutationTurn(key: key, ticket: ticket)
            endOperation()
            throw error
        }
    }

    public func values(for key: String) async throws -> AsyncStream<Data?> {
        await beginOperation()
        let id = UUID()
        var streamContinuation: AsyncStream<Data?>.Continuation?
        let stream = AsyncStream<Data?> { continuation in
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
            let current = try await backend.data(for: namespace.scopedKey(key))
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
        await acquireMigrationSlot()
        await waitForOperationsToDrain()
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
                var rollbackErrors: [String] = []
                for (key, original) in undo.snapshot() {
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

    private func beginOperation() async {
        while migrationInFlight || migrationRequested {
            await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
                migrationWaiters.append(continuation)
            }
        }
        activeOperations += 1
    }

    private func endOperation() {
        activeOperations = max(0, activeOperations - 1)
        guard activeOperations == 0 else { return }
        let waiters = migrationDrainWaiters
        migrationDrainWaiters.removeAll(keepingCapacity: true)
        waiters.forEach { $0.resume() }
    }

    private func waitForOperationsToDrain() async {
        guard activeOperations > 0 else { return }
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            migrationDrainWaiters.append(continuation)
        }
    }

    private func reserveMutation(for key: String) -> UInt64 {
        let ticket = nextMutationTicket[key, default: 0] &+ 1
        nextMutationTicket[key] = ticket
        if nextTicketToPublish[key] == nil {
            nextTicketToPublish[key] = 1
        }
        return ticket
    }

    private func waitForMutationTurn(key: String, ticket: UInt64) async {
        guard nextTicketToPublish[key, default: 1] != ticket else { return }
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            var waiters = mutationTurnWaiters[key, default: [:]]
            waiters[ticket, default: []].append(continuation)
            mutationTurnWaiters[key] = waiters
        }
    }

    private func finishMutationTurn(key: String, ticket: UInt64) {
        guard nextTicketToPublish[key, default: 1] == ticket else { return }
        let next = ticket &+ 1
        nextTicketToPublish[key] = next
        let waiters = mutationTurnWaiters[key]?[next] ?? []
        mutationTurnWaiters[key]?[next] = nil
        if mutationTurnWaiters[key]?.isEmpty == true {
            mutationTurnWaiters[key] = nil
        }
        waiters.forEach { $0.resume() }
    }

    private func acquireMigrationSlot() async {
        while migrationInFlight || migrationRequested {
            await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
                migrationSlotWaiters.append(continuation)
            }
        }
        migrationRequested = true
    }

    private func finishMigration() {
        migrationInFlight = false
        migrationRequested = false
        let waiters = migrationWaiters
        migrationWaiters.removeAll(keepingCapacity: true)
        waiters.forEach { $0.resume() }
        let slotWaiters = migrationSlotWaiters
        migrationSlotWaiters.removeAll(keepingCapacity: true)
        slotWaiters.forEach { $0.resume() }
    }

    private func notify(key: String, value: Data?) {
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
