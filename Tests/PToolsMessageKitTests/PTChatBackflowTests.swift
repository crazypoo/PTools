#if canImport(UIKit)
import UIKit
import XCTest
@testable import PooToolsMessageKit

final class PTChatBackflowTests: XCTestCase {
    func testPureMergeKeepsStableIdentityAndDoesNotRegressAttempt() {
        let identity = PTChatMessageIdentity(localID: "local-1", serverID: "server-1",
                                             timestamp: 100, conversationID: "conversation", attempt: 2)
        let pending = PTChatMessageValue(identity: identity, sendStatus: .Sending,
                                         source: .live, sequence: 2)
        let ack = PTChatMessageValue(identity: .init(localID: "local-1", serverID: "server-1",
                                                     timestamp: 100, conversationID: "conversation"), sendStatus: .Arrived,
                                     deliveryStatus: .delivered, source: .acknowledgement, sequence: 3)
        let stale = PTChatMessageValue(identity: PTChatMessageIdentity(localID: "local-1",
                                                                        serverID: "server-1",
                                                                        timestamp: 100,
                                                                        conversationID: "conversation",
                                                                        attempt: 1),
                                       sendStatus: .Error, source: .history, sequence: 1)

        let result = PTChatMessageMerger.merge(existing: [pending], incoming: [stale, ack])
        XCTAssertEqual(result.messages.count, 1)
        XCTAssertEqual(result.messages[0].identity.localID, "local-1")
        XCTAssertEqual(result.messages[0].sendStatus, .Arrived)
        XCTAssertEqual(result.messages[0].deliveryStatus, .delivered)
        XCTAssertGreaterThanOrEqual(result.conflicts.count, 1)
    }

    func testSameTimestampDifferentStableIDsRemainDistinct() {
        let first = PTChatMessageValue(identity: .init(localID: "b", timestamp: 10), sequence: 1)
        let second = PTChatMessageValue(identity: .init(localID: "a", timestamp: 10), sequence: 1)
        let result = PTChatMessageMerger.merge(existing: [], incoming: [first, second])
        XCTAssertEqual(result.messages.map { $0.identity.localID }, ["a", "b"])
    }

    func testOpaquePageTokenAndAtomicInMemoryTransaction() async throws {
        let values = (0..<3).map {
            PTChatMessageValue(identity: .init(localID: "\($0)", timestamp: Double($0 + 1)), sequence: UInt64($0))
        }
        let repository = PTInMemoryChatMessagePersistence(messages: values)
        let first = try await repository.fetchPage(.init(conversationID: "c", limit: 1))
        XCTAssertEqual(first.messages.map { $0.identity.localID }, ["0"])
        XCTAssertTrue(first.hasMore)
        XCTAssertNotNil(first.nextToken)
        let second = try await repository.fetchPage(.init(conversationID: "c", pageToken: first.nextToken, limit: 1))
        XCTAssertEqual(second.messages.map { $0.identity.localID }, ["1"])
        let transaction = PTChatMessageTransaction(operations: [
            .upsert(.init(identity: .init(localID: "3", timestamp: 4), sequence: 3))
        ])
        let committed = try await repository.perform(transaction)
        XCTAssertEqual(committed.messages.count, 4)
    }

    @MainActor func testTypedCustomRegistrationAndUnknownDowngradeContract() {
        let registry = PTChatCustomMessageRegistry()
        XCTAssertEqual(registry.register(typeID: "order-card", cellIdentifier: "OrderCell"), .registered)
        XCTAssertEqual(registry.register(typeID: "order-card", cellIdentifier: "OtherCell"), .conflict)
        XCTAssertEqual(registry.registration(for: "missing"), nil)
        let context = PTChatCustomMessageContext(stableID: "local", scopeID: UUID(),
                                                  bindingGeneration: 2, typeID: "order-card")
        XCTAssertEqual(context.typeID.rawValue, "order-card")
    }

    func testWindowRetainsRequiredRowsAndAttachmentLocalPath() {
        let values = (0..<5).map {
            PTChatMessageValue(identity: .init(localID: "\($0)", timestamp: Double($0 + 1)), sequence: UInt64($0))
        }
        let plan = PTChatMessageWindowPlanner.plan(messages: values, policy: .keepLast(2),
                                                   visibleIDs: ["1"], pendingIDs: ["0"],
                                                   anchor: .init(stableID: "1", offset: 8))
        XCTAssertTrue(Set(plan.retained.map { $0.identity.stableID }).isSuperset(of: ["0", "1"]))
        XCTAssertEqual(plan.anchor?.stableID, "1")

        let local = PTChatAttachmentValue(localPath: "/tmp/message.bin")
        let remote = PTChatAttachmentValue(remoteID: "remote-1", remoteURL: "https://example.invalid/a")
        let merged = PTChatMessageMerger.mergeAttachment(local: local, remote: remote)
        XCTAssertEqual(merged?.localPath, "/tmp/message.bin")
        XCTAssertEqual(merged?.remoteID, "remote-1")
    }

    @MainActor func testSharedResourceBudgetAndCustomAttachmentLease() {
        let budget = PTChatResourceBudget(maximumCost: 3)
        let registry = PTChatAttachmentResourceRegistry(budget: budget)
        XCTAssertTrue(registry.register(identifier: "video", cost: 2))
        let first = registry.acquire(identifier: "video")
        XCTAssertNotNil(first)
        XCTAssertNil(registry.acquire(identifier: "video"))
        XCTAssertEqual(budget.activeCost, 2)
        XCTAssertTrue(registry.release(first))
        XCTAssertEqual(budget.activeCost, 0)
    }

    func testLayoutCacheKeyIncludesVersionWidthFontAndLocale() {
        let base = PTChatLayoutCacheKey(content: "body", contentVersion: 1, width: 320,
                                        font: "body-17", localeIdentifier: "en_US")
        XCTAssertNotEqual(base, .init(content: "body", contentVersion: 2, width: 320,
                                      font: "body-17", localeIdentifier: "en_US"))
        XCTAssertNotEqual(base, .init(content: "body", contentVersion: 1, width: 321,
                                      font: "body-17", localeIdentifier: "en_US"))
        XCTAssertNotEqual(base, .init(content: "body", contentVersion: 1, width: 320,
                                      font: "body-17", localeIdentifier: "zh_CN"))
    }
}
#endif
