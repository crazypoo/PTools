#if canImport(UIKit)
import UIKit
import XCTest
@testable import PooToolsMessageKit

final class PTChatUpgradeTests: XCTestCase {
    @MainActor func testLegacyIdentityAndBinding() {
        let view = PTChatView()
        let first = PTChatListModel()
        first.msgId = "old"
        view.chatDataArr.append(first)
        XCTAssertEqual(first.diffId, "old")
        let snapshot = view.messageStateSnapshots()[0]
        XCTAssertEqual(view.bindMessageID(identity: first.diffId, messageID: "server"), .bound)
        XCTAssertNil(view.message(withID: "old"))
        XCTAssertTrue(view.message(withID: "server") === first)
        XCTAssertTrue(view.message(withLocalIdentity: first.localIdentity) === first)
        XCTAssertEqual(snapshot.messageID, "old")
        XCTAssertEqual(first.diffId, "old")
        let second = PTChatListModel(diffIdentifier: "other")
        second.msgId = "second"
        view.chatDataArr.append(second)
        XCTAssertEqual(view.bindMessageID(identity: "other", messageID: "server"), .ambiguous)
        first.msgId = "direct"
        XCTAssertTrue(view.message(withID: "direct") === first)
        view.chatDataArr.removeAll()
        XCTAssertNil(view.message(withID: "direct"))
    }

    @MainActor func testOrderedTransactionAndScope() {
        let view = PTChatView()
        let model = PTChatListModel(diffIdentifier: "local")
        let attempt = model.beginSendAttempt()
        view.chatDataArr = [model]
        let scope = view.currentStateScope
        let outcome = view.applyStateTransaction([
            .init(identity: "local", change: .receipt(.init(status: .read, version: 2))),
            .init(identity: "local", change: .receipt(.init(status: .unread, version: 1))),
            .init(identity: "local", change: .send(.Arrived, attempt: attempt)),
            .init(identity: "local", change: .delivery(.delivered))
        ], scope: scope)
        XCTAssertEqual(outcome.outcomes, [.changed, .unchanged, .changed, .changed])
        XCTAssertEqual(outcome.changedIdentities, ["local"])
        XCTAssertEqual(model.readStatus, .read)
        XCTAssertEqual(model.messageStatus, .Arrived)
        XCTAssertEqual(model.deliveryStatus, .delivered)
        XCTAssertEqual(view.diagnostics.stateTransactions, 1)
        XCTAssertEqual(view.diagnostics.listSubmissions, 0)
        view.resetMessageScope()
        XCTAssertEqual(view.applyStateTransaction([.init(identity: "local", change: .receipt(.init(status: .unread), authoritative: true))], scope: scope).outcomes, [.staleScope])
        XCTAssertEqual(model.readStatus, .read)
    }

    @MainActor func testCoalescedTransactions() async {
        let view = PTChatView()
        let model = PTChatListModel(diffIdentifier: "local")
        view.chatDataArr = [model]
        let scope = view.currentStateScope
        var results: [PTChatMutationOutcome] = []
        view.scheduleStateTransaction([.init(identity: "local", change: .receipt(.init(status: .read)))], scope: scope) {
            results.append(contentsOf: $0.outcomes)
        }
        view.scheduleStateTransaction([.init(identity: "local", change: .receipt(.init(status: .unread)))], scope: scope) {
            results.append(contentsOf: $0.outcomes)
        }
        for _ in 0..<20 where results.count < 2 { await Task.yield() }
        XCTAssertEqual(results, [.changed, .unchanged])
        XCTAssertEqual(view.diagnostics.stateTransactions, 1)
    }

    func testVisibilityDwellAndKeyboard() {
        let rect = CGRect(x: 0, y: 0, width: 100, height: 100)
        XCTAssertEqual(PTChatVisibilityGeometry.fraction(of: rect, inside: rect,
            occludedBy: CGRect(x: 0, y: 50, width: 100, height: 50)), 0.5)
        XCTAssertEqual(PTChatVisibilityGeometry.fraction(of: rect, inside: CGRect(x: 0, y: 100, width: 100, height: 100), occludedBy: nil), 0)
        var tracker = PTChatDwellTracker()
        XCTAssertTrue(tracker.update(["a"], now: 0, duration: 1).newlyQualified.isEmpty)
        XCTAssertEqual(tracker.update(["a"], now: 1, duration: 1).newlyQualified, ["a"])
        XCTAssertTrue(tracker.update(["a"], now: 2, duration: 1).newlyQualified.isEmpty)
        XCTAssertTrue(tracker.update([], now: 3, duration: 1).changed)
        XCTAssertTrue(tracker.update(["a"], now: 4, duration: 1).newlyQualified.isEmpty)
        XCTAssertEqual(tracker.update(["a"], now: 5, duration: 1).newlyQualified, ["a"])
        tracker.reset()
        XCTAssertTrue(tracker.update(["a"], now: 6, duration: 1).newlyQualified.isEmpty)
    }

    @MainActor func testResourceBrokerDedupAndCancellation() {
        let broker = PTChatResourceBroker<Int>(maximumActive: 1)
        var starts = 0
        var callbacks: [PTChatResourceBroker<Int>.Completion] = []
        var received: [Int] = []
        let start: PTChatResourceBroker<Int>.Start = { completion in
            starts += 1; callbacks.append(completion); return nil
        }
        let first = broker.request(key: "a", start: start) { if let value = $0 { received.append(value) } }
        broker.request(key: "a", start: start) { if let value = $0 { received.append(value) } }
        broker.request(key: "b", start: start) { if let value = $0 { received.append(value) } }
        XCTAssertEqual(starts, 1)
        XCTAssertEqual(broker.activeCount, 1)
        broker.cancel(first)
        callbacks[0](1)
        XCTAssertEqual(received, [1])
        XCTAssertEqual(starts, 2)
        callbacks[1](2)
        XCTAssertEqual(received, [1, 2])
        XCTAssertEqual(broker.activeCount, 0)
    }

