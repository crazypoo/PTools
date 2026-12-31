# PTools 发布清单

## 6.0.4 PT604-V1 高频 UIKit、Collection 与发布闭环

- [x] `VERSION`、README、ROADMAP、CHANGELOG、RELEASE 和 PT604-V1 task/scope/acceptance ledger 已切换到 `6.0.4` 候选边界。
- [x] PT604-V1-001～016 已完成 6.0.3 基线、Collection 延期项、PhotoKit/Waterfall/Grid、公共 A/B fixture、严格候选绑定和当前版本门禁。
- [x] PT604-V1-017～028 已完成图片请求 owner、零尺寸 admission、downsample/cancellation、Kingfisher/GIF/cache 生命周期。
- [x] PT604-V1-029～042 已完成 PTActionLayoutButton、PTLayoutButton 退役、Cell 复用和 RichText 缓存/附件所有权。
- [x] PT604-V1-043～062 已完成导航/Overlay/HUD/反馈与 Search/Form/Picker/Input/轻控件收口。
- [x] PT604-V1-063～072 已完成 TabBar、Banner、Segment、PageContainer/PTPaging、NestedScroll 和 PageControl 高频更新收口。
- [x] PT604-V1-073～080 已完成 SPM/API 所有权、Demo/消费者矩阵、迁移文档、A/B runbook、静态门禁和 handoff；当前 PTools 入口没有 active CocoaPods pod 声明。
- [ ] Xcode consumer、宿主 runtime、真机、视觉/Accessibility、本地化、Instruments、Release Archive/signing 和正式 `6.0.4` tag 仍由 Jax 验收；本轮不自动创建 tag、不推送远端。

## 6.0.4 PT604-V2 高频运行时与发布收口

- [x] 已建立 `Data/pt604-v2-scope.json`、`Data/pt604-v2-task-ledger.json`、`Data/pt604-v2-release-contract.json`、`Data/pt604-v2-acceptance-matrix.json` 和 `Data/pt604-v2-ab-manifest.json`。
- [x] 当前 workflow 按 `VERSION` 路由 6.0.2、6.0.3、6.0.4；V2 gate 只接受显式 candidate 的 exact commit/tree，working-tree 仅用于开发反馈。
- [x] PT604-V2-001～030 已完成六阶段源码、静态合同、Demo/消费者矩阵、PTWeb 依赖闭环和 release handoff；对应任务台账已全部标记 `DONE`。
- [ ] Xcode consumer、宿主 runtime、真机、视觉、Accessibility、本地化、Instruments、Release Archive/signing 和正式 `6.0.4` tag 仍由 Jax 验收；本轮不自动创建 tag、不推送远端。

## 6.0.3 PTCollectionView V1

- [x] `VERSION`、README、ROADMAP、CHANGELOG 和 PT603-V1～V4 task/scope ledger 已切换到 `6.0.3` 候选边界。
- [x] PT603-V1-001～008（阶段 A）已完成 Collection scope、身份/公开 API 基线、opt-in 性能计数器、确定性 benchmark fixture、消费者矩阵、actor 所有权清单和 version-aware source gate。
- [x] PT603-V1-009～020（阶段 B）已完成稳定 ID ModelStore、事务 owner、changed-only 内容提交和可见 Cell 快速路径。
- [x] PT603-V1-021～032（阶段 C）已完成原生 repeated group、瀑布流增量 geometry、revisioned layout/height cache 和回归 fixture。
- [x] PT603-V1-033～042（阶段 D）已完成全局 row/page 索引、无限投影 bounded slot、Index/drag/drop 局部更新、Banner refresh anchor 和 AutoScroll no-op admission。
- [x] PT603-V1-043～052（阶段 E）已完成 Cell binding receipt、PhotoKit prefetch lease、Smart Prefetch revision、Skeleton commit 事件、runtime attachment generation 和 decoration 成本收口。
- [x] PT603-V1-053～060（阶段 F）已完成 Performance Lab/压力入口、consumer acceptance matrix、真机 A/B 模板、release contract、candidate-aware final gate 和 60 项 ledger 收口。
- [ ] Xcode consumer、Archive、宿主、真机、视觉、Instruments 性能证据和正式 `6.0.3` tag 仍由 Jax 验收；不以静态准备冒充性能收益，本轮不自动创建 tag。

