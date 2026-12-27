# PT-TABBAR-ADAPTIVE-001～100 implementation ledger

Branch: `feature/pt-tabbar-adaptive-001-100`  
Base: `master @ a8edb0b60f113c1a2890979ee0aeb9ca4ed96b1b`  
Status: development, **not ready for merge/release**. This ledger records code changes, not successful UIKit verification.

- I: implementation landed in branch, not yet runtime-verified.
- P: partially implemented; remaining work stated.
- O: open.
- Implementation landed: 90/100; partial: 6/100; open: 4/100; formal runtime-verified closure: 0/100 (developer reports prior checkout compiles and initially works on iPhone; full evidence deferred).

## Usage (new source-compatible options)

```swift
var adaptive = PTTabBarAdaptiveConfiguration()
adaptive.policy = .preserveCustom
adaptive.allowsCenterButtonScaling = false
adaptive.allowsFontScaling = false
adaptive.allowsBadgeCompression = false // opt in for red-dot fallback
adaptive.allowsScrollableFallback = true

var motion = PTTabBarSelectionAnimationConfiguration()
motion.style = .liquid
motion.allowsInteractiveDragging = true
motion.allowsGlassFusion = true
motion.pressElevation = 2
motion.velocityForMaximumStretch = 900

let layout = PTTabBarLayoutAppearance(
    tab26Mode: true,
    tabSelectedMetail: true,
    adaptiveConfiguration: adaptive,
    selectionAnimationConfiguration: motion
)
let bar = PTTabBarView(frame: .zero,
                       appearance: PTTabBarAppearance(layout: layout))
```

Legacy global bridge: `PTAppBaseConfig.share.tabBarAdaptiveConfiguration` and `tabBarSelectionAnimationConfiguration` are captured when the appearance is constructed. Old public static geometry symbols remain as compatibility estimates. The renderer reads local safe areas; horizontal, center-raised and vertical rail bars may use reversible scrolling when all tabs cannot fit the configured touch target, without enabling overflow. Explicitly enabling drag is necessary to change legacy gesture behavior. Original appearance values are not rewritten. Default fitting may change the effective offset and badge anchor when enabled; compare existing business themes before release.

## Tasks

### Geometry

| ID | Status | Scope | Evidence / remaining work |
|---|---|---|---|
| 001 | I | 统一横向容器、背景与底部间距解算 | PTTabBarLayoutEngine.HorizontalMetrics |
| 002 | I | 使用宿主局部底部安全区 | PTTabBarView.horizontalMetrics |
| 003 | I | 实时布局移除机型/Face ID 依赖 | 实例布局；静态兼容 API 保留 |
| 004 | I | 零安全区时保留配置的悬浮间距 | horizontalMetrics + XCTest |
| 005 | I | 玻璃背景约束跟随实际容器 | PTTabBarView |
| 006 | I | 普通 Item 约束使用有效底部边界 | PTTabBarView |
| 007 | I | 窗口宽度变化触发边距重新计算 | resolvedHorizontalInset |
| 008 | I | 运行时几何签名避免重复更新 | lastHorizontalMetrics/Inset/CenterButtonSize |
| 009 | I | 所有可用空间/左右安全区及极端高度统一解算 | sideInsets、rowInsets、railGroupLength；保护真实左右安全区与受限高度 |
| 010 | I | 所有布局模式共用一份完整几何结果 | RendererGeometry 统一 surface/row/dynamicSurface；普通约束、Rail/scroll 容量及 Dynamic frame 消费共享结果，DynamicFrames 集中拆分 action/row/menu |

### Configuration

| ID | Status | Scope | Evidence / remaining work |
|---|---|---|---|
| 011 | I | 新增自适应策略 | PTTabBarAdaptivePolicy |
| 012 | I | 保留旧全局配置入口 | PTAppBaseConfig |
| 013 | I | 新增不可变外观快照配置 | PTTabBarLayoutAppearance |
| 014 | I | 保留 per-item 优先级与原始值 | PTTabBarItemView |
| 015 | I | 提供边距压缩权限 | allowsHorizontalInsetCompression |
| 016 | I | 提供媒体缩放和偏移限制权限 | allowsIconScaling/allowsContentOffsetClamping |
| 017 | I | 提供字体缩放和标题隐藏权限 | allowsFontScaling/allowsIconOnlyFallback |
| 018 | I | 提供中间按钮缩放权限 | allowsCenterButtonScaling |
| 019 | I | 保留显式关闭与既有 API | disabled + 兼容入口 |
| 020 | I | 全参数消费路径审计及主题更新 | 新增独立 interactionSurfaceStyle / allowsTransientSelectionSurface / interactionSurfaceFadeDuration，常驻背景配置及现有外观字段保持原语义 |

### Item

