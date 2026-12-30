import Dispatch
import XCTest
import PToolsDebugCore
import PToolsDebugMetricsCore

final class PTDebugCoreTests: XCTestCase {
    func testSceneOwnersOnlyActivateAndDeactivateAtFirstAndLastOwner() {
        var ledger = PTDebugSessionOwnerLedger()
        XCTAssertEqual(ledger.acquire(""), .unchanged)
        XCTAssertEqual(ledger.acquire("scene-A"), .activate)
        XCTAssertEqual(ledger.acquire("scene-A"), .unchanged)
        XCTAssertEqual(ledger.acquire("scene-B"), .retained)
        XCTAssertEqual(ledger.count, 2)
        XCTAssertEqual(ledger.release("scene-A"), .retained)
        XCTAssertEqual(ledger.release("scene-B"), .deactivate)
        XCTAssertEqual(ledger.release("scene-B"), .unchanged)
        XCTAssertTrue(ledger.isEmpty)
    }

    func testGlobalStopClearsAllOwners() {
        var ledger = PTDebugSessionOwnerLedger()
        _ = ledger.acquire("a")
        _ = ledger.acquire("b")
        XCTAssertTrue(ledger.reset())
        XCTAssertFalse(ledger.reset())
        XCTAssertEqual(ledger.acquire("c"), .activate)
    }

    func testCapabilityLeasesAreIndependentAndSceneScoped() {
        var ledger = PTDebugCapabilityLeaseLedger()
        let sessionA = UUID()
        let sessionB = UUID()
        let consoleA = PTDebugCapabilityLeaseKey(owner: "a", sceneID: "scene-a",
                                                 sessionID: sessionA, capability: .console)
        let consoleB = PTDebugCapabilityLeaseKey(owner: "b", sceneID: "scene-b",
                                                 sessionID: sessionB, capability: .console)
        let networkA = PTDebugCapabilityLeaseKey(owner: "a", sceneID: "scene-a",
                                                 sessionID: sessionA, capability: .network)
        XCTAssertEqual(ledger.acquire(consoleA), .activate)
        XCTAssertEqual(ledger.acquire(consoleB), .retained)
        XCTAssertEqual(ledger.acquire(networkA), .activate)
        XCTAssertEqual(ledger.ownerCount, 2)
        XCTAssertEqual(ledger.activeCapabilities, [.console, .network])
        XCTAssertEqual(ledger.release(consoleA), .retained)
        XCTAssertEqual(ledger.release(consoleB), .deactivate)
        XCTAssertTrue(ledger.hasLease(for: .network))
        ledger.removeAll(for: "a")
        XCTAssertTrue(ledger.activeCapabilities.isEmpty)
    }

    func testCapabilityPolicyKeepsAutomaticStartupConsoleOnly() {
        let policy = PTDebugCapabilityPolicy.safeDefault
        XCTAssertTrue(policy.permits(.console, automatic: true))
        XCTAssertFalse(policy.permits(.network, automatic: true))
        XCTAssertFalse(policy.permits(.studio, automatic: true))
        XCTAssertTrue(policy.permits(.studio, automatic: false))
        XCTAssertTrue(PTDebugPrivacyMatrix(policy: policy).isAllowed(.localView, capability: .console))
    }

    func testConfigurationValidationRejectsNonFiniteAndOutOfRangeValues() {
        XCTAssertEqual(PTDebugConfigurationValidation.finite(.infinity, fallback: 7.5), 7.5)
        XCTAssertEqual(PTDebugConfigurationValidation.bounded(200, fallback: 12, range: 1...96), 12)
        XCTAssertNil(PTDebugConfigurationValidation.optionalBounded(.nan, range: 0...1))
        XCTAssertEqual(PTDebugConfigurationValidation.optionalBounded(0.5, range: 0...1), 0.5)
    }

    @MainActor
    func testEventCenterAssignsMonotonicSequenceAndReportsGapMetadata() {
        let center = PTDebugEventCenter.shared
        center.resetHistory()
        center.publish(PTDebugEvent(name: "one", source: "test"))
        center.publish(PTDebugEvent(name: "two", source: "test"))
        let result = center.read(after: 0, limit: 10)
        XCTAssertEqual(result.events.map(\.sequence), [1, 2])
        XCTAssertEqual(result.nextSequence, 3)
        XCTAssertFalse(result.hasGap)
    }

