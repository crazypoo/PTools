import UIKit
import XCTest
@testable import ptools

@MainActor
final class PTTabBarG4StressTests: XCTestCase {
    func testThirtyItemsOneHundredSelectionAndPresentationCycles() throws {
        let selection = PTTabBarDynamicSelectionTransaction()
        var input = PTTabBarProjectionInput()
        input.configuration.overflowPolicy = .automatic
        input.hasConfiguredAction = true
        let ids = (0..<30).map(String.init)
        try selection.reconcile(ids: ids, input: input)
        let surface = PTTabBarDynamicSurface(frame: CGRect(x: 0, y: 0, width: 390, height: 400))
        surface.menuView.apply(rows: ids.dropFirst(3).map {
            .init(id: $0, title: "Tab " + $0, image: nil, selected: false, badge: .number(2))
        })
        surface.layoutIfNeeded()
        let bottom = surface.barSurface.frame.maxY
        for i in 0..<100 {
            let token = try XCTUnwrap(selection.toggleMenu())
            selection.completeMenu(generation: token)
            surface.transition(open: true, maxMenuHeight: 220, animated: false)
            selection.select(index: i % ids.count)
            surface.reset()
            selection.completeMenu(generation: token)
            XCTAssertEqual(selection.state.selectedIndex, i % ids.count)
            XCTAssertEqual(selection.state.menu, .closed)
            XCTAssertTrue(surface.menuView.isHidden)
            XCTAssertEqual(surface.barSurface.frame.maxY, bottom)
            XCTAssertEqual(surface.menuView.rows.count, 27)
        }
    }

    // CPU-only timings, not display FPS or release regression evidence.
    func testProjectionTimingThirtyTabs() {
        var input = PTTabBarProjectionInput()
        input.configuration.overflowPolicy = .automatic
        let ids = (0..<30).map(String.init)
        var elapsed: [Double] = []
        for _ in 0..<1000 {
            let start = CACurrentMediaTime()
            let result = try? PTTabBarSlotProjection.resolve(ids: ids, selectedID: ids.last, rememberedID: nil, input: input)
            elapsed.append((CACurrentMediaTime() - start) * 1000)
            XCTAssertEqual(result?.overflowIDs.count, 26)
        }
        elapsed.sort()
        let p95 = elapsed[949]
        print("TAB-036 projection_cpu_ms p95=\(p95) n=\(elapsed.count); not animation frame time")
        let attachment = XCTAttachment(string: "projection_cpu_ms p95=\(p95) n=\(elapsed.count)")
        attachment.name = "TabBar projection CPU timing"
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
