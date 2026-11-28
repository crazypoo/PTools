// Compile in an iOS consumer linked to the PooToolsTabbar product.
import UIKit
import ptools

@MainActor
func tabBarPublicAPISmoke() {
    let bar = PTTabBarView()
    let item = PTTabBarItemConfig(title: "Home",
                                 content: PTTabBarImageContent(normal: UIImage()),
                                 viewController: UIViewController())
    bar.setup(configs: [item])
    bar.select(0)
    let config = PTTabBarDynamicConfiguration()
    _ = config.overflowPolicy
}
