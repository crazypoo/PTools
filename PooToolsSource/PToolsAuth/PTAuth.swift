// English: Actor-based authentication service with single-flight token refresh.
// Español: Servicio de autenticación basado en actor con refresh de token single-flight.
// 中文：基于 actor 的认证服务，确保令牌刷新 single-flight。

import Foundation
import CryptoKit
#if canImport(AuthenticationServices)
import AuthenticationServices
#endif
#if SWIFT_PACKAGE
import PToolsAuthCore
import PToolsStorage
import PToolsStorageCore
#endif

public actor PTKeychainAuthCredentialStore: PTAuthCredentialStore {
    private let storage: PTKeychainStorage
    private let key: String

    public init(service: String = "PooTools.Auth", key: String = "token") {
        storage = PTKeychainStorage(service: service)
        self.key = key
    }

    public func loadToken() async throws -> PTAuthToken? {
        guard let data = try await storage.data(for: key) else { return nil }
        if let envelope = try? JSONDecoder().decode(PTAuthCredentialEnvelope.self, from: data) {
            return envelope.token
        }
        return try JSONDecoder().decode(PTAuthToken.self, from: data)
    }

    public func saveToken(_ token: PTAuthToken) async throws {
        try await saveCredentialEnvelope(PTAuthCredentialEnvelope(token: token))
    }

    public func removeToken() async throws { try await storage.removeValue(for: key) }

    public func loadCredentialEnvelope() async throws -> PTAuthCredentialEnvelope? {
        guard let data = try await storage.data(for: key) else { return nil }
        if let envelope = try? JSONDecoder().decode(PTAuthCredentialEnvelope.self, from: data) {
            return envelope
        }
        let token = try JSONDecoder().decode(PTAuthToken.self, from: data)
        return PTAuthCredentialEnvelope(token: token)
    }

    public func saveCredentialEnvelope(_ envelope: PTAuthCredentialEnvelope) async throws {
        try await storage.set(JSONEncoder().encode(envelope), for: key)
    }
}

public actor PTAuthRefreshCoordinator {
    private var inFlight: (token: PTAuthToken, id: UUID, task: Task<PTAuthToken, Error>)?
    private var ownerGeneration: UInt64 = 0

    public init() {}

    public func begin(generation: UInt64) {
        ownerGeneration = generation
    }

    public func refresh(token: PTAuthToken, using provider: any PTAuthRemoteProvider) async throws -> PTAuthToken {
        if let inFlight, inFlight.token == token { return try await inFlight.task.value }
        inFlight?.task.cancel()
        let id = UUID()
        let task = Task { try await provider.refresh(token: token) }
        inFlight = (token: token, id: id, task: task)
        defer {
            if self.inFlight?.id == id { self.inFlight = nil }
        }
        return try await task.value
    }

    public func cancel(expectedGeneration: UInt64) {
        guard ownerGeneration == expectedGeneration else { return }
        let task = inFlight?.task
        inFlight = nil
        task?.cancel()
    }
}

