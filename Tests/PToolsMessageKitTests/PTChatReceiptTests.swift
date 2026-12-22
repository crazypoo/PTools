#if canImport(UIKit)
import UIKit
import XCTest
@testable import PooToolsMessageKit

final class PTChatReceiptTests: XCTestCase {
    @MainActor func testLegacyAndModernReceipt() {
        let model = PTChatListModel()
        model.creatorId = "me"
        let config = PTChatConfig()
        config.imOwnerId = "me"
        XCTAssertEqual(model.readStatus, .unknown)
        XCTAssertFalse(model.isRead)
        XCTAssertEqual(config.receiptPresentation(for: model).text, config.unreadStatusName)
        config.readStatusVisibility = .outgoingOnly
        XCTAssertEqual(config.readStatusHeight(for: model), 0)
        model.isRead = false
        XCTAssertEqual(model.readStatus, .unread)
        XCTAssertGreaterThan(config.readStatusHeight(for: model), 0)
        model.isRead = true
        XCTAssertEqual(config.receiptPresentation(for: model).text, config.readStatusName)
        model.messageStatus = .Sending
        XCTAssertEqual(config.readStatusHeight(for: model), 0)
        model.messageStatus = .Error
        XCTAssertEqual(config.readStatusHeight(for: model), 0)
        model.messageStatus = .Arrived
        model.creatorId = "other"
        XCTAssertEqual(config.readStatusHeight(for: model), 0)
    }

    @MainActor func testStableIdentityAndRevision() {
        let model = PTChatListModel(diffIdentifier: "local")
        let id = model.diffId
        let initial = model.diffHash
        model.msgId = "server"
        XCTAssertEqual(id, model.diffId)
        model.readStatus = .read
        XCTAssertNotEqual(initial, model.diffHash)
        XCTAssertFalse(model.applyReadReceipt(.init(status: .unread)))
        XCTAssertTrue(model.applyReadReceipt(.init(status: .unread), authoritative: true))
    }

    @MainActor func testDuplicateAndOutOfOrderReceipts() {
        let model = PTChatListModel()
        let receipt = PTChatReadReceipt(status: .read, readAt: 123, version: 2)
        XCTAssertTrue(model.applyReadReceipt(receipt))
        XCTAssertFalse(model.applyReadReceipt(receipt))
        XCTAssertFalse(model.applyReadReceipt(.init(status: .unread, version: 1), authoritative: true))
        XCTAssertEqual(model.readReceipt, receipt)
        XCTAssertNil(PTChatReadReceipt(status: .read, readCount: 5, recipientCount: 2).recipientCount)
    }

    @MainActor func testLateAckAndStaleAttempt() {
        let model = PTChatListModel()
        let first = model.beginSendAttempt(at: 100)
        XCTAssertTrue(model.applySendStatus(.Error, attempt: first))
        let second = model.beginSendAttempt(at: 101)
        XCTAssertNotEqual(first, second)
        XCTAssertFalse(model.applySendStatus(.Arrived, attempt: first))
        XCTAssertTrue(model.applySendStatus(.Error, attempt: second))
        XCTAssertTrue(model.applySendStatus(.Arrived, attempt: second))
        XCTAssertFalse(model.applySendStatus(.Error, attempt: second))
    }

    @MainActor func testTransportStateTransactionIsIndependentFromReceiptPresentation() {
        let model = PTChatListModel()
        model.messageType = .SystemMessage
        let attempt = model.beginSendAttempt(at: 100)
        XCTAssertFalse(model.supportsReadReceipt)

        XCTAssertTrue(model.applyStateChange(.send(.Arrived, attempt: attempt)))
        XCTAssertTrue(model.applyStateChange(.delivery(.delivered)))
        XCTAssertEqual(model.messageStatus, .Arrived)
        XCTAssertEqual(model.deliveryStatus, .delivered)

        XCTAssertFalse(model.applyStateChange(.receipt(.init(status: .read))))
    }

    @MainActor func testConfigurationIsolationAndBatchResults() {
        let a = PTChatConfig(), b = PTChatConfig()
        a.imOwnerId = "a"; b.imOwnerId = "b"
        a.readStatusVisibility = .outgoingOnly; b.readStatusVisibility = .outgoingOnly
        let model = PTChatListModel(diffIdentifier: "local")
        model.msgId = "server"; model.creatorId = "a"
        let view = PTChatView(configuration: a)
        view.chatDataArr = [model]
        let result = view.applyReadReceipts(["server": .init(status: .read), "missing": .init(status: .read)])
        XCTAssertEqual(result.changed, ["server"])
        XCTAssertEqual(result.missing, ["missing"])
        XCTAssertGreaterThan(a.readStatusHeight(for: model), 0)
        XCTAssertEqual(b.readStatusHeight(for: model), 0)
        XCTAssertTrue(view.configuration === a)
    }

