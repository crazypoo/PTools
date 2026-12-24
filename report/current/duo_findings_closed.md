<!--
Current report metadata.
AUTO-GENERATED FILE.
Repository: crazypoo/PTools
Branch: master
Source revision: 9194bed5b854db037aab1812ce176667c1f73cc5
Source version: 6.0.1
Source inputs digest: 2f67a6c8c47314660e0f589c6dc44f9efabc03879667518f53a9b8ea9378f20a
Generator version: 1
Generator: Scripts/audit_duo_uikit_coverage.py
Generated at: 2026-12-24T12:27:23Z
-->
Generator: Scripts/audit_duo_uikit_coverage.py
Source revision: 402216bd4881cb54a662143977c464064c604b92
Generated at: 2026-12-24T08:30:04.648590+00:00
Audit rule version: 5.69.0-duo-2026-10-24-r4
Source manifest hash: 50e3963653fc1d3f39c92d670e1192c4a37a80bec38e3df57a9e669832463389

# iPhone Duo Findings Closure / Hallazgos / 审计项闭环

| ID | 文件 | 决定 | 静态状态 | 运行/设备状态 | 说明 |
| --- | --- | --- | --- | --- | --- |
| `DUO-A01` | `PooToolsSource/Core/PTMarcos_swift.swift` | `display-only-allowed` | `pass_static` | `pending_device` | 历史兼容全局值，仅允许展示、像素或兼容读取 |
| `DUO-A02` | `PooToolsSource/Category/AutoScale+PTEX.swift` | `fixed` | `pass_static` | `pending_device` | 新版缩放支持 View-local overload，旧入口保留兼容 |
| `DUO-A03` | `PooToolsSource/Inspector/ElementInspectorConfiguration.swift` | `fixed` | `pass_static` | `pending_device` | 面板宽度从宿主 bounds 解析 |
| `DUO-A04` | `PooToolsSource/WhereIsMyEye/PTEyeTrackingDataManager.swift` | `fixed` | `pass_static` | `pending_device` | 物理标定与 View 坐标映射分离，并对不可信状态降级 |
| `DUO-A05` | `PooToolsSource/Category/UIScreen+PTEX.swift` | `display-only-allowed` | `pass_static` | `pending_device` | UIScreen.size 仅作为显示器元数据 |
| `DUO-A06` | `PooToolsSource/Category/CGFloat+PTEX.swift` | `fixed` | `pass_static` | `pending_device` | 旧安全区符号保留兼容，新布局提供局部 View 入口 |
| `DUO-N01` | `PooToolsSource/Category/UIImageView+PTEX.swift` | `fixed` | `pass_static` | `pending_device` | 同一 Window 坐标系和可视 pane 判断 |
| `DUO-N02` | `PooToolsSource/PhotoPicker/PTMediaLibViewController.swift` | `fixed` | `pass_static` | `pending_device` | fakeNav 使用真实 pullbar frame、本地 safe area 和幂等 inset 更新 |
| `DUO-N03` | `PooToolsSource/Base/PTBaseWebViewController.swift` | `fixed` | `pass_static` | `pending_device` | WebView top constraint 使用实测局部导航边界 |
| `DUO-N04` | `PooToolsSource/MediaViewer/PTMediaBrowserCell.swift` | `fixed` | `pass_static` | `pending_device` | 零尺寸时延后解码而不是读取主屏 |
| `DUO-N05` | `PooToolsSource/LocalConsole/LocalConsole.swift` | `needs-review` | `needs-review` | `pending_device` | 控制台方向和起始位置使用宿主 bounds; missing: windowsBySceneID |
| `DUO-N06` | `PooToolsSource/Inspector/ViewHierarchyRoot.swift` | `fixed` | `pass_static` | `pending_device` | Inspector 根节点跟随被检查 Window |
| `DUO-N07` | `PooToolsSource/QRCodeScan/PTScanQRController.swift` | `fixed` | `pass_static` | `pending_device` | 扫码控件使用宿主 safe area |
| `DUO-N08` | `PooToolsSource/DebugNetwork/PTNetworkWatcherViewController.swift` | `fixed` | `pass_static` | `pending_device` | Debug overlay 使用当前控制器宿主 |
| `DUO-N09` | `PooToolsSource/Category/UIImage+PTEX.swift` | `fixed` | `pass_static` | `pending_device` | 像素化尺度脱离主屏幕宽度 |
