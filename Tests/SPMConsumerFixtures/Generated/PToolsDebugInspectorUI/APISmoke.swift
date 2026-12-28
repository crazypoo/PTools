// English: Import-only smoke coverage is intentional; product APIs differ.
// Español: La cobertura de humo solo importa el módulo porque las APIs varían.
// 中文：这里只做模块导入冒烟检查，因为各 product API 不同。
import UIKit
import PToolsDebugInspectorUI

/// Product-only UIKit sample. It proves the isolated UI leaf can be consumed
/// without importing PooToolsDEBUG or the legacy Inspector facade.
@MainActor
func makeInspectorUIKitProductSample() -> UIViewController {
    let controller = UIViewController()
    controller.view.backgroundColor = .systemBackground
    PTDebugInspectorHighlight.show(controller.view)
    return controller
}

#if canImport(SwiftUI)
import SwiftUI

/// SwiftUI host sample deliberately bridges only to the isolated UIKit leaf.
struct InspectorUIKitProductRepresentable: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> UIViewController {
        makeInspectorUIKitProductSample()
    }

    func updateUIViewController(_ uiViewController: UIViewController, context: Context) {}
}
#endif