// English: Serialize durable credential reads and writes independently from
// the session actor so a slow keychain implementation cannot reorder a stale
// sign-in, refresh, or sign-out write.
// Español: Serializa las lecturas y escrituras duraderas de credenciales fuera
// del actor de sesión para que un Keychain lento no reordene escrituras obsoletas.
// 中文：在会话 actor 之外串行化凭据持久化读写，避免慢速 Keychain 让旧登录、刷新或登出写入乱序。
private actor PTAuthCredentialStoreCoordinator {
    private let store: any PTAuthCredentialStore
    private var nextTicket: UInt64 = 0
    private var nextTicketToRun: UInt64 = 1
    private var waiters: [UInt64: [UUID: CheckedContinuation<Void, Error>]] = [:]
    private var skippedTickets: Set<UInt64> = []
    private var epoch: UInt64 = 0

    init(store: any PTAuthCredentialStore) {
        self.store = store
    }

    func advanceEpoch(_ value: UInt64) {
        if value > epoch { epoch = value }
    }

    func loadCredentialEnvelope() async throws -> PTAuthCredentialEnvelope? {
        let ticket = reserve()
        try await waitForTurn(ticket)
        defer { finish(ticket) }
        try Task.checkCancellation()
        return try await store.loadCredentialEnvelope()
    }

    func saveCredentialEnvelope(_ envelope: PTAuthCredentialEnvelope,
                                epoch expectedEpoch: UInt64) async throws {
        let ticket = reserve()
        try await waitForTurn(ticket)
        defer { finish(ticket) }
        try Task.checkCancellation()
        guard epoch == expectedEpoch else { throw PTAuthError.sessionChanged }
        try await store.saveCredentialEnvelope(envelope)
        // A newer auth operation may have fenced this write while the backend
        // was suspended.  The following queued operation owns the final state;
        // never publish this stale envelope back into the session actor.
        guard epoch == expectedEpoch else { throw PTAuthError.sessionChanged }
    }

    func removeToken(epoch expectedEpoch: UInt64) async throws {
        let ticket = reserve()
        try await waitForTurn(ticket)
        defer { finish(ticket) }
        try Task.checkCancellation()
        guard epoch == expectedEpoch else { throw PTAuthError.sessionChanged }
        try await store.removeToken()
        guard epoch == expectedEpoch else { throw PTAuthError.sessionChanged }
    }

    private func reserve() -> UInt64 {
        nextTicket &+= 1
        return nextTicket
    }

    private func waitForTurn(_ ticket: UInt64) async throws {
        guard ticket == nextTicketToRun else {
            let waiterID = UUID()
            try await withTaskCancellationHandler(operation: {
                try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                    if Task.isCancelled {
                        continuation.resume(throwing: CancellationError())
                        return
                    }
                    waiters[ticket, default: [:]][waiterID] = continuation
                }
            }, onCancel: {
                Task { await self.cancelWaiter(ticket: ticket, id: waiterID) }
            })
            return try Task.checkCancellation()
        }
    }

    private func cancelWaiter(ticket: UInt64, id: UUID) {
        guard let continuation = waiters[ticket]?.removeValue(forKey: id) else { return }
        if waiters[ticket]?.isEmpty == true { waiters[ticket] = nil }
        continuation.resume(throwing: CancellationError())
        skippedTickets.insert(ticket)
        if ticket == nextTicketToRun { advanceIfPossible() }
    }

    private func finish(_ ticket: UInt64) {
        guard ticket == nextTicketToRun else {
            skippedTickets.insert(ticket)
            return
        }
        advanceIfPossible()
    }

    private func advanceIfPossible() {
        guard nextTicketToRun <= nextTicket else { return }
        repeat {
            nextTicketToRun &+= 1
        } while skippedTickets.remove(nextTicketToRun) != nil

        let continuations = waiters.removeValue(forKey: nextTicketToRun).map { Array($0.values) } ?? []
        continuations.forEach { $0.resume() }
    }
}

