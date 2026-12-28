import XCTest
@testable import PToolsDatabase
@testable import PToolsDatabaseCore
@testable import PToolsRealtimeCore
@testable import PToolsAuthCore
@testable import PToolsAuth
@testable import PToolsTransferCore
@testable import PToolsTransfer
@testable import PToolsSyncCore
@testable import PToolsSync
@testable import PToolsStoreKit
@testable import PToolsObservabilityCore
@testable import PToolsObservability
@testable import PToolsWebCore
@testable import PToolsWebBridge
@testable import PToolsMapCore
@testable import PToolsMap
@testable import PToolsAppIntegrity
@testable import PToolsConfiguration
@testable import PToolsStorage
@testable import PooToolsRouter

final class PTApplicationInfrastructureTests: XCTestCase {
    func testDatabaseBindsValuesAndReadsRows() async throws {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("ptools-application-infrastructure-\(UUID().uuidString).sqlite")
        defer { try? FileManager.default.removeItem(at: url) }

        let database = try PTDatabase(fileURL: url)
        try await database.execute("CREATE TABLE users (id INTEGER PRIMARY KEY, name TEXT)")
        _ = try await database.insert(
            PTDatabaseQuery("INSERT INTO users (name) VALUES (?)", arguments: [.text("Jax")])
        )

        let rows = try await database.query("SELECT id, name FROM users WHERE name = ?", arguments: [.text("Jax")])
        XCTAssertEqual(rows.count, 1)
        XCTAssertEqual(rows.first?["name"], .text("Jax"))
    }

    func testMigrationValidatorRejectsGapsAndAcceptsExplicitDestructivePlan() throws {
        XCTAssertThrowsError(try PTDatabaseMigrationValidator.validate([
            PTDatabaseMigration(fromVersion: 0, toVersion: 2, statements: ["CREATE TABLE demo (id INTEGER)"])
        ], currentVersion: 0))

        let validation = try PTDatabaseMigrationValidator.validate([
            PTDatabaseMigration(fromVersion: 0, toVersion: 1, statements: ["CREATE TABLE demo (id INTEGER)"]),
            PTDatabaseMigration(fromVersion: 1, toVersion: 2, statements: ["DROP TABLE demo"], isDestructive: true)
        ], currentVersion: 0)
        XCTAssertEqual(validation.pendingVersions, [1, 2])
    }

    func testDatabasePaginationClampsInputAndUsesLookAhead() async throws {
        let database = try PTDatabase()
        try await database.execute("CREATE TABLE values (id INTEGER PRIMARY KEY)")
        for index in 0..<3 {
            _ = try await database.insert(PTDatabaseQuery("INSERT INTO values (id) VALUES (?)", arguments: [.integer(Int64(index))]))
        }
        let page = try await database.page(PTDatabaseQuery("SELECT id FROM values ORDER BY id"), offset: -2, limit: 2)
        XCTAssertEqual(page.offset, 0)
        XCTAssertEqual(page.limit, 2)
        XCTAssertEqual(page.values.count, 2)
        XCTAssertTrue(page.hasMore)
    }

    func testDatabaseRuntimeSnapshotAndCustomMigration() async throws {
        let database = try PTDatabase()
        let result = try await database.migrate(steps: [
            PTTestMigrationStep(fromVersion: 0, toVersion: 1)
        ])
        XCTAssertEqual(result.appliedVersions, [1])
        XCTAssertEqual(result.finalSchemaVersion, 1)
        let runtime = try await database.runtimeSnapshot()
        XCTAssertEqual(runtime.schemaVersion, 1)
        XCTAssertFalse(runtime.sqliteVersion.isEmpty)
    }

    func testMemoryDatabasesAreIsolatedAndTransactionScopeRejectsNestedUse() async throws {
        let first = try PTDatabase()
        let second = try PTDatabase()
        let runtime = try first.runtimeSnapshot()
        XCTAssertEqual(runtime.storageMode, .memory)

        try first.execute("CREATE TABLE phase_b_values (id INTEGER PRIMARY KEY, value TEXT)")
        try await first.transaction { database in
            try await database.execute("INSERT INTO phase_b_values (value) VALUES ('committed')")
        }
        let rows = try first.query("SELECT value FROM phase_b_values")
        XCTAssertEqual(rows.count, 1)
        XCTAssertThrowsError(try second.query("SELECT value FROM phase_b_values"))

        do {
            _ = try await first.transaction { database in
                try await database.transaction { 1 }
            }
            XCTFail("Nested transactions must fail closed")
        } catch let error as PTDatabaseError {
            guard case .transactionFailed = error else {
                XCTFail("Unexpected database error: \(error)")
                return
            }
        }
    }

