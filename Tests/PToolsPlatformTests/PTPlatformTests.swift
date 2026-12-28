// English: Small deterministic checks for the 5.34 platform contracts.
// Español: Comprobaciones deterministas pequeñas para los contratos de plataforma 5.34.
// 中文：5.34 平台契约的小型确定性检查。

import XCTest
@testable import PToolsBackgroundTasks
@testable import PToolsConnectivity
@testable import PToolsNotifications
@testable import PToolsDeepLink
@testable import PToolsRouteCore
@testable import PToolsStorage
@testable import PToolsStorageCore

final class PTPlatformTests: XCTestCase {
    func testDeepLinkProducesTypedRouteParameters() throws {
        let url = try XCTUnwrap(URL(string: "myapp://orders/42?preview=true"))
        let request = try PTDeepLinkParser.request(
            from: url,
            configuration: PTDeepLinkConfiguration(schemes: ["myapp"])
        )

        XCTAssertEqual(request.route.id.rawValue, "orders")
        XCTAssertEqual(request.parameters["path0"], .integer(42))
        XCTAssertEqual(request.parameters["preview"], .boolean(true))
        XCTAssertEqual(request.source, .urlScheme)
    }

    func testDeepLinkDefaultsFailClosedAndUniversalLinksUseExactHostAllowlist() throws {
        let customURL = try XCTUnwrap(URL(string: "myapp://orders/42"))
        XCTAssertThrowsError(try PTDeepLinkParser.request(from: customURL)) { error in
            XCTAssertEqual(error as? PTDeepLinkError, .unsupportedScheme)
        }

        let universalURL = try XCTUnwrap(URL(string: "https://example.com/orders/42"))
        XCTAssertThrowsError(try PTDeepLinkParser.request(from: universalURL)) { error in
            XCTAssertEqual(error as? PTDeepLinkError, .unsupportedHost)
        }

        let request = try PTDeepLinkParser.request(
            from: universalURL,
            configuration: PTDeepLinkConfiguration(universalLinkHosts: ["EXAMPLE.COM"])
        )
        XCTAssertEqual(request.source, .universalLink)
    }

    func testDeepLinkRejectsReservedOverridesDuplicatesNonFiniteValuesAndUnsafePorts() throws {
        let configuration = PTDeepLinkConfiguration(schemes: ["myapp"])
        for rawValue in [
            "myapp://orders/42?path0=evil",
            "myapp://orders/42?token=a&token=b",
            "myapp://orders/42?price=nan"
        ] {
            XCTAssertThrowsError(try PTDeepLinkParser.request(from: XCTUnwrap(URL(string: rawValue)),
                                                               configuration: configuration))
        }
        let portURL = try XCTUnwrap(URL(string: "myapp://orders:8443/42"))
        XCTAssertThrowsError(try PTDeepLinkParser.request(from: portURL, configuration: configuration)) { error in
            XCTAssertEqual(error as? PTDeepLinkError, .unsupportedHost)
        }
    }

    func testTypedStorageUsesNamespaceAndRoundTripsValue() async throws {
        let storage = PTStorage(namespace: PTStorageNamespace(module: "tests", feature: "platform"),
                                 backend: PTMemoryStorage())
        let key = PTStorageKey<String>("name")

        try await storage.set("PTools", for: key)

        let value = try await storage.value(for: key)
        let otherValue = try await storage.data(for: "other-name")
        XCTAssertEqual(value, "PTools")
        XCTAssertNil(otherValue)
    }

    func testStorageNamespaceEncodingSeparatesDottedAndEmptyScopes() {
        let dotted = PTStorageNamespace(module: "a.b", feature: "c")
        let split = PTStorageNamespace(module: "a", feature: "b.c")
        let emptyAccount = PTStorageNamespace(module: "a", feature: "b", account: "")
        let nilAccount = PTStorageNamespace(module: "a", feature: "b")

        XCTAssertNotEqual(dotted.scopedKey("value"), split.scopedKey("value"))
        XCTAssertNotEqual(emptyAccount.scopedKey("value"), nilAccount.scopedKey("value"))
    }

