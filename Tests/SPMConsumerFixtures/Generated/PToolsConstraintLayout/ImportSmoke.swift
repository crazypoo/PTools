// English: Minimal iOS host source for the isolated SwiftPM product PToolsConstraintLayout.
// Español: Fuente mínima del host iOS para el producto SwiftPM aislado PToolsConstraintLayout.
// 中文：用于隔离验证 SwiftPM product PToolsConstraintLayout 的最小 iOS 宿主源码。
import UIKit
import PToolsConstraintLayout

@main
final class ConsumerApp: UIResponder, UIApplicationDelegate {
    var window: UIWindow?

    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        window = UIWindow(frame: UIScreen.main.bounds)
        window?.rootViewController = UIViewController()
        window?.makeKeyAndVisible()
        return true
    }
}
