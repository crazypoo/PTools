# PT601-V9-001～086 实施状态

本文件记录当前工作树的源码和静态合同进度，不替代 Xcode 编译、Archive、运行时、视觉、性能或真机验收。真机和最终编译由 Jax 执行。

## 当前边界

- 计划：`PT601-V9-001..086`
- 版本：`6.0.1`
- 保护 tag：`6.0.0` 未修改
- commit / push / tag / Actions：本轮不执行
- 外部证据：`PENDING_JAX`
- Inspector 当前清单：303 个 Swift 文件；键盘命令扩展已迁移到 `PToolsUIFoundation`

## 阶段进度

| 阶段 | 任务范围 | 当前状态 | 源码台账 |
| --- | --- | --- | --- |
| A | 001～010 | `IN_PROGRESS` | 5 `CODE_DONE` / 5 `IN_PROGRESS` |
| B | 011～024 | `IN_PROGRESS` | 11 `CODE_DONE` / 3 `IN_PROGRESS` |
| C | 025～041 | `IN_PROGRESS` | 14 `CODE_DONE` / 3 `IN_PROGRESS` |
| D | 042～053 | `CODE_DONE` | 12 `CODE_DONE` / 0 `IN_PROGRESS` |
| E | 054～063 | `CODE_DONE` | 10 `CODE_DONE` / 0 `IN_PROGRESS` |
| F | 064～074 | `IN_PROGRESS` | 6 `CODE_DONE` / 5 `IN_PROGRESS` |
| G | 075～086 | `IN_PROGRESS` | 9 `CODE_DONE` / 3 `IN_PROGRESS` |

当前源码台账合计为 67 `CODE_DONE`、19 `IN_PROGRESS`。`CODE_DONE` 只表示对应源码合同已经落地；不表示设备、Archive 或消费者工程已经通过。

## 已落地的源码闭环

### Inspector 生命周期、安全与资源边界

- `Inspector.stop()` 现在先撤销 Manager 自有队列、视图层级、Context Menu 交互和会话引用；`Coordinator.removeAllChildren()` 改为逐个移除，避免数组遍历时修改集合。
- `KeyboardAnimatable` 使用带锁的 observer token owner 和 generation gate，重复注册、停止和对象释放均会移除 token；键盘通知跨任务只传递 Sendable 快照。
- `ContextMenuPresenter` 改为按 `ObjectIdentifier` 的 weak view entry，并提供 `removeAllInteractions()`。
- `SnapshotStore` 支持取消待执行 snapshot、限制最大数量和延迟；snapshot provider 置空后不会重新排队。
- `MainThreadOperation` 增加 exactly-once 终止门闩；`UIView`/`UIImage` snapshot 和 IconKit 渲染移除无保护上下文/尺寸路径；`NSObject.safeValue(forKey:)` 不再回退到任意 KVC，只允许显式 typed provider。
- `ViewHierarchy` 只采集 connected foreground scene 的窗口，并稳定排序；滑动面板 KVO observer 改为显式 start/stop，补上释放路径。
- UIView 的全局 swizzle 保留一次性安装策略，停止后通过 Inspector session gate 拒绝继续挂载交互，避免反向撤销 UIKit swizzle 引发竞态。

### Inspector Runtime / StudioBridge 解耦