## 6.0.3 PTCollectionView V2

- [x] PT603-V2-001～022 的 5 个阶段已完成源码与静态收口：事务/receipt、布局几何与缓存、projection/滚动/拖拽代际、PhotoKit/Skeleton 生命周期、A/B harness 和 candidate-aware gate。
- [x] `Data/pt603-v2-task-ledger.json`、`Data/pt603-v2-scope.json`、`Data/pt603-v2-acceptance-matrix.json`、`Data/pt603-v2-release-contract.json` 和 `Data/pt603-v2-handoff.md` 已形成可追溯交接证据；A/B 脚本在没有真实同设备样本时保持 `PENDING_JAX`，不伪造通过。
- [ ] Xcode consumer、Archive、宿主 runtime、真机、视觉、Instruments 性能证据和正式 `6.0.3` tag 仍由 Jax 验收；本轮不自动创建 tag、不推送远端。

## 6.0.3 PTCollectionView V3

- [x] PT603-V3-001～013 已完成源码、静态 gate、ledger、公共 API A/B fixture、真实样本 validator、release contract 和 handoff 收口。
- [x] PhotoKit lease、Smart Prefetch/refresh token、布局几何/Waterfall checkpoint、Item Snap 和 projection/refresh 代际边界已完成代码级收口。
- [ ] Xcode consumer、Archive、宿主 runtime、真机、视觉、Instruments 性能证据和正式 `6.0.3` tag 仍由 Jax 验收；本轮不自动创建 tag、不推送远端。

## 6.0.3 PTCollectionView V4

- [x] PT603-V4-001～009 已完成源码与静态收口：refresh intent/receipt、physical Slot 刷新、Smart Prefetch dataset epoch、PhotoKit reset/teardown、Waterfall append checkpoint、结构化 geometry key、Grid repeated group、公共 API A/B fixture、strict A/B harness 和当前 release gate。
- [x] `Data/pt603-v4-task-ledger.json`、`Data/pt603-v4-scope.json`、`Data/pt603-v4-acceptance-matrix.json`、`Data/pt603-v4-release-contract.json`、`Data/pt603-v4-ab-manifest.json` 与 `Data/pt603-v4-handoff.md` 已形成可追溯交接证据；缺少真实同设备样本时保持 `PENDING_JAX`。
- [ ] Xcode consumer、Archive、宿主 runtime、真机、视觉、Instruments 性能证据和正式 `6.0.3` tag 仍由 Jax 验收；本轮不自动创建 tag、不推送远端。

## 6.0.1

- [x] `VERSION`、README、ROADMAP、CHANGELOG 和 PT601-V1 状态/追踪文档已同步到 `6.0.1`。
- [x] PT601-V1-001～128 的源码、静态 contract、live-manifest gate、provenance 和 release checklist 已生成。
- [x] PT601-V2-001～097 的源码、逐项 ledger、provenance、阶段 fixture、严格 Phase F validator 和 live-manifest capture 入口已生成。
- [x] V1 历史 ledger 保持不可变；历史 manifest 明确标为 `HISTORICAL_REFERENCE_ONLY`，不替代当前 Apple toolchain 的 live 结果。
- [ ] Demo host、SwiftPM consumer、Archive、真机、视觉、性能与正式 tag 仍需由 Jax 验收；本轮不自动创建 tag。

## 6.0.2 Debug V2

- [x] PT602-V2-001～006（阶段 A）的 candidate-aware release gate、capability policy/lease 和 Demo 旧入口收口已实施。
- [x] PT602-V2-007～018（阶段 B）的 Console、Network、Crash、File、UserDefaults 和诊断包隐私边界已实施，静态门禁通过。
- [x] PT602-V2-019～022（阶段 C）的 Instruments 采样代际、owner lease、性能测量生命周期和泄漏记录预算已实施，静态门禁通过。
- [x] PT602-V2-023～027（阶段 D）的 Studio/Inspector 传输代际、Location opt-in、Color capture 预算、Loaded Libraries 取消和 Eye Tracking 生命周期已实施，静态门禁通过。
- [ ] SwiftPM/Xcode consumer、Archive、宿主 runtime、真机、视觉、Instruments 性能证据和正式 tag 仍由 Jax 验收；未执行项保持 `PENDING_JAX`，不提前视为发布通过。