public actor PTAuthService {
    private let credentialStore: PTAuthCredentialStoreCoordinator
    private let remoteProvider: (any PTAuthRemoteProvider)?
    private let refreshCoordinator = PTAuthRefreshCoordinator()
    private var session: PTAuthSession?
    private var currentState: PTAuthState = .unknown
    private var stateContinuations: [UUID: AsyncStream<PTAuthState>.Continuation] = [:]
    private var sessionGeneration: UInt64 = 0
    private var refreshOperation: (session: PTAuthSession, id: UUID, task: Task<PTAuthSession, Error>)?

    public init(credentialStore: any PTAuthCredentialStore = PTKeychainAuthCredentialStore(),
                remoteProvider: (any PTAuthRemoteProvider)? = nil) {
        self.credentialStore = PTAuthCredentialStoreCoordinator(store: credentialStore)
        self.remoteProvider = remoteProvider
    }

    public func restore(userID: String) async throws -> PTAuthState {
        guard !userID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw PTAuthError.sessionChanged
        }
        let generation = beginSessionOperation()
        // Publish the new operation before the first suspension. A previous
        // restore/sign-in must never be able to publish its old state after a
        // newer operation has taken ownership of the session.
        transition(.anonymous)
        await refreshCoordinator.begin(generation: generation)
        await credentialStore.advanceEpoch(generation)
        guard generation == sessionGeneration else { throw PTAuthError.sessionChanged }
        await refreshCoordinator.cancel(expectedGeneration: generation)
        guard generation == sessionGeneration else { throw PTAuthError.sessionChanged }
        guard let envelope = try await credentialStore.loadCredentialEnvelope() else {
            guard generation == sessionGeneration else { throw PTAuthError.sessionChanged }
            session = nil
            transition(.signedOut)
            return .signedOut
        }
        // Legacy unscoped envelopes cannot be safely assigned to an arbitrary
        // account. They must be re-authenticated and replaced by signIn(),
        // rather than becoming a token for whichever user restores first.
        guard envelope.userID == userID else {
            if generation == sessionGeneration {
                session = nil
                transition(.signedOut)
            }
            throw PTAuthError.sessionChanged
        }
        guard generation == sessionGeneration else { throw PTAuthError.sessionChanged }
        let restored = PTAuthSession(userID: userID, token: envelope.token)
        session = restored
        let restoredState: PTAuthState = envelope.token.isExpired ? .expired(restored) : .authenticated(restored)
        transition(restoredState)
        return restoredState
    }

    public func signIn(_ session: PTAuthSession) async throws {
        let generation = beginSessionOperation()
        transition(.authenticating)
        await refreshCoordinator.begin(generation: generation)
        await credentialStore.advanceEpoch(generation)
        guard generation == sessionGeneration else { throw PTAuthError.sessionChanged }
        await refreshCoordinator.cancel(expectedGeneration: generation)
        guard generation == sessionGeneration else { throw PTAuthError.sessionChanged }
        try await commitSignIn(session, generation: generation)
    }

    public func signOut() async throws {
        let generation = beginSessionOperation()
        transition(.signedOut)
        await refreshCoordinator.begin(generation: generation)
        await credentialStore.advanceEpoch(generation)
        guard generation == sessionGeneration else { throw PTAuthError.sessionChanged }
        await refreshCoordinator.cancel(expectedGeneration: generation)
        guard generation == sessionGeneration else { throw PTAuthError.sessionChanged }
        try await credentialStore.removeToken(epoch: generation)
        guard generation == sessionGeneration else { throw PTAuthError.sessionChanged }
    }

    public func state() -> PTAuthState { currentState }

    public func stateStream() -> AsyncStream<PTAuthState> {
        let id = UUID()
        return AsyncStream(bufferingPolicy: .bufferingNewest(1)) { continuation in
            stateContinuations[id] = continuation
            continuation.yield(currentState)
            continuation.onTermination = { @Sendable [weak self] _ in
                Task { await self?.removeStateContinuation(id) }
            }
        }
    }

    public func authenticate(using provider: any PTAuthProvider,
                             request: PTAuthAuthorizationRequest) async throws -> PTAuthSession {
        let generation = beginSessionOperation()
        transition(.authenticating)
        await refreshCoordinator.begin(generation: generation)
        await credentialStore.advanceEpoch(generation)
        guard generation == sessionGeneration else { throw PTAuthError.sessionChanged }
        await refreshCoordinator.cancel(expectedGeneration: generation)
        guard generation == sessionGeneration else { throw PTAuthError.sessionChanged }
        do {
            let authenticated = try await provider.authenticate(using: request)
            guard generation == sessionGeneration else { throw PTAuthError.sessionChanged }
            try await commitSignIn(authenticated, generation: generation)
            return authenticated
        } catch is CancellationError {
            if generation == sessionGeneration { transition(.signedOut) }
            throw PTAuthError.cancelled
        } catch {
            if generation == sessionGeneration { transition(.signedOut) }
            throw error
        }
    }

    public func validToken() async throws -> PTAuthToken {
        guard let session else { throw PTAuthError.missingToken }
        guard session.token.isExpired else {
            if currentState != .authenticated(session) { transition(.authenticated(session)) }
            return session.token
        }
        let generation = sessionGeneration
        transition(.expired(session))
        guard let remoteProvider else { throw PTAuthError.refreshUnavailable }
        transition(.refreshing(session))
        let operationID = UUID()
        let task: Task<PTAuthSession, Error>
        if let refreshOperation, refreshOperation.session == session {
            task = refreshOperation.task
        } else {
            refreshOperation?.task.cancel()
            task = Task { [weak self] in
                guard let self else { throw PTAuthError.sessionChanged }
                return try await self.performRefresh(session: session,
                                                     generation: generation,
                                                     operationID: operationID,
                                                     provider: remoteProvider)
            }
            refreshOperation = (session: session, id: operationID, task: task)
        }
        do {
            return try await task.value.token
        } catch is CancellationError {
            if generation == sessionGeneration { transition(.expired(session)) }
            throw PTAuthError.cancelled
        } catch let error as PTAuthError {
            if generation == sessionGeneration, currentState != .expired(session) {
                transition(.expired(session))
            }
            throw error
        } catch {
            if generation == sessionGeneration {
                transition(.expired(session))
            }
            throw PTAuthError.refreshFailed(String(describing: error))
        }
    }

    private func performRefresh(session: PTAuthSession,
                                generation: UInt64,
                                operationID: UUID,
                                provider: any PTAuthRemoteProvider) async throws -> PTAuthSession {
        defer {
            if refreshOperation?.id == operationID { refreshOperation = nil }
        }
        guard generation == sessionGeneration, self.session == session else {
            throw PTAuthError.sessionChanged
        }
        let token = try await refreshCoordinator.refresh(token: session.token, using: provider)
        guard generation == sessionGeneration, self.session == session else {
            throw PTAuthError.sessionChanged
        }
        let updated = PTAuthSession(userID: session.userID, token: token)
        // The credential write is part of the single-flight operation. Waiters
        // receive the committed session instead of each racing to persist it.
        try await credentialStore.saveCredentialEnvelope(
            PTAuthCredentialEnvelope(userID: session.userID,
                                     revision: UInt64(generation),
                                     token: token),
            epoch: generation)
        guard generation == sessionGeneration, self.session == session else {
            throw PTAuthError.sessionChanged
        }
        self.session = updated
        transition(.authenticated(updated))
        return updated
    }

    private func commitSignIn(_ newSession: PTAuthSession,
                              generation: UInt64) async throws {
        try await credentialStore.saveCredentialEnvelope(
            PTAuthCredentialEnvelope(userID: newSession.userID,
                                     revision: generation,
                                     token: newSession.token),
            epoch: generation)
        guard generation == sessionGeneration else { throw PTAuthError.sessionChanged }
        session = newSession
        transition(.authenticated(newSession))
    }

    private func transition(_ state: PTAuthState) {
        guard currentState != state else { return }
        currentState = state
        stateContinuations.values.forEach { $0.yield(state) }
    }

    private func removeStateContinuation(_ id: UUID) {
        stateContinuations[id] = nil
    }

    private func beginSessionOperation() -> UInt64 {
        if sessionGeneration < UInt64.max { sessionGeneration += 1 }
        refreshOperation?.task.cancel()
        refreshOperation = nil
        // Fence the previous credential immediately. No caller can read the
        // old token while the replacement operation is awaiting storage or a
        // provider response.
        session = nil
        return sessionGeneration
    }
}

