# PooTools

<p align="center">
<a href=""><img src="https://img.shields.io/badge/distribution-SwiftPM--only-ff69b4.svg"></a>
<a href=""><img src="https://img.shields.io/badge/platform-iOS%2017.0%2B-ff69b5152950834.svg"></a>
</p>

## About

PooTools 是面向 iOS 应用的 UIKit、Foundation、媒体、网络、权限和调试工具库。Core 是默认
基础边界，其他功能按需安装。

PTools 支持中文、粤语、英文和西班牙语资源。当前代码基线为 iOS 17+ / Swift 6+，版本事实
以 `VERSION` 和正式 Git tag 为准；当前候选版本为 `6.0.4`，高频 UIKit/Collection V1 的真机、宿主回归与发布证据仍由 Jax 验收。

### 6.0.4 PT604-V1 高频 UIKit、Collection 与发布闭环

PT604-V1-001～080 已完成源码与静态收口。范围包括 Collection 延期项、图片/GIF、PTActionLayoutButton（PTLayoutButton 已正式退役）、导航/Overlay/HUD、输入/Picker、TabBar/Banner/Segment/PageControl，以及最终 SPM/API 所有权、Demo/消费者矩阵、A/B runbook 和发布 handoff。当前门禁为 `Scripts/CI/validate_pt604_v1_release_gate.py`，任务与状态见 `Data/pt604-v1-task-ledger.json`。

6.0.4 仅使用 Swift Package Manager 的 PTools 入口；Demo 的 CocoaPods 依赖仅服务第三方宿主能力，不包含 PTools/PooTools pod 声明。`PTLayoutButton` 是明确的 breaking change，复杂图文按钮请迁移到 `PTActionLayoutButton`，共享 `PTLayoutButtonStyle` 仍保留在 `PooToolsSource/Button/PTActionLayoutButton.swift`。Xcode、宿主、真机、性能、Accessibility/本地化视觉和 Archive 证据保持 `PENDING_JAX`，本轮不自动创建 tag 或推送。

### 6.0.4 PT604-V2 高频运行时与发布收口

PT604-V2-001～030 已完成六个阶段（A～F）的源码与静态收口，并补齐行为合同、Demo/消费者矩阵、String Catalog/可访问性/隐私合同、PTWeb SwiftPM 依赖闭环和交接记录。V2 继续保持 SwiftPM-only，重点覆盖按钮/加载协调器、Fusion/RichText、图片/GIF、Collection/Form、Overlay/TabBar/Banner/Segment 及最新 PTWeb SwiftPM 依赖闭环。源码门禁、Python 合同和 `git diff --check` 已纳入交接；Xcode、宿主、真机、性能、Archive 和最终 tag 保持 `PENDING_JAX`，详见 `Data/pt604-v2-handoff.md`。

### 6.0.3 PTCollectionView 性能专项 release boundary

6.0.3 已完成 PT603-V1-001～060 的源码和静态收口，范围锁定在 PTCollectionView、直接关联的布局/滚动/Banner/Prefetch/Skeleton/Cell 协作者、Demo/测试和发布合同。稳定 ID、事务更新、增量 geometry、Banner projection、资源生命周期、Performance Lab、consumer acceptance matrix、A/B 模板和 candidate-aware release gate 由 `Data/pt603-v1-task-ledger.json` 跟踪；基准脚本不伪造耗时，Xcode、宿主、Archive、真机、视觉和 Instruments 证据保持 `PENDING_JAX`。6.0.2 tag 与历史 Debug 代码不被改写，正式 `6.0.3` tag 由 Jax 在外部验收后决定。

### 6.0.3 PTCollectionView V2 transaction/layout closure boundary

PT603-V2-001～022 已完成源码和静态收口，继续围绕事务投影、瀑布流/Tag 几何、滚动与拖拽代际、PhotoKit/Skeleton 生命周期、A/B harness 和发布门禁补齐 V1 的运行时边界。任务、范围、验收矩阵和交接记录分别见 `Data/pt603-v2-task-ledger.json`、`Data/pt603-v2-scope.json`、`Data/pt603-v2-acceptance-matrix.json` 和 `Data/pt603-v2-handoff.md`；Swift/Xcode、宿主、真机、Archive、视觉和 Instruments 证据保持 `PENDING_JAX`，正式 `6.0.3` tag 由 Jax 外部验收后决定。

### 6.0.3 PTCollectionView V3 final runtime/layout/release closure