    func testStorageObservationInitialValueSurvivesAnUnrelatedKeyWrite() async throws {
        let gate = PTStorageReadGate()
        let backend = PTDelayedStorageBackend(gate: gate)
        let storage = PTStorage(namespace: PTStorageNamespace(module: "tests", feature: "observation"),
                                 backend: backend)
        let expected = Data("watched".utf8)
        try await storage.set(expected, for: "watched")

        let streamTask = Task { try await storage.values(for: "watched") }
        await gate.waitUntilEntered()
        try await storage.set(Data("unrelated".utf8), for: "other")
        await gate.release()

        let stream = try await streamTask.value
        var iterator = stream.makeAsyncIterator()
        let initial = await iterator.next() ?? nil
        XCTAssertEqual(initial, expected)
    }

    func testStorageMigrationDrainsAnInFlightMutationBeforeStarting() async throws {
        let gate = PTMigrationGate()
        let backend = PTMemoryStorage()
        let storage = PTStorage(namespace: PTStorageNamespace(module: "tests", feature: "migration"),
                                 backend: backend)
        let migration = PTBlockingStorageMigration(gate: gate)
        let migrationTask = Task { try await storage.apply([migration], fromVersion: 0) }
        await gate.waitUntilEntered()

        let mutationTask = Task {
            try await storage.set(Data("after-migration".utf8), for: "value")
            return true
        }
        await Task.yield()
        XCTAssertFalse(mutationTask.isCancelled)
        await gate.release()
        let finalVersion = try await migrationTask.value
        let mutationCompleted = try await mutationTask.value
        let stored = try await storage.data(for: "value")
        XCTAssertEqual(finalVersion, 1)
        XCTAssertTrue(mutationCompleted)
        XCTAssertEqual(stored, Data("after-migration".utf8))
    }

    func testStorageMigrationRollbackRestoresBackendAndPublishedSnapshot() async throws {
        let storage = PTStorage(namespace: PTStorageNamespace(module: "tests", feature: "rollback"),
                                 backend: PTMemoryStorage())
        try await storage.set(Data("original".utf8), for: "value")

        do {
            _ = try await storage.apply([PTFailingStorageMigration()], fromVersion: 0)
            XCTFail("The migration fixture must fail")
        } catch {
            // Expected: the source value must be restored before the error is returned.
        }
        let restored = try await storage.data(for: "value")
        XCTAssertEqual(restored, Data("original".utf8))

        let stream = try await storage.values(for: "value")
        var iterator = stream.makeAsyncIterator()
        let initial = await iterator.next()
        XCTAssertEqual(initial ?? nil, Data("original".utf8))
    }

    func testConnectivitySnapshotKeepsNewAddressFamilyFlags() throws {
        let snapshot = PTConnectivitySnapshot(status: .satisfied,
                                               interfaces: [.wifi],
                                               supportsIPv4: true,
                                               supportsIPv6: true)
        let data = try JSONEncoder().encode(snapshot)
        let decoded = try JSONDecoder().decode(PTConnectivitySnapshot.self, from: data)
        XCTAssertTrue(decoded.supportsIPv4)
        XCTAssertTrue(decoded.supportsIPv6)
    }

    func testConnectivitySnapshotReadsLegacyPayload() throws {
        let legacy = """
        {"status":"unknown","interfaces":[],"isExpensive":false,"isConstrained":false,"timestamp":0}
        """.data(using: .utf8)!
        let decoded = try JSONDecoder().decode(PTConnectivitySnapshot.self, from: legacy)
        XCTAssertFalse(decoded.supportsIPv4)
        XCTAssertFalse(decoded.supportsIPv6)
    }

    func testBackgroundHostConfigurationRejectsDuplicateIdentifiers() {
        let configuration = PTBackgroundTaskHostConfiguration(
            registrations: [.init(identifier: "same", kind: .appRefresh)],
            backgroundURLSessionIdentifiers: ["same"]
        )
        XCTAssertFalse(configuration.isValid)
    }