extension PTAuthService: PTNetworkCredentialProvider {
    public func currentToken() async throws -> PTAuthToken? {
        guard session != nil else { return nil }
        switch currentState {
        case .authenticated, .expired, .refreshing, .signedIn:
            return session?.token
        case .unknown, .anonymous, .authenticating, .signedOut:
            return nil
        }
    }

    public func refreshToken() async throws -> PTAuthToken {
        try await validToken()
    }

    public func authorizationDidExpire() async {
        if let session {
            transition(.expired(session))
        } else {
            transition(.signedOut)
        }
    }

    public func sessionIdentity() async throws -> String? {
        guard let session else { return nil }
        return "\(session.userID)#\(sessionGeneration)"
    }

    public func credentialSnapshot() async throws -> PTNetworkCredentialSnapshot {
        guard let session else {
            return PTNetworkCredentialSnapshot(token: nil,
                                               sessionIdentity: nil,
                                               epoch: sessionGeneration)
        }
        switch currentState {
        case .authenticated, .expired, .refreshing, .signedIn:
            return PTNetworkCredentialSnapshot(token: session.token,
                                               sessionIdentity: "\(session.userID)#\(sessionGeneration)",
                                               epoch: sessionGeneration)
        case .unknown, .anonymous, .authenticating, .signedOut:
            return PTNetworkCredentialSnapshot(token: nil,
                                               sessionIdentity: nil,
                                               epoch: sessionGeneration)
        }
    }
}

// English: URLSession adapter keeps authorization transport typed and independent from the network module.
// Español: El adaptador URLSession mantiene el transporte de autorización tipado e independiente del módulo de red.
// 中文：URLSession 适配器让认证传输保持类型化，并与 Network 模块解耦。
public struct PTURLSessionAuthNetworkAdapter: PTAuthNetworkAdapter {
    public let session: URLSession