- 新增 `PToolsDebugInspectorRuntime`：`PTDebugInspectorNodeRegistry` 以 weak view、当前 session 的短期 ID 和 parentID 统一维护远程树、highlight 与编辑目标。
- 新增 `PToolsDebugRuntime`：从 `Debug` 目录迁出 `PTInstruments.swift` 和 `PTDebugInventory.swift`，StudioBridge 不再反向导入 `PooToolsDEBUG`。
- `PTStudioDiagnosticAgent` 复用 Runtime registry，远程编辑增加 Inspector session 绑定和目标身份检查，旧 session 的 undo 不会作用到新树。
- `Package.swift` 增加独立的 InspectorRuntime/DebugRuntime targets（Runtime target 不扩大公共产品面）；`PooTools.xcodeproj` 的 Instruments 源引用已指向新的 owner 目录。
- Core 现在提供有界快照模型、`.` 全树/祖先保留筛选和结构化 inserted/removed/updated/moved diff；Runtime collector 统一本机与 Studio 的树遍历、session ID、循环保护和预览预算。
- Core 节点现在提供结构化约束快照与 UI-neutral property descriptor；Runtime 将 UIKit 约束转换成只读值模型，Studio wire、privacy gate 和 fingerprint 同步保留，旧 v2 JSON 缺少新字段时仍可解码。
- Runtime snapshot attributes 增加 user-interface style、accessibility contrast、RTL layout direction、Dynamic Type、VoiceOver element/traits 等无文本 traits；Inspector preview 遇到 secure text 内容会显示 redacted 状态，不生成截图。
- Inspector section header 增加 VoiceOver 状态和值、本地化 key 与 Reduce Motion 分支；SwiftUI Inspector modifier 尊重 Reduce Motion，`UIViewControllerRepresentable` 拆除时显式停止 Inspector session，避免 host 离开后残留生命周期。
- 键盘通知的 Sendable 快照、scene 坐标转换和 `UIViewPropertyAnimator` 驱动器已下沉到 `PToolsUIFoundation`；Inspector 只保留兼容闭包类型与 observer generation。
- Inspector 的几何 hash 改为明确的 value components；字体 runtime 独立为 `PToolsInspectorFontRuntime`，Icon 绘制复用 scene resolver；文档 picker 已移除 `MobileCoreServices` 和本文件的 umbrella 日志依赖。
- C 阶段继续收敛：Inspector 回调改为本地 MainActor/Sendable 类型；Weak wrapper 拒绝释放对象后的地址复用误命中；`SnapshotStore` 使用可注入 `PTClock`；防抖、搜索、集合排序和数值控件均有 bounded/latest-wins 保护；删除空的 Optional/AnyHashable 入口。
- UIKit helper 进一步收紧：错误的 UITableView 注册不再返回临时 Cell/Header/Footer；UIStepper 配置先规范化范围和步长；现代 SDK 已具备的系统 Hashable retroactive conformance 已移除；UILabel/UITextField/UITextView/UIImageView/UIButton/UIScrollView/UIKeyCommandTableView 不再为这些 helper 引入 umbrella import。
- Modal 路由现在由 `PToolsOverlay` 的 `PTModalRoute`/`PTModalRouteResolver` 统一持有；Inspector Coordinator 通过 `presentContent`/`dismissPresentedContent` 接入，避免各功能直接复制 `present/dismiss` 生命周期。
- `UIKeyCommand.Options`、输入常量和构造器已迁移到 `PToolsUIFoundation/PTKeyboardCommand.swift`；Inspector 继续使用同一公开 API，但 keyboard command 的 canonical owner 不再是 Inspector 目录。控件菜单继续复用 `PTControlMenuCoordinator`。
- UIView/CALayer/StackView 的配置入口现在会拒绝非有限值、限制尺寸/间距/透明度范围；Stepper、边距和文本控件继续走同一套受限输入路径，避免 Inspector 把非法数值直接写入 UIKit。
- Studio diagnostics 增加 paired peer/client 门禁，preview 的 base64 和 reply privacy gate 都有 120,000 字符上限；remote snapshot/highlight/edit 继续绑定 session、revision、expected value 和 typed mutation。
- Core→Studio 的 wire 映射已抽到 `PTDebugInspectorWireMapper`，由 Foundation-only fixture 直接验证 frame、attributes、constraints、preview 和 parentID，不让 Agent 私有实现成为唯一行为证据。
- Inspector 行为交叉表已经落到 5 条双侧证据链：敏感 preview、stale revision、foreground scene、预算和取消分别登记真实源码路径、实现入口和具体测试方法；静态校验器只验证路径/方法存在，执行状态仍是 `NOT_RUN`。

### V8 遗留运行时边界

- Auth：拒绝空 userID 和无归属 legacy envelope；401 replay 绑定 token/session identity，并在 refresh 前后检查当前 session。
- Transfer：持久 resume envelope 绑定 owner + source/account scope；内存 transaction generation 与持久 owner 分离；terminal cache 保留最新结果并按 oldest-first 清理所有关联 map。
- Database：restore 使用 staged copy、integrity check、previous rollback 和 replacement reopen 后再删除旧文件。
- iCloud：只把 ubiquitous item 的 `.current` 视为可读；移除无法保证一致性的旧式裸数据库备份/恢复入口，保留 snapshot + validator 合同。
- Observability：每个 sink 使用稳定且去重的 sink ID，多个相同类型 sink 不再共享同一个 ack bit。
- Gallery 的 TabBar mode 选择在横向 segment 之外增加完整菜单兜底；Storage 迁移失败会回滚原值、刷新已发布快照并通知观察者。
- TabBar V8 新增源码级回归 fixture：11 个 presentation mode 的稳定逻辑选中、窄屏 fallback、120 帧连续插值，以及 Water/Viscous 策略切换不改变逻辑 selection。
- F-072 已增加四个可点击 Demo 入口：UIKit Inspector 的当前 Scene/编辑/退出、SwiftUI Inspector 的绑定展示/退出、Console 会话的显式打开/恢复，以及普通 App 不启动 Inspector 的负例；`PToolsDebugInspectorUI` consumer smoke 也包含独立 UIKit leaf 与 SwiftUI host 样例。

