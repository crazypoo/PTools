# PT-TABBAR-DRAG-MEDIA-001～080 实施说明

本轮把 TabBar 的拖动预览、媒体同步、磁性吸附和水滴式流体连接收敛到同一套可配置交互管线。实现面向 iOS 17+，不依赖私有 UIKit API，也不改变原有选中事务、回调、当前索引或无障碍选中状态。

## 状态

- 代码实施：001～080 已完成。
- 真机验证：由业务侧在 iOS 17、iOS 26+、RTL、竖向/横向和不同刷新率设备上执行。
- 工程级构建：本地工程的依赖/模拟器环境验证需以实际开发机状态为准。

## 配置入口

```swift
var motion = PTTabBarSelectionAnimationConfiguration.water
motion.allowsInteractiveDragging = true
motion.allowsMagneticSnap = true
motion.fluidConfiguration.isEnabled = true
motion.fluidConfiguration.allowsFusion = true

let layout = PTTabBarLayoutAppearance(
    tabSelectedMetail: true,
    selectionAnimationConfiguration: motion
)

let appearance = PTTabBarAppearance(layout: layout)
let bar = PTTabBarView(frame: .zero, appearance: appearance)
```

可用预设：`.systemLike`、`.minimal`、`.elastic`、`.magnetic`、`.water`、`.viscous`、`.playful` 和 `.performance`。预设只提供起始策略，业务仍可以在实例级覆盖。

拖动物理和媒体动画是两个独立维度：

```swift
motion.dragPhysicsStyle = .magnetic       // direct / elastic / magnetic / liquid / waterDroplet / viscous
motion.itemAnimationStyle = .symbolTransition // none / crossFade / scale / spring / bounce / symbolTransition / liquid
motion.itemAnimationDuration = 0.15
motion.allowsItemAnimationDuringDrag = true
```

单个 Item 可以覆盖媒体动画样式；未设置时继承 TabBar 配置：

```swift
let item = PTTabBarItemConfig(
    title: "Home",
    content: content,
    viewController: viewController,
    itemAnimationOverride: .spring
)
```

## 行为契约

| 范围 | 实施内容 |
|---|---|
| 001～016 | 拖动候选态与已提交态分离；预览只更新视觉，不切换控制器、不触发业务回调。 |
| 017～032 | 标题颜色/字体、位图、远程位图和 Lottie 统一接收预览态；异步媒体结果使用 generation 校验。 |
| 033～048 | 使用实际 Item frame 进行磁性捕获、释放阻力、速度权重、滞回和 RTL/竖向物理轴解算。 |
| 049～064 | 维护 attached、stretching、detached、attracting、merging、settling 阶段；以一条可复用 `CAShapeLayer` 绘制有界连接几何。 |
| 065～072 | 提供流体参数、预设、Item 级动画覆盖、减弱动态效果降级和磁性触感去重。 |
| 073～080 | DisplayLink 生命周期、取消/中断清理、调试指标、Demo 控件和回归测试完成；不创建逐帧 View 或 Effect。 |

`currentIndex`、选择事务、选择回调、`UIAccessibilityTraits.selected` 和释放命中规则仍只由已提交选择路径负责。手指离开真实可选 Item、Center Action、Overflow 或 TabBar 空白区时不会误提交邻近 Tab。

## 性能与并发边界

- UIKit、媒体和 `CAShapeLayer` 状态均在 `@MainActor` 管线内更新。
- 拖动输入只更新目标值；弹性跟踪由 DisplayLink 按实际时间步进，停止收敛后自动注销。
- 流体效果复用单个 Layer，几何参数有限幅；不在每帧创建 View、视觉 Effect、Task 或反馈生成器。
- 远程 Lottie 加载可取消，旧 generation 的结果不能回写当前 Item。
- 开启 Reduce Motion 时关闭弹性/流体/媒体过渡，保留直接预览和选择语义。

## 真机验收清单

1. 在 iOS 17 与 iOS 26+ 分别验证默认值和显式 `allowsInteractiveDragging`。
2. 验证普通、Center Raised、Mini、Dynamic、滚动回退、RTL、竖向布局和不同 Item 宽度。
3. 拖动经过多个 Item，确认图标和标题同步、磁性捕获不抖动、触感不重复，水滴连接不产生残留层。
4. 拖动取消、屏幕旋转、窗口尺寸变化、菜单打开、App 进入后台后重新拖动，确认状态和 Layer 完整清理。
5. 验证普通图片、远程图片、Lottie、异步加载切换和 Reduce Motion；确认业务回调只在最终提交时执行。
6. 在 60/120Hz 设备观察拖动流畅度、CPU/内存和长期重复拖动后的 Layer/View 数量。

## PT601-V7 presentation/physics boundary

The V7 presentation mode is independent from the drag physics preset. Existing
hosts can keep Water or Viscous while opting into one of the ten presentation
styles, and `standard` remains the no-migration default:

```swift
var motion = PTTabBarSelectionAnimationConfiguration.water
motion.allowsInteractiveDragging = true

let presentation = PTTabBarPresentationConfiguration(
    mode: .inkDrop,
    isEnabled: true,
    allowsInteractivePreview: true
)
let layout = PTTabBarLayoutAppearance(
    tabSelectedMetail: true,
    selectionAnimationConfiguration: motion
)
let appearance = PTTabBarAppearance(
    selectedColor: .systemBlue,
    presentationConfiguration: presentation,
    layout: layout
)
bar.applyAppearance(appearance)
```

`Water` emphasizes a quick deforming droplet and fusion; `Viscous` keeps a
slower, thicker trailing response with stronger resistance. Neither preset is
silently replaced by `InkDrop`; the presentation renderer consumes the shared
selection snapshot while the existing motion owner continues to own drag
physics, callbacks and committed selection.

When space is insufficient or the host is a vertical rail, inspect
`bar.effectivePresentationStyle.reason`. The requested mode remains stored and
can be restored when the host returns to a supported horizontal layout. The
Gallery demo in `ui.tabbar-presentation-gallery` exposes these controls with
offline symbols and real child view controllers.