| ID | Status | Scope | Evidence / remaining work |
|---|---|---|---|
| 021 | I | 媒体按实际 Item bounds 等比适配 | fittedItemContent |
| 022 | I | 保留正负及非对称 Insets | contentSize 与原有测试 |
| 023 | I | Offset 原始值与有效值分离 | fittedContentOffset |
| 024 | I | 不因极端 Offset 清空全部 Icon | fittedItemContent |
| 025 | I | 标题使用实际字体行高 | measuredTitleHeight |
| 026 | I | 测量 normal/selected 最大行高 | PTTabBarItemView |
| 027 | I | 紧凑间距和可选仅图标布局 | updateAdaptiveTitleAndSpacing |
| 028 | I | 长标题单行截断并保留无障碍名称 | PTTabBarItemView |
| 029 | I | 自定义 UIView/Lottie 全场景保持状态 | 普通/Mini/Center/Dynamic 独立拥有媒体约束；已加载 Lottie suspend/resume 保留播放进度；远程加载仍有 generation 防止旧结果回写；运行时矩阵待验 |
| 030 | I | 标题、媒体、Badge 完整布局冲突解算 | 标题宽高约束和软性 group 对齐优先级；保留 required 自定义媒体约束，无法同时容纳时优先保留标题并裁切媒体；显式 Badge frame/禁用降级维持调用方规则；运行验证仍待完成 |

### Visual and Badge

| ID | Status | Scope | Evidence / remaining work |
|---|---|---|---|
| 031 | I | 选中背景 Insets 与媒体独立 | 原有 selectionFrame 路径保留 |
| 032 | I | 选中材质独立覆盖及继承 | selectedSurfaceVisualStyle |
| 033 | I | 悬浮圆角按当前背景尺寸更新 | PTTabBarView.layoutSubviews |
| 034 | I | 主背景各个自定义圆角/边框完整适配 | 核对旧字段实际作用于图片加载进度层；新增 opt-in appliesPersistentMediaCorners，复用原生/旧版 corner resolver；保留默认历史行为，实际光学对比见 040 |
| 035 | I | Badge 使用可见区域锚点 | Badge SlotPresentation 与 UIView.layoutTabBarBadge：按实际 Item 区域定位，不重建拖拽 |
| 036 | I | 保留 Badge 原始内容与拖拽配置 | Badge 业务值、拖拽配置与回调保持；重复 setup 时按稳定 ID 恢复原角标，移除旧媒体回调，避免索引串号 |
| 037 | I | 数字/文本/红点极限降级策略 | allowsBadgeCompression：超限数字/文本显示红点，原内容保持，扩宽后恢复 |
| 038 | I | RTL Badge 与选择指示器联动 | Badge 按 effectiveUserInterfaceLayoutDirection 锚定；Overflow Indicator 原物理方向语义保留 |
| 039 | I | 暗黑/透明度/材质变化重渲染 | 局部 style/contrast/Dynamic Type/方向变化观察、Reduce Transparency/Motion 联动刷新 |
| 040 | P | 视觉截图对比基线 | 截图生成 XCTest 已有；新 CI 将分别留存 iPhone/iPad xcresult，未取得实际截图及原生光学对比 |

### Advanced

| ID | Status | Scope | Evidence / remaining work |
|---|---|---|---|
| 041 | I | 中间按钮可选尺寸压缩 | resolvedCenterButtonSize |
| 042 | I | 中间按钮内部、标签与阴影完整适配 | Center 持久材质视图、有效半径、内部偏移边界、标签及局部安全区中心 |
| 043 | I | Accessory 使用有效边距/中间按钮尺寸 | PTBaseTabBarViewController |
| 044 | I | Accessory 高度与安全区完整闭环 | accessoryFrame 统一局部安全区、键盘遮挡、有效行高与 Center lift；控制器仅在目标矩形变化时更新约束，避免过小窗口越界 |
| 045 | I | Mini 迁移媒体不重写原宿主约束 | PTTabBarItemView.layoutSubviews |
| 046 | I | Mini 恢复、切换与尺寸一致性 | moveMinimizedContent 统一媒体所有权与大小恢复、重复收起幂等、Rail 恢复约束 |
| 047 | I | Dynamic 投影行高不大于可用背景 | refreshDynamicProjection |
| 048 | I | Dynamic 投影最小点击尺寸接入 | minimumTouchTarget |
| 049 | I | Overflow 禁用/回退/中心按钮联动 | AxisCapacity + 可逆横/纵向 scroll fallback 覆盖 normal、centerRaised、Rail；不强制开启 Overflow，保留真实 Item 与独立中间按钮 |
| 050 | I | Rail、动态、普通模式统一几何 | 普通、Center/Rail、滚动使用共享 axis capacity，Dynamic 复用有效行高与 touchTarget；完整 renderer 统一输出仍见 010 |

### Compatibility

| ID | Status | Scope | Evidence / remaining work |
|---|---|---|---|
| 051 | I | 窗口几何变化触发重新布局 | 现有 transition/布局回调 + 新签名 |
| 052 | P | macOS 小窗口运行时复现与验证 | 增加极窄窗口及 Center/Rail 容量回归用例；macOS 宿主现场未运行 |
| 053 | P | iPad 分屏/Stage Manager | 新增 iPad simulator 独立测试矩阵；实际分屏、Stage Manager 和真机尚待验证 |
| 054 | I | 多语言刷新及标题重新测量 | 本地化标题、centerTitle 真正读写覆盖与局部字体行高刷新，旧 API 和媒体身份保留 |
| 055 | I | RTL 及物理 Offset 方向 | 局部布局方向观察、物理 Offset/RTL Badge 语义保留，Demo 可切换 LTR/RTL |
| 056 | I | Dynamic Type 字体家族和无障碍缩放保护 | PTUIAccessibility + 字体缩放条件 |
| 057 | P | Swift 6 类型检查及并发审计 | 用户报告上一轮分支可编译，iPhone 初步使用正常（未提供具体 SHA/日志）；本轮新提交未重新编译，完整 Swift 6 CI 类型检查待验收 |
| 058 | P | CocoaPods/SPM 源文件归属兼容 | 旧 CI 已通过 SPM ownership/iOS 17 manifest；48964809340 分发 job 通过 Swift 6/iOS 17 与 Core 源目录检查，但历史 boundary 脚本缺 rg；修复工具准备顺序，尚无 lint 通过结果 |
| 059 | I | Demo Catalog 可调容器页面 | Demo Catalog / TabBar Item Insets 新增 Transient Glass 模式，与常驻 Liquid Glass 直接对比 |
| 060 | P | 完整迁移文档及发布验证 | 精确提交 worktree/iPad/分发验收命令及实际 CI 阻塞记录已补；发布验证未完成 |