    public init(session: URLSession = .shared) {
        self.session = session
    }

    public func send(_ request: PTAuthNetworkRequest) async throws -> PTAuthNetworkResponse {
        var urlRequest = URLRequest(url: request.url)
        urlRequest.httpMethod = request.method
        urlRequest.httpBody = request.body
        request.headers.forEach { urlRequest.setValue($0.value, forHTTPHeaderField: $0.key) }
        let (data, response) = try await session.data(for: urlRequest)
        let http = response as? HTTPURLResponse
        return PTAuthNetworkResponse(statusCode: http?.statusCode ?? 0,
                                     headers: (http?.allHeaderFields ?? [:]).reduce(into: [String: String]()) { result, item in
                                         result[String(describing: item.key)] = String(describing: item.value)
                                     },
                                     body: data)
    }
}

// English: Single-flight 401 replay prevents a burst of requests from refreshing the same token repeatedly.
// Español: El replay single-flight de 401 evita refrescar el mismo token muchas veces en una ráfaga.
// 中文：401 single-flight 重放避免并发请求重复刷新同一个令牌。
public actor PTAuthUnauthorizedReplayCoordinator {
    private let policy: PTAuthRetryPolicy
    private var refreshTask: (token: PTAuthToken?, sessionIdentity: String?, id: UUID, task: Task<PTAuthToken, Error>)?

    public init(policy: PTAuthRetryPolicy = .init()) {
        self.policy = policy
    }

    /// Source-compatible overload for callers that only have a token. New
    /// callers should use the identity-aware overload below so an account
    /// switch during refresh cannot replay the old request into the new one.
    public func send(_ request: PTAuthNetworkRequest,
                     token: PTAuthToken?,
                     adapter: any PTAuthNetworkAdapter,
                     refresh: @escaping @Sendable () async throws -> PTAuthToken) async throws -> PTAuthNetworkResponse {
        try await send(request,
                       token: token,
                       currentSessionIdentity: { token?.accessToken },
                       adapter: adapter,
                       refresh: refresh)
    }

    /// Identity-aware 401 replay. The identity closure is sampled before the
    /// first request, before refresh, and before replay. A token match alone is
    /// insufficient because two accounts can legitimately issue equal-shaped
    /// token values or a provider can rotate credentials during the await.
    public func send(_ request: PTAuthNetworkRequest,
                     token: PTAuthToken?,
                     currentSessionIdentity: @escaping @Sendable () async throws -> String?,
                     adapter: any PTAuthNetworkAdapter,
                     refresh: @escaping @Sendable () async throws -> PTAuthToken) async throws -> PTAuthNetworkResponse {
        let initialIdentity = try await currentSessionIdentity()
        var response = try await adapter.send(Self.authorized(request, token: token))
        guard response.statusCode == 401,
              !request.isRefreshRequest,
              request.allowsUnauthorizedReplay,
              policy.maxUnauthorizedReplay > 0 else { return response }
        guard try await currentSessionIdentity() == initialIdentity else {
            throw PTAuthError.sessionChanged
        }
        let refreshed: PTAuthToken
        if let refreshTask,
           refreshTask.token == token,
           refreshTask.sessionIdentity == initialIdentity {
            refreshed = try await refreshTask.task.value
        } else {
            refreshTask?.task.cancel()
            let id = UUID()
            let task = Task { try await refresh() }
            refreshTask = (token: token, sessionIdentity: initialIdentity, id: id, task: task)
            defer {
                if self.refreshTask?.id == id { self.refreshTask = nil }
            }
            refreshed = try await task.value
        }
        guard try await currentSessionIdentity() == initialIdentity else {
            throw PTAuthError.sessionChanged
        }
        response = try await adapter.send(Self.authorized(request, token: refreshed))
        return response
    }

    private static func authorized(_ request: PTAuthNetworkRequest,
                                   token: PTAuthToken?) -> PTAuthNetworkRequest {
        guard let token else { return request }
        var headers = request.headers
        headers["Authorization"] = "\(token.tokenType) \(token.accessToken)"
        return PTAuthNetworkRequest(url: request.url,
                                    method: request.method,
                                    headers: Self.canonicalAuthorizationHeaders(headers, token: token),
                                    body: request.body,
                                    isRefreshRequest: request.isRefreshRequest,
                                    allowsUnauthorizedReplay: request.allowsUnauthorizedReplay)
    }

    private static func canonicalAuthorizationHeaders(_ headers: [String: String], token: PTAuthToken?) -> [String: String] {
        var result = headers.filter { $0.key.caseInsensitiveCompare("Authorization") != .orderedSame }
        if let token { result["Authorization"] = "\(token.tokenType) \(token.accessToken)" }
        return result
    }
}