## 机械证据与命令

- `Data/pt601-v9-task-ledger.json`：86 项有序台账，source/static/unit/consumer/archive/device/external 分开记录；当前源码台账为 67 `CODE_DONE`、19 `IN_PROGRESS`、0 `TODO`。
- `Data/pt601-v9-inspector-inventory.json`：303 个 Inspector 文件的 imports、危险信号和声明级扫描入口。
- `Data/pt601-v9-ownership-audit.json`：315 个 Inspector、Runtime、InspectorRuntime、StudioBridge 文件的 target/owner 机械账本，84 个 public extension、41 个 retroactive 信号和 223 个 umbrella import；语义 owner 仍标记 `REVIEW_REQUIRED`。
- `Data/pt601-v9-behavior-crosswalk.json`：V8 的 54 项逐条交叉核对，以及 5 条 Inspector 行为双侧路径，历史状态不自动提升为当前 PASS。
- `Scripts/CI/validate_pt601_v9_behavior_crosswalk.py`：校验行为 fixture 的源码路径、实现路径、测试文件和具体测试方法均真实存在；不会把未执行测试或真机结果提升为 PASS。
- `Scripts/CI/generate_pt601_v9_audit.py`：生成任务、资产、V8 crosswalk。
- `Scripts/CI/generate_pt601_v9_ownership_audit.py`：生成 imports、public extension、retroactive、KVC、swizzle、observer 和资源边界信号。
- `Scripts/CI/validate_pt601_v9_contract.py`：校验版本、保护 tag、86 项任务、303 个当前 Inspector 文件、54 项 crosswalk、ownership boundary 和 `PENDING_JAX`。
- `Scripts/CI/validate_pt601_v9_release_gate.py`：绑定 exact candidate SHA/tree/source digest；没有 Jax 提供的四类外部证据时只返回 `PENDING_JAX`，不会创建 tag。

已执行并通过：

```text
generated ownership audit=315 files publicExtensions=84 retroactive=41 importPtools=223
generated inventory=303 tasks=86 v8Crosswalk=54 behaviorMappings=5
PASS [PT601_V9_BEHAVIOR_CROSSWALK] mappings=5 routes=source+implementation+test executed=NOT_RUN external=PENDING_JAX
PASS [PT601_V9_CONTRACT] tasks=86 inspectorFiles=303 v8Crosswalk=54 external=PENDING_JAX
PASS: Demo registry (169 modules, 48 runnable modules still without a direct demo); Factory Gate (registry + compatibility fallback)
PASS touched Swift frontend parse
PASS Package.swift frontend parse
git diff --check: PASS
```

SwiftPM manifest 的完整 `dump-package`/consumer build 仍受当前执行环境的 sandbox/module-cache 限制，未将其伪记为通过；你本地 Xcode、真机和 Archive 结果保持 `PENDING_JAX`。

## 下一步未闭环项

- C 阶段的通用 UIKit helper 逐符号 owner/call-site 解耦、重复 public extension 收敛和 retroactive conformance 迁移。
- C 阶段的 Modal/路由、Menu/keyboard command canonical owner、UIView/CALayer/StackView、UIKit 控件、字体/符号资源和 UTType picker 已完成源码合同；剩余 025/026/041 仍保留 `IN_PROGRESS` 的声明级 owner/call-site review。
- Inspector property panel 的真实 Runtime mutation 接线，以及 Studio 远程 preview/polling 的语义闭环。
- LegacyUI → formal InspectorUI 的最终产品收敛，以及 Inspector/Console Demo、Gallery/TabBar UI 的真机交互验收。
- 303 文件声明级 owner/call-site review、V8 54 项 exact diff、SwiftPM consumer matrix，以及 Jax 的 Xcode/Archive/真机验收。

## 证据约定

任何 `CODE_DONE` 都不能被解释为编译、运行时或真机 PASS；所有外部结果继续使用 `PENDING_JAX`。本轮不修改历史 V8 governance，也不执行提交、推送或打 tag。