    func testFileLeaseRejectsTraversalAndReleasesOnlyOwnedFile() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("pt-debug-lease-\(UUID().uuidString)")
        let store = PTDebugFileLeaseStore(rootURL: root)
        let lease = try await store.create(relativePath: "reports/sample.txt", data: Data("safe".utf8))
        XCTAssertTrue(FileManager.default.fileExists(atPath: root.appendingPathComponent("reports/sample.txt").path))
        do {
            _ = try await store.create(relativePath: "../outside.txt", data: Data())
            XCTFail("path traversal must be rejected")
        } catch {
            XCTAssertEqual(error as? PTDebugFileLeaseError, .invalidRelativePath)
        }
        try await store.release(lease)
        XCTAssertFalse(FileManager.default.fileExists(atPath: root.appendingPathComponent("reports/sample.txt").path))
        try? FileManager.default.removeItem(at: root)
    }

    func testFileLeaseDoesNotDeleteAReplacementAtTheSamePath() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("pt-debug-lease-replacement-\(UUID().uuidString)")
        let store = PTDebugFileLeaseStore(rootURL: root)
        let fileURL = root.appendingPathComponent("reports/sample.txt")
        let lease = try await store.create(relativePath: "reports/sample.txt", data: Data("owned".utf8))
        try FileManager.default.removeItem(at: fileURL)
        try Data("external".utf8).write(to: fileURL)

        do {
            try await store.release(lease)
            XCTFail("a lease must not delete a replacement file")
        } catch {
            XCTAssertEqual(error as? PTDebugFileLeaseError, .staleLease)
        }
        XCTAssertEqual(try Data(contentsOf: fileURL), Data("external".utf8))
        try? FileManager.default.removeItem(at: root)
    }

    func testRingBufferRolloverAndLatestValue() {
        var ring = PTDebugRingBuffer<Int>(capacity: 3)
        XCTAssertNil(ring.latestValue)
        XCTAssertFalse(ring.append(1))
        XCTAssertFalse(ring.append(2))
        XCTAssertFalse(ring.append(3))
        XCTAssertTrue(ring.append(4))
        XCTAssertTrue(ring.append(5))
        XCTAssertEqual(ring.count, 3)
        XCTAssertEqual(ring.latestValue, 5)
        XCTAssertEqual(ring.orderedValues, [3, 4, 5])
    }

    func testRingBufferOneElementCapacityIsBounded() {
        var ring = PTDebugRingBuffer<Int>(capacity: 0)
        XCTAssertFalse(ring.append(1))
        XCTAssertTrue(ring.append(2))
        XCTAssertEqual(ring.orderedValues, [2])
        XCTAssertEqual(ring.latestValue, 2)
    }

    func testRingBufferEnforcesEstimatedBytesAndCountsDrops() {
        var ring = PTDebugRingBuffer<String>(capacity: 10, maxBytes: 5)
        XCTAssertFalse(ring.append("aa", estimatedBytes: 2))
        XCTAssertFalse(ring.append("bb", estimatedBytes: 2))
        XCTAssertTrue(ring.append("cc", estimatedBytes: 2))
        XCTAssertEqual(ring.orderedValues, ["bb", "cc"])
        XCTAssertEqual(ring.droppedCount, 1)
        XCTAssertLessThanOrEqual(ring.estimatedByteCount, 5)
    }
    @MainActor
    func testConsoleEventObserversAreTokenScoped() {
        let center = PTDebugEventCenter.shared
        var seen: [String] = []
        let token = center.addObserver { seen.append($0.name) }
        center.publish(PTDebugEvent(name: "ping", source: "unit"))
        center.removeObserver(token)
        center.publish(PTDebugEvent(name: "ignored", source: "unit"))
        XCTAssertEqual(seen, ["ping"])
    }

    func testMetricsTimelineGeometryRemainsBoundedAndPositionStable() {
        let geometry = PTDebugTimelineGeometry(
            viewportWidth: 300, duration: 10, zoom: 1,
            visibleTrackCount: 3)
        XCTAssertEqual(geometry.contentWidth, 1_240)
        XCTAssertEqual(geometry.contentHeight, 144)
        XCTAssertEqual(PTDebugTimelineGeometry.xPosition(
            elapsed: 5, contentWidth: 1_240, duration: 10), 620)
        let zero = PTDebugTimelineGeometry(
            viewportWidth: 300, duration: 0, zoom: .nan,
            visibleTrackCount: 0)
        XCTAssertEqual(zero.contentWidth, 300)
        XCTAssertEqual(zero.contentHeight, 48)
    }

    // PR42: a non-gating, reproducible 100/500/1000 ring/geometry
    // microbenchmark. It is not an on-device FPS or Mac Studio UI result.
    func testDebugMetricsBoundedWorkloadMatrix() {
        for capacity in [100, 500, 1_000] {
            var elapsedMS: [Double] = []
            for _ in 0..<5 {
                let start = DispatchTime.now().uptimeNanoseconds
                var ring = PTDebugRingBuffer<Int>(capacity: capacity)
                for value in 0..<(capacity + 64) { ring.append(value) }
                let geometry = PTDebugTimelineGeometry(
                    viewportWidth: 320,
                    duration: TimeInterval(capacity) / 10,
                    zoom: 1,
                    visibleTrackCount: 3)
                XCTAssertEqual(ring.count, capacity)
                XCTAssertEqual(ring.latestValue, capacity + 63)
                XCTAssertEqual(ring.orderedValues.first, 64)
                XCTAssertEqual(geometry.contentHeight, 144)
                let end = DispatchTime.now().uptimeNanoseconds
                elapsedMS.append(Double(end - start) / 1_000_000)
            }
            let ordered = elapsedMS.sorted()
            print("PR42_METRICS_CORE capacity=\(capacity) medianMS=\(ordered[2]) p95MS=\(ordered[4])")
        }
    }

    func testDashboardSnapshotBuildsDeterministicModuleAndTimelineProjection() {
        let event = PTDebugEvent(name: "debug.lifecycle", source: "test",
                                 payload: ["state": "running"], sequence: 4)
        let events = PTDebugEventReadResult(events: [event],
                                            firstAvailableSequence: 4,
                                            nextSequence: 5,
                                            droppedCount: 0)
        let lifecycle = PTDebugLifecycleSnapshot(state: .running,
                                                 generation: 9,
                                                 activeCapabilities: [.console])
        let snapshot = PTDebugDashboardSnapshot.make(lifecycle: lifecycle, events: events)
        XCTAssertEqual(snapshot.health, "healthy")
        XCTAssertEqual(snapshot.timeline.first?.sequence, 4)
        XCTAssertEqual(snapshot.modules.first?.id, "console")
        XCTAssertEqual(snapshot.modules.first?.state, .running)
    }

    func testEnvironmentSettingsRollbackUsesAnOptimisticFence() {
        var store = PTDebugEnvironmentSettingsStore()
        let change = store.apply(PTDebugEnvironmentSettings(maximumLogBytes: 64_000))
        XCTAssertTrue(store.rollback(change))
        XCTAssertEqual(store.current.maximumLogBytes, 1_000_000)

        let newer = store.apply(PTDebugEnvironmentSettings(maximumLogBytes: 128_000))
        _ = store.apply(PTDebugEnvironmentSettings(maximumLogBytes: 256_000))
        XCTAssertFalse(store.rollback(newer))
        XCTAssertEqual(store.current.maximumLogBytes, 256_000)
    }

    func testDiagnosticPackageWriterRequiresRedactedBoundedOwnedFiles() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("pt-debug-package-\(UUID().uuidString)")
        let writer = PTDebugDiagnosticPackageWriter(rootURL: root, maximumBytes: 100_000)
        let selection = PTDebugDiagnosticPackageSelection(includedSections: [.metadata, .logs],
                                                          maximumBytes: 100_000)
        let lease = try await writer.write(
            selection: selection,
            sections: [
                .init(kind: .metadata, content: .init("safe")),
                .init(kind: .logs, content: .init("Authorization: [REDACTED]"))
            ])
        XCTAssertTrue(FileManager.default.fileExists(atPath: root.appendingPathComponent(lease.relativePath).path))
        try await writer.release(lease)
        XCTAssertFalse(FileManager.default.fileExists(atPath: root.appendingPathComponent(lease.relativePath).path))
        try? FileManager.default.removeItem(at: root)

        let typed = PTDebugRedactedDiagnosticContent("password=secret")
        XCTAssertFalse(typed.value.contains("secret"))
        let secondLease = try await writer.write(selection: selection,
                                                 sections: [.init(kind: .metadata, content: typed),
                                                            .init(kind: .logs, content: .init("safe"))])
        try await writer.release(secondLease)
    }

    func testEnvironmentRollbackRejectsABAAfterRevisionChanges() {
        var store = PTDebugEnvironmentSettingsStore()
        let first = store.apply(PTDebugEnvironmentSettings(maximumLogBytes: 64_000))
        _ = store.apply(PTDebugEnvironmentSettings(maximumLogBytes: 1_000_000))
        XCTAssertFalse(store.rollback(first))
        XCTAssertEqual(store.current.maximumLogBytes, 1_000_000)
    }

    func testEnvironmentSettingsDecodingClampsAndRejectsUnknownCapability() throws {
        let payload = Data(#"{"maximumLogBytes":1,"maximumTimelineEvents":999999999,"maximumNetworkRecords":-1,"enabledCapabilities":["console"]}"#.utf8)
        let decoded = try JSONDecoder().decode(PTDebugEnvironmentSettings.self, from: payload)
        XCTAssertEqual(decoded.maximumLogBytes, 16_384)
        XCTAssertEqual(decoded.maximumTimelineEvents, 100_000)
        XCTAssertEqual(decoded.maximumNetworkRecords, 16)
        XCTAssertEqual(decoded.enabledCapabilities, [.console])

        let unknown = Data(#"{"enabledCapabilities":["futureCapability"]}"#.utf8)
        XCTAssertThrowsError(try JSONDecoder().decode(PTDebugEnvironmentSettings.self, from: unknown))
    }

    func testEnvironmentRollbackRequiresExactReceiptAndPolicySnapshot() {
        var store = PTDebugEnvironmentSettingsStore()
        let beforePolicy = PTDebugCapabilityPolicy.safeDefault
        let afterPolicy = PTDebugCapabilityPolicy(manuallyAllowed: [.console],
                                                  automaticallyAllowed: [.console],
                                                  access: beforePolicy.access)
        let after = PTDebugEnvironmentSettings(enabledCapabilities: [.console])
        let change = store.apply(after, beforePolicy: beforePolicy, afterPolicy: afterPolicy)
        let forged = PTDebugEnvironmentChange(id: change.id,
                                              ownerID: change.ownerID,
                                              beforeRevision: change.beforeRevision,
                                              afterRevision: change.afterRevision,
                                              before: PTDebugEnvironmentSettings(maximumLogBytes: 16_384),
                                              after: change.after,
                                              beforePolicy: change.beforePolicy,
                                              afterPolicy: change.afterPolicy)
        XCTAssertFalse(store.rollback(forged))
        XCTAssertTrue(store.rollback(change))
    }

    func testEnvironmentSynchronizeInvalidatesRollbackReceipts() {
        var store = PTDebugEnvironmentSettingsStore()
        let change = store.apply(PTDebugEnvironmentSettings(maximumLogBytes: 64_000))
        store.synchronize(PTDebugEnvironmentSettings(maximumLogBytes: 128_000))
        XCTAssertFalse(store.rollback(change))
        XCTAssertEqual(store.current.maximumLogBytes, 128_000)
    }

    func testDiagnosticPackageRequiresExactlyOneMetadataSection() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("pt-debug-package-metadata-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let writer = PTDebugDiagnosticPackageWriter(rootURL: root)
        let selection = PTDebugDiagnosticPackageSelection(includedSections: [.logs])
        do {
            _ = try await writer.write(selection: selection,
                                       sections: [.init(kind: .logs, content: .init("safe"))])
            XCTFail("metadata must be required")
        } catch let error as PTDebugDiagnosticPackageError {
            XCTAssertEqual(error, .missingMetadata)
        }
    }

    @MainActor
    func testDebugEventReadUsesEpochAndExplicitEvictionGap() {
        let center = PTDebugEventCenter.shared
        center.resetHistory()
        center.updateMaximumHistoryCount(1)
        center.publish(PTDebugEvent(name: "debug.lifecycle", source: "test"))
        let firstEpoch = center.read(after: 0).epoch
        center.publish(PTDebugEvent(name: "network.request", source: "test"))
        let evicted = center.read(after: 0)
        XCTAssertEqual(evicted.epoch, firstEpoch)
        XCTAssertTrue(evicted.hasGap)

        center.resetHistory()
        let reset = center.read(after: 0)
        XCTAssertNotEqual(reset.epoch, firstEpoch)
        center.updateMaximumHistoryCount(2_048)
    }

}