PT603-V3-001～013 已完成源码与静态收口：legacy refresh/no-op、ModelStore 单一结构 owner、无限 projection、Normal/Grid/Waterfall 几何、Waterfall prefix/checkpoint、Item Snap 目标查询、PhotoKit 有界 lease、Smart Prefetch/refresh token、真实公共 API A/B fixture 与 candidate-aware final gate 均已纳入 `Data/pt603-v3-task-ledger.json`。A/B 运行入口为 `Scripts/CI/pt603_v3_ab_harness.py`，交接步骤见 `Data/pt603-v3-handoff.md`；Xcode、宿主、Archive、真机、视觉、Instruments 和正式 `6.0.3` tag 仍由 Jax 验收，保持 `PENDING_JAX`。

### 6.0.3 PTCollectionView V4 minimal compatibility/performance closure

PT603-V4-001～009 已完成源码与静态收口：legacy refresh intent/可信 receipt、Normal/Infinite physical Slot 刷新、Smart Prefetch dataset epoch、PhotoKit reset/teardown 证据、Waterfall append checkpoint/结构化 geometry key、Grid repeated group contract、公共 API A/B fixture、严格配对 harness 以及当前版本 release gate 均已纳入 `Data/pt603-v4-task-ledger.json`。当前门禁为 `Scripts/CI/validate_pt603_v4_release_gate.py`，A/B 入口为 `Scripts/CI/pt603_v4_ab_harness.py`；缺少真实同设备样本时保持 `PENDING_JAX`，Xcode、宿主、Archive、真机、视觉、Instruments 与正式 `6.0.3` tag 仍由 Jax 验收。

### 6.0.2 Debug 专项 release boundary

6.0.2 本轮范围锁定在 Debug 产品（PT602-V1-001～100、PT602-V2-001～027、PT602-V3-001～014、PT602-V4-001～008、PT602-V5-001～007），包括 Debug Dashboard、Inspector/Studio 诊断边界、性能/日志/Crash/Network 诊断和诊断包安全。业务模块、TabBar、Media、Auth、Database、YD1688 与 NeonOcean 不在本轮范围内。PT602-V5-001～007 的源码和静态门禁已完成；当前发行入口为 `Scripts/CI/validate_pt602_release_gate.py`，正式 `6.0.2` tag 需等待宿主工程、Archive、真机和性能验收后由 Jax 决定。

### 6.0.1 V1 release boundary

6.0.1 的主线分发只使用 Swift Package Manager；新代码按实际能力显式导入 canonical product，
例如网络使用 `import PooToolsNetwork`，模型使用 `PToolsModelCore`/`PToolsModel`，安全能力使用
`import PooToolsSecurity`。`PooToolsNetWork`、`PooToolsDataEncrypt`、SmartCodable、KakaJSON、
`PToolsNetworkLegacyAdapters` 和旧 umbrella 兼容入口不属于 6.0 live contract。
独立 consumer 的 `not_run`/`blocked` 不代表通过；当前边界请按 [V6 release contract](docs/PT6/PT6_V6_RELEASE_CONTRACT.md)、
[V6 migration guide](docs/PT6/PT6_V6_MIGRATION_GUIDE.md)、[PT601-V1 tracking](docs/PT601/PT601_V1_TRACKING.md)
和 [PT601-V1 release checklist](docs/PT601/PT601_V1_PHASE_F_STATUS.md)、
[PT601-V2 tracking](docs/PT601/PT601_V2_TRACKING.md) 查看。

PT601-V1 已完成源码与静态门禁闭环；Xcode consumer、Archive、真机、视觉和性能证据继续由 Jax
在目标环境填写，未把 `PENDING_JAX` 冒充为正式 GA。

PT601-V2-001～097 已完成源码、静态门禁、逐项 ledger 和 provenance 收口。阶段 F 对 live
manifest、CI、Archive、真机和性能证据采用 fail-closed 规则：历史报告只作背景，当前结果必须
在目标 Apple toolchain/宿主环境重新取得；未取得的结果保持 `BLOCKED_ENV` 或 `PENDING_JAX`。

`5.69.0` 重构了 PhotoPicker 的内部职责：页面协调由 `PTMediaLibViewController` 负责，实例配置和生命周期由 `PTMediaPickerSession` 负责，选择状态由 `PTMediaSelectionStore` 统一维护，相册变更由 PhotoKit 仓库处理，提交由可取消的 `PTMediaSubmissionCoordinator` 处理。旧的 `PTMediaLibConfig.share`、`PTMediaLibManager`、`PTMediaModel`、`PTResultModel` 和历史回调继续可用，迁移建议见 [PhotoPicker 5.69.0 迁移指南](docs/guides/PTPHOTOPICKER_569_MIGRATION_GUIDE.md)。