    @MainActor func testCancelledRunningJobRetainsCapacity() {
        let broker = PTChatResourceBroker<Int>(maximumActive: 1)
        var completions: [PTChatResourceBroker<Int>.Completion] = []
        var cancellations = 0
        let start: PTChatResourceBroker<Int>.Start = { done in
            completions.append(done); return { cancellations += 1 }
        }
        let first = broker.request(key: "a", start: start) { _ in XCTFail("Cancelled callback") }
        broker.cancel(first)
        broker.request(key: "a", start: start) { _ in }
        XCTAssertEqual(cancellations, 1)
        XCTAssertEqual(completions.count, 1)
        completions[0](nil)
        XCTAssertEqual(completions.count, 2)
        completions[1](2)
        XCTAssertEqual(broker.activeCount, 0)
    }

    @MainActor func testLayoutAndReceiptReuse() {
        let config = PTChatConfig()
        config.imOwnerId = "me"
        config.readStatusVisibility = .outgoingOnly
        let model = PTChatListModel()
        model.creatorId = "me"; model.readStatus = .read
        let cell = PTChatBaseCell(frame: CGRect(x: 0, y: 0, width: 320, height: 150))
        cell.chatConfiguration = config
        cell.setBaseSubviews(cellModel: model)
        XCTAssertFalse(cell.readStatusLabel.isHidden)
        config.showReadStatus = false
        cell.refreshReadStatus(cellModel: model)
        XCTAssertTrue(cell.readStatusLabel.isHidden)
        cell.prepareForReuse()
        XCTAssertNil(cell.outputModel)
        XCTAssertTrue(cell.readStatusLabel.isHidden)
        let types: [PTChatMessageType] = [.Text, .Media, .Voice, .Map, .File]
        for type in types {
            model.messageType = type
            let size = config.contentSize(for: model, containerWidth: 180)
            XCTAssertGreaterThan(size.height, 0)
            XCTAssertLessThanOrEqual(size.width, config.availableContentWidth(containerWidth: 180))
        }
    }

    @MainActor func testLastEligibleReceiptAndIndependentViews() {
        let a = PTChatConfig(), b = PTChatConfig()
        a.imOwnerId = "a"; b.imOwnerId = "b"
        a.readStatusVisibility = .lastOutgoingOnly
        b.readStatusVisibility = .outgoingOnly
        a.readStatusFont = .systemFont(ofSize: 13)
        b.readStatusFont = .systemFont(ofSize: 20)
        let viewA = PTChatView(configuration: a), viewB = PTChatView(configuration: b)
        let first = PTChatListModel(diffIdentifier: "first"), next = PTChatListModel(diffIdentifier: "next")
        first.creatorId = "a"; next.creatorId = "a"
        first.msgId = "1"; next.msgId = "2"; first.readStatus = .read
        viewA.chatDataArr = [first, next]
        viewB.chatDataArr = [first]
        XCTAssertEqual(b.readStatusHeight(for: first), 0)
        let result = viewA.applyStateTransaction([.init(identity: "next", change: .receipt(.init(status: .read)))])
        XCTAssertTrue(result.layoutChanged)
        XCTAssertEqual(viewA.diagnostics.layoutInvalidations, 1)
        XCTAssertEqual(viewB.diagnostics.stateTransactions, 0)
        XCTAssertNotEqual(a.readStatusFont.pointSize, b.readStatusFont.pointSize)
    }

    @MainActor func testDeleteWhileQueuedAndScopeReset() async {
        let view = PTChatView()
        let model = PTChatListModel(diffIdentifier: "local")
        view.chatDataArr = [model]
        var outcome: PTChatMutationOutcome?
        view.scheduleStateTransaction([.init(identity: "local", change: .receipt(.init(status: .read)))],
            scope: view.currentStateScope) { outcome = $0.outcomes.first }
        view.chatDataArr.removeAll()
        for _ in 0..<20 where outcome == nil { await Task.yield() }
        XCTAssertEqual(outcome, .missing)
        XCTAssertEqual(model.readStatus, .unknown)
        view.scheduleStateTransaction([.init(identity: "local", change: .receipt(.init(status: .read)))],
            scope: view.currentStateScope) { outcome = $0.outcomes.first }
        view.resetMessageScope()
        XCTAssertEqual(outcome, .staleScope)
    }

    @MainActor func testReceiptBatchBenchmark() {
        let config = PTChatConfig()
        config.showReadStatus = false
        let view = PTChatView(configuration: config)
        let models = (0..<5000).map { i -> PTChatListModel in
            let model = PTChatListModel(diffIdentifier: "benchmark-\(i)")
            model.msgId = "benchmark-\(i)"
            return model
        }
        view.chatDataArr = models
        let ids = models.map(\.msgId)
        measure(metrics: [XCTClockMetric(), XCTCPUMetric(), XCTMemoryMetric()]) {
            for model in models { model.readStatus = .unread }
            _ = view.updateReadStatus(messageIds: ids, status: .read)
        }
    }
}
#endif
