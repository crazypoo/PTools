// English: Real App Attest and DeviceCheck capability adapter; no fake success is returned.
// Español: Adaptador real de App Attest y DeviceCheck; nunca devuelve un éxito falso.
// 中文：真实的 App Attest 与 DeviceCheck 能力适配器，不伪造成功结果。

import Foundation
#if canImport(DeviceCheck)
import DeviceCheck
#endif

// System integrity APIs do not expose cancellation. The gate makes the
// Swift async bridge cancellable and ignores a late system callback after the
// caller has moved on or reset the current key epoch.
private final class PTAppIntegrityContinuationGate<Value: Sendable>: @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<Value, Error>?
    private var didFinish = false
    private var wasCancelled = false

    func install(_ continuation: CheckedContinuation<Value, Error>) {
        let cancelImmediately = withLock {
            if didFinish || wasCancelled { return true }
            self.continuation = continuation
            return false
        }
        if cancelImmediately {
            continuation.resume(throwing: CancellationError())
        }
    }

    func finishSuccess(_ value: Value) {
        let continuation = takeContinuation()
        continuation?.resume(returning: value)
    }

    func finishFailure(_ error: Error) {
        let continuation = takeContinuation()
        continuation?.resume(throwing: error)
    }

    func cancel() {
        let continuation = withLock { () -> CheckedContinuation<Value, Error>? in
            wasCancelled = true
            guard !didFinish else { return nil }
            didFinish = true
            let continuation = self.continuation
            self.continuation = nil
            return continuation
        }
        continuation?.resume(throwing: CancellationError())
    }

    private func takeContinuation() -> CheckedContinuation<Value, Error>? {
        withLock {
            guard !didFinish, !wasCancelled else { return nil }
            didFinish = true
            let continuation = self.continuation
            self.continuation = nil
            return continuation
        }
    }

    private func withLock<T>(_ operation: () -> T) -> T {
        lock.lock()
        defer { lock.unlock() }
        return operation()
    }
}

public enum PTAppIntegrityCapability: Sendable, Equatable {
    case unsupported
    case appAttest
    case deviceCheck
}

public enum PTAppIntegrityError: Error, Sendable, Equatable {
    case unsupported
    case unavailable
    case failed(String)
    case invalidChallenge
    case challengeReplayed
    case keyUnavailable
}

public struct PTAppAttestKey: Sendable, Equatable, Codable {
    public let keyID: String
    public let createdAt: Date
    public let environment: String

    public init(keyID: String, createdAt: Date = .now, environment: String = "production") {
        self.keyID = keyID
        self.createdAt = createdAt
        self.environment = environment
    }
}

public struct PTAttestationRequest: Sendable, Equatable, Codable {
    public let keyID: String
    public let clientDataHash: Data

    public init(keyID: String, clientDataHash: Data) {
        self.keyID = keyID
        self.clientDataHash = clientDataHash
    }
}

public struct PTAttestationResult: Sendable, Equatable, Codable {
    public let key: PTAppAttestKey
    public let attestation: Data

    public init(key: PTAppAttestKey, attestation: Data) {
        self.key = key
        self.attestation = attestation
    }
}

public struct PTAssertionRequest: Sendable, Equatable, Codable {
    public let keyID: String
    public let clientDataHash: Data
    public let challenge: PTAppIntegrityChallenge

    public init(keyID: String,
                clientDataHash: Data,
                challenge: PTAppIntegrityChallenge) {
        self.keyID = keyID
        self.clientDataHash = clientDataHash
        self.challenge = challenge
    }
}

public struct PTAssertionResult: Sendable, Equatable, Codable {
    public let keyID: String
    public let challenge: PTAppIntegrityChallenge
    public let assertion: Data

    public init(keyID: String,
                challenge: PTAppIntegrityChallenge,
                assertion: Data) {
        self.keyID = keyID
        self.challenge = challenge
        self.assertion = assertion
    }
}

public struct PTDeviceCheckToken: Sendable, Equatable, Codable {
    public let token: Data
    public let createdAt: Date

    public init(token: Data, createdAt: Date = .now) {
        self.token = token
        self.createdAt = createdAt
    }
}

public struct PTIntegrityErrorContext: Sendable, Equatable, Codable {
    public let operation: String
    public let keyID: String?
    public let challengeID: String?
    public let message: String