    func testSSEParserCombinesDataLines() {
        var parser = PTSSEParser()
        XCTAssertNil(parser.consume("event: update"))
        XCTAssertNil(parser.consume("id: 7"))
        XCTAssertNil(parser.consume("data: first"))
        XCTAssertNil(parser.consume("data: second"))

        let event = parser.finish()
        XCTAssertEqual(event, PTRealtimeEvent(event: "update", data: "first\nsecond", id: "7"))
    }

    func testSSEParserReadsServerRetryDirective() {
        var parser = PTSSEParser()
        XCTAssertNil(parser.consume("retry: 1500"))
        XCTAssertNil(parser.consume("data: ping"))
        XCTAssertEqual(parser.finish()?.retryAfter, .milliseconds(1500))
    }

    func testPKCEChallengeAndCallbackAreTyped() throws {
        let challenge = PTOAuthPKCE.makeChallenge(state: "state")
        var components = URLComponents(string: "demo://callback")!
        components.queryItems = [URLQueryItem(name: "code", value: "code"),
                                 URLQueryItem(name: "state", value: challenge.state)]
        let callback = try PTOAuthPKCE.validate(callbackURL: components.url!, expectedState: "state")
        XCTAssertEqual(callback.code, "code")
    }

    func testAuthUnauthorizedReplayUsesSingleFlightRefresh() async throws {
        let store = PTTestAuthCredentialStore()
        let remote = PTTestAuthRemoteProvider()
        let service = PTAuthService(credentialStore: store, remoteProvider: remote)
        let expired = PTAuthToken(accessToken: "expired", refreshToken: "refresh", expiresAt: .distantPast)
        try await service.signIn(PTAuthSession(userID: "demo", token: expired))

        let values = try await withThrowingTaskGroup(of: String.self, returning: [String].self) { group in
            for _ in 0..<100 {
                group.addTask { try await service.validToken().accessToken }
            }
            var result: [String] = []
            for try await value in group { result.append(value) }
            return result
        }
        XCTAssertEqual(values.count, 100)
        let refreshCount = await remote.refreshCount
        XCTAssertEqual(refreshCount, 1)
    }

    func testAuthUnauthorizedReplayRejectsAnAccountSwitchBeforeReplay() async throws {
        let store = PTTestAuthCredentialStore()
        let service = PTAuthService(credentialStore: store,
                                    remoteProvider: PTTestAuthRemoteProvider())
        try await service.signIn(PTAuthSession(userID: "account-a",
                                               token: PTAuthToken(accessToken: "token-a",
                                                                  refreshToken: "refresh-a",
                                                                  expiresAt: .distantFuture)))
        let transport = PTAccountSwitchingAuthTransport(service: service)
        let adapter = PTNetworkAuthorizationAdapter(credentials: service)
        let request = PTAuthNetworkRequest(url: URL(string: "https://example.invalid/orders")!,
                                           method: "GET")

        do {
            _ = try await adapter.sendWithDecision(request, using: transport)
            XCTFail("A request from account A must not replay after account B becomes current")
        } catch let error as PTAuthError {
            XCTAssertEqual(error, .sessionChanged)
        }
        let sendCount = await transport.sendCount
        XCTAssertEqual(sendCount, 1)
    }

    func testAuthRestoreRejectsUnscopedLegacyEnvelope() async throws {
        let store = PTTestAuthCredentialStore()
        try await store.saveToken(PTAuthToken(accessToken: "legacy-token",
                                              refreshToken: "legacy-refresh",
                                              expiresAt: .distantFuture))
        let service = PTAuthService(credentialStore: store,
                                    remoteProvider: PTTestAuthRemoteProvider())

        do {
            _ = try await service.restore(userID: "account-a")
            XCTFail("An unscoped legacy credential must not be assigned to an account")
        } catch let error as PTAuthError {
            XCTAssertEqual(error, .sessionChanged)
        }
    }