    @MainActor func testDuplicateIDsAndOffscreenExpiration() {
        let config = PTChatConfig()
        config.managesSendTimeouts = true
        let view = PTChatView(configuration: config)
        let a = PTChatListModel(diffIdentifier: "a"), b = PTChatListModel(diffIdentifier: "b")
        a.msgId = "same"; b.msgId = "same"
        a.beginSendAttempt(at: Date().timeIntervalSince1970 - 1000)
        view.chatDataArr = [a, b]
        XCTAssertEqual(view.applyReadReceipts(["same": .init(status: .read)]).ambiguous, ["same"])
        XCTAssertNil(view.message(withID: "same"))
        view.rescheduleSendTimeouts()
        XCTAssertEqual(a.messageStatus, .Error)
        XCTAssertEqual(b.messageStatus, .Arrived)
    }

    @MainActor func testPaginationGeneration() {
        let view = PTChatView()
        let first = view.beginPagination()!
        XCTAssertNil(view.beginPagination())
        view.cancelPagination()
        let second = view.beginPagination()!
        view.finishPagination(generation: first, hasMore: false, succeeded: true)
        XCTAssertEqual(view.paginationState, .loading)
        view.finishPagination(generation: second, hasMore: false, succeeded: true)
        XCTAssertEqual(view.paginationState, .exhausted)
    }

    @MainActor func testOpaquePaginationRetryAndCommittedCycle() {
        let view = PTChatView()
        let a = PTChatPageToken("a")
        let b = PTChatPageToken("b")
        let first = view.beginPagination(pageToken: a)!
        view.finishPagination(generation: first, hasMore: true, succeeded: false)
        let retry = view.beginPagination(pageToken: a)!
        XCTAssertNotEqual(first, retry)
        view.finishPagination(generation: first, hasMore: false, succeeded: true)
        XCTAssertEqual(view.paginationState, .loading)
        view.finishPagination(generation: retry, hasMore: true, succeeded: true, nextPageToken: b)
        XCTAssertEqual(view.currentPaginationPageToken, b)
        XCTAssertNil(view.beginPagination(pageToken: a))
        let next = view.beginPagination()!
        view.finishPagination(generation: next, hasMore: true, succeeded: true, nextPageToken: a)
        XCTAssertEqual(view.paginationState, .failed)
        XCTAssertEqual(view.currentPaginationPageToken, b)
        XCTAssertNotNil(view.beginPagination())
        view.cancelPagination()
        XCTAssertNotNil(view.beginPagination(pageToken: a))
    }

    @MainActor func testBatchStressFixtures() {
        for count in [100, 1000, 5000] {
            let config = PTChatConfig()
            config.showReadStatus = false
            let view = PTChatView(configuration: config)
            let models = (0..<count).map { index -> PTChatListModel in
                let model = PTChatListModel(diffIdentifier: "local-\(index)")
                model.msgId = "message-\(index)"
                model.creatorId = "owner"
                model.messageType = index.isMultiple(of: 7) ? .Media : .Text
                model.msgContent = "Fixture \(index)"
                return model
            }
            view.chatDataArr = models
            let ids = models.map(\.msgId)
            let changed = view.updateReadStatus(messageIds: ids, status: .read)
            XCTAssertEqual(changed.count, count)
            XCTAssertTrue(view.updateReadStatus(messageIds: ids, status: .read).isEmpty)
            XCTAssertTrue(models.allSatisfy(\.isRead))
        }
    }

    @MainActor func testTextMetricsBoundedWidth() {
        let config = PTChatConfig()
        let width: CGFloat = 320
        let a = config.textMetrics(for: "Hello", outgoing: true, containerWidth: width)
        let b = config.textMetrics(for: "Hello", outgoing: true, containerWidth: width)
        XCTAssertEqual(a.height, b.height)
        XCTAssertLessThanOrEqual(a.width, config.availableContentWidth(containerWidth: width))
        config.clearMessageLayoutCache()
    }

    @MainActor func testLastOutgoingAndSystemVisibility() {
        let model = PTChatListModel()
        let config = PTChatConfig()
        config.readStatusVisibility = .lastOutgoingOnly
        config.imOwnerId = "me"
        model.creatorId = "me"
        model.readStatus = .read
        XCTAssertEqual(config.readStatusHeight(for: model, isLastOutgoing: false), 0)
        XCTAssertGreaterThan(config.readStatusHeight(for: model, isLastOutgoing: true), 0)
        model.messageType = .Typing
        XCTAssertEqual(config.readStatusHeight(for: model), 0)
    }
}
#endif
