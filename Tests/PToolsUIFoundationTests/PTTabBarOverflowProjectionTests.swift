import UIKit
import XCTest
@testable import ptools

@MainActor
final class PTTabBarOverflowProjectionTests: XCTestCase {
    func testCapacityMatrix() throws {
        var input = PTTabBarProjectionInput()
        for n in 0...30 {
            let ids = (0..<n).map(String.init)
            for action in [false, true] {
                for placement in [PTTabBarActionPlacement.centerRaised, .trailing] {
                    for policy in [PTTabBarOverflowPolicy.disabled, .automatic, .custom(maxVisibleCount: 1), .custom(maxVisibleCount: 3), .custom(maxVisibleCount: 8)] {
                        input.configuration.overflowPolicy = policy
                        input.configuration.actionPlacement = placement
                        input.hasConfiguredAction = action
                        let p = try PTTabBarSlotProjection.resolve(ids: ids, selectedID: ids.last, rememberedID: nil, input: input)
                        let cap: Int
                        switch policy {
                        case .disabled: cap = n
                        case .automatic: cap = action ? 4 : 5
                        case .custom(let count): cap = count
                        }
                        XCTAssertEqual(p.slotCount, min(n, cap))
                        XCTAssertEqual(p.regularIDs + p.overflowIDs, ids)
                        XCTAssertEqual(p.representativeID, n > cap ? ids.last : nil)
                        XCTAssertEqual(p.actionPlacement, action ? placement : nil)
                        for id in ids { XCTAssertNotNil(p.slot(for: id)) }
                    }
                }
            }
        }
    }

    func testWidthAndCompactFallback() throws {
        var input = PTTabBarProjectionInput()
        input.configuration.overflowPolicy = .automatic
        input.hasConfiguredAction = true
        input.availableWidth = 200
        input.sideSpacing = 10
        input.actionWidth = 56
        input.actionGap = 4
        let ids = (0..<7).map(String.init)
        let p = try PTTabBarLayoutEngine.slotProjection(ids: ids, selectedID: nil, rememberedID: nil, input: input)
        XCTAssertEqual(p.effectiveCapacity, 2)
        XCTAssertEqual(p.regularIDs, ["0"])
        input.availableWidth = 10
        let compact = try PTTabBarLayoutEngine.slotProjection(ids: ids, selectedID: nil, rememberedID: nil, input: input)
        XCTAssertTrue(compact.requiresCompactFallback)
        XCTAssertEqual(compact.slotCount, 0)
        XCTAssertEqual(compact.overflowIDs, ids)
    }

    func testRepresentativeAndAtomicIdentityReconciliation() throws {
        var input = PTTabBarProjectionInput()
        input.configuration.overflowPolicy = .automatic
        let ids = (0..<7).map(String.init)
        var state = PTTabBarDynamicState()
        try state.reconcile(ids: ids, input: input)
        XCTAssertEqual(state.projection.representativeID, "4")
        XCTAssertTrue(state.synchronize(id: "6"))
        XCTAssertTrue(state.synchronize(id: "0"))
        XCTAssertEqual(state.projection.representativeID, "6")
        input.hasConfiguredAction = true
        try state.reconcile(ids: ids, input: input)
        XCTAssertEqual(state.projection.effectiveCapacity, 4)
        XCTAssertEqual(state.projection.representativeID, "6")
        try state.reconcile(ids: Array(ids.reversed()), input: input)
        XCTAssertEqual(state.selectedIndex, 6)
        XCTAssertEqual(state.projection.representativeID, "0")
        let snapshot = state
        XCTAssertThrowsError(try state.reconcile(ids: ["a", "a"], input: input))
        XCTAssertEqual(state, snapshot)
        input.configuration.overflowPolicy = .custom(maxVisibleCount: 0)
        XCTAssertThrowsError(try state.reconcile(ids: ids, input: input))
        XCTAssertEqual(state, snapshot)
        input.configuration.overflowPolicy = .automatic
        try state.reconcile(ids: ["6", "5", "4", "3", "2", "1"], input: input)
        XCTAssertEqual(state.selectedID, "1")
        try state.reconcile(ids: [], input: input)
        XCTAssertNil(state.selectedIndex)
        XCTAssertEqual(state.menu, .closed)
    }

