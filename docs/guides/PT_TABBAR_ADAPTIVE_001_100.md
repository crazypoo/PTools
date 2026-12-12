# PT-TABBAR-ADAPTIVE-001～100 implementation ledger

Branch: `feature/pt-tabbar-adaptive-001-100`  
Base: `master @ a8edb0b60f113c1a2890979ee0aeb9ca4ed96b1b`  
Status: development, **not ready for merge/release**. This ledger records code changes, not successful UIKit verification.

- I: implementation landed in branch, not yet runtime-verified.
- P: partially implemented; remaining work stated.
- O: open.
- Implementation landed: 86/100; partial: 10/100; open: 4/100; runtime-verified closure: 0/100.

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
| 010 | P | 所有布局模式共用一份完整几何结果 | AxisCapacity 统一普通、Center/Rail 和滚动兜底的容量、边距与点击预算；Dynamic 仍由独立 SlotProjection 输出，尚未完整统一 renderer 几何结果 |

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
| 020 | I | 全参数消费路径审计及主题更新 | PTTabBarView.applyAppearance 与控制器 applyTabBarAppearance；保留 per-item 覆盖、选择、Badge/媒体实例；显式 adoptMediaAppearance 支持媒体热更新 |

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
| 030 | P | 标题、媒体、Badge 完整布局冲突解算 | 自定义 UIView 自身必需约束保留、框架媒体约束降低优先级并限制裁切；标题垂直压缩优先级已调整；Badge/标题/极端固定尺寸组合仍需完整验证与调整 |

### Visual and Badge

| ID | Status | Scope | Evidence / remaining work |
|---|---|---|---|
| 031 | I | 选中背景 Insets 与媒体独立 | 原有 selectionFrame 路径保留 |
| 032 | I | 选中材质独立覆盖及继承 | selectedSurfaceVisualStyle |
| 033 | I | 悬浮圆角按当前背景尺寸更新 | PTTabBarView.layoutSubviews |
| 034 | P | 主背景各个自定义圆角/边框完整适配 | 热更新保留 raster 圆角/边框历史字段和媒体样式；主动采用媒体主题时复用图片加载路径；不同尺寸的实际光学/媒体裁切矩阵尚未完成 |
| 035 | I | Badge 使用可见区域锚点 | Badge SlotPresentation 与 UIView.layoutTabBarBadge：按实际 Item 区域定位，不重建拖拽 |
| 036 | I | 保留 Badge 原始内容与拖拽配置 | 既有 badge/drag 事务未替换 |
| 037 | I | 数字/文本/红点极限降级策略 | allowsBadgeCompression：超限数字/文本显示红点，原内容保持，扩宽后恢复 |
| 038 | I | RTL Badge 与选择指示器联动 | Badge 按 effectiveUserInterfaceLayoutDirection 锚定；Overflow Indicator 原物理方向语义保留 |
| 039 | I | 暗黑/透明度/材质变化重渲染 | 局部 style/contrast/Dynamic Type/方向变化观察、Reduce Transparency/Motion 联动刷新 |
| 040 | P | 视觉截图对比基线 | 已提供 240/320/390pt 截图生成测试；尚无实际截图和 native glass 对比证据 |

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
| 053 | P | iPad 分屏/Stage Manager | 新增非对称窗口/跨轴恢复、Accessory 安全区代码与测试；iPad/Stage Manager 现场未运行 |
| 054 | I | 多语言刷新及标题重新测量 | 本地化标题、centerTitle 真正读写覆盖与局部字体行高刷新，旧 API 和媒体身份保留 |
| 055 | I | RTL 及物理 Offset 方向 | 局部布局方向观察、物理 Offset/RTL Badge 语义保留，Demo 可切换 LTR/RTL |
| 056 | I | Dynamic Type 字体家族和无障碍缩放保护 | PTUIAccessibility + 字体缩放条件 |
| 057 | P | Swift 6 类型检查及并发审计 | 新增主线程 UIKit 实现与源码审计；最新 CI 尚在排队，无 Apple SDK 类型检查结论 |
| 058 | P | CocoaPods/SPM 源文件归属兼容 | 继续复用原有 Base、Badge、DarkMode Swift 文件，SPM 源目录已核对；SwiftPM 全模块矩阵已触发但无结果，CocoaPods 尚未执行 |
| 059 | I | Demo Catalog 可调容器页面 | PTDemoCatalog 原 TabBar Item Insets 页面新增实时宽/高、Liquid Glass、Spring、RTL 和 Badge 预览 |
| 060 | P | 完整迁移文档及发布验证 | 台账补充热更新 API、中心滚动、键盘和自定义内容迁移规则，尚缺正式发布验证 |