`5.69.0` 同时修复 `PTNavigationBarManager` 在真实 `UINavigationBar` 中的内容行对齐：左侧按钮、标题和右侧按钮共享宿主局部几何，保留旧导航高度 API 的兼容语义。需要实时内容行高度时使用 `currentNavigationContentHeight(in:)`，需要页面顶到实时导航栏下方时使用 `currentNavigationTopInset(in:navigationController:)`，详情见 [导航栏内容行对齐指南](docs/guides/PTNAVIGATION_BAR_MANAGER_ALIGNMENT_569.md)。

自定义导航栏还会区分 UIKit 实测内容行与宿主局部回退几何，转场和零尺寸布局不会覆盖上一份有效结果；系统垂直导航栏和自定义横向容器按导航栈切换所有权。Example 可通过 `navigation.duo-custom-nav-alignment-regression` 验证自定义标题与按钮在旋转、分屏和 iPhone Duo 下的对齐。

`5.68.0` 将 `PTBannerView` 的滚动实现统一到 `PTCollectionView`：保留 viewport 分页和无限循环，自动轮播在用户拖动及减速期间暂停、滚动完成后恢复，并默认隐藏 Banner 内部滚动条。迁移与配置示例见 [PTCollectionView 滚动样式指南](docs/guides/PTCOLLECTIONVIEW_SCROLL_STYLE_GUIDE.md) 和 [PTBannerView 迁移指南](docs/guides/PTBANNER_PTCOLLECTIONVIEW_MIGRATION_GUIDE.md)。

`PTCodeView` 同时支持本地生成和宿主提供的文本/图片验证码：使用 `setCode(_:)`、`setCodeImage(_:)` 和 `onRefreshRequested` 接入外部数据，不在控件内部联网；6.0 主线通过 SwiftPM `PooToolsCodeView` 使用。

`5.67.4` 统一了系统导航容器与 `PTNavBar` 的自定义标题布局：两者现在共享同一套可用区域、标题尺寸和安全降级解析逻辑，保留 `setCustomTitleView(_:fillSpace:)`、`.auto/.fixed/.fill` 和 SnapKit `.snp` 兼容入口。标题视图会在按钮、安全区、分屏和窗口尺寸变化后幂等刷新；迁移说明见 [导航标题布局指南](docs/guides/PTNAVIGATION_TITLE_LAYOUT_574.md)。

`6.0.1` 继续修复独立 `PToolsConstraintLayout` 的自动布局掩码、最终常量、句柄归属、remake 事务、首次 update、Safe Area 和非法属性校验，并加入可追溯的静态 fixture 门禁；旧 `.snp` 入口继续保持兼容，生产模块仍需按 opt-in 清单逐步迁移。接入与迁移请参阅 [PTLayout 6.0.1 V1 指南](docs/guides/PTLAYOUT_6_0_1_CONSTRAINT_LAYOUT_GUIDE.md) 和 [迁移清单](docs/guides/PTLAYOUT_MIGRATION_CHECKLIST.md)。

`5.66.1` 修复 `PTSearchViewController` 清空输入框后列表被错误清空的问题；点击 clear button 会恢复调用方提供的完整未筛选数据，并保留搜索过程中的结果状态隔离。

5.66.0 新增离线开源许可证能力：只需要 Foundation 的 `PToolsAcknowledgementsCore` 可提供清单查询、统计和导出；需要 UIKit 页面时使用 `PToolsAcknowledgements`。UIKit 适配层可用时，`PTAcknowledgementsViewController` 和 `PTAcknowledgementDetailViewController` 都优先继承 `PTBaseViewController`，复用 PTools 的导航与生命周期逻辑。构建期生成和接入方式见 [PTAcknowledgements 指南](docs/guides/PTACKNOWLEDGEMENTS_GUIDE.md)。

```sh
bash Scripts/pt_acknowledgements_build.sh
bash Scripts/validate_acknowledgements.sh .build/acknowledgements/PTAcknowledgements.json
```

`5.65.8` 将已有的 `PToolsNetworkModelCore` 与 `PToolsFontCatalogCore` target 正式发布为独立 SwiftPM product，调用方可以分别使用类型化网络响应契约和 Foundation-only 字体目录，不必依赖完整 `ptools` 聚合入口。

`5.65.7` 修复 SwiftPM 独立消费者的 BioID → KeyChain 和 ScrollBanner/Guide/MediaViewer → PageControl 依赖边界；新增覆盖全部 library products 的 iOS Xcode consumer host、Debug/Release 矩阵、诊断合并和发布门禁。BaboBuy/YD1688 属于外部宿主，必须在真实项目中完成最终回归。

`5.65.6` 修复 MediaViewer、ScrollBanner 跨 SwiftPM target 访问 Core 内部视频扩展名集合的问题，统一使用公开的 `URL.pt_isVideoResource` 入口；并将该入口纳入全模块符号审计。

