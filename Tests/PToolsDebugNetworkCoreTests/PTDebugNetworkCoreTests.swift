import Foundation
import XCTest
@testable import PToolsDebugNetworkCore

final class PTDebugNetworkCoreTests: XCTestCase {
    private func record(_ id: UUID = UUID(), status: Int? = nil) -> PTNetworkCaptureRecord {
        let now = Date()
        return PTNetworkCaptureRecord(
            id: id,
            request: PTNetworkRequestSnapshot(
                url: URL(string: "https://example.org/path?token=secret")!,
                method: "GET",
                headers: ["Authorization": "Bearer secret"],
                startedAt: now),
            response: status.map { PTNetworkCaptureResponseSnapshot(statusCode: $0) },
            timing: PTNetworkTiming(startedAt: now),
            source: .urlProtocol,
            completion: status == nil ? nil : .completed,
            phase: status == nil ? .created : .finalized)
    }

    func testCaptureStoreDeduplicatesAndPreservesSequence() async {
        let store = PTNetworkCaptureStore(maxRecords: 3)
        let id = UUID()
        let first = await store.insert(record(id))
        let duplicate = await store.insert(record(id))
        XCTAssertEqual(first.id, duplicate.id)
        XCTAssertEqual(first.sequence, duplicate.sequence)
        let firstCount = await store.summaries().count
        XCTAssertEqual(firstCount, 1)
        _ = await store.insert(record())
        let secondCount = await store.summaries().count
        XCTAssertEqual(secondCount, 2)
    }

    func testExactlyOnceFinalizeAndClear() async {
        let store = PTNetworkCaptureStore()
        let current = await store.insert(record())
        let timing = PTNetworkTiming(startedAt: current.timing.startedAt, endedAt: Date())
        let success = await store.finalize(
            id: current.id, response: PTNetworkCaptureResponseSnapshot(statusCode: 200),
            timing: timing, metrics: nil, error: nil, completion: .completed)
        let repeated = await store.finalize(
            id: current.id, response: PTNetworkCaptureResponseSnapshot(statusCode: 500),
            timing: timing, metrics: nil, error: nil, completion: .failed)
        XCTAssertTrue(success)
        XCTAssertFalse(repeated)
        let response = await store.record(id: current.id)?.response
        XCTAssertEqual(response?.statusCode, 200)
        await store.clear()
        let empty = await store.summaries()
        XCTAssertTrue(empty.isEmpty)
    }

    func testPrivacyRedactionOccursBeforeConsumerProjection() {
        let secret = record()
        let sanitized = secret.redacted()
        XCTAssertEqual(sanitized.request.headers["Authorization"], "[REDACTED]")
        XCTAssertFalse(sanitized.request.url.absoluteString.contains("secret"))
    }

    func testPrivacyRedactionFailsClosedForUnknownBodyAndFilePath() throws {
        let policy = PTNetworkPrivacyPolicy.default
        XCTAssertEqual(policy.redact(Data("token=secret".utf8), mimeType: nil),
                       PTNetworkPrivacyPolicy.redactedBinaryMarker)

        let externalURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("pt602-external-body-\(UUID().uuidString)")
        try Data("secret".utf8).write(to: externalURL)
        defer { try? FileManager.default.removeItem(at: externalURL) }

        let redacted = policy.redact(.file(url: externalURL, preview: nil, totalBytes: 6), mimeType: nil)
        if case .file = redacted {
            XCTFail("redaction must not export a live file URL")
        }
    }

    func testPendingRecordsParticipateInStoreBudget() async {
        let store = PTNetworkCaptureStore(maxRecords: 2)
        _ = await store.insert(record())
        _ = await store.insert(record())
        _ = await store.insert(record())
        let summaries = await store.summaries()
        XCTAssertLessThanOrEqual(summaries.count, 2)
        let dropped = await store.currentDroppedRecordCount()
        XCTAssertGreaterThan(dropped, 0)
    }