    func testKeychainAdapterValidatesEmptyKeysBeforeSecurityAccess() async {
        let storage = PTKeychainStorage(service: "")
        do {
            _ = try await storage.data(for: "account")
            XCTFail("An empty service must fail before touching Keychain")
        } catch PTStorageError.invalidKey {
            // English: Validation must happen before the system Keychain boundary.
            // Español: La validación debe ocurrir antes del límite del Keychain del sistema.
            // 中文：必须在进入系统 Keychain 边界前完成参数校验。
        } catch {
            XCTFail("Unexpected storage error: \(error)")
        }
    }

#if canImport(UserNotifications)
    func testLocationNotificationTriggerIsAValueSnapshot() throws {
        let trigger = PTNotificationLocationTrigger(identifier: "office",
                                                     latitude: 31.2,
                                                     longitude: 121.5,
                                                     radius: 80,
                                                     repeats: true)
        let decoded = try JSONDecoder().decode(PTNotificationLocationTrigger.self,
                                               from: JSONEncoder().encode(trigger))
        XCTAssertEqual(decoded, trigger)
    }
#endif
}

private actor PTStorageReadGate {
    private var blocked = true
    private var entered = false
    private var enteredWaiters: [CheckedContinuation<Void, Never>] = []
    private var releaseWaiters: [CheckedContinuation<Void, Never>] = []

    func waitUntilEntered() async {
        if entered { return }
        await withCheckedContinuation { enteredWaiters.append($0) }
    }

    func wait() async {
        entered = true
        let waiters = enteredWaiters
        enteredWaiters.removeAll(keepingCapacity: true)
        waiters.forEach { $0.resume() }
        guard blocked else { return }
        await withCheckedContinuation { releaseWaiters.append($0) }
    }

    func release() {
        blocked = false
        let waiters = releaseWaiters
        releaseWaiters.removeAll(keepingCapacity: true)
        waiters.forEach { $0.resume() }
    }
}

private actor PTDelayedStorageBackend: PTStorageBackend {
    private let gate: PTStorageReadGate
    private var values: [String: Data] = [:]

    init(gate: PTStorageReadGate) {
        self.gate = gate
    }

    func data(for key: String) async throws -> Data? {
        await gate.wait()
        return values[key]
    }

    func set(_ data: Data, for key: String) async throws {
        values[key] = data
    }

    func removeValue(for key: String) async throws {
        values[key] = nil
    }
}

private actor PTMigrationGate {
    private var entered = false
    private var released = false
    private var enteredWaiters: [CheckedContinuation<Void, Never>] = []
    private var releaseWaiters: [CheckedContinuation<Void, Never>] = []

    func waitUntilEntered() async {
        if entered { return }
        await withCheckedContinuation { enteredWaiters.append($0) }
    }

    func wait() async {
        entered = true
        let waiters = enteredWaiters
        enteredWaiters.removeAll(keepingCapacity: true)
        waiters.forEach { $0.resume() }
        if released { return }
        await withCheckedContinuation { releaseWaiters.append($0) }
    }

    func release() {
        released = true
        let waiters = releaseWaiters
        releaseWaiters.removeAll(keepingCapacity: true)
        waiters.forEach { $0.resume() }
    }
}

private struct PTBlockingStorageMigration: PTStorageMigration {
    let gate: PTMigrationGate
    let identifier = "phase-b-blocking-migration"
    let fromVersion = 0
    let toVersion = 1

    func migrate(using context: PTStorageMigrationContext) async throws {
        await gate.wait()
        try await context.write("migrated", Data("yes".utf8))
    }
}

private struct PTFailingStorageMigration: PTStorageMigration {
    let identifier = "phase-v9-failing-migration"
    let fromVersion = 0
    let toVersion = 1

    func migrate(using context: PTStorageMigrationContext) async throws {
        try await context.write("value", Data("temporary".utf8))
        throw PTStorageError.migrationFailed("fixture failure")
    }
}
