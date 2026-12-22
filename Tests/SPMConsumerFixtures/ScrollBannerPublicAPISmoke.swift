// English: Minimal public-API smoke source for the isolated PooToolsScrollBanner consumer.
// Español: Fuente mínima de humo de API pública para el consumer aislado PooToolsScrollBanner.
// 中文：PooToolsScrollBanner 独立 consumer 的最小公开 API 冒烟源码。

import UIKit
import PooToolsScrollBanner

@MainActor
private func pt6ScrollBannerPublicAPISmoke() -> UIView {
    PTCycleScrollView(frame: .zero)
}