    func testStoreDoesNotDeleteUnclaimedExternalBodyFile() async throws {
        let externalURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("pt602-external-store-body-\(UUID().uuidString)")
        try Data("do not delete".utf8).write(to: externalURL)
        defer { try? FileManager.default.removeItem(at: externalURL) }

        let now = Date()
        let capture = PTNetworkCaptureRecord(
            request: PTNetworkRequestSnapshot(url: URL(string: "https://example.org")!,
                                              body: .file(url: externalURL, preview: nil, totalBytes: 13),
                                              startedAt: now),
            timing: PTNetworkTiming(startedAt: now),
            source: .urlProtocol,
            phase: .finalized)
        let store = PTNetworkCaptureStore(maxRecords: 1)
        _ = await store.insert(capture)
        await store.clear()
        XCTAssertTrue(FileManager.default.fileExists(atPath: externalURL.path))
    }

    func testBodyPolicyClampsUnreasonableConfiguration() {
        let policy = PTNetworkBodyCapturePolicy(memoryPreviewLimit: Int.max,
                                                 fileThreshold: Int.max,
                                                 absoluteCaptureLimit: Int.max,
                                                 totalStoreMemoryBudget: Int.max)
        XCTAssertLessThanOrEqual(policy.memoryPreviewLimit, 8 * 1024 * 1024)
        XCTAssertLessThanOrEqual(policy.fileThreshold, 64 * 1024 * 1024)
        XCTAssertLessThanOrEqual(policy.absoluteCaptureLimit, 128 * 1024 * 1024)
    }

    func testBoundedUIStreamDropsStaleEventsButKeepsLatestSnapshot() async {
        let store = PTNetworkCaptureStore(maxRecords: 32)
        let changes = await store.changes(bufferingNewest: 4)
        let subscribers = await store.activeChangeSubscriberCount()
        XCTAssertEqual(subscribers, 1)
        let ids = (0..<10).map { _ in UUID() }
        for id in ids { _ = await store.insert(record(id)) }

        // A slow UI has four notifications, never ten queued snapshots, and a
        // resync marker makes the dropped delta explicit.
        var iterator = changes.makeAsyncIterator()
        var buffered: [PTNetworkCaptureChange] = []
        for _ in 0..<4 {
            if let change = await iterator.next() { buffered.append(change) }
        }
        XCTAssertTrue(buffered.contains(.resyncRequired))
        let latest = await store.summaries()
        XCTAssertEqual(latest.count, 10)
        XCTAssertEqual(latest.last?.id, ids[9])
    }

    func testCaptureGenerationRejectsOldRecordsAfterRestart() async {
        let store = PTNetworkCaptureStore()
        let generationA = PTNetworkCaptureGenerationRegistry.start()
        PTNetworkCaptureGenerationRegistry.stop()
        let generationB = PTNetworkCaptureGenerationRegistry.start()
        defer { PTNetworkCaptureGenerationRegistry.stop() }

        let oldRecord = await store.insertIfCurrent(record(), generation: generationA)
        XCTAssertNil(oldRecord)

        let newRecord = await store.insertIfCurrent(record(), generation: generationB)
        XCTAssertNotNil(newRecord)
        let count = await store.summaries().count
        XCTAssertEqual(count, 1)
    }

    func testStaleGenerationCannotRemoveOrReplaceNewerDuplicate() async {
        let store = PTNetworkCaptureStore()
        let id = UUID()
        let generationA = PTNetworkCaptureGenerationRegistry.start()
        PTNetworkCaptureGenerationRegistry.stop()
        let generationB = PTNetworkCaptureGenerationRegistry.start()
        defer { PTNetworkCaptureGenerationRegistry.stop() }

        let newer = PTNetworkCaptureRecord(id: id,
                                           request: PTNetworkRequestSnapshot(url: URL(string: "https://example.org/new")!),
                                           timing: PTNetworkTiming(startedAt: .now),
                                           source: .urlProtocol,
                                           phase: .finalized,
                                           captureGeneration: generationB)
        _ = await store.insert(newer)

        let stale = PTNetworkCaptureRecord(id: id,
                                           request: PTNetworkRequestSnapshot(url: URL(string: "https://example.org/old")!),
                                           timing: PTNetworkTiming(startedAt: .now),
                                           source: .urlProtocol,
                                           phase: .finalized,
                                           captureGeneration: generationA)
        let staleResult = await store.insertIfCurrent(stale, generation: generationA)
        XCTAssertNil(staleResult)

        let retained = await store.record(id: id)
        XCTAssertEqual(retained?.request.url.absoluteString, "https://example.org/new")
        let summaryCount = await store.summaries().count
        XCTAssertEqual(summaryCount, 1)
    }

}
