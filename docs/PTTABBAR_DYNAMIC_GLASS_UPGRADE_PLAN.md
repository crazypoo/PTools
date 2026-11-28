# PTools 自定义 TabBar 动态扩展升级闭环计划

**PTTABBAR_DYNAMIC_GLASS_UPGRADE_PLAN · v1.0 · 2026-11-28**

状态：设计待实施（所有任务 OPEN）；不代表已编译、已测试或已提交。

## 0. 基线与范围

- 仓库：[crazypoo/PTools](https://github.com/crazypoo/PTools)，分支 `master`，检查时 HEAD [`ec4eef6ac50fa9fca13a908aa6028928fcb6d011`](https://github.com/crazypoo/PTools/commit/ec4eef6ac50fa9fca13a908aa6028928fcb6d011)，提交时间 2026-11-17 17:47:34 UTC。实施前再次核对 HEAD 并记录差异。
- 最新 `Package.swift:12` 为 `.iOS(.v17)`；`PooTools.podspec:16` 为 `17.0`。保持 iOS 17+、UIKit、Swift 6、SPM 与 CocoaPods；不重新引入 iOS 13–16 支持。
- 已核查仓库树、核心 TabBar 源码、自适应布局、示例、两份现有测试、清单关键段。此文为静态源码审查后的实施设计；未运行 Xcode、模拟器或真机，未修改仓库。本轮视频未重新逐帧测量，动效参数依之前讨论和用户明确规则拟定，实际视频视觉需在 TAB-001 中建立对照基线。
- 需求：横向普通配置最多 5 个可见槽；有独立操作按钮最多 4 个可见槽；超过容量时最后一个槽变成扩展入口，其余业务 Tab 进入动态菜单；原始业务索引和 VC 导航栈不变。
- 范围：容量、选择、菜单、独立操作、玻璃动效、最小化、Accessory、适配、媒体、Badge、语言、无障碍、测试及发布。保持旧版默认行为，新能力显式启用。不迁移 YD1688 业务、不修改系统 TabGroup 语义、不新增第三方库、不使用私有 API。

## 1. 当前源码事实与差距

以下链接全部固定到本次 HEAD。Base 目录：[源码](https://github.com/crazypoo/PTools/tree/ec4eef6ac50fa9fca13a908aa6028928fcb6d011/PooToolsSource/Base)。行号为当前基线，实施中可能变化。

| 源码及定位 | 当前事实 | 缺口 / 改造方向 |
|---|---|---|
| `PTTabBarView.swift:17–70, 90–95, 426–515, 618–675` | `.normal` / `.centerRaised`；配置含 title/content/VC/内容 inset/offset；`items` 公有；setup 重建全部 Item，tag 与业务索引相同 | 不可截断 items；新增可见槽投影、稳定身份、可选 trailing 操作；setup 与增量更新分离 |
| `PTTabBarView.swift:144–164, 340–378, 739–748` | `hasCenterAction`、`didTapCenter`、独立 center hitTest；现有 centerRaised 为凸起中央按钮 | 保留中央布局，新增 trailing 位置；独立按钮由真实有效配置判断，不从 items 数量或临时 isHidden 推断 |
| `PTTabBarView.swift:189–240, 266–325, 842–887` | appearanceSnapshot、视觉容器、`PTVisualStyleResolver`、共享选中面；`tab26Mode` 或 `tabbarMetailMode` 开启容器，其他情况 iOS 27+ 才按 visualStyle 判断 | 复用 resolver，新增显式动态容器路径；核对实际 native glass 可用性和 iOS 26/27 SDK；不创建第二套全局材质系统 |
| `PTTabBarLayoutEngine.swift` | 安全的 itemWidth、selectionFrame、contentSize、fittedSize、verticalItemLength | 复用纯几何；宽度改按可见槽及操作按钮扣除，而非总业务数量；验证 44pt hit target |
| `PTTabBarState.swift` | currentIndex、layoutStyle | 扩充扩展代表项、菜单状态、布局投影与 generation；不复制 VC 选择状态 |
| `PTTabBarSelectionCoordinator.swift` | `select` / `synchronizeSelection`；should/will/did/inside、重复点击、Haptic、Spring mask | mask 目标按真实索引映射；选中与扩展开合分离；现有回调语义保留；隐藏项与最小化同步 |
| `PTTabBarItemView.swift` | `imageContent`、isSelectedItem、restore/detach、内容尺寸、badge hitTest | 每个真实项只拥有一份 UIView；菜单行采用轻量独立显示或安全移动，不复制可交互视图 |
| `PTTabBarMediaContent.swift` | 图片、Lottie、mediaGeneration、加载 Task、Reduce Motion | 保持 generation/cancel；菜单避免批量播放 Lottie；无位图的自定义内容需要可访问 fallback |
| `PTTabBarView.swift:696–736, 751–839, 888–1035` | 类型化 badge、拖动回调、最小化 reparent、reloadLanguage | 隐藏项 Badge 与真实身份同步；语言/重排/最小化后不丢数据、不残留 view |
| `PTBaseTabBarViewController.swift:111–120, 213–245, 422–432, 583–658` | UITabBarController；configure 保存所有 VC；didSelectInsideIndex 设置 selectedIndex；程序选择同步；scroll/minimize | 大于 5 时重点验证 UIKit More 容器是否干预 selected VC；仅在无法满足真实索引契约时引入隔离适配，不默认改基类 |
| `PTBaseTabBarViewController.swift:257–373, 437–484` | adaptive coordinator 用字符串索引；systemAdaptive renderer 独占；系统模式把 center action 合并进真实 Tab | 使用稳定 ID；新独立 action 不可混入真实 Tab；新策略需要自定义 rail 或独立 overlay，旧行为仅保留在 legacy 分支 |
| `PTBaseTabBarViewController+Support.swift` | pt_prefersTabBarHidden、pt_observedScrollView、pt_tabBarAccessoryView、Accessory 空区触摸穿透 | 使用已有 accessory，不新建宿主；菜单展开期间冻结/协调滚动收缩；隐藏时清理遮罩 |
| `PTBaseTabBarViewController+SystemTabs.swift` | iOS 18+ configTab/configTabGroup 及 delegate | 保持系统接口与自定义扩展互不干预；避免 didSelect 重复派发 |
| `PTAdaptiveBarLayoutResolver.swift` | 横向返回所有 tab IDs、overflow 空；纵向按长度选出可见项并保留 selected | 横向实现 5/4 槽规则；纵向不强套 5/4，保留空间算法但显式预留可访问扩展入口 |
| `PTAdaptiveBarCoordinator.swift` | context/policy/IDs/selection/accessory signature，geometry generation | 增加 action/overflow 策略及布局输入；仅真实变化触发重算 |
| `PTAdaptiveBarLayoutContext.swift` / `PTAdaptiveBarPresentationPolicy.swift` | 宿主 bounds、safeArea、RTL、iOS 27.1 reserved regions；renderer / axis；可见和溢出 ID | 保留单一几何所有权；扩展值类型结果，避免破坏 public initializer |
| `PTAdaptiveBarOverflowController.swift` | UITableViewController，仅标识符、onSelect | 可继续用于纵向/紧凑 fallback，升级标题/图标/选中/Badge 数据模型；横向用嵌入式菜单 renderer，不另建第二份业务状态 |
| `PTAppBaseConfig.swift:143–205` | tab26Mode、tabBarVisualStyle、tabSelectedMetailStyle、miniSize、Accessory 参数 | 兼容全局 legacy snapshot；新增能力建议实例级配置，禁止不同 Scene 互相污染 |
| `PooTools/PTTestTabbarViewController.swift:131–137` | 示例 `super.configure` 后调用 `ptCustomBar.setup(... .centerRaised, centerContent:)`、Badge | 保留既有接入顺序；新增动态 Demo，不强制调用方改 configure 两次 |

### 1.1 构建边界

- [`Package.swift`](https://github.com/crazypoo/PTools/blob/ec4eef6ac50fa9fca13a908aa6028928fcb6d011/Package.swift)：`PooToolsTabbar` product 指向 `ptools` target（25）；`Base` 目录已纳入该 target（1016–1050）；`PToolsUIFoundationTests` 依赖 ptools（1366–1373）。新文件优先放在 `PooToolsSource/Base/`，不拆新 product。
- [`PooTools.podspec`](https://github.com/crazypoo/PTools/blob/ec4eef6ac50fa9fca13a908aa6028928fcb6d011/PooTools.podspec)：Core 的 source glob 覆盖 Base（593）；Tabbar subspec 依赖 Core（931–936）。验证条件编译、Xcode 示例 target membership、资源路径和 import。
- `docs/modules/tabbar/README.zh-Hans.md` 的生成元数据仍标明 SPM product null / CocoaPods-only，但当前 Package.swift 已有 `PooToolsTabbar` product。此为需核验并修正 registry/生成文档的不一致，不能据此宣布独立 import 模块已经存在。

## 2. 业务契约：槽数与身份

### 2.1 横向容量

设 N 为真实业务 Tab 数，A 为有效独立 action 数（本阶段 0 或 1），C = 5 - A。

| N | A=0 | A=1 |
|---:|---|---|
| 0 | 无 Tab | 仅独立按钮（若配置） |
| 1–3 | N 个普通槽 | N 个普通槽 + action |
| 4 | 4 普通槽 | 4 普通槽 + action |
| 5 | 5 普通槽 | 3 普通槽 + 扩展槽（2 项）+ action |
| 6 | 4 普通槽 + 扩展槽（2 项） | 3 普通槽 + 扩展槽（3 项）+ action |
| 7 | 4 普通槽 + 扩展槽（3 项） | 3 普通槽 + 扩展槽（4 项）+ action |
| N > 7 | 4 普通槽 + 扩展槽（N-4 项） | 3 普通槽 + 扩展槽（N-3 项）+ action |

当 N<=C，不创建扩展槽；N>C，普通槽 C-1 个，扩展槽 1 个，隐藏业务项 N-C+1 个。扩展槽是投影不是第 N+1 个真实 Tab。独立按钮不是 VC，不增加 selectedIndex。新增策略下 centerRaised 与 trailing 都计一个独立按钮；旧策略关闭时维持原规则。只允许一个独立操作，冲突时明确拒绝或按配置优先级解决，不能出现两个都占位。

常规宽度固定上限；极窄窗口、RTL、大字体或避让区域无法满足每槽 44pt 时，允许进一步减少可见槽，或使用可访问的紧凑列表入口。明确记录降级原因，不通过压缩触摸面积或裁剪菜单来硬保 5/4。宽屏横向仍不超过配置上限；垂直 rail 保留几何自适应。

### 2.2 代表项与点击

- 前 C-1 项位置固定，溢出保持配置顺序；首次代表项是首个溢出项。若当前选中项属于溢出，以它为代表；切换普通项保留最后一次有效溢出代表；删除/移出后回退至首项。
- 建议扩展入口整体点击只展开/收起，不触发选择（含代表已选中时）；点菜单行才按真实索引调用统一 select。若未来要支持代表图标直接跳转，作为独立可选交互而非默认，避免窄槽内两个不足 44pt 的点击区。
- 菜单包含所有溢出项（包括代表项），显示真实标题、图标、选中状态、Badge；过多时垂直滚动，保持当前选择可见。选择通过 shouldSelect 后收起；被拒绝保持展开和旧选中。
- `select(index)`、`selectedIndex`、`selectedViewController`、深链、Badge 和双击均使用真实索引；代表槽永远不对外发虚假索引。独立操作仅调用其 action（legacy center 使用 didTapCenter）。
- 增删/重排/语言变化按稳定身份保留 VC、Badge、选择、代表项；无 ID 时可用 VC ObjectIdentifier 对当前实例生成内部身份，不使用标题；重复身份拒绝新配置并保留旧状态。删除已选项选择最近仍有效业务项，空列表清空 UI，回调策略显式记录。

## 3. 架构与公共 API 草案

```mermaid
flowchart TD
    C[PTBaseTabBarViewController] --> A[PTAdaptiveBarCoordinator]
    A --> R[PTAdaptiveBarLayoutResolver]
    R --> L[PTTabBarLayoutEngine + overflow projection]
    C --> V[PTTabBarView]
    L --> V
    V --> S[PTTabBarState / SelectionCoordinator]
    V --> I[PTTabBarItemView / MediaContent]
    V --> M[PTTabBarOverflowMenuView proposed]
    V --> B[existing visual style resolver + dynamic surface adapter]
    M --> S
    S --> C
    C --> AC[existing accessory and scroll lifecycle]
```

原则：业务 source of truth 为完整配置及真实选择；几何 resolver 输出可见投影；现有 selection coordinator 负责事件；View 只渲染；一个宿主拥有一个当前有效 renderer。新建最少必要内部类型，禁止平行重造 AdaptiveBarCoordinator、反馈、Badge、媒体和材质。

### 3.1 拟议类型（非现有 API，实施时按仓库命名规范定稿）

```swift
public enum PTTabBarOverflowPolicy: Sendable, Equatable {
    case disabled
    case automatic
    case custom(maxVisibleCount: Int)
}
public enum PTTabBarActionPlacement: Sendable, Equatable {
    case centerRaised
    case trailing
}
public enum PTTabBarOverflowPresentation: Sendable, Equatable {
    case menu
    case morphingGlass
}
public struct PTTabBarDynamicConfiguration: Sendable, Equatable {
    public var overflowPolicy: PTTabBarOverflowPolicy = .disabled
    public var overflowPresentation: PTTabBarOverflowPresentation = .menu
    public var actionPlacement: PTTabBarActionPlacement = .centerRaised
    public init() {}
}
```

`PTTabBarView.dynamicConfiguration` 建议为实例属性（@MainActor）；通过 controller 将其传给 adaptive signature。旧 `.normal` 和 `.centerRaised` 枚举不新增 case，避免外部 exhaustive switch 源码破坏。旧 setup、`items`、`appearanceSnapshot`、`centerTitle`、`didTapCenter` 不删除；新增独立 action 配置入口，可接收现有 `PTTabBarItemContent`，closure 仅在主 actor 使用。默认关闭新能力。自定义 maxVisibleCount 含扩展槽、不含独立 action；小于 1 视为无效配置并明确诊断，正常模式建议最少 2。新模式和 legacy 互斥使用同一个 action host。可选 `identifier` 通过兼容 initializer 或保留旧签名的新增 overload 接入，不强迫已有调用方修改。

```swift
// 新模式接入草案；configure/setup 仍沿用现有真实 Tab 数组
var dynamic = PTTabBarDynamicConfiguration()
dynamic.overflowPolicy = .automatic
dynamic.overflowPresentation = .morphingGlass
dynamic.actionPlacement = .trailing
ptCustomBar.dynamicConfiguration = dynamic
configure(items: allItems)
ptCustomBar.setup(configs: allItems, layoutStyle: .centerRaised,
                  centerContent: searchContent)
ptCustomBar.didTapCenter = { [weak self] in self?.openSearch() }
// 最终实现也可提供独立 configureAction 入口；上述需由新配置适配现有 centerContent。
```

不把 `dynamicGlass` 混入已有 `PTVisualStyle` 的公开枚举；玻璃是渲染策略，Overflow 是布局策略。公共配置值类型 Sendable，UIKit 内容配置仍 @MainActor。

### 3.2 投影及事件契约

内部建议 `PTTabBarSlotProjection` 包含 `regularIDs`、`overflowIDs`、`representativeID`、`actionPlacement`、`effectiveCapacity`、`geometry`；所有数组稳定有序，regular/overflow 不交叉，合并完整覆盖业务集合。`items` 始终完整；被隐藏 item 不参与 stack arrangedSubviews，但仍可按索引更新。保持原 `PTTabBarItemView` 实例；使用 visible slot -> real ID -> current index 映射，重排后重新绑定 tag、action、badge closure（或统一按 ID 解析），不保留过时闭包索引。禁止通过插入 fake UIViewController 构造扩展或 action。

最重要的早期技术门：`PTBaseTabBarViewController` 继承 UIKit UITabBarController，隐藏 system tabBar 不代表系统不会对 >5 个 VC 启用 More 机制。必须用真机/模拟器验证 6/7/12 个 VC 时 `selectedIndex`、`selectedViewController`、导航栈、返回操作及 selectedVC 实际视图。若系统 More 干预导致失败，不能简单截断 viewControllers 或 KVC 私有 hack。先尝试公开 API 支持的路径；否则设计 opt-in 的独立内容宿主/适配层，并明确与 inherited selectedIndex、UITabBarControllerDelegate、tabBarController 反查及 navigation ownership 的兼容边界，另行评审后才能进入渲染阶段。该项未实测，属于硬阻塞门 G0。

## 4. 状态机、动效与材质

状态分为 visibility（visible/hidden）、presentation（normal/minimized）、menu（closed/opening/open/closing），外加真实 selection、representative 和 transitionGeneration。不要用一个巨大 enum 混合全部组合；非法组合 hidden+open、minimized+open 强制归一。

| 事件 | 状态 / 行为 |
|---|---|
| 点击扩展槽 | normal+visible 时开合；没有溢出直接无操作 |
| 点击菜单项 | 使用现有 select；should 拒绝时不改变；成功更新代表后关闭 |
| 程序选择 | 静默同步视觉，不人为重复回调；菜单已开时建议关闭 |
| 点普通 Tab / 外部 / Escape | 关闭；外部覆盖层只在打开时处理，默认不让该次外部点击穿透 |
| 独立 action | 先关闭菜单，只触发 action；不变更 selection |
| 滚动收缩 | 菜单打开期间冻结自动收缩；关闭后按最新 scroll 状态重新评估 |
| push/pop、交互取消、全局隐藏 | 关闭菜单/清除遮罩；取消转场恢复可见状态，不恢复过时菜单 |
| 键盘、方向、Scene resize、renderer 切换 | 取消或完成旧 animator，重新投影；不重新创建 VC；菜单关闭后重算 |
| 配置更新 | 原子更新身份/投影；不允许旧 generation completion 覆盖新状态 |

### 4.1 回调

保留 `shouldSelectIndex` -> `willSelectIndex` -> UI 更新 -> `didSelectIndex` -> `didSelectInsideIndex` 的不同项路径；当前重复项直接 did/inside（不改 legacy 的 should/will 语义）；Haptic 只在现有 userInitiated 成功路径一次。新模式不得在打开菜单时发选择事件；菜单重复项执行当前重复语义但只发一次；程序 `synchronizeSelection` 保持静默。明确记录 `select` 与 UIKit delegate 两路事件去重、reentrant 回调（回调中 reload 或再次 select）及被拒绝路径。双击沿用真实 item，扩展入口开合不产生双击业务回调。

### 4.2 连续形变

新菜单 host 与胶囊共享一个可动画 surface，底部锚点固定；高度、宽度、cornerRadius、mask、item/menu alpha 联动，独立 action 保持位置。选中背景使用现有 sharedSelectionMaskView 的 selectionFrame，而不是新造第二套 mask。建议 `UIViewPropertyAnimator` / Spring（初始 0.35s、damping 0.8，仅调试起点），可中断、从当前 presentation 状态过渡；关闭先恢复代表内容，再稳定 mask。菜单最大高度由宿主 safeArea、keyboard、Accessory、reserved region 计算，超出滚动；不能用截图假装实时玻璃。

- iOS 17–25：现有 `PTVisualStyleResolver`、UIVisualEffectView、material blur、连续圆角及约束动画；避免把 material blur 说成原生折射。
- iOS 26+：在具备相应 SDK 和 runtime availability 时评估/接入公开 `UIGlassEffect`、`UIGlassContainerEffect`，优先复用现有 resolver/其适配层；容器子 effect surface 融合与分离必须实测。iOS 27+ 保持现有视觉分支；不得通过强制 legacy `tab26Mode` 修改其他外观默认。精确 SDK 符号/availability 需 TAB-004 编译证明。
- Reduce Motion：禁用长距离形变、弹跳、Lottie 自动播放，使用短淡入或无动画；Reduce Transparency：实色高对比回退；Light/Dark/Tint/RTL/Dynamic Type 与 trait changes 实时更新。
- 选中项 content 的 reparent 必须保证单一 UIView 父节点；菜单行优先使用轻量 raster/独立 label，任意 custom content 无 raster 时使用明确图标兜底。可见项继续支持 Lottie、自定义 UIView 和每项 insets。

## 5. 约束、触摸、Badge、性能

- 外层 host（controller view）提供菜单可点击区域；避免只扩大子 view frame 却超出父层 hitTest；关闭/隐藏时无透明盾牌，正常空隙触摸穿透；覆盖层生命周期和 accessibility modal focus 一致。使用局部 safe area，不用 UIScreen / 全局 keyWindow。菜单优先覆盖内容而非持续改变根 VC safeArea；正常 TabBar 保留现有内容 inset 契约。
- Accessory 复用 `accessoryContainerView`、`pt_tabBarAccessoryView`；建议展开时暂隐藏并保留实例，关闭后仅恢复当前 VC 的 accessory。中心凸起间距仍由 centerRaisedSet 兼容，trailing 不追加凸起高度。键盘出现默认关闭菜单，恢复时重新计算。
- Badge 真实源使用现有 `PTBadgeContent` 与业务 ID，支持旧 Any API；更新隐藏项、代表项、菜单行同步。建议入口：当前代表独立 Badge + 有其他未读时附加 dot（若视觉只能一枚则数字汇总优先，混合 text/dot 使用 dot；不可把任意 text 当数字）；具体聚合策略实例可配置。数字安全求和、显示上限 99+ 作为新模式默认建议；聚合入口不可拖删，不改变真实数据；只有具体真实项拖删回调使用真实 index。最小化只显示真实当前项 Badge。
- 语言更新复用 `reloadLanguage`，重新渲染标题但不重建 VC；不使用标题作为身份。多 Scene、trait、通知、KVO、Task 生命周期保持弱引用与 cancellation。菜单关闭不运行隐藏项持续动画；布局不重复添加 effect、手势或 observer。
- 性能指标为建议验收门而非现有实测：同设备同数据 release 对比 legacy，关闭态布局 P95 回归 ≤10%；60Hz 动画 P95 frame interval ≤16.7ms（120Hz 记录目标 8.3ms 与实测）；100 次开合/切换后无持续对象增长、无 retain cycle；30 个真实 Tab 的菜单采用复用列表，不预创建 30 个动画渲染层。记录设备、OS、build、采样次数、Instruments trace；如设备能力不达标，先明确基线与瓶颈再评审阈值，不能静默改验收。

## 6. 实施闭环任务（TAB-001～040）

所有任务均 OPEN。表中编号是稳定追踪 ID；每项需代码/测试/证据及 reviewer，不能凭代码提交标 DONE。P0 为发布阻塞，P1 为完整体验；本计划未授权实际修改。

| ID | 级别 | 实施范围 / 产物 | 关闭条件 |
|---|---|---|---|
| TAB-001 | P0 | 基线锁定、公共 API/调用点扫描；视频关键帧和现有 Demo 对比 | 记录 HEAD、API 清单、视频与 legacy 截图、包构建基线 |
| TAB-002 | P0 | 扩展现有 LayoutEngine/AdaptiveResolver 投影，不再新建布局中心 | 纯计算单测、布局输入/输出可追踪 |
| TAB-003 | P0 | PTTabBarState 扩展与 reducer/状态归一 | 禁止 hidden/open 与 minimized/open；中断测试通过 |
| TAB-004 | P0 | 现有材质 resolver 的 iOS 26+ native glass SDK 验证和适配 | 实际 Xcode 构建、公开 API 检查、真机截图/视频 |
| TAB-005 | P0 | iOS 17–25 material fallback | iOS 17/18 编译运行、无 unavailable API 崩溃、透明度回退 |
| TAB-006 | P0 | 复用共享 selection mask，槽位坐标映射 | 普通/隐藏/代表变化均正确，无负尺寸、无需重复 mask |
| TAB-007 | P1 | 可选手势跟随切换与取消 | 不抢内容滚动/Badge 拖动；should 拒绝或取消不改选择 |
| TAB-008 | P0 | 横向扩展菜单轻量行、长列表 | 所有隐藏项可达，正确标题/图标/选择，scroll 边界通过 |
| TAB-009 | P0 | 胶囊菜单连续形变 | 底部锚点不跳、无闪烁、快速反复开关稳定 |
| TAB-010 | P0 | 独立 trailing action host，兼容 centerRaised | 两种位置正确；独立按钮不进入 selectedIndex |
| TAB-011 | P0 | 复用 accessory 与菜单协调 | 开合、切换 VC、空 accessory 不截触摸 |
| TAB-012 | P0 | scroll minimize、restore、菜单冻结规则 | 选择隐藏项后收缩、恢复及快速滚动一致 |
| TAB-013 | P0 | safeArea、键盘、hitTest、遮罩 | 窄屏/横屏/键盘/外部点击正确；隐藏无透明层 |
| TAB-014 | P0 | 图片/Lottie/custom content、内容 inset/offset | 保持每项尺寸与选中态，无重复父节点、取消异步加载 |
| TAB-015 | P0 | iPad/垂直 rail/iOS 27.1 reserved regions | 自适应单 owner、可达 overflow、无遮挡；RTL 通过 |
| TAB-016 | P1 | 接入 PTFeedbackCenter，保持现有 Haptic | 用户选择一次、程序同步无新增反馈、拒绝无反馈 |
| TAB-017 | P0 | Swift 6 actor、SPM/CocoaPods/Xcode membership | 两种集成与 public imports 可编译、无新增并发警告 |
| TAB-018 | P0 | 现有 Demo 与测试回归、性能基线 | 旧配置视觉/行为无回归；生成证据报告 |
| TAB-019 | P0 | 5/4 自动容量规则（含 0、边界、custom） | N=0…30、A=0/1 全组合单测通过 |
| TAB-020 | P0 | overflow 数据统一；复用已有 adaptive overflow fallback | regular/overflow 完整、无重复、菜单稳定顺序 |
| TAB-021 | P0 | action 配置显隐与容量联动 | 有效 action 变化时 5↔4 重算，minimize 临时隐藏不改配置容量 |
| TAB-022 | P0 | 真实 ID/index 与可见 slot 映射 | 所有 API/回调/deep link 真索引，重排后无旧闭包 |
| TAB-023 | P0 | 代表项默认/记忆/删除 fallback | 切普通项后保留；程序选择隐藏项及时更新 |
| TAB-024 | P0 | 动画中断、generation 与快速连续事件 | 100 次交叉开关/选中/隐藏无过时 completion |
| TAB-025 | P0 | 类型化 Badge 持久状态、聚合与拖删 | 隐藏项更新、移除/重排、聚合不误删，真实拖删回调正确 |
| TAB-026 | P0 | 动态增删、重排与原子 reconcile | 4↔5↔6、action toggle、空配置、重复 ID 处理正确 |
| TAB-027 | P0 | >5 真实 VC 容器可行性技术门（优先） | 6/7/12 个真实 VC 选择和导航保持，无系统 More 干预或获批准的公开 API 适配方案 |
| TAB-028 | P0 | 全容量组合、公开 API 兼容回归 | 基线矩阵全通过、旧初始化和调用源码可编译 |
| TAB-029 | P0 | 系统/自定义 renderer 单 owner、独立 action 策略 | 不把新 action 合并到真实系统 Tab；旧系统模式语义保留 |
| TAB-030 | P0 | should/will/did/inside/delegate/reentrant 去重 | 事件 trace 与契约完全一致，拒绝不关闭菜单 |
| TAB-031 | P0 | VoiceOver / Switch Control / Escape / Focus | 所有操作有语义标签与可选状态，开合焦点恢复 |
| TAB-032 | P0 | Reduce Motion/Transparency、Dynamic Type、RTL | 实机或模拟器验证、无裁剪、不依赖颜色辨认选中 |
| TAB-033 | P0 | 多语言与长标题刷新 | 语言变化、代表更新不重建 VC，真实 ID 不变 |
| TAB-034 | P0 | 多 Scene、旋转、split resize、后台恢复 | Scene 间无状态污染；新 bounds 安全重排 |
| TAB-035 | P0 | 异步媒体、observer、animator 内存生命周期 | 内存图无泄漏；旧任务取消，隐藏项无后台动画 |
| TAB-036 | P0 | 性能采样与 30 项压力 | 达到第 5 节阈值或获明确批准的基线调整，附 trace |
| TAB-037 | P0 | 示例专页：数量、action、主题、Badge、媒体、accessory 开关 | 一页可演示所有组合，含 0/1/4/5/6/12/30 项 |
| TAB-038 | P0 | 文档、模块 registry/生成文档、迁移指南 | 三语说明/生成规则一致，SPM product/import 经 fixture 证实 |
| TAB-039 | P0 | CI 与 release gate、回滚开关 | SPM/POD/example/test matrix 成功，disabled 无回归 |
| TAB-040 | P0 | 最终审查、证据归档、发布决定 | 所有 P0 DONE、P1 已完成或明确延期批准；用户真机验收；未通过不得发布 |

### 6.1 实施顺序 / PR 门禁（编号非顺序）

| Gate / PR | 任务 | 阶段验收 |
|---|---|---|
| G0 基线 / 设计 | 001、027 | 先验证 >5 VC 及确定 SDK/产品边界，失败阻断后续 UI 实施 |
| G1 数据与布局 | 002、003、019–023、026、030 | 纯投影、真实索引、增删和回调可独立测试；legacy 路径稳定 |
| G2 视觉与操作 | 004–006、008–010、014、024、025 | dynamic demo 核心效果，原生/兼容材质、代表/Badge 正确 |
| G3 生命周期与适配 | 007、011–013、015–016、029、031–035 | 导航/滚动/键盘/多 Scene/无障碍闭环 |
| G4 构建与发布 | 017–018、028、036–040 | 双集成、矩阵、性能、文档、真机验收和可回滚 |

建议独立分支 `feature/pttabbar-dynamic-overflow`，分阶段 PR 或按阶段独立 commit；不直接在受保护 master 试验。每个 gate 失败应在原阶段修复，不能跳过。最终合并前 rebase/核对新的 master 差异。

## 7. 测试矩阵与验收脚本设计

复用现有 [`PTTabBarAndGradientTests.swift`](https://github.com/crazypoo/PTools/blob/ec4eef6ac50fa9fca13a908aa6028928fcb6d011/Tests/PToolsUIFoundationTests/PTTabBarAndGradientTests.swift)（selection/content geometry）及 [`PTAdaptiveBarLayoutTests.swift`](https://github.com/crazypoo/PTools/blob/ec4eef6ac50fa9fca13a908aa6028928fcb6d011/Tests/PToolsUIFoundationTests/PTAdaptiveBarLayoutTests.swift)（overflow selected preservation、rail reserved region、renderer owner、multi-scene）。建议新增 `PTTabBarOverflowProjectionTests.swift`、`PTTabBarSelectionIntegrationTests.swift`、`PTTabBarDynamicLifecycleTests.swift` 于同 target。UI automation target 若不存在，先在 TAB-001/037 建立并验证，不声称已有可运行 UI suite。

| 矩阵 | 最低覆盖 |
|---|---|
| 容量 | N=0…30 × action off/center/trailing × disabled/automatic/custom；N=4/5/6 边界；invalid capacity/duplicate IDs |
| 选择 | 每个真实 index、should 拒绝、repeat/double tap、programmatic、deep link、delegate、reentrant、系统 More 技术门 |
| 动态更新 | 5→6→4；action show/hide；insert/remove/reorder selected/representative；全清空；语言切换 |
| 设备与 OS | iOS 17、18、26、27/27.1（具备对应 SDK/设备时）；小屏/常规/大屏 iPhone，iPad 横竖屏/Split View；reserved region 测试值及实际支持设备如可用 |
| 材质 | legacy classic/material、tab26Mode、automatic、glass；浅/深、Reduce Transparency、Reduce Motion |
| 内容 | 图片、选中图片、Lottie、本地/远程资源、任意 custom UIView、insets、offset、超长标题、RTL |
| Badge | number/text/dot、移除、溢出聚合、拖删、异步更新、重排、最小化 |
| 生命周期 | 100 次开关、快速 select、push/pop/cancel、keyboard、scroll、Accessory、background、两个 Scene |
| 包与兼容 | legacy API 编译 fixture；PooToolsTabbar product / ptools import 验证；CocoaPods Core/Tabbar；Example；现有 SPM parity gates |

### 7.1 必做人工验收

1. 5 Tab 无 action：5 个正常入口；添加第 6 个变为 4+扩展，选择第 6 项到真实 VC，图标正确；返回普通项再开菜单仍保持代表。
2. 4 Tab 有 action：4 个正常入口+按钮；添加第 5 个变为 3+扩展+按钮，隐藏 2 项可选；点击 action 只执行操作，不改变 VC。
3. 7/12 Tab 任意选择、push 后切走、切回来，验证导航栈和 scroll offset 不丢；确认系统 More 没接管自定义路径。
4. shouldSelect 返回 false 时选择隐藏项，菜单与原 VC/Badge 不变化；事件日志无虚假 selectedIndex。
5. 打开菜单后快速开关、滚动、旋转、键盘、push/pop 取消；不出现残留 overlay、无响应区域或约束警告。
6. 代表项 Badge、隐藏项 Badge、拖删、语言切换和 Lottie；隐藏项选择后最小化，恢复布局正确。
7. iOS 17/18 与 iOS 26/27 同场景录屏，与视频逐项对比，光学差异以 renderer 能力注明；iPad/RTL/VoiceOver 可操作。
8. 禁用动态配置后旧 normal/centerRaised、旧 26 风格、accessory、系统 adaptive 及 API 完全按既有表现。

### 7.2 构建建议（执行前确认实际 scheme）

```bash
git rev-parse HEAD
swift package dump-package
xcodebuild -list
# 根据实际 scheme、模拟器 UDID 和仓库现有 CI 脚本执行：
# xcodebuild ... build / test -resultBundlePath ...
# pod lib lint ... (按现有依赖和 CI 环境)
```

不能以 `swift build` 的 macOS 结果替代 UIKit iOS target 编译；不能把上次 SPM build 用户确认等同于本次完整 matrix。证据包含 commit SHA、命令、Xcode/SDK/OS、设备、测试结果、截图录屏、Instruments 及遗留缺陷。实际 scheme、CI 脚本和 registry 生成命令在 G0 记录。

## 8. 风险与回滚

| 风险 | 严重度 | 对策 |
|---|---|---|
| UITabBarController >5 的 More/VC 路由 | 阻塞 | TAB-027 优先实测；仅公开 API；必要时批准 opt-in 宿主适配 |
| `items` 公有可变数组与 index 捕获 | 高 | 保持完整数组、ID 映射、明确 mutation/reconcile 契约、兼容性审查 |
| 系统 renderer 中 center 合并 | 高 | 新配置选择 custom rail / 独立 overlay；legacy 保持不变 |
| 玻璃、menu、minimize 多重动画冲突 | 高 | generation、一个动画 owner、状态归一、取消测试 |
| UIView 内容只有一个父节点 | 高 | 轻量菜单行、受控 reparent、媒体任务取消 |
| 触摸遮罩、安全区或系统 More 导致页面不可操作 | 高 | host-level hitTest、单 owner、关闭即清理、人工真机回归 |
| 现有公开枚举增加 case 破坏 exhaustive switch | 高 | 新策略类型，不更改既有枚举的 case 集合 |
| SPM/Pods/文档 registry 不一致 | 高 | manifest 为构建事实，修复生成来源，双集成验证 |

回滚：实例 `overflowPolicy = .disabled` 恢复旧投影、关闭菜单并清理手势/overlay/animator，保留真实 VC 及 selection；若 native glass 故障，独立切换到 material renderer；保留旧 `.centerRaised` API。发布前验证关闭新功能不影响老 App。若需要代码回滚，按 PR 逆序 revert，保留原 API，避免数据库迁移（本功能不要求持久化）。

## 9. 关闭记录与最终 DoD

每项任务记录 `ID / 状态(OPEN, IN_PROGRESS, BLOCKED, VERIFIED, DONE) / 依赖 / commit / changed files / test names / evidence path / reviewer / unresolved risk`。VERIFIED 表示有测试证据，DONE 表示 review 通过；没有证据不能标 DONE。

发布必须满足：完整容量和真实索引契约；所有 VC 保持；新独立按钮不进入导航；动态菜单与玻璃效果真机验证；现有两套测试无回归；Swift 6 与 iOS17+、SPM/CocoaPods 通过；无新增 blocker、无私有 API、无透明触摸屏障；legacy 默认关闭；文档与 demo 一致；所有 P0 完成且 P1 完成或得到明确延期同意。用户确认前不发布、不迁移 YD1688。

### 9.1 本次仍待确认的设计选择

已明确的用户规则是 5/4 槽容量与溢出扩展。本文建议但尚未得到独立确认的细节：扩展槽整块点击开合、记忆最后代表项、菜单展开暂隐藏 accessory、极窄时减少容量、聚合 Badge 的 99+ 与混合 dot 规则、默认 opt-in、垂直 rail 使用空间容量、分阶段 PR、动画及性能阈值。TAB-001/G0 将这些形成评审记录。若用户偏好不同，修改策略配置而不是重写核心架构。
