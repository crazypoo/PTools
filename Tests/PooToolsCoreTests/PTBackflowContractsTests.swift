import XCTest
@testable import PToolsCore

final class PTBackflowContractsTests: XCTestCase {
    func testTemporaryLeaseStoreNeverReportsAURLWhileAnotherLeaseIsActive() async {
        let store = PTTemporaryResourceLeaseStore()
        let url = URL(fileURLWithPath: "/tmp/ptools-media.bin")
        let firstDate = Date(timeIntervalSince1970: 100)
        let first = await store.acquire(url: url,
                                        ownerID: UUID(),
                                        ttl: 10,
                                        now: firstDate)
        let second = await store.acquire(url: url,
                                         ownerID: UUID(),
                                         ttl: 20,
                                         now: firstDate)
        XCTAssertNotNil(first)
        XCTAssertNotNil(second)

        let firstExpired = await store.reapExpired(now: Date(timeIntervalSince1970: 111))
        XCTAssertTrue(firstExpired.isEmpty)

        let allExpired = await store.reapExpired(now: Date(timeIntervalSince1970: 121))
        XCTAssertEqual(allExpired, [url])
    }

    func testNonIdempotentAdmissionRequiresExplicitResolutionForUnknownResult() async {
        let admission = PTNonIdempotentAdmission<String>()
        guard case .admitted(let token) = await admission.admit("payment") else {
            return XCTFail("first admission should be accepted")
        }
        guard case .rejectedInFlight = await admission.admit("payment") else {
            return XCTFail("duplicate in-flight work must be rejected")
        }
        let markedUnknown = await admission.resolve("payment", token: token, result: .unknown)
        XCTAssertTrue(markedUnknown)
        guard case .rejectedUnknownResult = await admission.admit("payment") else {
            return XCTFail("unknown work must not be retried implicitly")
        }
        let confirmed = await admission.confirmUnknown("payment", token: token)
        XCTAssertTrue(confirmed)
        guard case .rejectedCompleted = await admission.admit("payment") else {
            return XCTFail("completed work must remain closed")
        }
    }

    func testResourceDiagnosticsTracksMultipleResourcesAndActiveTasks() async {
        let diagnostics = PTResourceDiagnostics()
        let owner = UUID()
        await diagnostics.register(PTResourceUsageRecord(ownerID: owner,
                                                          resource: "image",
                                                          cost: 4,
                                                          activeTaskCount: 2))
        await diagnostics.register(PTResourceUsageRecord(ownerID: owner,
                                                          resource: "video",
                                                          cost: 8,
                                                          activeTaskCount: 1))

        let snapshot = await diagnostics.snapshot()
        XCTAssertEqual(snapshot.activeOwners, 1)
        XCTAssertEqual(snapshot.activeResources, 2)
        XCTAssertEqual(snapshot.activeTasks, 3)
        XCTAssertEqual(snapshot.totalCost, 12)

        await diagnostics.release(ownerID: owner, resource: "image")
        let remainingRecords = await diagnostics.recordsSnapshot()
        XCTAssertEqual(remainingRecords.count, 1)
    }

    func testFieldMergePreservesPendingLocalValueAndLetsRemoteNullClearWhenConfigured() {
        let policy = PTFieldMergePolicy(remoteNullClears: true, preservePendingLocal: true)
        let pending = PTFieldCandidate(value: PTFieldValue.value("draft"), version: 1, isPending: true)
        let remote = PTFieldCandidate<String>(value: .null, version: 2)
        let pendingResult = policy.resolve(local: pending, remote: remote)
        guard case .value("draft") = pendingResult.value else {
            return XCTFail("pending local value should win until the host resolves it")
        }

        let resolved = policy.resolve(local: .init(value: .value("old"), version: 1), remote: remote)
        guard case .null = resolved.value else {
            return XCTFail("a newer remote null should clear the field")
        }
    }

    func testDecimalSafetyRejectsInvalidDivisionAndKeepsExactDivisibility() throws {
        XCTAssertThrowsError(try PTDecimalSafety.divided(Decimal(1), by: .zero)) { error in
            XCTAssertEqual(error as? PTDecimalError, .divideByZero)
        }
        XCTAssertTrue(try PTDecimalSafety.isDivisible(Decimal(12), by: Decimal(3)))
        XCTAssertFalse(try PTDecimalSafety.isDivisible(Decimal(12), by: Decimal(5)))
        XCTAssertEqual(try PTDecimalSafety.rounded(Decimal(string: "1.235")!, scale: 2), Decimal(string: "1.24")!)
    }
}
