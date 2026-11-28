import UIKit
import XCTest
import ptools

@MainActor
final class PTTabBarPublicCompatibilityTests: XCTestCase {
    func testLegacyInitializerSetupAndCallbacks() {
        let bar = PTTabBarView(frame: CGRect(x: 0, y: 0, width: 390, height: 80))
        let vc = UIViewController()
        let item = PTTabBarItemConfig(title: "Home", content: PTTabBarImageContent(normal: UIImage()), viewController: vc)
        bar.setup(configs: [item])
        XCTAssertEqual(bar.items.count, 1)
        var received: [Int] = []
        bar.didSelectIndex = { received.append($0) }
        bar.select(0)
        XCTAssertEqual(received, [0])
        bar.badge(index: 0, badgeValue: 5)
        bar.removeBadge(index: 0)
        XCTAssertTrue(bar.reloadLanguage(titles: ["Inicio"]))
        bar.reloadItem(at: 0)
        bar.reloadData()
        XCTAssertTrue(item.viewController === vc)
    }

    func testNewValueConfigurationDefaultsToLegacy() {
        let config = PTTabBarDynamicConfiguration()
        XCTAssertEqual(config.overflowPolicy, .disabled)
        XCTAssertEqual(config.actionPlacement, .centerRaised)
    }
}