// English: The authorization adapter is transport-neutral and replays one request at most once.
// Español: El adaptador de autorización es neutral al transporte y repite cada solicitud como máximo una vez.
// 中文：授权适配器与传输层解耦，并且每个请求最多只重放一次。
public actor PTNetworkAuthorizationAdapter {
    private let credentials: any PTNetworkCredentialProvider
    private let policy: PTAuthRetryPolicy
    private var refreshTask: (snapshot: PTNetworkCredentialSnapshot, id: UUID, task: Task<PTAuthToken, Error>)?

    public init(credentials: any PTNetworkCredentialProvider,
                policy: PTAuthRetryPolicy = .init()) {
        self.credentials = credentials
        self.policy = policy
    }

    public func send(_ request: PTAuthNetworkRequest,
                     using transport: any PTAuthNetworkAdapter) async throws -> PTAuthNetworkResponse {
        try await sendWithDecision(request, using: transport).response
    }

    public func sendWithDecision(_ request: PTAuthNetworkRequest,
                                 using transport: any PTAuthNetworkAdapter) async throws -> (response: PTAuthNetworkResponse, decision: PTNetworkAuthorizationDecision) {
        let initial = try await credentials.credentialSnapshot()
        let firstResponse = try await transport.send(Self.authorized(request, token: initial.token))
        // A successful response is still scoped to the credential snapshot
        // that authorized it. Do not hand an old account's response to a new
        // account when the transport was suspended during the request.
        guard try await credentials.credentialSnapshot() == initial else {
            throw PTAuthError.sessionChanged
        }
        guard firstResponse.statusCode == 401,
              !request.isRefreshRequest,
              request.allowsUnauthorizedReplay,
              policy.maxUnauthorizedReplay > 0 else {
            return (firstResponse, .authorized)
        }

        // A 401 may outlive an account switch. Never refresh or replay an
        // old account's request after the credential provider has changed.
        guard try await credentials.credentialSnapshot() == initial else {
            throw PTAuthError.sessionChanged
        }

        let refreshed: PTAuthToken
        do {
            refreshed = try await refresh(for: initial)
        } catch is CancellationError {
            throw CancellationError()
        } catch let error as PTAuthError where error == .sessionChanged {
            throw error
        } catch {
            if try await credentials.credentialSnapshot() == initial {
                await credentials.authorizationDidExpire()
            }
            throw error
        }
        let refreshedSnapshot = try await credentials.credentialSnapshot()
        guard refreshedSnapshot.token == refreshed,
              refreshedSnapshot.sessionIdentity == initial.sessionIdentity,
              refreshedSnapshot.epoch == initial.epoch else {
            throw PTAuthError.sessionChanged
        }
        let replayedResponse = try await transport.send(Self.authorized(request, token: refreshed))
        guard try await credentials.credentialSnapshot() == refreshedSnapshot else {
            throw PTAuthError.sessionChanged
        }
        guard replayedResponse.statusCode != 401 else {
            if try await credentials.credentialSnapshot() == refreshedSnapshot {
                await credentials.authorizationDidExpire()
            }
            return (replayedResponse, .expired)
        }
        return (replayedResponse, .replayed)
    }

    private func refresh(for snapshot: PTNetworkCredentialSnapshot) async throws -> PTAuthToken {
        if let refreshTask,
           refreshTask.snapshot == snapshot {
            return try await refreshTask.task.value
        }
        refreshTask?.task.cancel()
        let id = UUID()
        let task = Task { try await credentials.refreshToken() }
        refreshTask = (snapshot: snapshot, id: id, task: task)
        defer {
            if self.refreshTask?.id == id { self.refreshTask = nil }
        }
        return try await task.value
    }

    private static func authorized(_ request: PTAuthNetworkRequest,
                                   token: PTAuthToken?) -> PTAuthNetworkRequest {
        guard let token else { return request }
        var headers = request.headers.filter { $0.key.caseInsensitiveCompare("Authorization") != .orderedSame }
        headers["Authorization"] = "\(token.tokenType) \(token.accessToken)"
        return PTAuthNetworkRequest(url: request.url,
                                    method: request.method,
                                    headers: headers,
                                    body: request.body,
                                    isRefreshRequest: request.isRefreshRequest,
                                    allowsUnauthorizedReplay: request.allowsUnauthorizedReplay)
    }
}

