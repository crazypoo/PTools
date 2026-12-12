# PT-TABBAR-ADAPTIVE-001～100 implementation ledger

Branch: `feature/pt-tabbar-adaptive-001-100`  
Base: `master @ a8edb0b60f113c1a2890979ee0aeb9ca4ed96b1b`  
Status: development, **not ready for merge/release**. This ledger records code changes, not successful UIKit verification.

- I: implementation landed in branch, not yet runtime-verified.
- P: partially implemented; remaining work stated.
- O: open.
- Implementation landed: 62/100; partial: 31/100; open: 7/100; runtime-verified closure: 0/100.

## Usage (new source-compatible options)

```swift
var adaptive = PTTabBarAdaptiveConfiguration()
adaptive.policy = .preserveCustom
adaptive.allowsCenterButtonScaling = false
adaptive.allowsFontScaling = false

var motion = PTTabBarSelectionAnimationConfiguration()
motion.style = .liquid
motion.allowsInteractiveDragging = true

let layout = PTTabBarLayoutAppearance(
    tab26Mode: true,
    tabSelectedMetail: true,
    adaptiveConfiguration: adaptive,
    selectionAnimationConfiguration: motion
)
let bar = PTTabBarView(frame: .zero,
                       appearance: PTTabBarAppearance(layout: layout))
```

Legacy global bridge: `PTAppBaseConfig.share.tabBarAdaptiveConfiguration` and `tabBarSelectionAnimationConfiguration` are captured when the appearance is constructed. Old public static geometry symbols remain as compatibility estimates. Explicitly enabling drag is necessary to change legacy gesture behavior. Original appearance values are not rewritten. Default fitting may change the effective offset and badge anchor when enabled; compare existing business themes before release.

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
| 009 | P | 所有可用空间/左右安全区及极端高度统一解算 | 横向高度已接入；左右安全区及极限窗口待完善 |
| 010 | P | 所有布局模式共用一份完整几何结果 | 水平主路径完成；Rail/动态仍有独立几何 |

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
| 020 | P | 全参数消费路径审计及主题更新 | 未完成全部参数、实时主题变更与迁移测试 |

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
| 029 | P | 自定义 UIView/Lottie 全场景保持状态 | 未重建 Item；特殊视图约束与动画状态待验 |
| 030 | P | 标题、媒体、Badge 完整布局冲突解算 | 主要媒体与标题已接入；Badge/自定义内容极端情况待完善 |

### Visual and Badge

| ID | Status | Scope | Evidence / remaining work |
|---|---|---|---|
| 031 | I | 选中背景 Insets 与媒体独立 | 原有 selectionFrame 路径保留 |
| 032 | I | 选中材质独立覆盖及继承 | selectedSurfaceVisualStyle |
| 033 | I | 悬浮圆角按当前背景尺寸更新 | PTTabBarView.layoutSubviews |
| 034 | P | 主背景各个自定义圆角/边框完整适配 | 未改变配置定义；非胶囊及全部组合待审计 |
| 035 | P | Badge 使用可见区域锚点 | 默认采用 topTrailing；旧视觉位置和极限宽度仍需对比 |
| 036 | I | 保留 Badge 原始内容与拖拽配置 | 既有 badge/drag 事务未替换 |
| 037 | P | 数字/文本/红点极限降级策略 | 未实现自适应压缩或红点降级 |
| 038 | P | RTL Badge 与选择指示器联动 | 既有方向语义保留；运行时验证待做 |
| 039 | P | 暗黑/透明度/材质变化重渲染 | Reduce Transparency 更新已接入；全主题验证待做 |
| 040 | O | 视觉截图对比基线 | 待采集 |

### Advanced

| ID | Status | Scope | Evidence / remaining work |
|---|---|---|---|
| 041 | I | 中间按钮可选尺寸压缩 | resolvedCenterButtonSize |
| 042 | P | 中间按钮内部、标签与阴影完整适配 | 主尺寸与半径已接入；内部材质/标签待验 |
| 043 | I | Accessory 使用有效边距/中间按钮尺寸 | PTBaseTabBarViewController |
| 044 | P | Accessory 高度与安全区完整闭环 | 高度配置保留；复杂窗口/键盘待验 |
| 045 | I | Mini 迁移媒体不重写原宿主约束 | PTTabBarItemView.layoutSubviews |
| 046 | P | Mini 恢复、切换与尺寸一致性 | 恢复使用局部几何，程序切换路径已修；真机待验 |
| 047 | I | Dynamic 投影行高不大于可用背景 | refreshDynamicProjection |
| 048 | I | Dynamic 投影最小点击尺寸接入 | minimumTouchTarget |
| 049 | P | Overflow 禁用/回退/中心按钮联动 | 沿用旧政策；极窄窗口替代方案未完成 |
| 050 | P | Rail、动态、普通模式统一几何 | 部分接入；垂直容量与跨模式过渡待完善 |

### Compatibility

