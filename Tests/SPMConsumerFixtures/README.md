# SwiftPM consumer fixtures

Generated sources cover every library product and are consumed by `Tests/SPMConsumerHost`.
The generated status is `not_run` until the independent Xcode target is built.
`PooToolsScrollBanner` additionally uses `ScrollBannerPublicAPISmoke.swift` so its first
public UIKit construction failure is isolated from the all-product matrix.

生成源码覆盖每个 library product；只有 Xcode 独立 consumer target 构建成功后才能记录 pass。
`PooToolsScrollBanner` 另外使用 `ScrollBannerPublicAPISmoke.swift`，用于在全量矩阵之前
单独定位它的第一个公开 UIKit 构建错误。