    public init(operation: String,
                keyID: String? = nil,
                challengeID: String? = nil,
                message: String) {
        self.operation = operation
        self.keyID = keyID
        self.challengeID = challengeID
        self.message = message
    }
}

public struct PTAppIntegrityChallenge: Codable, Sendable, Equatable {
    public let identifier: String
    public let nonce: Data
    public let expiresAt: Date

    public init(identifier: String = UUID().uuidString,
                nonce: Data,
                expiresAt: Date) {
        self.identifier = identifier
        self.nonce = nonce
        self.expiresAt = expiresAt
    }

    public func isValid(at date: Date = .now) -> Bool { date < expiresAt && !nonce.isEmpty }
}

public struct PTAppIntegrityPayload: Codable, Sendable, Equatable {
    public let keyID: String
    public let challenge: PTAppIntegrityChallenge
    public let artifact: Data

    public init(keyID: String, challenge: PTAppIntegrityChallenge, artifact: Data) {
        self.keyID = keyID
        self.challenge = challenge
        self.artifact = artifact
    }
}

public protocol PTAppIntegrityKeyStore: Sendable {
    func keyID() async throws -> String?
    func save(keyID: String) async throws
    func removeKey() async throws
    /// Remove only the pointer owned by the caller's key epoch. Implementors
    /// with synchronous storage should override this atomically; the default
    /// preserves source compatibility for older stores.
    func removeKey(ifEquals keyID: String?) async throws
}

public extension PTAppIntegrityKeyStore {
    func removeKey(ifEquals keyID: String?) async throws {
        guard try await self.keyID() == keyID else { return }
        try await removeKey()
    }
}

// English: Store only the non-secret App Attest key identifier in UserDefaults; the key stays in the system service.
// Español: Guarda solo el identificador no secreto de App Attest en UserDefaults; la clave permanece en el servicio del sistema.
// 中文：只把非敏感的 App Attest key ID 存入 UserDefaults，真正的密钥仍由系统服务保管。
public actor PTUserDefaultsAppIntegrityKeyStore: PTAppIntegrityKeyStore {
    private let storageKey: String

    public init(storageKey: String = "PTools.AppIntegrity.keyID") {
        self.storageKey = storageKey
    }

    public func keyID() async throws -> String? {
        UserDefaults.standard.string(forKey: storageKey)
    }

    public func save(keyID: String) async throws {
        UserDefaults.standard.set(keyID, forKey: storageKey)
    }

    public func removeKey() async throws {
        UserDefaults.standard.removeObject(forKey: storageKey)
    }

    public func removeKey(ifEquals keyID: String?) async throws {
        guard UserDefaults.standard.string(forKey: storageKey) == keyID else { return }
        UserDefaults.standard.removeObject(forKey: storageKey)
    }
}

public actor PTAppIntegrityChallengeLedger {
    private struct ConsumedChallenge: Sendable {
        let consumedAt: Date
        let expiresAt: Date
    }

    private var consumedIdentifiers: [String: ConsumedChallenge] = [:]
    private let maximumEntries: Int
    private let retention: TimeInterval

    public init(maximumEntries: Int = 1_024,
                retention: TimeInterval = 24 * 60 * 60) {
        self.maximumEntries = max(1, maximumEntries)
        self.retention = max(1, retention.isFinite ? retention : 24 * 60 * 60)
    }

    public func consume(_ challenge: PTAppIntegrityChallenge,
                        now: Date = .now) throws {
        guard challenge.isValid(at: now) else { throw PTAppIntegrityError.invalidChallenge }
        consumedIdentifiers = consumedIdentifiers.filter {
            let retentionDeadline = $0.value.consumedAt.addingTimeInterval(retention)
            return now < retentionDeadline || now < $0.value.expiresAt
        }
        guard consumedIdentifiers[challenge.identifier] == nil else {
            throw PTAppIntegrityError.challengeReplayed
        }
        guard consumedIdentifiers.count < maximumEntries else {
            throw PTAppIntegrityError.failed("challenge ledger capacity reached")
        }
        consumedIdentifiers[challenge.identifier] = ConsumedChallenge(consumedAt: now,
                                                                      expiresAt: challenge.expiresAt)
    }

    public func reset() {
        consumedIdentifiers.removeAll(keepingCapacity: true)
    }

    public func retainedChallengeCount() -> Int {
        consumedIdentifiers.count
    }
}