### Native Glass

| ID | Status | Scope | Evidence / remaining work |
|---|---|---|---|
| 061 | I | iOS 26+ 使用公开 UIGlassEffect | PTVisualStyleResolver + refreshSelectionMaterial |
| 062 | I | 选中玻璃交互材质开关 | isInteractive |
| 063 | I | 原生玻璃 tint 继承自定义颜色 | UIGlassEffect.tintColor |
| 064 | I | Classic/Material 明确覆盖优先 | selectedSurfaceVisualStyle |
| 065 | I | 显式 glass 在 iOS 26 生效 | usesGlassSurfaceContainer |
| 066 | I | UIGlassContainerEffect 融合 | 选中专用 UIGlassContainerEffect + 原生 trail glass；普通与 Dynamic 复用 |
| 067 | I | 光学边界、父容器裁切与高光 | native glass 光学边界取消外层强裁切；真实高光与折射需原生设备视觉验收 |
| 068 | I | 旧 SDK 编译条件与运行时版本分支 | compiler(>=6.2)/iOS 26 |
| 069 | I | iOS 17/18 Blur 和弹性回退 | PTVisualStyleResolver |
| 070 | I | Reduce Transparency 材质回退 | 既有观察器调用新的刷新路径 |

### Animation

| ID | Status | Scope | Evidence / remaining work |
|---|---|---|---|
| 071 | I | 独立动画样式配置 | automatic/none/slide/spring/liquid |
| 072 | I | 可调时长与阻尼 | selectionAnimationConfiguration |
| 073 | I | 液态选中游标拉伸 | sharedMaskGlassView.transform |
| 074 | I | 弹性吸附与回弹 | UIViewPropertyAnimator |
| 075 | I | 按压高光、浮起与释放反馈 | touchDown、release/cancel、可配置 pressedScale 与 pressElevation；玻璃材质独立 |
| 076 | I | 中断时读取当前 presentation 位置 | interruptSelectionAnimation |
| 077 | I | 动画代际避免旧 completion 修改新状态 | selectionAnimationGeneration |
| 078 | I | Reduce Motion 降级 | updateSelectionMaskFrame |
| 079 | I | 速度驱动的形变与方向 | selectionStretch 按方向与速度计算有界形变，拖动和切换共用 |
| 080 | I | 重复点击独立液态反馈 | 重复选中使用独立 keyframe 反馈，不改变原回调和触觉配置 |

### Gestures

| ID | Status | Scope | Evidence / remaining work |
|---|---|---|---|
| 081 | I | 可选开启横向拖动 | allowsInteractiveDragging |
| 082 | I | 拖动期间仅预览，不提交页面 | handleSelectionPan |
| 083 | I | 松手后调用现有选中事务 | select(target,userInitiated:) |
| 084 | I | 拦截后恢复当前游标 | shouldSelectIndex 路径保留 |
| 085 | I | 取消及失败恢复 | cancelSelectionPreview |
| 086 | I | 排除 Badge 拖拽及中心点击 | gesture delegate / shouldBegin |
| 087 | I | 排除垂直滚动方向 | gestureRecognizerShouldBegin |
| 088 | I | Mini/隐藏/尺寸变化取消预览 | 尺寸/材质/轴/隐藏/Mini/投影变化取消预览并清理动画 |
| 089 | I | Dynamic Overflow 拖动与选中联动 | Dynamic 可见普通槽位支持拖动预览；代表槽仍保留菜单语义，不误切隐藏控制器 |
| 090 | I | Rail 与所有高级模式交互一致 | Rail 按 Y 轴交互；normal/centerRaised/Rail 的滚动兜底明确交给 UIScrollView，排除 selection pan，保留真实 Tab 点击回调和 Mini 专用行为 |

### Performance and verification