`5.65.5` 修复 `PooToolsInput` 的 `YoshikoTextField` 富文本导入，并将 MediaViewer、ScrollBanner、WhatsNewsKit 的 `PToolsUIFoundation` 直接依赖纳入 SwiftPM target 声明；全模块跨 target 符号审计保持通过。

`5.65.4` 全量收口 SwiftPM 独立 target 的导入和直接依赖边界，覆盖 SmartScreenshot、ProgressBar 以及 C7Collector、Hud、Network、Paging、SplitView、Debug、权限等可选模块；同时新增跨 target 符号归属门禁，避免 CocoaPods 聚合模块掩盖独立编译错误。

`5.65.3` 修复 WhatsNewsKit 跨 target 访问内部 `HSL` 类型的问题，改用 Core 公开颜色 API。

`5.65.2` 修复 Banner、WhatsNewsKit 和 Vision 的 SwiftPM 独立 target 依赖与导入边界；CocoaPods 聚合模块不再掩盖这些缺失声明。

`5.65.1` 修复骨架显示时真实 Cell 文案透出的问题，并让 `shimmer-avatar` 的头像占位保持为圆形；骨架隐藏后会恢复调用方原先设置的列表透明度。

`5.65.0` 为 `PTCollectionView` 提供了独立骨架覆盖层。骨架不会修改 Diffable 数据或触发业务 Cell 回调，旧入口仍可直接使用；需要自定义布局、内容和动画时，参见 [PTCollectionView Skeleton 指南](docs/guides/PTCOLLECTIONVIEW_SKELETON_GUIDE.md)。

5.64.10 为所有 `TextFieldEffects` 样式提供统一的输入活动状态回调：`activityChangeHandler` 会在获得焦点、失去焦点、文本变化或程序化赋值导致状态改变时通知外部调用方，`isActive` 可随时读取当前状态。详见 [Input 输入框指南](docs/guides/PTINPUT_TEXTFIELD_EFFECTS.md)。

5.64.9 修复 `YoshikoTextField` 的边框颜色与占位符配置耦合问题：`activeBorderColor` 只控制激活边框，默认沿用共享占位符配置，需要时可单独设置 `activePlaceholderColor`、`activePlaceholderFont` 和 `activePlaceholderAtt`；悬浮状态会按占位符实际高度动态预留输入区域。

5.64.8 起默认 `Core` / `Device` 不链接 CoreNFC；未使用 NFC 的 App 不会因设备能力检测被动携带 NFC 框架。需要 NFC 时请显式选择 `PooTools/NFCKit`，并由宿主配置对应的使用说明和 entitlement；否则不要添加 NFC 使用说明或能力声明，并在 App Review Notes 中说明未使用 NFC。

5.64.6 统一了 Input TextFieldEffects / `PTHoshiTextField` 的占位符、富文本和间距配置，并补齐 Input 的 SwiftPM / CocoaPods 直接依赖。图片加载现在按窗口屏幕比例统一点尺寸与像素尺寸，图片视图和按钮会先显示占位图，待布局稳定后再进行高分辨率解码。详见 [Input 输入框指南](docs/guides/PTINPUT_TEXTFIELD_EFFECTS.md) 与 [高分辨率图片加载指南](docs/guides/PTIMAGE_HIRES_LOADING.md)。

5.64.5 完成 SwiftPM 全仓跨 target 兼容性治理：补齐跨模块源码的直接 import 和 target 依赖，Banner 的轻量清理逻辑改用 UIKit 原生 API，并新增 target、符号、条件编译、资源和消费者矩阵报告。SwiftPM 使用说明见 [SwiftPM Product / Module 矩阵](docs/guides/SPM_PRODUCT_MODULE_IMPORT_MATRIX.md)。

5.64.4 修复 SwiftPM 与 CocoaPods 独立 Target 对聚合模块符号的隐式依赖：调试诊断显式导入 UIKit，Input、Stepper、Router、SocketKit、Share、DEBUG 和权限相关入口的模块依赖保持显式且一致。

5.64.1 为 `PTRichText` 的 `.image`、远程图片和动态图片附件增加 `baselineOffset`。例如：

```swift
let richText: PTRichText = "图片 \(.image(image, .custom(size: CGSize(width: 24, height: 24)), baselineOffset: -2))"
let configuration = PTRichTextImageConfiguration(size: CGSize(width: 24, height: 24), baselineOffset: 2)
let remoteText = PTRichText.image(source: imageURL, configuration: configuration)
```

5.64.0 将 `PTCustomerAlertController` 的操作按钮统一为 iOS 17+ 可用的胶囊布局：支持长文案、多按钮滚动、主/取消操作排序、Dynamic Type、Reduce Transparency 和 iOS 26 原生 Glass 回退。使用方式见 [PTCustomerAlertController 胶囊操作指南](docs/guides/PTCUSTOMER_ALERT_CAPSULE_ACTIONS.md)。