public enum PTOAuthPKCE {
    public static func makeChallenge(state: String = UUID().uuidString) -> PTAuthPKCEChallenge {
        var generator = SystemRandomNumberGenerator()
        let bytes = (0..<32).map { _ in UInt8.random(in: 0...255, using: &generator) }
        let verifier = Data(bytes).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
        let digest = SHA256.hash(data: Data(verifier.utf8))
        let challenge = Data(digest).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
        return PTAuthPKCEChallenge(verifier: verifier, challenge: challenge, state: state)
    }

    public static func validate(callbackURL: URL,
                                expectedState: String,
                                expectedNonce: String? = nil,
                                expectedRedirectURL: URL? = nil) throws -> PTAuthCallback {
        guard let components = URLComponents(url: callbackURL, resolvingAgainstBaseURL: false),
              let queryItems = components.queryItems else { throw PTAuthError.invalidCallback }
        if let expectedRedirectURL {
            guard let expected = URLComponents(url: expectedRedirectURL, resolvingAgainstBaseURL: false),
                  Self.redirectBoundaryMatches(components, expected) else {
                throw PTAuthError.invalidCallback
            }
        }

        var values: [String: [String]] = [:]
        for item in queryItems {
            guard let value = item.value else {
                if ["code", "state", "nonce"].contains(item.name) { throw PTAuthError.invalidCallback }
                continue
            }
            values[item.name, default: []].append(value)
        }
        func sensitiveValue(_ key: String) throws -> String? {
            let matches = values[key] ?? []
            guard matches.count <= 1 else { throw PTAuthError.invalidCallback }
            return matches.first
        }
        guard let code = try sensitiveValue("code"), !code.isEmpty else { throw PTAuthError.invalidCallback }
        guard try sensitiveValue("state") == expectedState else { throw PTAuthError.stateMismatch }
        let nonce = try sensitiveValue("nonce")
        if let expectedNonce, nonce != expectedNonce { throw PTAuthError.nonceMismatch }
        return PTAuthCallback(code: code, state: expectedState, nonce: nonce)
    }

    private static func redirectBoundaryMatches(_ callback: URLComponents,
                                                _ expected: URLComponents) -> Bool {
        guard callback.user == nil, callback.password == nil, callback.fragment == nil,
              expected.user == nil, expected.password == nil, expected.fragment == nil,
              let callbackScheme = callback.scheme,
              let expectedScheme = expected.scheme,
              callbackScheme.caseInsensitiveCompare(expectedScheme) == .orderedSame,
              (callback.host ?? "").caseInsensitiveCompare(expected.host ?? "") == .orderedSame,
              callback.path == expected.path else { return false }
        func normalizedPort(_ value: URLComponents) -> Int? {
            if let port = value.port { return port }
            switch value.scheme?.lowercased() {
            case "http": return 80
            case "https": return 443
            default: return nil
            }
        }
        return normalizedPort(callback) == normalizedPort(expected)
    }
}

// English: Generate, validate, and exchange PKCE values without retaining tokens in URLs.
// Español: Genera, valida e intercambia valores PKCE sin retener tokens en las URL.
// 中文：生成、校验并交换 PKCE 值，不把令牌长期放进 URL。
public enum PTOAuthPKCEGenerator {
    public static func makeChallenge(state: String = UUID().uuidString) -> PTAuthPKCEChallenge {
        PTOAuthPKCE.makeChallenge(state: state)
    }
}

public enum PTOAuthCallbackValidator {
    public static func validate(callbackURL: URL,
                                expectedState: String,
                                expectedNonce: String? = nil,
                                expectedRedirectURL: URL? = nil) throws -> PTAuthCallback {
        try PTOAuthPKCE.validate(callbackURL: callbackURL,
                                 expectedState: expectedState,
                                 expectedNonce: expectedNonce,
                                 expectedRedirectURL: expectedRedirectURL)
    }
}

