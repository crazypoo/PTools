// Compile in an iOS consumer linked to the canonical ptools product for TabBar APIs.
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
    for mode in PTTabBarPresentationMode.allCases {
        let presentation = PTTabBarPresentationConfiguration(mode: mode,
                                                              isEnabled: mode != .standard)
        bar.presentationConfiguration = presentation
        let encoded = try? JSONEncoder().encode(presentation)
        _ = encoded.flatMap { try? JSONDecoder().decode(PTTabBarPresentationConfiguration.self, from: $0) }
    }
}