5.63.6 修复 `PTNavBar` 作为普通 View 使用时的自定义按钮布局：按钮尺寸会在重新挂载前从 `bounds` 快照，伪导航栏使用宿主的实际高度，并与系统导航栏复用同一套按钮布局逻辑。

5.63.5 为 TabBar 选中背景增加独立样式覆盖。旧配置保持原有材质继承行为；需要普通颜色时，可以这样配置：

```swift
let layout = PTTabBarLayoutAppearance(
    tabSelectedMetail: true,
    tabSelectedMetailColor: .systemBlue,
    tabSelectedMetailStyle: .classic
)
let appearance = PTTabBarAppearance(layout: layout)
```

`tabSelectedMetailStyle` 使用 `nil` 时继续继承 TabBar 的整体样式；`.classic` 为纯色，`.material` 和 `.glass` 分别使用系统材质或玻璃效果。

5.63.4 修复 `pt_loadCoreImage` 在异步加载开始前未显示 `emptyImage` 的问题，避免图片视图在请求期间继续展示旧内容。

5.63.0 增加 iPhone Duo 自适应 Navigation / TabBar：默认复用 UIKit 的 Scene-aware 垂直 Bar 能力，旧系统和未提供 vertical edge 的场景保持横向 PTools 外观；几何、overflow、reserved region 和 DEBUG overlay 说明见 [iPhone Duo 自适应 Bar 指南](docs/guides/PTIPHONE_DUO_ADAPTIVE_BARS.md)。

DebugNetwork 2.0 是只读观测工具，支持 immutable capture、Timeline、过滤、脱敏 cURL/HAR/Text 导出和多 Scene presentation。使用方式见 [DebugNetwork 指南](docs/debug/DEBUG_NETWORK.md)。

5.61.0 增加 `PTSplitViewController` 的 iPhone / iPad 自适应分栏、compact 导航栈、Router、状态
恢复和 Inspector Demo，同时增加 `PTNetworkSpeedTester`、`PTPingSession`、HeartRate 安全状态和
`PTStorage` 文件 I/O 收口。使用示例见
[SplitView 指南](docs/splitview/PTSplitViewController_Guide.md)、[测速指南](docs/network/PTNetworkSpeedTester_Guide.md)、
[Ping 指南](docs/ping/PTPingSession_Guide.md) 和 [5.61.0 迁移说明](docs/migrations/5.61_RUNTIME_SAFETY.md)。

5.62.0 增加可选的应用基础设施：SQLite 数据库、认证、离线同步、后台传输、StoreKit 2、可观测性、
WKWebView Bridge、MapKit、App Attest/DeviceCheck、远程配置和 SSE/WebSocket 实时能力。它们不进入
默认 Core 或 `PooToolsAll`，按需选择 `PTools*` SwiftPM product。
使用边界和迁移示例见 [5.62.0 应用基础设施指南](docs/guides/PTOOLS_APPLICATION_INFRASTRUCTURE_5_62.md)。

5.62.1 解耦 TabBar 的选中背景 Insets、Item 内容 Insets 和内容 Offset，并修复 `UILabel` / `UIImageView`
使用 `backgroundGradient` 时渐变层遮挡文字或图片的问题。迁移方式见
[5.62.1 TabBar 与渐变迁移说明](docs/migration/5.62.1_TABBAR_CONTENT_SELECTION.md)。

5.62.2 修复 `tabItemContentInsets` 不改变真实 `content.view` 尺寸的问题：正值缩小内容、有限负值扩展内容，
并让 Badge、Mini、UIImage、Lottie 和自定义 Content 复用同一份尺寸计算。迁移方式见
[5.62.2 TabBar Content Size 修正](docs/migration/5.62.2_TABBAR_CONTENT_SIZE_FIX.md)。

`PTCollectionView` 的 Diffable 内容刷新、稳定身份、布局失效和快速更新用法见
[PTCollectionView Diffable 更新指南](docs/guides/PTCOLLECTIONVIEW_UPDATE_GUIDE.md)。

5.63.3 修复 Header / Cell 重复间距，补充 Section 外边距、Header spacing、嵌套 Grid 宽度和
真实 layout attributes 测量方式，详见 [PTCollectionView Header / Cell 间距指南](docs/guides/PTCOLLECTIONVIEW_HEADER_CELL_SPACING.md)。

运行中切换 Normal、Gird、WaterFall、Horizontal、Tag 和 Custom 布局，以及保留位置、选中状态和配置同步，
见 [PTCollectionView Runtime Layout 切换指南](docs/guides/PTCOLLECTIONVIEW_LAYOUT_SWITCH_GUIDE.md)。