public protocol PTAppIntegrityChallengeProvider: Sendable {
    func challenge() async throws -> PTAppIntegrityChallenge
}

public protocol PTAppIntegrityUploader: Sendable {
    func upload(_ payload: PTAppIntegrityPayload) async throws
}

public struct PTNetworkIntegrityAdapter: PTAppIntegrityUploader {
    public let endpoint: URL
    public let session: URLSession

    public init(endpoint: URL, session: URLSession = .shared) {
        self.endpoint = endpoint
        self.session = session
    }

    public func upload(_ payload: PTAppIntegrityPayload) async throws {
        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.httpBody = try JSONEncoder().encode(payload)
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let (_, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw PTAppIntegrityError.failed("Integrity upload failed")
        }
    }
}

public actor PTAppIntegrityService {
    private let keyStore: any PTAppIntegrityKeyStore
    private let challengeLedger: PTAppIntegrityChallengeLedger
    private var keyGenerationTask: Task<String, Error>?
    private var keyGenerationID: UUID?
    private var keyGenerationEpoch: UInt64 = 0
    #if canImport(DeviceCheck)
    private let appAttest = DCAppAttestService.shared
    private let deviceCheck = DCDevice.current
    #endif

    public init(keyStore: any PTAppIntegrityKeyStore = PTUserDefaultsAppIntegrityKeyStore(),
                challengeLedger: PTAppIntegrityChallengeLedger = .init()) {
        self.keyStore = keyStore
        self.challengeLedger = challengeLedger
    }

    public nonisolated var capability: PTAppIntegrityCapability {
        #if canImport(DeviceCheck)
        if DCAppAttestService.shared.isSupported { return .appAttest }
        if DCDevice.current.isSupported { return .deviceCheck }
        #endif
        return .unsupported
    }

    public func currentKey() async throws -> PTAppAttestKey? {
        guard let keyID = try await keyStore.keyID() else { return nil }
        return PTAppAttestKey(keyID: keyID)
    }

    public func resetKey() async throws {
        let previousKeyID = try await keyStore.keyID()
        keyGenerationEpoch &+= 1
        keyGenerationTask?.cancel()
        keyGenerationTask = nil
        keyGenerationID = nil
        try await keyStore.removeKey(ifEquals: previousKeyID)
        await challengeLedger.reset()
    }

    #if canImport(DeviceCheck)
    public func generateKey() async throws -> String {
        if let keyGenerationTask {
            return try await keyGenerationTask.value
        }
        let operationID = UUID()
        let epoch = keyGenerationEpoch
        let task = Task { [weak self] in
            guard let self else { throw PTAppIntegrityError.unavailable }
            return try await self.generateAndPersistKey(epoch: epoch)
        }
        keyGenerationID = operationID
        keyGenerationTask = task
        defer {
            if keyGenerationID == operationID {
                keyGenerationID = nil
                keyGenerationTask = nil
            }
        }
        return try await task.value
    }

    private func generateAndPersistKey(epoch: UInt64) async throws -> String {
        guard appAttest.isSupported else { throw PTAppIntegrityError.unsupported }
        let keyID: String = try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<String, Error>) in
            appAttest.generateKey { keyID, error in
                if let error { continuation.resume(throwing: PTAppIntegrityError.failed(error.localizedDescription)) }
                else if let keyID { continuation.resume(returning: keyID) }
                else { continuation.resume(throwing: PTAppIntegrityError.unavailable) }
            }
        }
        guard epoch == keyGenerationEpoch else { throw PTAppIntegrityError.unavailable }
        // A generated key is not usable until its durable pointer is saved.
        // Do not return a success that cannot be recovered after relaunch.
        try await keyStore.save(keyID: keyID)
        guard epoch == keyGenerationEpoch else {
            // Reset may have raced the durable save. Remove only the key this
            // generation wrote; never delete a newer generation's pointer.
            try? await keyStore.removeKey(ifEquals: keyID)
            throw PTAppIntegrityError.unavailable
        }
        return keyID
    }

    #endif

    public func storedKeyID() async throws -> String? {
        try await keyStore.keyID()
    }

    #if canImport(DeviceCheck)

    public func rotateKey() async throws -> String {
        // Keep the old pointer until the replacement has been generated and
        // durably saved. A failed rotation therefore does not strand the app.
        return try await generateKey()
    }

    public func attest(keyID: String, clientDataHash: Data) async throws -> Data {
        guard appAttest.isSupported else { throw PTAppIntegrityError.unsupported }
        let epoch = keyGenerationEpoch
        let gate = PTAppIntegrityContinuationGate<Data>()
        let attestation = try await withTaskCancellationHandler(operation: {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Data, Error>) in
                gate.install(continuation)
                guard !Task.isCancelled else {
                    gate.cancel()
                    return
                }
                appAttest.attestKey(keyID, clientDataHash: clientDataHash) { attestation, error in
                    if let error { gate.finishFailure(PTAppIntegrityError.failed(error.localizedDescription)) }
                    else if let attestation { gate.finishSuccess(attestation) }
                    else { gate.finishFailure(PTAppIntegrityError.unavailable) }
                }
            }
        }, onCancel: {
            gate.cancel()
        })
        guard epoch == keyGenerationEpoch else { throw PTAppIntegrityError.unavailable }
        return attestation
    }

    public func assertion(keyID: String, clientDataHash: Data) async throws -> Data {
        guard appAttest.isSupported else { throw PTAppIntegrityError.unsupported }
        let epoch = keyGenerationEpoch
        let gate = PTAppIntegrityContinuationGate<Data>()
        let assertion = try await withTaskCancellationHandler(operation: {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Data, Error>) in
                gate.install(continuation)
                guard !Task.isCancelled else {
                    gate.cancel()
                    return
                }
                appAttest.generateAssertion(keyID, clientDataHash: clientDataHash) { assertion, error in
                    if let error { gate.finishFailure(PTAppIntegrityError.failed(error.localizedDescription)) }
                    else if let assertion { gate.finishSuccess(assertion) }
                    else { gate.finishFailure(PTAppIntegrityError.unavailable) }
                }
            }
        }, onCancel: {
            gate.cancel()
        })
        guard epoch == keyGenerationEpoch else { throw PTAppIntegrityError.unavailable }
        return assertion
    }

    public func deviceCheckToken() async throws -> Data {
        guard deviceCheck.isSupported else { throw PTAppIntegrityError.unsupported }
        let epoch = keyGenerationEpoch
        let gate = PTAppIntegrityContinuationGate<Data>()
        let token = try await withTaskCancellationHandler(operation: {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Data, Error>) in
                gate.install(continuation)
                guard !Task.isCancelled else {
                    gate.cancel()
                    return
                }
                deviceCheck.generateToken { token, error in
                    if let error { gate.finishFailure(PTAppIntegrityError.failed(error.localizedDescription)) }
                    else if let token { gate.finishSuccess(token) }
                    else { gate.finishFailure(PTAppIntegrityError.unavailable) }
                }
            }
        }, onCancel: {
            gate.cancel()
        })
        guard epoch == keyGenerationEpoch else { throw PTAppIntegrityError.unavailable }
        return token
    }
    #endif

    public func assert(challenge: PTAppIntegrityChallenge,
                       artifact: Data,
                       keyID: String? = nil) async throws -> PTAppIntegrityPayload {
        let epoch = keyGenerationEpoch
        let resolvedKeyID: String?
        if let keyID {
            resolvedKeyID = keyID
        } else {
            resolvedKeyID = try await keyStore.keyID()
        }
        guard let keyID = resolvedKeyID else {
            throw PTAppIntegrityError.keyUnavailable
        }
        guard epoch == keyGenerationEpoch,
              try await keyStore.keyID() == keyID else {
            throw PTAppIntegrityError.unavailable
        }
        // Resolve the key before consuming the nonce. A transient key-store
        // failure must be retryable and must not burn a valid challenge.
        try await challengeLedger.consume(challenge)
        guard epoch == keyGenerationEpoch,
              try await keyStore.keyID() == keyID else {
            throw PTAppIntegrityError.unavailable
        }
        return PTAppIntegrityPayload(keyID: keyID, challenge: challenge, artifact: artifact)
    }
}