| ID | Status | Scope | Evidence / remaining work |
|---|---|---|---|
| 091 | I | 不用持续定时器/Metal/第三方依赖 | UIKit property animator |
| 092 | I | 动画帧不重建 SnapKit 约束 | 选中游标使用 frame/transform |
| 093 | I | 避免重复字体配置写入 | PTTabBarItemView |
| 094 | I | 布局签名/字体测量/约束开销全面优化 | 静态容器约束一次创建、有效尺寸/偏移变化才更新，减少重复媒体加载和延时布局；性能实测在 095 |
| 095 | O | 60/120Hz、CPU/GPU/内存真机性能基线 | 未运行 |
| 096 | I | 新增本地几何和配置回归 XCTest | 新增 AxisCapacity、Accessory、主题替换、Custom UIView 约束、Center/Rail 切换及真实 UIControl 回调回归用例 |
| 097 | P | 全交互状态与回调测试 | 新增横纵 scroll fallback 回调序列、热更新身份、Mini 自定义约束测试；实际触摸注入/原生玻璃/全高级模式组合尚未执行 |
| 098 | O | 执行 iOS UIKit XCTest 与构建 | 首次 CI 48949728786 已取消；最新代码测试 48962167672 queued，尚无编译/XCTest 通过证据 |
| 099 | O | 运行 CocoaPods 与 SPM 分发验收 | SwiftPM 全模块矩阵已触发（48962002255），无通过证据；CocoaPods lint 未执行 |
| 100 | O | 真机原生对比及完整合并门槛 | 真机原生光学对比、性能及合并门槛未达到 |

## Compatibility and migration (round 2)

- Default `.preserveCustom` leaves original appearance and per-item values immutable. Geometry can compress effective spacings to preserve a usable row. The `.disabled` policy does not disable basic finite-value and safe-area correction.
- `allowsBadgeCompression` defaults to false. With true, oversized numeric/text badges can display a red dot, while the original text/value and accessibility label remain intact; normal sizing restores the original presentation. Existing badge animation and long-press ownership are not recreated during resize.
- `allowsScrollableFallback` defaults to true for horizontal, center-raised and Rail layouts when configured minimum touch lengths cannot fit. It never enables Overflow implicitly; an active successful Overflow projection takes precedence. Center action stays reachable inside the scroll region when its raised presentation cannot fit; it returns to its original raised presentation when space recovers.
- `allowsInteractiveDragging` remains opt-in. On dynamic bars, the representative item continues to open the menu; drag targets are only visible normal slots. Scrolling fallback prioritizes normal scrolling rather than competing with the selection pan. Mini uses its own existing tap/double-tap path.
- `allowsGlassFusion` and `pressElevation` apply to liquid motion without changing selected-material override. The selection fusion host uses public UIKit glass on supported OS/SDKs; older systems retain fallback materials. Exact optical parity is not guaranteed.
- Existing `tabbarRadius`, per-corner values, `tabbarCapsule`, border width/color and value label settings historically target raster media. They are not repurposed as main bar styling. `tabbarValueLabelFont` is a new optional layout snapshot override; when nil the old `loadImageShowValueFont` path remains. The legacy global dedicated font is used only after an explicit assignment.
- Runtime `selectionAnimationConfiguration` may be changed independently without rebuilding items. Round 3 adds explicit in-place appearance replacement (see below).
- The existing Demo Catalog / TabBar Item Insets demo now includes width and height sliders, motion and RTL selectors, and Liquid Glass mode. Resize changes the same preview bar rather than rebuilding it.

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

## Verification

Run on macOS/Xcode with iOS Simulator installed:

```bash
git fetch origin
git switch feature/pt-tabbar-adaptive-001-100
bash Scripts/CI/test_tabbar_dynamic.sh
```

The existing script includes PTTabBarAndGradientTests and the Dynamic/Selection/Adaptive integration suites. No UIKit test has been executed in the current Linux environment. The scoped workflow `.github/workflows/pt-tabbar-adaptive.yml` is installed. First run [48949728786](https://github.com/crazypoo/PTools/actions/runs/48949728786) was cancelled. Latest code under test: `5cf70253d78582e300e438a10154e9b2d49ab42c`; [PTTabBar Adaptive 48962167672](https://github.com/crazypoo/PTools/actions/runs/48962167672) was queued when this ledger was updated. The earlier round-3 [SwiftPM full module matrix 48962002255](https://github.com/crazypoo/PTools/actions/runs/48962002255) was also queued at inspection. This documentation-only update does not change test inputs. Verify source compatibility, standalone bars, app themes, Badge drag, actual iOS 26/27 optics, macOS window resize, and SPM/CocoaPods distribution before merging.

## Remaining priority

1. Obtain actual Apple SDK compilation and XCTest results; fix any discovered source/runtime issues and capture real geometry screenshots.
2. Complete a single renderer geometry result and joint title/Badge/custom-media extreme-size rendering matrix.
3. Verify iPad/Stage Manager and macOS small windows, media rounding/borders and real iOS 26+ optics.
4. Run 60/120Hz Instruments and full distribution checks; record CocoaPods lint, SwiftPM matrix and actual device results. Keep master unchanged until the gates pass.