Core 的 `UIControl` 原生菜单、动态菜单和 Selection Menu 用法见
[UIControl Menu 指南](docs/guides/PTCONTROL_MENU_GUIDE.md)。

## Requirements

- iOS 17.0+
- Swift 6+
- Xcode 适配当前 SDK

## Installation

### Swift Package Manager

在 Xcode 中添加：

```text
https://github.com/crazypoo/PTools.git
```

### PTools 6.0 主线安装规则

PTools 6.0 主线以 Swift Package Manager 为唯一推荐安装入口，调用方应选择最小的公开 product，
并在 target 中直接声明实际使用的 Swift module。`PooToolsAll` 仅用于完整展厅或确实需要全量能力的
宿主，不应作为业务模块的隐式依赖。产品/import 对照和 6.0 迁移行为见
[PT6 SwiftPM Product / Module Matrix](docs/PT6/PT6_SPM_PRODUCT_IMPORT_MATRIX_6.md) 与
[6.0 迁移说明](docs/migration/MIGRATION_6.md)。

5.69.x 仅作为历史回滚资料保留；需要固定 5.69 兼容行为时使用消费者自己保存的原始 checkout
和 lock。6.0 主线不再创建或维护 PTools Podspec、PTools Podfile 声明或 CocoaPods 发布入口。

最常用的 product 是 `ptools`（Core）。其他功能 product 与 import module 的对应关系见
[模块选择与安装指南](docs/guides/MODULES.md)。

模型转换可以单独使用 Foundation-only 的 `PToolsModelCore` / `PToolsModel`，不需要引入
SmartCodable 或 KakaJSON：

```swift
struct User: Codable { let id: Int; let name: String }
let user = try User.pt.model(from: #"{"id":1,"name":"Jax"}"#)
let json = try user.pt.jsonString()
```

PTModel 与 Network 的嵌套模型、响应包裹和 `modelPath` 用法见
[5.60.0 Quick Start](docs/model/PTMODEL_NETWORK_QUICKSTART_5_60.md)。

设备身份与系统能力可单独使用 SwiftPM `PToolsDevice`，迁移方式见
[DeviceKit 迁移指南](docs/migrations/DEVICEKIT_TO_PTOOLS_DEVICE.md)。

Form 2.0 的多 Section、布局、校验、键盘、无障碍和自定义 Renderer 用法见
[PTools Form 2.0 指南](docs/guides/PTOOLS_FORM_GUIDE.md)，从 5.56.x 迁移请阅读
[Form 2.0 迁移说明](docs/migrations/5.57_FORM_2.md)。

引导提示使用 SwiftPM `PooToolsInstructions`。它复用
Overlay 的 Scene、Anchor、定位和生命周期能力，不创建第三方引导窗口。使用示例见
[PooToolsInstructions 指南](docs/guides/PTINSTRUCTIONS_GUIDE.md)。

分段和分页控件从 5.31.1 起提供稳定 ID、动态角标更新、懒加载页面、生命周期、Header/固定 Header、内外层滚动协调、刷新控件和回顶入口。旧 JX 场景迁移请阅读
[YDShipOrder Paging 教程](docs/migrations/YD_SHIP_ORDER_PTOOLS_PAGING_TUTORIAL.md)。

包入口、直接依赖、测试领域、文档治理和公开 API 迁移分别见
[PACKAGE_MATRIX](docs/architecture/PACKAGE_MATRIX.md)、
[DEPENDENCY_MATRIX](docs/architecture/DEPENDENCY_MATRIX.md)、
[TEST_MATRIX](docs/maintainers/TEST_MATRIX.md)、
[PTools 文档索引](docs/index/README.zh-Hans.md) 和
[6.0 迁移说明](docs/migration/MIGRATION_6.md)。

5.35.0 的 P1 高阶能力使用说明见
[P1 Advanced Capabilities 指南](docs/guides/PTOOLS_P1_ADVANCED_CAPABILITIES.md)。

5.36.1 的 P0/P1/P2 收口与 P2 现代系统扩展使用说明见
[P2 Modern Extensions 指南](docs/guides/PTOOLS_P2_MODERN_EXTENSIONS.md)。

### Native HTTP Server

`PToolsHTTPServer` 基于 iOS 17+ `Network.framework` 和 Swift 6 actor，提供类型化请求/响应、
增量 HTTP/1.1 解析、Keep-Alive、静态文件 Range、SSE、gzip、TLS、Bonjour 和可选中间件。
文件浏览器单独位于 `PToolsHTTPFilePortal`；旧的 `PooTools/GCDWebServer` subspec 只保留为
兼容别名，不再引入 GCDWebServer 或 WebUploader。迁移示例见
[GCDWebServer 迁移指南](docs/migrations/GCDWEBSERVER_TO_PTOOLS_HTTP_SERVER.md)。