### Native Glass

| ID | Status | Scope | Evidence / remaining work |
|---|---|---|---|
| 061 | I | iOS 26+ 使用公开 UIGlassEffect | 复用单一 sharedSelectionMaskView，常驻或临时均支持 UIKit 原生玻璃；闲置隐藏临时表面 |
| 062 | I | 选中玻璃交互材质开关 | isInteractive |
| 063 | I | 原生玻璃 tint 继承自定义颜色 | UIGlassEffect.tintColor |
| 064 | I | Classic/Material 明确覆盖优先 | selectedSurfaceVisualStyle |
| 065 | I | 显式 glass 在 iOS 26 生效 | usesGlassSurfaceContainer |
| 066 | I | UIGlassContainerEffect 融合 | 交互表面独立选择材质，原生 UIGlassContainerEffect 和 trail 继续复用，不按拖动帧重复创建 Effect |
| 067 | I | 光学边界、父容器裁切与高光 | native glass 光学边界取消外层强裁切；真实高光与折射需原生设备视觉验收 |
| 068 | I | 旧 SDK 编译条件与运行时版本分支 | compiler(>=6.2)/iOS 26 |
| 069 | I | iOS 17/18 Blur 和弹性回退 | PTVisualStyleResolver |
| 070 | I | Reduce Transparency 材质回退 | 临时动画可独立关闭；交互结束恢复常驻材质或隐藏临时表面；Reduce Motion/Transparency 保留降级 |

### Animation

| ID | Status | Scope | Evidence / remaining work |
|---|---|---|---|
| 071 | I | 独立动画样式配置 | 单击切换即使关闭常驻背景也能显示临时游标，从旧选中槽动画至新槽 |
| 072 | I | 可调时长与阻尼 | selectionAnimationConfiguration |
| 073 | I | 液态选中游标拉伸 | CADisplayLink 驱动的弹性跟随、相邻槽位连续尺寸插值、抓取偏移、平滑膨胀及轴向拉伸；保留直接跟随 opt-out |
| 074 | I | 弹性吸附与回弹 | 临界阻尼跟随 + UISpringTimingParameters 松手吸附，继承实际运动速度与当前玻璃形变 |
| 075 | I | 按压高光、浮起与释放反馈 | 按压和重复选择可显示临时液态游标，松手回弹后收起；旧反馈 completion 使用代际保护 |
| 076 | I | 中断时读取当前 presentation 位置 | 拖动开始读取 presentation transform，松手保留当前形变/拖尾并从当前帧延续；动画中断不从固定起点重启 |
| 077 | I | 动画代际避免旧 completion 修改新状态 | selectionAnimationGeneration |
| 078 | I | Reduce Motion 降级 | 单一游标生命周期含运动、退出 Effect 过渡及新交互打断；旧 completion 不隐藏新交互 |
| 079 | I | 速度驱动的形变与方向 | 过滤有符号速度、渐变拖尾尺寸和位置、限幅预测及边缘阻力；静止自动回归零速 |
| 080 | I | 重复点击独立液态反馈 | 重复点击反馈使用同一交互表面，不改变业务回调与触觉语义 |

### Gestures

| ID | Status | Scope | Evidence / remaining work |
|---|---|---|---|
| 081 | I | 可选开启横向拖动 | iOS 26+ 默认开启横向/垂直 drag-to-select，旧系统默认关闭，允许显式 opt-out/opt-in；不依赖永久选中背景开关 |
| 082 | I | 拖动期间仅预览，不提交页面 | 弹性预览只更新游标 geometry，不触发控制器、媒体及选择回调；实际 Item 命中规则保持 |
| 083 | I | 松手后调用现有选中事务 | 松手命中真实可选 Item 才提交原 select 事务；排除独立 Center Action、Overflow 代表、禁用 Item 和槽位外区域 |
| 084 | I | 拦截后恢复当前游标 | 保留 shouldSelectIndex 与当前 selection 事务；拦截后吸附回原游标，释放期间避免被动 layout 抢占 |
| 085 | I | 取消及失败恢复 | 取消/失败/脱离窗口/应用失活/配置或布局变化释放 display link 与预览 |
| 086 | I | 排除 Badge 拖拽及中心点击 | gesture delegate / shouldBegin |
| 087 | I | 排除垂直滚动方向 | gestureRecognizerShouldBegin |
| 088 | I | Mini/隐藏/尺寸变化取消预览 | 单一跟随状态、弱代理、失效 link 身份校验、速度一次性消费；Mini/Overflow/尺寸及显式关闭取消 |
| 089 | I | Dynamic Overflow 拖动与选中联动 | 可见真实 Tab 拖动；代表槽保留菜单语义；过期 Surface/菜单回调使用身份与代际校验 |
| 090 | I | Rail 与所有高级模式交互一致 | Rail 按 Y 轴交互；normal/centerRaised/Rail 的滚动兜底明确交给 UIScrollView，排除 selection pan，保留真实 Tab 点击回调和 Mini 专用行为 |