public struct PTOAuthPKCEProvider: PTAuthProvider {
    public let kind: PTAuthProviderKind = .oauthPKCE
    private let configuration: PTAuthPKCEConfiguration
    private let authorize: @Sendable (URL) async throws -> URL
    private let exchange: @Sendable (PTOAuthPKCETokenExchangeRequest) async throws -> PTAuthSession

    public init(configuration: PTAuthPKCEConfiguration,
                authorize: @escaping @Sendable (URL) async throws -> URL,
                exchange: @escaping @Sendable (PTOAuthPKCETokenExchangeRequest) async throws -> PTAuthSession) {
        self.configuration = configuration
        self.authorize = authorize
        self.exchange = exchange
    }

    public func authenticate(using request: PTAuthAuthorizationRequest) async throws -> PTAuthSession {
        let challenge = PTOAuthPKCEGenerator.makeChallenge(state: request.state)
        let callbackURL = try await authorize(try authorizationURL(challenge: challenge))
        let callback = try PTOAuthCallbackValidator.validate(callbackURL: callbackURL,
                                                             expectedState: challenge.state,
                                                             expectedNonce: configuration.nonce ?? request.nonce,
                                                             expectedRedirectURL: configuration.redirectURL)
        let exchangeRequest = PTOAuthPKCETokenExchangeRequest(callback: callback,
                                                              clientID: configuration.clientID,
                                                              redirectURL: configuration.redirectURL,
                                                              codeVerifier: challenge.verifier)
        return try await exchange(exchangeRequest)
    }

    public func authorizationURL(challenge: PTAuthPKCEChallenge) throws -> URL {
        guard var components = URLComponents(url: configuration.authorizationURL,
                                              resolvingAgainstBaseURL: false) else {
            throw PTAuthError.invalidCallback
        }
        var items = components.queryItems ?? []
        items.append(contentsOf: [
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "client_id", value: configuration.clientID),
            URLQueryItem(name: "redirect_uri", value: configuration.redirectURL.absoluteString),
            URLQueryItem(name: "code_challenge", value: challenge.challenge),
            URLQueryItem(name: "code_challenge_method", value: "S256"),
            URLQueryItem(name: "state", value: challenge.state)
        ])
        if !configuration.scopes.isEmpty {
            items.append(URLQueryItem(name: "scope", value: configuration.scopes.joined(separator: " ")))
        }
        if let nonce = configuration.nonce {
            items.append(URLQueryItem(name: "nonce", value: nonce))
        }
        components.queryItems = items
        guard let url = components.url else { throw PTAuthError.invalidCallback }
        return url
    }
}

public protocol PTAppleAuthorizationAdapter: Sendable {
    func authorize(nonce: String) async throws -> PTAuthSession
}

public struct PTAppleAuthProvider: PTAuthProvider {
    public let kind: PTAuthProviderKind = .apple
    private let adapter: any PTAppleAuthorizationAdapter

    public init(adapter: any PTAppleAuthorizationAdapter) {
        self.adapter = adapter
    }

    public func authenticate(using request: PTAuthAuthorizationRequest) async throws -> PTAuthSession {
        guard request.provider == .apple else { throw PTAuthError.unsupportedProvider }
        return try await adapter.authorize(nonce: request.nonce ?? request.state)
    }
}

public protocol PTPasskeyAuthorizationAdapter: Sendable {
    func authorize(request: PTAuthAuthorizationRequest) async throws -> PTAuthSession
}

public struct PTPasskeyProvider: PTAuthProvider {
    public let kind: PTAuthProviderKind = .passkey
    private let adapter: any PTPasskeyAuthorizationAdapter

    public init(adapter: any PTPasskeyAuthorizationAdapter) {
        self.adapter = adapter
    }

    public func authenticate(using request: PTAuthAuthorizationRequest) async throws -> PTAuthSession {
        guard request.provider == .passkey else { throw PTAuthError.unsupportedProvider }
        return try await adapter.authorize(request: request)
    }
}

public struct PTAppleAuthCapability: Sendable {
    public init() {}
    public var isAvailable: Bool {
        #if canImport(AuthenticationServices)
        return true
        #else
        return false
        #endif
    }
}

public struct PTPasskeyCapability: Sendable {
    public init() {}
    public var isAvailable: Bool {
        #if canImport(AuthenticationServices)
        return true
        #else
        return false
        #endif
    }
}