    func testTransferSnapshotPreservesPriorityAndState() {
        let request = PTTransferRequest(source: .download(URL(string: "https://example.invalid")!), priority: .high)
        let snapshot = PTTransferSnapshot(request: request, state: .paused)
        XCTAssertEqual(snapshot.request.priority, .high)
        XCTAssertEqual(snapshot.state, .paused)
        XCTAssertEqual(snapshot.request.policy.maxConcurrent, 3)
    }

    func testTransferDownloadConfigurationNormalizesTimeoutsAndPreservesRequestContract() {
        let configuration = PTTransferDownloadConfiguration(requestTimeout: 30,
                                                              resourceTimeout: 10)
        let request = PTTransferRequest(
            source: .download(URL(string: "https://example.invalid/file.bin")!),
            destination: URL(fileURLWithPath: "/tmp/file.bin"),
            headers: ["Authorization": "Bearer test"],
            allowsResume: false,
            downloadConfiguration: configuration
        )

        XCTAssertEqual(configuration.requestTimeout, 30)
        XCTAssertEqual(configuration.resourceTimeout, 30)
        XCTAssertEqual(request.headers["Authorization"], "Bearer test")
        XCTAssertFalse(request.allowsResume)
        XCTAssertEqual(request.downloadConfiguration, configuration)
    }

    func testTransferResumeStoreCompareAndSwapIsAtomicAtTheNativeStoreBoundary() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("ptools-resume-cas-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = PTFileTransferResumeStore(directoryURL: directory)
        let id = PTTransferID()
        let first = Data("first".utf8)
        let second = Data("second".utf8)
        try await store.save(first, for: id)
        let staleReplacement = try await store.compareAndSwap(expected: Data("stale".utf8),
                                                              replacement: second,
                                                              for: id)
        XCTAssertFalse(staleReplacement)
        let successfulReplacement = try await store.compareAndSwap(expected: first,
                                                                    replacement: second,
                                                                    for: id)
        XCTAssertTrue(successfulReplacement)
        let loaded = try await store.load(for: id)
        XCTAssertEqual(loaded, second)
    }

    func testConfigurationTargetingUsesStableBucket() {
        let context = PTConfigurationContext(environment: .staging,
                                             appVersion: "5.62.0",
                                             buildNumber: "62",
                                             deviceFamily: "iPhone",
                                             locale: "zh-Hans")
        let targeting = PTConfigurationTargeting(environment: .staging,
                                                  minimumAppVersion: "5.0.0",
                                                  minimumBuildNumber: 60,
                                                  locale: "zh-Hans",
                                                  deviceFamily: "iPhone",
                                                  percentage: 100,
                                                  stableIdentifier: "demo")
        XCTAssertTrue(targeting.matches(context))
    }

    func testWebBootstrapHasPromiseAppNamespace() {
        let source = PTWebScriptBootstrap(methods: ["ping"]).source()
        XCTAssertTrue(source.contains("window.App"))
        XCTAssertTrue(source.contains("PToolsBridge"))
    }

    func testWebSecurityPolicyRequiresExplicitMethodsAndOrigins() throws {
        let policy = PTWebSecurityPolicy(allowedMethods: ["ping"],
                                         allowedOrigins: ["https://example.com"],
                                         allowedNavigationSchemes: ["https"])
        XCTAssertTrue(policy.allows(method: PTWebMethod("ping")))
        XCTAssertFalse(policy.allows(method: PTWebMethod("delete")))
        XCTAssertTrue(policy.allows(origin: "https://example.com"))
        XCTAssertFalse(policy.allows(origin: "https://evil.example"))
        XCTAssertTrue(policy.allows(navigation: try XCTUnwrap(URL(string: "https://example.com/path"))))
        XCTAssertFalse(policy.allows(navigation: try XCTUnwrap(URL(string: "http://example.com/path"))))
        XCTAssertFalse(PTWebSecurityPolicy().allows(origin: "https://example.com"))
    }

    func testObservabilitySpanHandleEndsExactlyOnceAndRedactsText() async {
        let recorder = PTObservabilityRecorder(configuration: PTObservabilityConfiguration(sampleRate: 1))
        let span = await recorder.startSpan(name: "checkout")
        await span.setAttribute("token=secret", for: "message")
        await span.addEvent("request", attributes: ["Authorization": "secret"])
        await span.end()
        await span.end()
        let records = await recorder.snapshot()
        XCTAssertEqual(records.filter { if case .span = $0 { return true }; return false }.count, 1)
        XCTAssertTrue(String(describing: records).contains("[REDACTED]"))
    }