| ID | Status | Scope | Evidence / remaining work |
|---|---|---|---|
| 051 | I | 窗口几何变化触发重新布局 | 现有 transition/布局回调 + 新签名 |
| 052 | P | macOS 小窗口运行时复现与验证 | 实现路径已修改，未在 Mac/iOS SDK 运行 |
| 053 | P | iPad 分屏/Stage Manager | 已有回调；未执行矩阵 |
| 054 | P | 多语言刷新及标题重新测量 | 旧 API 保留；新增测量，待运行测试 |
| 055 | P | RTL 及物理 Offset 方向 | 语义保留，待运行验证 |
| 056 | I | Dynamic Type 字体家族和无障碍缩放保护 | PTUIAccessibility + 字体缩放条件 |
| 057 | P | Swift 6 类型检查及并发审计 | MainActor 路径，未编译 |
| 058 | P | CocoaPods/SPM 源文件归属兼容 | 复用既有文件；未执行构建矩阵 |
| 059 | O | Demo Catalog 可调容器页面 | 未实现 |
| 060 | O | 完整迁移文档及发布验证 | 本台账仅为实施记录，待补完整文档 |

### Native Glass

| ID | Status | Scope | Evidence / remaining work |
|---|---|---|---|
| 061 | I | iOS 26+ 使用公开 UIGlassEffect | PTVisualStyleResolver + refreshSelectionMaterial |
| 062 | I | 选中玻璃交互材质开关 | isInteractive |
| 063 | I | 原生玻璃 tint 继承自定义颜色 | UIGlassEffect.tintColor |
| 064 | I | Classic/Material 明确覆盖优先 | selectedSurfaceVisualStyle |
| 065 | I | 显式 glass 在 iOS 26 生效 | usesGlassSurfaceContainer |
| 066 | P | UIGlassContainerEffect 融合 | 既有 Dynamic 容器保留；普通选中玻璃融合未完成 |
| 067 | P | 光学边界、父容器裁切与高光 | 解除选中内部裁切；外层边界待真机比较 |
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
| 075 | P | 按压高光、浮起与释放反馈 | 原生 interactive 材质；独立按压动画未完成 |
| 076 | I | 中断时读取当前 presentation 位置 | interruptSelectionAnimation |
| 077 | I | 动画代际避免旧 completion 修改新状态 | selectionAnimationGeneration |
| 078 | I | Reduce Motion 降级 | updateSelectionMaskFrame |
| 079 | P | 速度驱动的形变与方向 | 方向已区分，速度驱动尚未实现 |
| 080 | P | 重复点击独立液态反馈 | 原有回调和触觉保留，视觉反馈待完善 |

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
| 088 | P | Mini/隐藏/尺寸变化取消预览 | 已接入部分生命周期；完整中断验证待做 |
| 089 | P | Dynamic Overflow 拖动与选中联动 | 当前有意排除 Dynamic 模式 |
| 090 | P | Rail 与所有高级模式交互一致 | 当前仅支持横向预览拖动，Rail 仅有位移动画 |

### Performance and verification

| ID | Status | Scope | Evidence / remaining work |
|---|---|---|---|
| 091 | I | 不用持续定时器/Metal/第三方依赖 | UIKit property animator |
| 092 | I | 动画帧不重建 SnapKit 约束 | 选中游标使用 frame/transform |
| 093 | I | 避免重复字体配置写入 | PTTabBarItemView |
| 094 | P | 布局签名/字体测量/约束开销全面优化 | 已有签名；待 Instruments 检查 |
| 095 | O | 60/120Hz、CPU/GPU/内存真机性能基线 | 未运行 |
| 096 | I | 新增本地几何和配置回归 XCTest | PTTabBarAndGradientTests 新增九项 |
| 097 | P | 全交互状态与回调测试 | 已有测试入口；新增交互专项尚不完整 |
| 098 | O | 执行 iOS UIKit XCTest 与构建 | Linux 工作环境无 Apple SDK |
| 099 | O | 运行 CocoaPods 与 SPM 分发验收 | 未运行 |
| 100 | O | 真机原生对比及完整合并门槛 | 未达到，禁止宣告完成 |

## Verification

Run on macOS/Xcode with iOS Simulator installed:

```bash
git fetch origin
git switch feature/pt-tabbar-adaptive-001-100
bash Scripts/CI/test_tabbar_dynamic.sh
```

The existing script includes PTTabBarAndGradientTests and the Dynamic/Selection/Adaptive integration suites. No test has been executed in the current Linux environment. Verify source compatibility, standalone bars, app themes, Badge drag, actual iOS 26/27 optics, macOS window resize, and SPM/CocoaPods distribution before merging.

## Remaining priority

1. Apple SDK compile and XCTest; resolve any compile/runtime failures.
2. Full ordinary-bar glass fusion and press/velocity interaction; visual compare on iOS 26.
3. Complete extreme-size/overflow, custom view, Mini/Rail/accessory and Badge matrix.
4. Demo Catalog, migration docs, performance and distribution gates.