## 6.0.2 Debug V3

- [x] PT602-V3-001～004：当前 6.0.2 门禁、候选路径/资源目录范围、V2 001～032 交叉台账和历史 PT601 门禁隔离已完成。
- [x] PT602-V3-005～011：Debug capability/access、日志/网络运行时、Crash/诊断隐私、采样代际、Inspector 取消和残余清理已完成源码收口。
- [x] PT602-V3-012～014：Dashboard 实时游标/间隙提示与 Demo 入口、typed redacted 诊断包/私有 lease/预算前置、环境 revision/ABA 回滚和最终 release handoff 静态收口已完成。
- [ ] SwiftPM/Xcode consumer、Archive、宿主 runtime、真机、视觉、Instruments 性能证据和正式 tag 仍由 Jax 验收；未执行项保持 `PENDING_JAX`，不提前视为发布通过。

## 6.0.2 Debug V5

- [x] PT602-V5-001～002：URLProtocol transport/capture admission 解耦、capture generation 线性提交和跨 stop/restart 代际淘汰已完成。
- [x] PT602-V5-003～005：typed settings policy/rollback、revisioned log/network budget、allowlisted diagnostic artifact 和 presenter-scoped sharing 已完成。
- [x] PT602-V5-006～007：Dashboard epoch cursor、有限 catch-up、生命周期安全本地化、V4 closure、V5 ledger、candidate gate、CI workflow 和 release handoff 静态门禁已完成。
- [ ] SwiftPM/Xcode consumer、Archive、宿主 runtime、真机、视觉、Instruments 性能证据和正式 tag 仍由 Jax 验收；未执行项保持 `PENDING_JAX`，不提前视为发布通过。

## 6.0.2 Debug V4

- [x] PT602-V4-001～003：6.0.2 当前 release gate、历史/当前 contract 隔离、V3 交叉台账和解析器错误分类已完成。
- [x] PT602-V4-004～006：采样器与 Network URLProtocol 代际生命周期、typed 诊断包、环境设置、预算和分享 capability 边界已完成。
- [x] PT602-V4-007～008：Dashboard observer 合并刷新、有限间隙重同步、滚动/Dynamic Type、五语言 Debug 目录、Demo 入口和 release handoff 静态门禁已完成。
- [ ] SwiftPM/Xcode consumer、Archive、宿主 runtime、真机、视觉、Instruments 性能证据和正式 tag 仍由 Jax 验收；未执行项保持 `PENDING_JAX`，不提前视为发布通过。

## 6.0.0

- [x] `VERSION` 已切换到 `6.0.0`，当前主线仅通过 SwiftPM 分发 PTools。
- [x] PTools Podspec、PTools Podfile 声明、PTools CocoaPods lint/构建脚本和 CocoaPods 专用宏已从当前交付路径移除。
- [ ] Demo host 的第三方 Pods、Xcode host build、consumer/真机/Archive 与正式 tag 仍需由 Jax 在对应宿主环境验收。

## 5.69.0