    func testMenuGenerationAndIllegalCombinations() throws {
        var input = PTTabBarProjectionInput()
        input.configuration.overflowPolicy = .automatic
        var state = PTTabBarDynamicState()
        try state.reconcile(ids: (0..<7).map(String.init), input: input)
        let stale = try XCTUnwrap(state.toggleMenu())
        let current = try XCTUnwrap(state.toggleMenu())
        state.completeMenu(generation: stale)
        XCTAssertEqual(state.menu, .closing)
        state.completeMenu(generation: current)
        XCTAssertEqual(state.menu, .closed)
        let token = try XCTUnwrap(state.toggleMenu())
        state.setHidden(true)
        state.completeMenu(generation: token)
        XCTAssertEqual(state.menu, .closed)
        state.setHidden(false)
        state.setMinimized(true)
        XCTAssertNil(state.toggleMenu())
    }

    func testSelectionTraceVetoReentrantAndSilentSync() throws {
        var input = PTTabBarProjectionInput()
        input.configuration.overflowPolicy = .automatic
        let ids = (0..<7).map(String.init)
        let transaction = PTTabBarDynamicSelectionTransaction()
        try transaction.reconcile(ids: ids, input: input)
        var trace: [String] = []
        transaction.shouldSelect = { trace.append("should:\($0)"); return $0 != 4 }
        transaction.willSelect = { trace.append("will:\($0)") }
        transaction.applySelection = { trace.append("apply:\($0)") }
        transaction.didSelect = { [weak transaction] index in
            trace.append("did:\(index)")
            transaction?.select(index: index)
            transaction?.synchronize(id: ids[index])
        }
        transaction.didSelectInside = { trace.append("inside:\($0)") }
        transaction.feedback = { trace.append("feedback") }
        _ = transaction.toggleMenu()
        transaction.select(index: 4, userInitiated: true)
        XCTAssertEqual(trace, ["should:4"])
        XCTAssertEqual(transaction.state.menu, .opening)
        trace = []
        transaction.select(index: 6, userInitiated: true)
        XCTAssertEqual(trace, ["should:6", "will:6", "apply:6", "did:6", "inside:6", "feedback"])
        XCTAssertEqual(transaction.state.menu, .closed)
        trace = []
        transaction.select(index: 6)
        XCTAssertEqual(trace, ["apply:6", "did:6", "inside:6"])
        trace = []
        transaction.synchronize(id: "1")
        XCTAssertEqual(trace, ["apply:1"])
        transaction.willSelect = { [weak transaction] _ in
            try? transaction?.reconcile(ids: Array(ids.reversed()), input: input)
        }
        trace = []
        transaction.select(index: 3)
        XCTAssertEqual(trace, ["should:3"])
        XCTAssertEqual(transaction.state.selectedID, "1")
        trace = []
        transaction.independentAction { trace.append("action") }
        XCTAssertEqual(trace, ["action"])
        XCTAssertEqual(transaction.state.selectedID, "1")
    }

    func testStableConfigIdentityAndStagedViewDoesNotChangeLegacyItems() throws {
        let vc = UIViewController()
        let content = PTTabBarImageContent(normal: UIImage())
        let first = PTTabBarItemConfig(title: "First", content: content, viewController: vc)
        let localized = PTTabBarItemConfig(title: "Localized", content: content, viewController: vc)
        XCTAssertEqual(first.dynamicIdentity, localized.dynamicIdentity)
        let explicit = PTTabBarItemConfig(identifier: "business", title: "First", content: content, viewController: vc)
        XCTAssertNotEqual(explicit.dynamicIdentity, first.dynamicIdentity)
        var input = PTTabBarProjectionInput()
        input.configuration.overflowPolicy = .automatic
        let view = PTTabBarView()
        try view.stageDynamicSelection(configs: [first], input: input)
        XCTAssertTrue(view.items.isEmpty)
        XCTAssertThrowsError(try view.stageDynamicSelection(configs: [first, localized], input: input))
        XCTAssertEqual(view.tabBarState.dynamicSelection?.state.ids, [first.dynamicIdentity])
    }
}