    func testObservabilityPersistentBufferFlushesBoundedRecords() async {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("ptools-observability-\(UUID().uuidString).jsonl")
        let buffer = PTPersistentObservabilityBuffer(fileURL: url, maximumRecords: 2)
        let recorder = PTObservabilityRecorder(persistentBuffer: buffer)
        await recorder.record(event: PTObservabilityEvent(name: "one"))
        await recorder.record(event: PTObservabilityEvent(name: "two"))
        await recorder.record(event: PTObservabilityEvent(name: "three"))
        let pendingCount = await buffer.pending().count
        XCTAssertEqual(pendingCount, 2)
        let sink = PTTestObservabilitySink()
        let flushed = await buffer.flush(to: [sink])
        let received = await sink.records.count
        XCTAssertEqual(flushed, 2)
        XCTAssertEqual(received, 2)
        try? FileManager.default.removeItem(at: url)
    }

    func testObservabilityPersistsPartialPerSinkAcknowledgements() async {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("ptools-observability-partial-(UUID().uuidString).jsonl")
        defer { try? FileManager.default.removeItem(at: url) }

        let buffer = PTPersistentObservabilityBuffer(fileURL: url, maximumRecords: 10)
        await buffer.append(.event(PTObservabilityEvent(name: "partial")))
        let firstSink = PTTestObservabilityDeliverySink(identifier: "sink-a", shouldSucceed: true)
        let secondSink = PTTestObservabilityDeliverySink(identifier: "sink-b", shouldSucceed: false)

        let firstFlush = await buffer.flush(to: [firstSink, secondSink])
        let firstCallCount = await firstSink.callCount()
        let secondCallCount = await secondSink.callCount()
        XCTAssertEqual(firstFlush, 0)
        XCTAssertEqual(firstCallCount, 1)
        XCTAssertEqual(secondCallCount, 1)

        await secondSink.setShouldSucceed(true)
        let secondFlush = await buffer.flush(to: [firstSink, secondSink])
        let finalFirstCallCount = await firstSink.callCount()
        let finalSecondCallCount = await secondSink.callCount()
        let pending = await buffer.pending()
        XCTAssertEqual(secondFlush, 1)
        XCTAssertEqual(finalFirstCallCount, 1)
        XCTAssertEqual(finalSecondCallCount, 2)
        XCTAssertTrue(pending.isEmpty)
    }

    func testMapValueTypesRemainSendableContracts() {
        let coordinate = PTMapCoordinate(latitude: 31.2, longitude: 121.4)
        let route = PTMapRoute(distance: 100, expectedTravelTime: 30, coordinates: [coordinate])
        let details = PTMapRouteDetails(route: route, eta: PTMapETA(distance: 100, expectedTravelTime: 30))
        XCTAssertEqual(details.route.coordinates.first, coordinate)
    }

    func testRealtimeSubscriptionAndRetryValueTypes() throws {
        var parser = PTSSEParser()
        _ = parser.consume("retry: 250")
        XCTAssertEqual(parser.reconnectDelay, .milliseconds(250))
        let subscription = PTRealtimeSubscription(topic: "orders")
        XCTAssertEqual(subscription.id.rawValue, "orders")
    }

    func testSSEParserConsumesBoundedBytesAndFlushesEOF() {
        var parser = PTSSEParser(maximumEventBytes: 64, maximumDataLines: 4)
        for byte in Data("id: 9\ndata: hello".utf8) {
            _ = parser.consume(byte: byte)
        }
        XCTAssertFalse(parser.didExceedBudget)
        XCTAssertEqual(parser.finish(), PTRealtimeEvent(data: "hello", id: "9"))

        var oversized = PTSSEParser(maximumEventBytes: 8, maximumDataLines: 1)
        for byte in Data(repeating: 0x61, count: 32) {
            _ = oversized.consume(byte: byte)
        }
        XCTAssertTrue(oversized.didExceedBudget)
    }

