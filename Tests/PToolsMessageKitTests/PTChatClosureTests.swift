#if canImport(UIKit)
import UIKit
import XCTest
@testable import PooToolsMessageKit

final class PTChatClosureTests: XCTestCase {
    @MainActor func testReceiptPresentationMatrix() {
        let config = PTChatConfig()
        config.imOwnerId = "owner"
        config.readStatusVisibility = .outgoingOnly
        config.readStatusWrapsText = true
        config.readStatusScalesWithDynamicType = true
        config.readStatusTextProvider = { _ in String(repeating: "已读状态 Reader confirmed القراءة ", count: 10) }
        let model = PTChatListModel()
        model.creatorId = "owner"
        model.readStatus = .read
        let standard = UITraitCollection(preferredContentSizeCategory: .large)
        let accessible = UITraitCollection(preferredContentSizeCategory: .accessibilityExtraExtraExtraLarge)
        let narrow = config.receiptPresentation(for: model, containerWidth: 180, traits: standard)
        let wide = config.receiptPresentation(for: model, containerWidth: 700, traits: standard)
        let large = config.receiptPresentation(for: model, containerWidth: 180, traits: accessible)
        XCTAssertGreaterThan(narrow.height, wide.height)
        XCTAssertGreaterThan(large.height, narrow.height)
        XCTAssertGreaterThan(large.font.pointSize, narrow.font.pointSize)
        XCTAssertEqual(narrow.accessibilityText, narrow.text)
        config.readStatusDisplayMode = .icon
        let icon = config.receiptPresentation(for: model, containerWidth: 180, traits: accessible)
        XCTAssertNotNil(icon.image)
        XCTAssertNil(icon.text)
        XCTAssertNotNil(icon.accessibilityText)
        config.readStatusDisplayMode = .hidden
        let hidden = config.receiptPresentation(for: model, containerWidth: 180, traits: accessible)
        XCTAssertTrue(hidden.isHidden)
        XCTAssertEqual(hidden.spacing, 0)
        XCTAssertNil(hidden.accessibilityText)
    }

    @MainActor func testPhysicalDirectionAndPaneWidths() {
        let config = PTChatConfig()
        config.imOwnerId = "owner"
        config.mirrorsMessageDirectionInRTL = true
        let model = PTChatListModel()
        model.creatorId = "owner"
        let cell = PTChatBaseCell(frame: CGRect(x: 0, y: 0, width: 180, height: 200))
        cell.chatConfiguration = config
        cell.semanticContentAttribute = .forceRightToLeft
        XCTAssertFalse(cell.isMessageOnRight(model))
        cell.semanticContentAttribute = .forceLeftToRight
        XCTAssertTrue(cell.isMessageOnRight(model))
        model.creatorId = "other"
        XCTAssertFalse(cell.isMessageOnRight(model))
        cell.semanticContentAttribute = .forceRightToLeft
        XCTAssertTrue(cell.isMessageOnRight(model))
        for width in [CGFloat(180), 320, 700] {
            XCTAssertLessThanOrEqual(config.receiptMaximumWidth(containerWidth: width), width)
            for type in [PTChatMessageType.Text, .Media, .Map, .File, .Voice] {
                model.messageType = type
                model.msgContent = "A long sample message"
                let size = config.contentSize(for: model, containerWidth: width)
                XCTAssertGreaterThan(size.height, 0)
                XCTAssertLessThanOrEqual(size.width, config.availableContentWidth(containerWidth: width))
            }
        }
    }

