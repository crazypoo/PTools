import UIKit
import XCTest
@testable import ptools

@MainActor
final class PTTabBarDynamicLifecycleTests: XCTestCase {
    func testMenuHeightAvoidsKeyboardAndReservedRegions() {
        let safe = CGRect(x: 0, y: 20, width: 390, height: 780)
        let row = CGRect(x: 10, y: 744, width: 320, height: 56)
        XCTAssertEqual(PTTabBarDynamicMenuGeometry.maximumHeight(safeRect: safe, rowFrame: row, obstructions: []), 724)
        XCTAssertEqual(PTTabBarDynamicMenuGeometry.maximumHeight(safeRect: safe, rowFrame: row,
                        obstructions: [CGRect(x: 0, y: 300, width: 390, height: 100)]), 336)
        XCTAssertEqual(PTTabBarDynamicMenuGeometry.maximumHeight(safeRect: safe, rowFrame: row,
                        obstructions: [CGRect(x: 0, y: 600, width: 390, height: 200)]), 0)
        XCTAssertEqual(PTTabBarDynamicMenuGeometry.maximumHeight(safeRect: safe, rowFrame: row,
                        obstructions: [CGRect(x: 350, y: 300, width: 40, height: 100)]), 724)
    }

    func testIndependentTransactionsAndDeferredMinimize() throws {
        var input = PTTabBarProjectionInput()
        input.configuration.overflowPolicy = .automatic
        let first = PTTabBarDynamicSelectionTransaction()
        let second = PTTabBarDynamicSelectionTransaction()
        let ids = (0..<7).map(String.init)
        try first.reconcile(ids: ids, input: input)
        try second.reconcile(ids: ids, input: input)
        let token = try XCTUnwrap(first.toggleMenu())
        first.completeMenu(generation: token)
        first.setMinimized(true)
        XCTAssertFalse(first.state.minimized)
        XCTAssertEqual(first.state.menu, .open)
        XCTAssertEqual(second.state.menu, .closed)
        first.select(index: 6)
        first.setMinimized(true)
        XCTAssertTrue(first.state.minimized)
        XCTAssertEqual(first.state.selectedID, "6")
        XCTAssertEqual(second.state.selectedID, "0")
        first.setHidden(true)
        first.completeMenu(generation: token)
        XCTAssertEqual(first.state.menu, .closed)
        XCTAssertFalse(first.state.minimized)
    }

    func testLocalizationRetainsIDsAndSelectedState() throws {
        let vc = UIViewController()
        let content = PTTabBarImageContent(normal: UIImage())
        let initial = PTTabBarItemConfig(identifier: "a", title: "Initial", content: content, viewController: vc)
        let translated = PTTabBarItemConfig(identifier: "a", title: "Translated long title", content: content, viewController: vc)
        XCTAssertEqual(initial.dynamicIdentity, translated.dynamicIdentity)
        var input = PTTabBarProjectionInput()
        input.configuration.overflowPolicy = .custom(maxVisibleCount: 1)
        var state = PTTabBarDynamicState()
        let other = PTTabBarItemConfig(identifier: "b", title: "B", content: PTTabBarImageContent(normal: UIImage()), viewController: UIViewController())
        try state.reconcile(ids: [initial.dynamicIdentity, other.dynamicIdentity], input: input)
        let before = state
        let rows = PTTabBarDynamicMenuRow.rows(configs: [translated, other], state: state, badges: .init())
        XCTAssertEqual(rows.first?.title, "Translated long title")
        XCTAssertEqual(rows.first?.id, initial.dynamicIdentity)
        XCTAssertEqual(state, before)
        XCTAssertTrue(rows.first?.selected == true)
    }

    func testGestureInstallAndUninstallDoesNotDuplicateRecognizers() {
        let row = UIView()
        let driver = PTTabBarDynamicPanDriver()
        driver.install(row: row, anchors: { [] }, canBegin: { true })
        driver.install(row: row, anchors: { [] }, canBegin: { true })
        XCTAssertEqual(row.gestureRecognizers?.count, 1)
        driver.uninstall()
        XCTAssertTrue(row.gestureRecognizers?.isEmpty ?? true)
    }
}
