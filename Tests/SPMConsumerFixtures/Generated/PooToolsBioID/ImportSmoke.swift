// English: Minimal iOS host source for the isolated SwiftPM product PooToolsBioID.
// Español: Fuente mínima del host iOS para el producto SwiftPM aislado PooToolsBioID.
// 中文：用于隔离验证 SwiftPM product PooToolsBioID 的最小 iOS 宿主源码。
import UIKit
import PooToolsBioID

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