## Quick Start

### Base 页面

```swift
@MainActor
final class ExampleViewController: PTBaseViewController {
    override func preferredNavigationBarStyle() -> PTNavigationBarStyle {
        .solid(.systemBackground)
    }
}
```

### 列表页面

`PTListViewController` 只承载一个 `PTCollectionView`，`.Normal` 可用于类表格纵向列表，其他
布局类型继续提供 Gird（网格）、Waterfall、Tag、Horizontal 和 Custom；公开枚举使用历史拼写 `.Gird`。

```swift
@MainActor
final class ExampleListViewController: PTListViewController {
    override func makeListViewConfiguration() -> PTCollectionViewConfig {
        let configuration = PTCollectionViewConfig()
        configuration.viewType = .Normal
        return configuration
    }
}
```

已展示的列表也可以安全切换布局；`.Gird` 是当前公开 case 的历史拼写：

```swift
list.updateLayoutConfiguration(animated: true) { config in
    config.viewType = .Gird
    config.rowCount = 2
    config.cellLeadingSpace = 8
    config.cellTrailingSpace = 8
}

list.switchLayout(to: .Normal, scrollPolicy: .firstVisibleItem)
```

### 图片和媒体

图片加载优先使用 `PTLoadImageFunction.loadImage(source:)`，大图按 `targetSize` 通过
`PTImageDownsampler` 解码；视频缩略图使用 `PTVideoThumbnailService` 和变体缓存；保存图片或视频使用
`PTMediaSaveService`。旧入口仍兼容，迁移条件见
[MIGRATION_6.md](docs/migration/MIGRATION_6.md)。

### Rich Text

富文本统一使用 `PTRichText`，底层存储为 Foundation `AttributedString`，需要 UIKit 展示时显式桥接：

```swift
let title: PTRichText = "欢迎 \(userName, .foreground(.secondaryLabel))"
titleLabel.pt_apply(richText: title)
```

图片和视频附件通过 `PTLoadImageFunction` 的统一 source 入口加载；Core 模块只负责封面、播放标记、
时长和点击事件，不在富文本内持有播放器：

```swift
@MainActor
func applyMedia() {
    let text = PTRichText("封面：")
        .appendingImage(source: imageSource,
                        configuration: .init(estimatedAspectRatio: 1))
        .appendingVideo(source: videoURL,
                        configuration: .init(estimatedAspectRatio: 16.0 / 9.0))

    let loader = PTLoadImageFunction.makeRichTextMediaLoader()
    titleLabel.pt_apply(richText: text,
                        mediaLoader: loader) { interaction in
        if case .media(.video(let id)) = interaction {
            // 交给宿主播放器或 PTMediaBrowser 处理，不在 PTRichText 内创建 AVPlayer。
            print("播放视频附件：\(id)")
        }
    }
}
```

`imageSource` 可以直接使用 URL、String、UIImage、Data、AVAsset 或其他
`PTLoadImageFunction.loadImage(source:)` 支持的来源。下载中的内容先显示占位图，复用或替换富文本时旧请求会取消，
避免异步结果串写。Action、链接、匹配、Markdown、本地化和附件描述仍保持为值数据；点击行为通过
`PTTextActionRegistry` 或控件回调注册，不把闭包写进富文本模型。

内嵌图片需要参与多行布局时，直接使用 `UILabel.pt_apply(richText:)` 即可；渲染器会在 UIKit 显示副本上
安全处理附件的 `baselineOffset`，不会强制修改调用方的 `numberOfLines` 或 `lineBreakMode`。可在 Example
中打开 `Rich Text · Attachment Multiline Regression` 验证 24×24 图片、不同高度和换行 Action。
详见 [PTRichText 多行附件布局指南](docs/guides/PTRICHTEXT_MULTILINE_ATTACHMENTS.md)。

需要只限制一段长文本而保留后续日期、Action 和附件时，使用 `PTRichTextFlowLabel` 与显式片段属性：

```swift
let order = PTRichText(string: "Order 20261024-PT-000000000000",
                       with: [.numberOfLines(1),
                              .fragmentLineBreakMode(.byTruncatingTail),
                              .keepWithNextAttachment()])
let flowLabel = PTRichTextFlowLabel()
flowLabel.numberOfLines = 0
flowLabel.pt_apply(richText: order + " " + attachment + "\nCreated 2026-10-24 12:34")
```

旧的 `UILabel`/`UITextView` 入口继续保持完整文本行为；片段限行不会隐式改写宿主的全局行数或段落换行配置。

### 搜索页面