### Performance and verification

| ID | Status | Scope | Evidence / remaining work |
|---|---|---|---|
| 091 | I | 不用持续定时器/Metal/第三方依赖 | 按需 CADisplayLink 对齐设备刷新节奏；静止收敛、释放、取消时撤销 run-loop 注册，无常驻帧循环/Metal/第三方依赖 |
| 092 | I | 动画帧不重建 SnapKit 约束 | 逐帧只更新已有 frame/transform 与拖尾；尺寸变化时刷新原约束布局，不新建约束或 glass effect |
| 093 | I | 避免重复字体配置写入 | PTTabBarItemView |
| 094 | I | 布局签名/字体测量/约束开销全面优化 | 共享几何函数移除重复 Dynamic frame 算法；零尺寸 raster 等实际 layout 再加载，模式切换取消旧任务，避免无效解码 |
| 095 | O | 60/120Hz、CPU/GPU/内存真机性能基线 | 提供 ProMotion preferredFrameRateRange 提示与数学测试用例；实际设备帧率、CPU/GPU/内存尚未测量 |
| 096 | I | 新增本地几何和配置回归 XCTest | 本轮新增 6 个 XCTest：60/120Hz 数学一致性、速度与预测静止衰减、轴向插值/阻力、松手速度与 press handoff、跟随取消/配置切换及离窗清理；未执行 |
| 097 | I | 全交互状态与回调测试 | 弹性跟随、动量一次性消费、失效帧回调、旧业务回调保护及独立材质均已落实；实际触摸/全交互运行待验 |
| 098 | O | 执行 iOS UIKit XCTest 与构建 | 用户报告上一版本真机拖动生硬；新增弹性运动引擎、Demo 和测试尚未重新编译/执行，验收由用户后续进行 |
| 099 | O | 运行 CocoaPods 与 SPM 分发验收 | 48964809340 distribution job 因 rg 缺失失败，未执行 CocoaPods lint；已先准备质量门禁工具，48965118800 distribution queued；SwiftPM matrix 48964508160 inventory queued |
| 100 | O | 真机原生对比及完整合并门槛 | 真机光学对比、性能和合并门槛未达到 |

## Compatibility and migration (round 2)

- Default `.preserveCustom` leaves original appearance and per-item values immutable. Geometry can compress effective spacings to preserve a usable row. The `.disabled` policy does not disable basic finite-value and safe-area correction.
- `allowsBadgeCompression` defaults to false. With true, oversized numeric/text badges can display a red dot, while the original text/value and accessibility label remain intact; normal sizing restores the original presentation. Existing badge animation and long-press ownership are not recreated during resize.
- `allowsScrollableFallback` defaults to true for horizontal, center-raised and Rail layouts when configured minimum touch lengths cannot fit. It never enables Overflow implicitly; an active successful Overflow projection takes precedence. Center action stays reachable inside the scroll region when its raised presentation cannot fit; it returns to its original raised presentation when space recovers.
- `allowsInteractiveDragging` defaults to true on iOS 26+ and false on older systems after round 9. An explicit Boolean assignment remains authoritative. On dynamic bars, the representative item continues to open the menu; drag targets are only visible normal slots. Scrolling fallback prioritizes normal scrolling rather than competing with the selection pan. Mini uses its own existing tap/double-tap path.
- `allowsGlassFusion` and `pressElevation` apply to liquid motion without changing selected-material override. The selection fusion host uses public UIKit glass on supported OS/SDKs; older systems retain fallback materials. Exact optical parity is not guaranteed.
- Existing `tabbarRadius`, per-corner values, `tabbarCapsule`, border width/color and value label settings historically target raster media. The round-4 audit confirmed these historical fields configure the image-load progress decoration, which is removed after loading. They are not repurposed as main bar styling. `tabbarValueLabelFont` is a new optional layout snapshot override; when nil the old `loadImageShowValueFont` path remains. The legacy global dedicated font is used only after an explicit assignment.
- Runtime `selectionAnimationConfiguration` may be changed independently without rebuilding items. Round 3 adds explicit in-place appearance replacement (see below).
- The existing Demo Catalog / TabBar Item Insets demo now includes width and height sliders, motion and RTL selectors, and Liquid Glass mode. Resize changes the same preview bar rather than rebuilding it.

## PT601-V7 presentation modes (standard plus ten opt-in effects)

V7 adds a typed presentation layer on top of the existing `PTTabBarView`. The
default remains `standard`; an existing host does not need migration. The
configuration is local to the bar, so one scene can use an effect without
changing another scene or `PTAppBaseConfig`.