    func testWebExternalNavigationRequiresAllowlistMainFrameAndGesture() throws {
        let url = try XCTUnwrap(URL(string: "sms:+123456789"))
        let policy = PTWebSecurityPolicy(allowedExternalSchemes: ["sms"])
        XCTAssertTrue(policy.allows(externalNavigation: url, isMainFrame: true, hasUserGesture: true))
        XCTAssertFalse(policy.allows(externalNavigation: url, isMainFrame: false, hasUserGesture: true))
        XCTAssertFalse(policy.allows(externalNavigation: url, isMainFrame: true, hasUserGesture: false))
        XCTAssertFalse(PTWebSecurityPolicy().allows(externalNavigation: url, isMainFrame: true, hasUserGesture: true))
    }

    func testAppIntegrityChallengeIsSingleUse() async throws {
        let keyStore = PTTestIntegrityKeyStore()
        try await keyStore.save(keyID: "demo-key")
        let service = PTAppIntegrityService(keyStore: keyStore)
        let challenge = PTAppIntegrityChallenge(nonce: Data("nonce".utf8),
                                                expiresAt: .distantFuture)
        let payload = try await service.assert(challenge: challenge, artifact: Data("assertion".utf8))
        XCTAssertEqual(payload.keyID, "demo-key")
        do {
            _ = try await service.assert(challenge: challenge, artifact: Data())
            XCTFail("A challenge must not be accepted twice")
        } catch let error as PTAppIntegrityError {
            XCTAssertEqual(error, .challengeReplayed)
        }
    }

    func testAppIntegrityChallengeLedgerRetainsLongLivedConsumedChallenges() async throws {
        let ledger = PTAppIntegrityChallengeLedger(maximumEntries: 2, retention: 1)
        let now = Date(timeIntervalSince1970: 10_000)
        let first = PTAppIntegrityChallenge(identifier: "first",
                                            nonce: Data("1".utf8),
                                            expiresAt: now.addingTimeInterval(10_000))
        let second = PTAppIntegrityChallenge(identifier: "second",
                                             nonce: Data("2".utf8),
                                             expiresAt: now.addingTimeInterval(10_000))
        try await ledger.consume(first, now: now)
        try await ledger.consume(second, now: now)
        let retainedCount = await ledger.retainedChallengeCount()
        XCTAssertEqual(retainedCount, 2)
        do {
            try await ledger.consume(PTAppIntegrityChallenge(identifier: "third",
                                                              nonce: Data("3".utf8),
                                                              expiresAt: now.addingTimeInterval(10_000)),
                                     now: now.addingTimeInterval(2))
            XCTFail("A full ledger must fail closed")
        } catch {
            // Expected capacity failure.
        }
        await ledger.reset()
        let resetCount = await ledger.retainedChallengeCount()
        XCTAssertEqual(resetCount, 0)
    }

    func testConfigurationSnapshotKeepsWinningSource() async throws {
        let key = PTConfigKey(name: "feature.enabled", defaultValue: false)
        let data = try JSONEncoder().encode(true)
        let store = PTConfigurationStore(defaults: [key.name: data])
        let snapshot = try await store.refresh()
        XCTAssertEqual(snapshot.source(for: key.name), .defaults)
        XCTAssertTrue(try snapshot.value(for: key))
    }

    func testConfigurationSnapshotsUseContextScopedPersistenceAndRevision() async throws {
        let storage = PTStorage(namespace: PTStorageNamespace(module: "tests", feature: "configuration"),
                                 backend: PTMemoryStorage())
        let key = PTConfigKey(name: "feature.enabled", defaultValue: false)
        let first = PTConfigurationStore(context: PTConfigurationContext(environment: .staging,
                                                                          appVersion: "6.0.1",
                                                                          buildNumber: "1",
                                                                          deviceFamily: "iPhone",
                                                                          locale: "en"),
                                         defaults: [key.name: try JSONEncoder().encode(true)],
                                         storage: storage)
        let second = PTConfigurationStore(context: PTConfigurationContext(environment: .production,
                                                                           appVersion: "6.0.1",
                                                                           buildNumber: "1",
                                                                           deviceFamily: "iPhone",
                                                                           locale: "en"),
                                          defaults: [key.name: try JSONEncoder().encode(false)],
                                          storage: storage)

        let firstSnapshot = try await first.refresh()
        let secondSnapshot = try await second.refresh()
        XCTAssertGreaterThan(firstSnapshot.revision, 0)
        XCTAssertGreaterThan(secondSnapshot.revision, 0)
        XCTAssertEqual(try firstSnapshot.value(for: key), true)
        XCTAssertEqual(try secondSnapshot.value(for: key), false)
        let firstCached = try await first.loadCachedSnapshot()
        let secondCached = try await second.loadCachedSnapshot()
        XCTAssertEqual(firstCached?.context.environment, .staging)
        XCTAssertEqual(secondCached?.context.environment, .production)
    }