- [x] Duo 收尾代码项已完成：AutoScale/Permission 使用局部容器几何，PhotoPicker pullbar 使用实测 frame 并幂等更新 inset，EyeTracking 增加标定可信度和失效降级。
- [x] 审计器改为证据驱动：焦点状态不再由硬编码 `fixed` 直接决定；新增几何白名单、self-test、CI metadata、测试矩阵模板和提交快照过期告警。
- [x] iPhone Duo 增量审计已按当前源码 revision 重新生成 inventory、global geometry hits、coverage、findings closure 和 test matrix；报告带有 manifest hash 与规则版本。
- [x] A01-A06 与 N01-N09 的源码消费点已完成局部坐标、安全区、Window/Scene 所有权和零尺寸媒体路径收口；旧公开兼容入口保留。
- [x] `validate_duo_adaptive_bars.sh` 严格门禁、Swift 前端解析、`git diff --check` 和 PooTools-Example iOS Simulator Debug 完整构建通过。
- [x] PooTools-Example iOS Simulator Release（arm64、无签名）构建通过；外部 Pods 弃用警告和 Metal 工具链搜索路径警告单独保留。
- [ ] XCUITest、截图差异、Instruments 和真实 iPhone Duo 外屏/内屏/折叠验收仍需执行；未执行项保持 pending，不作为发布通过依据。
- [x] `PTNavigationBarManager` 使用真实 `UINavigationBar` 宿主的内容行解析；左、标题、右内容共享 host-local `contentRect`，保留旧高度 API 兼容语义。
- [x] 内容行更新接入安装、样式、Push/Pop、Large Title 和 `PTBaseNavControl` 布局生命周期；重复几何不重建约束，背景层仍独立覆盖状态栏区域。
- [x] 新增 `PTNavigationContentRowResolver` 纯值回归测试、非 44pt 宿主高度测试、safe-area/large-title 边界测试，以及运行时容器高度回归。
- [x] 新增默认关闭的 `PTOOLS_NAVIGATION_GEOMETRY_DEBUG=1` DEBUG 诊断开关；仅在异常时输出 host/frame/row/reserved-intersection/midY，不输出业务内容。
- [x] 导航栏内容行对齐指南和 `currentNavigationContentHeight(in:)` 兼容说明已补齐。
- [x] 自定义导航栏内容行现在区分 observed/fallback/deferred 几何证据，系统/自定义渲染器切换按导航栈收敛；背景层不再依赖私有 UIKit 子视图清理。
- [x] 新增 `navigation.duo-custom-nav-alignment-regression` Demo，覆盖自定义标题、左右按钮、旋转、分屏和安全区变化。
- [x] Duo 合盖/展开恢复改为统一 `reconcileNavigationBar(in:reason:)`：trait、safe-area、layout、尺寸转场和容器入 Window 都会按当前可见控制器重新收敛 renderer 与导航项 owner。
- [x] 自定义/系统渲染器切换仅清理 PTools-owned native wrapper；状态栏与 active reserved region 进入内容行 resolver，DEBUG 诊断包含 owner、window rect、碰撞交集和 generation，并按签名去重。
- [x] 新增导航渲染器重复切换、可见控制器变化、取消转场和稳定回调 no-op 的纯值回归用例；Demo 展示 A1/A2/A4/A5/A6 场景与当前 Scene 几何摘要。
- [ ] iPhone 15 Pro Max / BaboBuy 真机 View Debugger、iOS 17/26/27 视觉回归和现场 frame 证据仍需宿主现场完成；不能以模拟器构建替代真机验收。
- [ ] 真正可折叠 iPhone Duo 的 A1–A9（含不旋转展开、展开竖屏、重复 20 轮、交互式 Pop 和系统/经典双策略）截图、日志与点击验证仍为 `PENDING_DEVICE`；未获得设备前不宣称 100% 完成。
- [x] `VERSION`、`PooTools.podspec` 的 canonical version source、CHANGELOG、README、ROADMAP 和 Podfile.lock 同步到 `5.69.0`。
- [x] PhotoPicker 拆分为页面协调、实例 Session、唯一选择 Store、Selection Policy、PhotoKit Album Repository、提交协调器和纯 UI View/Cell 边界。
- [x] 图片/视频混选、pending 选择、取消、编辑替换、相册变化、截图刷新和临时视频回收路径已完成代码级收敛。
- [x] 删除旧 `PTFetchImageOperation`，保留 `PTMediaRequestCoordinator`、`PTMediaSaveUI` 和公开 Manager/API 兼容入口。
- [x] SwiftPM manifest、`git diff --check`、PooTools-Example iOS Simulator Debug / Release 构建和 PhotoPicker 选择策略静态测试准备完成。
- [x] N00 首屏阶段补齐统一 `PTMediaPickerTrace` signpost；不记录媒体内容、字节或用户文件名。
- [x] N01 首屏采用有界批次并渐进建模；退出、切换相册和刷新使用 generation 取消过期任务。
- [x] N02 刷新先走边界快照，同边界的 PhotoKit 通知仅在必要时进入一次完整 fallback；无变化不重建、不提交 Grid。
- [x] N03/N04/N05 补齐多行 Row 替换与滚动锚点、公开异步视频大小校验、CIImage 保存 fallback 和临时副本失败/取消清理。
- [x] H01-H04 收敛选择投影、PhotoKit 变更事务、Snapshot generation 门禁和拍照自动选中的资源级 exactly-once 终态；新增 `PTMediaSelectionProjectionTests`。
- [x] P01：PhotoKit 事务按资源 ID 增量投影，旧模型稳定复用，新增资源和变化资源独立建模。
- [x] P02：Grid 提交状态区分 desired、scheduled、committed 和 in-flight，no-op、过期 completion、局部插入/删除/内容更新均有明确终态。
- [x] P03/P04：缩略图占位与 nil/错误/取消保护、拍摄资源有界可见性等待、超时清理和安全诊断已落地。
- [x] P05：实例级 `onFeedback` 与默认提示兼容路由、保存 operationID 及终态事件已落地。
- [x] P06：PhotoPicker 已迁移到 `cellInCollectionV2` / `configureCell` 单一路径，并保留 `PTCollectionView` 局部更新回退。
- [x] P07：新增 PhotoPicker 回归测试、Demo 双反馈入口、迁移文档和本轮源码验证记录。
- [ ] CocoaPods 独立 consumer、PhotoKit 真机/宿主回归、视觉回归和性能对照仍需完成后才创建正式 `5.69.0` tag。