```swift
let presentation = PTTabBarPresentationConfiguration(
    mode: .expandingLabel,
    isEnabled: true,
    iconTitlePolicy: .selectedHorizontal,
    animationDuration: 0.32,
    maximumLift: 12
)

let appearance = PTTabBarAppearance(
    selectedColor: .systemBlue,
    presentationConfiguration: presentation,
    layout: PTTabBarLayoutAppearance(tabSelectedMetail: true,
                                     tabSelectedMetailColor: .systemBlue.withAlphaComponent(0.18))
)
bar.applyAppearance(appearance)
```

Every effect uses the same public value boundary. This is a compilable mode
matrix; the caller can pass any returned configuration to the example above:

```swift
func v7Presentation(_ mode: PTTabBarPresentationMode) -> PTTabBarPresentationConfiguration {
    switch mode {
    case .standard: return .init()
    case .expandingLabel: return .init(mode: .expandingLabel, isEnabled: true, iconTitlePolicy: .selectedHorizontal)
    case .floatingIsland: return .init(mode: .floatingIsland, isEnabled: true)
    case .elasticLine: return .init(mode: .elasticLine, isEnabled: true)
    case .frostedLens: return .init(mode: .frostedLens, isEnabled: true)
    case .flippingCard: return .init(mode: .flippingCard, isEnabled: true)
    case .orbitCentered: return .init(mode: .orbitCentered, isEnabled: true)
    case .drawerBookmark: return .init(mode: .drawerBookmark, isEnabled: true)
    case .spotlight: return .init(mode: .spotlight, isEnabled: true)
    case .splitIslands: return .init(mode: .splitIslands, isEnabled: true)
    case .inkDrop: return .init(mode: .inkDrop, isEnabled: true)
    }
}
```

Precedence is: local `bar.presentationConfiguration` override, then the
appearance snapshot, then the global default. The requested mode is retained
when the host cannot support it; inspect `bar.effectivePresentationStyle` for
the effective mode and a reason such as `verticalRail`, `overflowProjection`,
`insufficientWidth`, or `minimized`. The fallback does not reorder controllers,
drop badges, or change the committed selection.

The ten effects are presentation/layout modes, not replacements for the
existing selection-motion presets. `Water` is a lower-tension droplet preview
with visible deformation and fusion; `Viscous` has a slower, thicker trailing
response and stronger resistance. `InkDrop` is the opt-in two-lobe/neck
presentation. Set `selectionAnimationConfiguration` independently when a host
wants a particular drag physics preset.

The Demo Catalog entry `ui.tabbar-presentation-gallery` is the reference host.
It uses offline SF Symbols, real child view controllers, selectable 2/3/5/6/12
tab counts, center/overflow/rail/mini controls, material and accessibility
controls, and reports requested/effective mode and fallback reason. The older
`ui.tabbar-insets` demo remains unchanged.

## Round 3: live theme and advanced-mode migration

```swift
let updated = PTTabBarAppearance(
    selectedColor: .systemPink,
    visualStyle: .glass,
    layout: PTTabBarLayoutAppearance(tab26Mode: true, tabSelectedMetail: true)
)
// Standalone bar:
bar.applyAppearance(updated, adoptMediaAppearance: false)
// Or use PTBaseTabBarViewController.applyTabBarAppearance(updated)
// to update host sizing and accessory material as well.
```

- A replacement snapshot updates bar layout, material hierarchy, text fonts/colors, center styling and selection animation without replacing the item or controller identity. Per-item insets/offsets remain authoritative.
- By default, existing media-specific themes are preserved. Pass `adoptMediaAppearance: true` to propagate the new snapshot through `PTTabBarItemContent.applyTabBarAppearance`. The protocol default is a no-op for source compatibility. Built-in raster content reapplies its image styling; active Lottie content does not restart merely because the theme changed.
- A caller-overridden center title is retained unless `resetCenterTitleOverride: true` is supplied on the standalone API.
- The framework now manages its own media size/center constraints separately from custom UIView constraints. A caller's required fixed size may take priority; constrained slots can clip content rather than deleting those constraints. This is intentionally not a promise that arbitrary custom layouts fit in every extreme geometry.
- Mini owns one media view, and a suspended loaded Lottie pauses instead of resetting progress. Pending remote Lottie loads are cancelled during suspension and reloaded when necessary.
- Axis capacity includes both sides of a center action, including odd tab counts. Scroll fallback retains all real items and the real center action without forcing a menu, and disables the conflicting selection pan.
- Accessory geometry is clamped to the host's actual safe rectangle and avoids overlapping keyboard area. The existing global accessory height/gap remain the preferred configuration, with effective geometry reduced if the host cannot fit them.
- New XCTest cases exercise pure capacity/accessory geometry, theme replacement, custom constraints, center/rail fallback and control callbacks. Actual UIKit execution remains a release gate.

## Round 4: geometry and media compatibility

- `RendererGeometry` supplies the outer surface, usable classic item row, dynamic host rectangle and row height. `DynamicFrames` supplies the bar, independent action, row and expanded-menu frames for LTR and RTL. Existing projection business rules remain unchanged.
- Long titles have an effective width limit, and configured spacing may compress when the available height cannot preserve the icon budget. Badge placement prefers the area above the actual title. Explicit badge frames and non-compressible content remain authoritative; a locked oversized badge or fixed custom UIView may still overlap or clip in an impossible slot. Opt in to badge compression if required. Fitted numeric badges retain the exact accessible value even when the visual string is capped.
- Raster media waits for valid bounds before calling the shared image loader, rather than relying on one deferred layout retry. Changing selection or suspending rendering cancels stale loads; loaded Lottie continues to use its existing pause/resume path.
- The previous corner and border parameters remain load-progress decoration by default. To also use them for persistent raster clipping and borders:

```swift
var adaptive = PTTabBarAdaptiveConfiguration()
adaptive.appliesPersistentMediaCorners = true
let layout = PTTabBarLayoutAppearance(
    tabbarBorderColor: .systemPink,
    tabbarBorderWidth: 1,
    tabbarCapsule: true,
    adaptiveConfiguration: adaptive
)
```

- Selection mask updates from passive layout must not consume a pending animated selection or update the hidden Mini mask. Regression tests cover these guards.

### Acceptance matrix (not yet executed)

| Environment / scenario | Evidence required |
|---|---|
| iOS 17/18 and iOS 26+ | Actual UIKit tests and classic/material/glass snapshots; verify older SDK availability branches |
| Width 160/240/320/390pt, height 44/49/68/83pt | Compare original/custom insets, signed offsets, title fit, badge values and scroll restoration |
| Center/Rail/Dynamic/Mini, LTR/RTL | Verify actual taps, drag cancellation, blocked selection, menu and action ownership, badge drag, selected real controller identity |
| iPad split view / Stage Manager / Mac window | Resize live; verify safe areas, keyboard/accessory, no invalid constraints or unreachable real tabs |
| Native optical comparison | Record native and custom bar on the same iOS 26+ device; compare press, drag, release and interruption at the same settings |
| 60/120Hz performance | Instruments Core Animation, Time Profiler, Allocations; record device, OS, build SHA, duration, frame hitches and CPU/memory baseline |
| Distribution | Run package ownership/parity scripts, SwiftPM build/tests and CocoaPods lint; retain logs and exact SHA |

## Round 5: constrained content and interaction transaction

- For adaptive content, the actual title line receives a bounded width/height. Required caller-owned media constraints stay active. Soft group centering/top alignment may yield to keep the title in the viewport; the oversized media may be clipped. This is a deliberate precedence rule, not a guarantee that mutually incompatible fixed dimensions can all be displayed. Existing explicit badge frames and compression opt-outs still take precedence.
- Cancelled selection previews are invalidated. Subsequent changed/ended events for the old touch cannot restart or commit the preview. External selection cancels pending preview, and release validates the current visible candidate set.
- A selection generation and item identity check stop callbacks from committing stale selections after a nested selection or item replacement. Public callback order remains unchanged for ordinary non-reentrant selection.
- The overflow menu refuses to mark itself open without a usable viewport; opening cancels a selection preview. Localized center title updates the real owned label and the independent dynamic action accessibility label.
- Fixed an out-of-scope `animated` reference in `endSelectionPress()`. No Apple SDK compilation result is available yet.
- Three additional XCTest cases cover oversized required custom content, cancelled/blocked/accepted drag releases and nested selection callbacks. They are source changes only until the runner executes them.

## Round 6: CI entry repair and remaining callback regressions