    func testRouterRegistrationInvalidatesThePreviousSingletonCache() async throws {
        let key = "phase-b-router-\(UUID().uuidString)"
        let manager = PTRouterServiceManager.shared
        await manager.registerService(named: key, creator: { PTTestRouterService(value: "A") })
        let first = await manager.getService(named: key) as? PTTestRouterService
        await manager.registerService(named: key, creator: { PTTestRouterService(value: "B") })
        let second = await manager.getService(named: key) as? PTTestRouterService
        XCTAssertEqual(first?.value, "A")
        XCTAssertEqual(second?.value, "B")
        _ = await manager.unregisterService(named: key)
    }
}

private struct PTTestMigrationStep: PTDatabaseMigrationStep {
    let fromVersion: Int
    let toVersion: Int
    let isDestructive = false

    func migrate(using database: PTDatabase) async throws {
        try await database.execute("CREATE TABLE IF NOT EXISTS migration_demo (id INTEGER PRIMARY KEY)")
    }
}

private actor PTTestObservabilitySink: PTObservabilitySink {
    private(set) var records: [PTObservabilityRecord] = []
    func receive(_ record: PTObservabilityRecord) async { records.append(record) }
}

private actor PTTestObservabilityDeliverySink: PTObservabilityIdempotentSink,
    PTObservabilityIdentifiedSink {
    let identifier: String
    private var shouldSucceed: Bool
    private var calls = 0

    init(identifier: String, shouldSucceed: Bool) {
        self.identifier = identifier
        self.shouldSucceed = shouldSucceed
    }

    func receive(_ record: PTObservabilityRecord) async {
        calls += 1
    }

    func receiveResult(_ record: PTObservabilityRecord) async -> Bool {
        calls += 1
        return shouldSucceed
    }

    func receiveResult(_ record: PTObservabilityRecord, idempotencyKey: String) async -> Bool {
        calls += 1
        return shouldSucceed
    }

    func setShouldSucceed(_ value: Bool) { shouldSucceed = value }
    func callCount() -> Int { calls }
}

private actor PTTestAuthCredentialStore: PTAuthCredentialStore {
    private var token: PTAuthToken?
    func loadToken() async throws -> PTAuthToken? { token }
    func saveToken(_ token: PTAuthToken) async throws { self.token = token }
    func removeToken() async throws { token = nil }
}

private actor PTTestAuthRemoteProvider: PTAuthRemoteProvider {
    private(set) var refreshCount = 0
    func refresh(token: PTAuthToken) async throws -> PTAuthToken {
        refreshCount += 1
        try await Task.sleep(for: .milliseconds(5))
        return PTAuthToken(accessToken: "fresh", refreshToken: token.refreshToken, expiresAt: .distantFuture)
    }
}

private actor PTTestIntegrityKeyStore: PTAppIntegrityKeyStore {
    private var value: String?
    func keyID() async throws -> String? { value }
    func save(keyID: String) async throws { value = keyID }
    func removeKey() async throws { value = nil }
}

private struct PTTestRouterService: Sendable {
    let value: String
}

private actor PTAccountSwitchingAuthTransport: PTAuthNetworkAdapter {
    let service: PTAuthService
    private(set) var sendCount = 0

    init(service: PTAuthService) {
        self.service = service
    }

    func send(_ request: PTAuthNetworkRequest) async throws -> PTAuthNetworkResponse {
        sendCount += 1
        if sendCount == 1 {
            try await service.signIn(PTAuthSession(userID: "account-b",
                                                   token: PTAuthToken(accessToken: "token-b",
                                                                      refreshToken: "refresh-b",
                                                                      expiresAt: .distantFuture)))
            return PTAuthNetworkResponse(statusCode: 401)
        }
        return PTAuthNetworkResponse(statusCode: 200)
    }
}