需要完整搜索容器时选择 `PooTools/Search` 或 `PooToolsSearch`；只使用输入框时继续选择
`PooTools/SearchBar` 或 `PooToolsSearchBar`。搜索基类复用 `PTListViewController`、`PTCollectionView`
和 `PTSearchBar`，统一处理取消、防抖、竞态、历史、分页、刷新、空状态和错误状态。

```swift
@MainActor
final class ExampleSearchViewController: PTSearchViewController<String> {
    private let source: [String] = []

    override func search(keyword: String) async throws -> [String] {
        source.filter { $0.localizedCaseInsensitiveContains(keyword) }
    }

    override func didSelect(item: String, at indexPath: IndexPath) {
        // English: Handle the selected result.
        // Español: Procesa el resultado seleccionado.
        // 中文：处理用户选中的搜索结果。
    }
}
```

### Picker

- 单图片、单视频和相机：`PooToolsImagePicker` / `PooTools/ImagePicker`。
- 多选、原图、Live Photo、自定义 PhotoKit 浏览：`PooToolsPhotoPicker` / `PooTools/PhotoPicker`。
- 需要把滚轮选择器放入已有页面时，先 `configure(...)`，再添加到宿主 View；覆盖层展示才调用 `show()`。

### Network

新代码使用 `PTNetworkRequest` 与 `PTNetworkExecutor`，普通参数、Body、上传、下载、取消、缓存、
重试、去重和认证刷新统一由 Network 请求管线处理。新代码必须使用类型化入口；动态 `Any` 与 KakaJSON 只存在于显式 opt-in 的 legacy adapter product，不是 6.0 默认公共入口。

### SF Symbols

Core 使用 `PToolsSymbols` 提供类型化 SF Symbols、别名、回退和可选变量值解析。新代码优先使用
`UIImage(ptSymbol:)` 或 `UIImage.pt_symbol(_:fallback:)`；只有服务端或运行时拼接名称才使用
`PTSymbol(rawValue:)`。具体迁移规则见
[SafeSFSymbols 迁移指南](docs/migrations/SAFESFSYMBOLS_TO_PTSYMBOL.md)。

### Socket / Security

新 WebSocket 代码使用 actor 隔离的 `PTWebSocketClient`；`PTSocketManager`、旧 DataEncrypt
和其他已退休的 5.x 入口不再属于 6.0 公共 API。新安全代码使用 `PTSecurity` 的
CryptoKit/Security.framework 入口，不把第三方类型暴露到新入口。

### Debug

Debug 和 PTInstruments 不会自动进入 Core 运行路径；测试环境显式安装 `PooToolsDEBUG` 后，
使用 `LocalConsole.console(for:)` 或 `PTInstrumentRecorder`。多 Scene 页面应传入明确的
`UIWindowScene`，避免控制台显示到错误窗口。5.18.0 起可通过 `PTDebugHookRegistry` 统一安装/卸载
诊断 Hook，并使用 `.pttrace` 的导入、回放和对比入口分析录制结果。

## Documentation

- [模块选择与安装](docs/guides/MODULES.md)
- [Example 页面与回归入口](docs/guides/EXAMPLE.md)
- [当前架构](docs/architecture/ARCHITECTURE.md)
- [Swift 6 并发边界](docs/architecture/CONCURRENCY.md)
- [Debug 与 PTInstruments](docs/architecture/DEBUG_AND_INSTRUMENTS.md)
- [依赖与模块边界](docs/architecture/DEPENDENCIES.md)
- [CocoaPods / SwiftPM 包矩阵](docs/architecture/PACKAGE_MATRIX.md)
- [直接依赖矩阵](docs/architecture/DEPENDENCY_MATRIX.md)
- [5.x 到 6.0 迁移](docs/migration/MIGRATION_6.md)
- [PT601-V1 实施追踪](docs/PT601/PT601_V1_TRACKING.md)
- [6.0.0 版本历史唯一入口](docs/PT6/PT6_VERSION_HISTORY.md)
- [V6 模块指南边界](docs/PT6/PT6_V6_MODULE_GUIDES.md)
- [V6 文档保留规则](docs/PT6/PT6_V6_DOCUMENTATION_RETENTION.md)
- [6.x 路线图](docs/PT6/PT6_V6_ROADMAP.md)
- [测试矩阵](docs/maintainers/TEST_MATRIX.md)
- [发布流程](docs/maintainers/RELEASE.md)
- [质量与验收](docs/maintainers/QUALITY.md)
- [路线图](ROADMAP.md)
- [变更记录](CHANGELOG.md)

## Privacy and Permissions

使用相机、相册、麦克风、定位、联系人、蓝牙、健康数据或其他系统能力时，请在宿主 App 的
Info.plist 配置对应的隐私权限说明。压缩/解压相关能力按项目需要链接 `libz.tbd`。

## License

PooTools 使用 MIT License，详见 [LICENSE](LICENSE)。