- Run [48963767584](https://github.com/crazypoo/PTools/actions/runs/48963767584) reached the Apple SDK runner. Its Swift syntax step and package ownership/iOS 17 manifest check passed. Its regression command stopped with `BLOCKED: set PTTABBAR_TEST_SCHEME to the discovered package test scheme` before compilation or XCTest. This is not a successful build.
- The repository has both an example Xcode project/workspace and a Swift package. The corrected test script creates a disposable detached worktree of HEAD and moves only its root-level example project/workspace out of the package root. The original checkout is untouched. It prints discovered schemes, chooses the manifest-named package scheme or explicit override, and retains the actual destination and test case tree. Tracked edits must be committed first, so that the recorded SHA matches the source under test.
- The scoped workflow now contains iPhone and iPad simulator jobs plus a separate Tabbar CocoaPods lint/distribution contract job. An iPad simulator run alone is not proof of Stage Manager or split-view support.
- Selection request generation is checked after menu callbacks and each custom content selection callback. A nested transaction must not be overwritten by the older transaction; nested pending state is restored on return. Added two targeted integration XCTest cases.
- Latest scoped run [48964809340](https://github.com/crazypoo/PTools/actions/runs/48964809340) is queued at this record (code and test SHA `4775d866e4a0e27d8554811ed6e5276f7aa5ae28`). Previous matrix [48964508160](https://github.com/crazypoo/PTools/actions/runs/48964508160) is queued. No test result is assumed.

### Local repeatable gates

From a clean, committed feature-branch checkout on macOS with Xcode:

```bash
QUALITY_REPORT_DIR=/tmp/pttools-tabbar-iphone PTTABBAR_SIMULATOR_FAMILY=iPhone bash Scripts/CI/test_tabbar_dynamic.sh
QUALITY_REPORT_DIR=/tmp/pttools-tabbar-ipad PTTABBAR_SIMULATOR_FAMILY=iPad bash Scripts/CI/test_tabbar_dynamic.sh
bash Scripts/validate_build_entries.sh
bash Scripts/validate_distribution_parity.sh
pod lib lint PooTools.podspec --subspec=Tabbar --allow-warnings --skip-tests
```

The test gate requires nonzero executed cases, zero failures and skips, and evidence of all eight requested test suites. Archive the SHA, toolchain, destination, xcodebuild logs, xcresult and lint output. Physical devices, optical recordings and Instruments evidence remain separate release gates.

## Round 7: distribution runner prerequisite

The distribution job of [48964809340](https://github.com/crazypoo/PTools/actions/runs/48964809340) passed the initial Swift 6/iOS 17 configuration checks, Core directory ownership and Example ownership, then failed in `Scripts/validate_core_boundary.sh` because `rg` was missing. Its subsequent CocoaPods preparation and lint steps were skipped. The iPhone/iPad jobs were later cancelled without compilation results.

Commit `1372b16e6741a37573077b7ed01302f957511abd` moves the existing `prepare_quality_environment.sh` tool bootstrap before the distribution contracts. The historical Core boundary gate is neither disabled nor relaxed. CocoaPods lint still runs against the local checkout after contract checks pass.

Latest [48965118800](https://github.com/crazypoo/PTools/actions/runs/48965118800): distribution, iPhone and iPad jobs queued at inspection. [SwiftPM full matrix 48964508160](https://github.com/crazypoo/PTools/actions/runs/48964508160): inventory queued. No new runtime evidence yet. Avoid unnecessary source pushes that cancel the active CI. The code-implementation count remains 89/100; do not increment validation tasks without passing evidence.

## Round 8: business-logic closure before acceptance

The developer reports the previous branch checkout compiles and initially works on iPhone. At their request this round focuses on business logic only, without waiting for CI, device comparison, distribution or performance acceptance. No formal pass is inferred for the new commits.

- Retired UIControl and double-tap events verify the current Item identity, attachment and renderer state. The overflow representative remains a menu control rather than a real tab double-tap target. Empty setup clears the previous selection mask.
- Any actual host size change invalidates a selection preview, even when the computed side insets are unchanged. Selection checks its request again after Mini media transfer.
- Dynamic menu callbacks validate the current Surface and eligible real ID. Opening completion also validates the transaction object and generation. Menu invalidation closes the UI even if the recalculated projection is unchanged. Teardown removes callbacks and defers the close notification until the old renderer is removed.
- Mini owns badge positioning and accessibility label/value while the media is detached from its ordinary item; removing a badge clears the corresponding Mini value. Returning to the regular renderer restores Item ownership.
- Repeated setup restores tracked badge content/configuration by stable ID rather than index. Old media callbacks are cleared when their identity/media no longer matches; a removed badge cannot reappear solely from the store.
- Five new regression cases target these paths. They have not been executed in this round. No new public configuration fields were added.

The business-logic implementation scope is recorded as complete against the current ledger; this is not proof of absence of runtime defects. Remaining ten tasks are formal verification, performance, visual or distribution acceptance (040, 052, 053, 057, 058, 060, 095, 098, 099, 100). Keep master unchanged until separate acceptance is requested.

## Round 9: iOS 26 drag-to-select parity

- Root cause: the previous gesture was implemented but defaulted to disabled and was gated by `tabSelectedMetail`. The configuration now defaults to enabled on iOS 26 and later, disabled on older systems. Explicit `allowsInteractiveDragging = false` still disables it; explicit true opts older systems in. This is a deliberate interaction-default change, not a change to selected material or other appearance parameters.
- The pan starts on an enabled, visible, real selectable item, and follows the relevant axis. Preview changes the selection surface position and target title tint only. At round 9 a temporary item highlight was used without a persistent selected surface; round 10 replaces it with an optional reusable transient surface (below). Preview never invokes content selection, controller switching or selection callbacks.
- Release commits only on the actual eligible item frame. Leaving the row, releasing in the independent Center Action, overflow representative or an empty slot cannot select a neighboring page. Existing selection veto, cancellation and generation guards remain in effect. Scroll fallback retains UIScrollView ownership; Mini and expanded menus do not compete for this pan.
- Use `bar.selectionAnimationConfiguration.allowsInteractiveDragging = true` to opt in explicitly; round 10 removes the need to enable `tabSelectedMetail` for full interactive glass. The framework does not require private UIKit APIs.
- Existing compatibility test now checks OS-aware default and explicit opt-out. Three new integration cases exercise drag without selected background, preview/commit separation, release outside the row, selected-surface movement/veto and independent control exclusions. These are authored tests, not executed evidence; physical touch and native optical parity remain separate verification items.
- No new public configuration fields and no master merge. Business implementation scope remains complete in the ledger; overall implementation/acceptance count remains 90/100 pending actual tests, distribution and device/performance comparison.

## Round 10: transient interaction surface independent of persistent selection

Three independently configured dimensions: `tabSelectedMetail` controls the idle persistent selected background; the existing `style` controls motion; `interactionSurfaceStyle` controls the interaction material. All use a single shared selection surface.

```swift
var motion = PTTabBarSelectionAnimationConfiguration()
motion.style = .liquid
motion.allowsInteractiveDragging = true
motion.interactionSurfaceStyle = .glass
motion.allowsTransientSelectionSurface = true
motion.interactionSurfaceFadeDuration = 0.2
let layout = PTTabBarLayoutAppearance(
    tab26Mode: true,
    tabSelectedMetail: false,
    selectionAnimationConfiguration: motion
)
```

- New public enum `PTTabBarInteractionSurfaceStyle`: automatic, none, classic, material, glass. The default transient option is enabled and fade duration is 0.2 seconds. Automatic honors an explicit selected-material override; with no persistent background and no explicit override, iOS 26+ prefers native glass. Older systems use the existing style/fallback resolver; the iOS 26 drag-default rule is unchanged.
- `allowsTransientSelectionSurface = false` or `interactionSurfaceStyle = .none` disables temporary material. A configured persistent background continues to use its existing selection animation; when neither surface is enabled, drag selection retains title/item highlight feedback. `style = .none` disables timed motion while allowing direct drag feedback.
- A hidden surface retains measured committed-slot geometry. Tap selection reveals it, animates from the old frame and settles; press/drag/repeat reuse the surface, while the preview never calls media/controller selection. Veto, invalid release and cancellations restore the committed frame/idle state.
- Persistent mode restores its original material after interaction; transient-only mode hides when idle. UIKit visual effects are removed through an effect transition rather than reducing a glass parent opacity; the configured material is restored on the next interaction. Solid fallback uses a fade. Generation/animator identity guards prevent a previous fade or feedback from hiding new interaction.
- Reparenting reuses the same surface in ordinary, Center, Rail, dynamic and scroll hosts. The scroll renderer retains scroll gesture priority; Mini and open overflow menus do not start the drag. Hidden, resized, rebuilt and hot-updated bars cancel obsolete interaction.
- Demo Catalog now includes "Transient Glass" alongside "Liquid Glass". Six new integration tests and adjusted older assertions cover transient visibility, actual selection transaction, veto/cancel, material restoration, opt-out/re-enable, Mini and fade interruption.
- Business implementation status remains 90/100 tasks landed with all planned business code implemented; ten verification tasks remain. New code and tests have not been compiled or executed in this round. No master merge.

## Round 11: continuous elastic glass motion

Physical iPhone testing by the developer found the previous drag too stiff. The old implementation directly assigned a frame and instantaneous velocity deformation for each pan event and restarted a zero-initial-velocity spring on release. The revised pipeline uses a bounded critically damped tracker, continuous slot geometry, filtered signed velocity, prediction with decay, optical lift and a velocity-aware release spring.

```swift
var motion = PTTabBarSelectionAnimationConfiguration()
motion.style = .liquid
motion.interactionSurfaceStyle = .glass
motion.allowsInteractiveDragging = true
motion.allowsElasticDragTracking = true
motion.dragTrackingResponse = 0.105
motion.dragVelocitySmoothingDuration = 0.055
motion.dragPredictionDuration = 0.025
motion.dragLiftScale = 1.045
```

- Display-synchronized tracking is the default for liquid animation on an attached window when Reduce Motion is off. The critical spring uses elapsed time rather than fixed frame increments, interpolates size across physical slot centers, preserves the initial grab offset on the current slot, and applies bounded edge resistance. It requests the actual screen's available maximum refresh rate; the OS decides the delivered rate.
- The velocity filter controls both a capped predictive lead and smooth directional trail/lift. Once the finger stops sending movement, input speed decays, the prediction returns to zero, and a converged tracker unregisters the display link. A new input restarts it. Cancellation, release, hidden/resize/rebuild, window detachment and app inactivity stop tracking.
- Release carries the current rendered transform/trail and dominant tracker velocity (85%, with 15% final finger speed) into UIKit spring timing. Normalized initial velocity is bounded and consumed only once before nested selection callbacks. Existing selection veto, release hit-testing, scroll priority, Mini/Overflow constraints and transient idle visibility remain authoritative.
- Use `allowsElasticDragTracking = false` to compare direct following. Demo's Elastic/Direct options provide a same-layout A/B comparison. No new rendering dependency or private UIKit API; the effect remains an approximation, not Apple's private native TabBar implementation.
- Six regression cases authored, not executed. 90/100 ledger tasks landed; the remaining ten are verification tasks. No claim of real 120Hz, optical parity or performance measurements.

## Verification

Run on macOS/Xcode with iOS Simulator installed:

```bash
git fetch origin
git switch feature/pt-tabbar-adaptive-001-100
bash Scripts/CI/test_tabbar_dynamic.sh
```

The existing script includes PTTabBarAndGradientTests and the Dynamic/Selection/Adaptive integration suites. No UIKit XCTest execution has yet been confirmed. The prior Apple runner passed syntax and manifest checks but failed before compilation at scheme discovery. The latest scoped run [48965118800](https://github.com/crazypoo/PTools/actions/runs/48965118800) was queued at inspection, testing `1372b16e6741a37573077b7ed01302f957511abd`. This documentation-only change does not alter source test inputs. Verify source compatibility, standalone bars, app themes, Badge drag, actual iOS 26/27 optics, macOS window resize, and SPM/CocoaPods distribution before merging.

## Remaining priority

1. Obtain Apple SDK compilation and XCTest results, including the new oversized-media and interaction regressions; resolve failures before further feature expansion.
2. Capture real screenshots, actual touch/drag tests, Mac/iPad window matrix and native glass comparison.
3. Run 60/120Hz performance and CocoaPods/SPM distribution checks, record build SHA and actual evidence; do not merge or release until the gates pass.