    @MainActor func testScopedPaginationRejectsStaleAndDuplicateResponses() {
        let chat = PTChatView()
        let oldScope = chat.currentStateScope
        let oldGeneration = chat.beginPagination()!
        chat.resetMessageScope()
        let newScope = chat.currentStateScope
        let generation = chat.beginPagination()!
        let existing = PTChatListModel(diffIdentifier: "existing")
        existing.msgId = "same-server"
        let duplicate = PTChatListModel(diffIdentifier: "other-local")
        duplicate.msgId = "same-server"
        let new = PTChatListModel(diffIdentifier: "new")
        new.msgId = "new-server"
        chat.chatDataArr = [existing]
        XCTAssertFalse(chat.commitHistoryPage([new], generation: oldGeneration, scope: oldScope, hasMore: true))
        XCTAssertEqual(chat.chatDataArr.count, 1)
        XCTAssertTrue(chat.commitHistoryPage([duplicate, new, new], generation: generation, scope: newScope, hasMore: false))
        XCTAssertEqual(chat.chatDataArr.map(\.diffId), ["new", "existing"])
        XCTAssertFalse(chat.commitHistoryPage([new], generation: generation, scope: newScope, hasMore: false))
    }

    func testAnchorGeometryAndDwellStress() {
        let rect = CGRect(x: 0, y: 0, width: 100, height: 100)
        XCTAssertEqual(PTChatVisibilityGeometry.fraction(of: rect, inside: rect,
            occludedBy: CGRect(x: 0, y: 50, width: 100, height: 50)), 0.5)
        XCTAssertEqual(PTChatScrollGeometry.restoredOffset(frameMinY: 500, delta: -20,
            contentHeight: 1000, viewportHeight: 300, topInset: 10, bottomInset: 20), 510)
        XCTAssertEqual(PTChatScrollGeometry.restoredOffset(frameMinY: 950, delta: 0,
            contentHeight: 1000, viewportHeight: 300, topInset: 10, bottomInset: 20), 720)
        var dwell = PTChatDwellTracker()
        for index in 0..<5000 {
            let now = Double(index) * 2
            let identity = "\(index)"
            XCTAssertTrue(dwell.update([identity], now: now, duration: 0.5).newlyQualified.isEmpty)
            XCTAssertEqual(dwell.update([identity], now: now + 0.5, duration: 0.5).newlyQualified, [identity])
            XCTAssertTrue(dwell.update([identity], now: now + 1, duration: 0.5).newlyQualified.isEmpty)
        }
    }

    @MainActor func testBrokerStressAndConcurrentReceiptMutations() {
        let chat = PTChatView()
        let broker = PTChatResourceBroker<Int>(maximumActive: 4, maximumPending: 128)
        var callbacks: [PTChatResourceBroker<Int>.Completion] = []
        var delivered = 0
        for wave in 0..<50 {
            let models = (0..<100).map { index -> PTChatListModel in
                let model = PTChatListModel(diffIdentifier: "\(wave)-\(index)")
                model.msgId = model.diffId
                model.messageType = [.Map, .Media, .Voice, .File][index % 4]
                return model
            }
            chat.chatDataArr = models
            var tokens: [UUID?] = []
            for index in 0..<100 {
                tokens.append(broker.request(key: "\(wave)-\(index / 2)", start: { done in
                    callbacks.append(done); return nil
                }, completion: { value in
                    XCTAssertEqual(value, 1); delivered += 1
                }))
            }
            for index in stride(from: 0, to: 100, by: 2) { broker.cancel(tokens[index]) }
            let result = chat.applyStateTransaction(models.map {
                .init(identity: $0.diffId, change: .receipt(.init(status: .read)))
            })
            XCTAssertEqual(result.changedIdentities.count, 100)
            while !callbacks.isEmpty { callbacks.removeFirst()(1) }
            XCTAssertEqual(broker.activeCount, 0)
            XCTAssertEqual(broker.pendingCount, 0)
            XCTAssertTrue(models.allSatisfy(\.isRead))
        }
        XCTAssertEqual(delivered, 2500)
        XCTAssertEqual(broker.startedCount, 2500)
        XCTAssertEqual(broker.coalescedCount, 2500)
        XCTAssertEqual(broker.cancelledSubscriberCount, 2500)
        XCTAssertEqual(broker.peakActiveCount, 4)
        XCTAssertEqual(broker.rejectedCount, 0)
        XCTAssertEqual(chat.diagnostics.listSubmissions, 0)
    }
}
#endif
