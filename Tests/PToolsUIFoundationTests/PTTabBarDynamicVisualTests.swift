import UIKit
import XCTest
@testable import ptools

@MainActor
final class PTTabBarDynamicVisualTests: XCTestCase {
    func testOverflowIndicatorAppearanceSupportsImagesOffsetsAndHiddenState() {
        let closed = UIImage(systemName: "chevron.compact.up")
        let open = UIImage(systemName: "chevron.compact.down")
        var appearance = PTTabBarOverflowIndicatorAppearance(collapsedImage: closed,
                                                               expandedImage: open,
                                                               size: CGSize(width: 18, height: 12),
                                                               offsetX: -6, offsetY: 4,
                                                               tintColor: .systemOrange)
        XCTAssertTrue(appearance.image(isExpanded: false) === closed)
        XCTAssertTrue(appearance.image(isExpanded: true) === open)
        XCTAssertEqual(appearance.resolvedSize, CGSize(width: 18, height: 12))
        XCTAssertEqual(appearance.resolvedX, -6)
        XCTAssertEqual(appearance.resolvedY, 4)
        appearance.expandedImage = nil
        XCTAssertNil(appearance.image(isExpanded: true))
        appearance.offsetX = .infinity
        appearance.offsetY = .nan
        appearance.size = CGSize(width: -.infinity, height: -2)
        XCTAssertEqual(appearance.resolvedX, 0)
        XCTAssertEqual(appearance.resolvedY, 0)
        XCTAssertEqual(appearance.resolvedSize, CGSize(width: 13, height: 0))
    }

    func testBadgeAggregateAndIdentityRemoval() {
        var store = PTTabBarDynamicBadgeStore()
        let ids = ["a", "b", "c"]
        XCTAssertTrue(store.set(.number(Int.max), for: "a", validIDs: ids))
        XCTAssertTrue(store.set(.number(Int.max), for: "b", validIDs: ids))
        XCTAssertEqual(store.aggregate(ids: ["a", "b", "a"]), .number(100))
        XCTAssertEqual(store.values["a"], .number(Int.max))
        XCTAssertTrue(store.set(.text("new"), for: "c", validIDs: ids))
        XCTAssertEqual(store.aggregate(ids: ids), .redDot)
        XCTAssertNil(store.remove(id: "aggregate", validIDs: ids))
        XCTAssertEqual(store.remove(id: "a", validIDs: ["c", "a", "b"]), 1)
        store.reconcile(ids: ["b"])
        XCTAssertEqual(store.values, ["b": .number(Int.max)])
        XCTAssertTrue(store.set(.number(0), for: "b", validIDs: ["b"]))
        XCTAssertNil(store.aggregate(ids: ["b"]))
    }

    func testMaterialFallbackAndStableBottomAnchor() {
        let surface = PTTabBarDynamicSurface(frame: CGRect(x: 0, y: 0, width: 390, height: 400))
        surface.applyMaterial(style: .classic)
        XCTAssertNil(surface.fusionHost.effect)
        XCTAssertNil(surface.barSurface.effect)
        surface.menuView.apply(rows: (0..<30).map {
            .init(id: String($0), title: "Tab \($0)", image: nil, selected: $0 == 29, badge: .number($0))
        })
        surface.layoutIfNeeded()
        let bottom = surface.barSurface.frame.maxY
        surface.transition(open: true, maxMenuHeight: 180, animated: false)
        XCTAssertEqual(surface.barSurface.frame.maxY, bottom)
        XCTAssertEqual(surface.menuView.frame.height, 180)
        XCTAssertFalse(surface.menuView.isHidden)
        for _ in 0..<100 {
            surface.transition(open: false, maxMenuHeight: 180)
            surface.transition(open: true, maxMenuHeight: 180)
            surface.reset()
        }
        XCTAssertTrue(surface.menuView.isHidden)
        XCTAssertEqual(surface.barSurface.frame.maxY, bottom)
        XCTAssertEqual(surface.menuView.frame.height, 0)
    }

    func testFourOverflowRowsFitWithoutScrollAndKeepActionContentVisible() {
        let surface = PTTabBarDynamicSurface(frame: CGRect(x: 0, y: 0, width: 390, height: 400))
        let content = PTTabBarImageContent(normal: UIImage(systemName: "plus.circle") ?? UIImage())
        XCTAssertTrue(surface.configureAction(content: content, placement: .trailing, title: "Action"))
        surface.menuView.apply(rows: [
            .init(id: "3", title: "收藏", image: UIImage(systemName: "heart"), selected: false, badge: nil),
            .init(id: "4", title: "订单", image: nil, selected: true, badge: .number(8)),
            .init(id: "5", title: "消息", image: nil, selected: false, badge: nil),
            .init(id: "6", title: "设置", image: nil, selected: false, badge: .number(12))
        ])
        surface.layoutIfNeeded()
        let actionFrame = surface.actionButton.frame
        XCTAssertGreaterThan(content.view.bounds.width, 0)
        XCTAssertGreaterThan(content.view.bounds.height, 0)
        XCTAssertTrue(content.view.superview === surface.actionButton)
        XCTAssertTrue(surface.actionButton.superview === surface)
        surface.transition(open: true, maxMenuHeight: 340, animated: false)
        surface.menuView.tableView.layoutIfNeeded()
        let table = surface.menuView.tableView
        XCTAssertFalse(table.isScrollEnabled)
        XCTAssertLessThanOrEqual(table.contentSize.height, table.bounds.height + 1)
        XCTAssertEqual(table.adjustedContentInset, .zero)
        XCTAssertEqual(table.indexPathsForVisibleRows?.count, 4)
        XCTAssertEqual(surface.actionButton.frame, actionFrame)
        XCTAssertGreaterThan(content.view.bounds.width, 0)
        surface.reset()
        XCTAssertEqual(surface.menuView.frame.height, 0)
        XCTAssertEqual(table.frame.height, 0)
        XCTAssertEqual(surface.actionButton.frame, actionFrame)
    }

    func testActionDoesNotStealContentAndUsesIndependentControl() {
        let surface = PTTabBarDynamicSurface(frame: CGRect(x: 0, y: 0, width: 390, height: 300))
        let content = PTTabBarImageContent(normal: UIImage())
        let foreign = UIView()
        foreign.addSubview(content.view)
        XCTAssertFalse(surface.configureAction(content: content, placement: .trailing, title: "Search"))
        XCTAssertTrue(content.view.superview === foreign)
        content.view.removeFromSuperview()
        XCTAssertTrue(surface.configureAction(content: content, placement: .trailing, title: "Search"))
        surface.layoutIfNeeded()
        XCTAssertTrue(content.view.superview === surface.actionButton)
        var count = 0
        surface.onAction = { count += 1 }
        surface.actionButton.sendActions(for: .touchUpInside)
        XCTAssertEqual(count, 1)
        XCTAssertTrue(surface.configureAction(content: nil, placement: .trailing, title: ""))
        XCTAssertNil(content.view.superview)
    }
}