## 5.68.0

- [x] `VERSION`、`PooTools.podspec` 的 canonical version source、CHANGELOG、README 和迁移指南同步到 `5.68.0`。
- [x] `PTCodeView` 外部文本/图片刷新、生命周期、无障碍和空尺寸绘制安全边界已实现，并登记 SwiftPM `PooToolsCodeView` 与 CocoaPods `CodeView` 的一致映射。
- [x] CodeView 独立 iOS 测试 target、三语模块文档和 Example 外部内容演示已补齐。
- [x] `PTBannerView` 已统一使用 `PTCollectionView` 的 viewport 分页、无限循环、拖动生命周期和自动轮播协调器；Banner 内部滚动条默认隐藏。
- [x] Debug / Release arm64 iOS Simulator Xcode 完整构建通过；构建使用 `/tmp` DerivedData，未在仓库留下 `xcresult`。
- [x] `git diff --check` 和 SwiftPM manifest 检查通过。
- [ ] SwiftPM/CocoaPods 独立 consumer、视觉回归、Instruments、`iphone26` 真机回归完成后，才允许创建正式 `5.68.0` tag。

## 5.67.1

- [x] `VERSION`、podspec 版本来源、CHANGELOG、README 和 PTLayout 文档同步到 `5.67.1`。
- [x] PTLayout P0 引擎修复、原子组激活、诊断缓存上限和真实安装计数已落地。
- [x] F01-F56 均有 XCTest 方法和机器可读执行映射；静态 fixture 不再被视为运行时通过。
- [x] Xcode iOS Simulator runtime XCTest 已通过：F01-F56 全部执行并通过；`.xcresult` 已在验证后清理，保留 JSON 和 CSV 摘要。
- [ ] 视觉截图、SPM/CocoaPods consumer 和 `iphone26` 真机验证完成后，才允许创建 `5.67.1` tag。

## 5.67.0

- [x] `VERSION`、`PooTools.podspec`、`CHANGELOG.md`、`README.md` 和 PTLayout 发布报告同步。
- [x] `PToolsConstraintLayout` 的 UIKit/Foundation 独立边界、CocoaPods `ConstraintLayout` subspec、SwiftPM product 和聚合入口已登记。
- [x] 56 个故障夹具、10 个 Demo ID、依赖方向、源码所有权、SnapKit 隔离和迁移覆盖静态门禁通过。
- [x] PooTools-Example iOS Simulator Debug / Release 构建通过。
- [ ] 完成外部 iOS 宿主运行时、视觉回归、性能对比和 watchOS/visionOS/macOS 宿主验证后再创建正式 `5.67.0` tag。

## 5.66.1

- [ ] `VERSION`、`PooTools.podspec`、`CHANGELOG.md`、`README.md` 和 `Podfile.lock` 同步。
- [ ] `PTSearchViewController` 清空输入框后恢复未筛选列表，搜索结果和显式清空行为回归通过。
- [ ] 完成 Xcode Simulator Debug/Release、CocoaPods lint 和宿主真机回归后再创建 `5.66.1` tag。
