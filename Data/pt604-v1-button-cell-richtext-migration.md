# PT604-V1 阶段 D 迁移说明

## PTLayoutButton → PTActionLayoutButton

`PTLayoutButton` 已从当前 target 删除，不提供 alias、wrapper 或 deprecated facade。复杂图文布局统一使用 `PTActionLayoutButton`；轻量系统按钮继续使用 `PTBaseButton` 或原生 `UIButton`。

```swift
let button = PTActionLayoutButton()
button.layoutStyle = .leftImageRightTitle
button.imageSize = CGSize(width: 24, height: 24)
button.midSpacing = 6
button.normalTitle = "Title"
button.normalImage = image
button.configBackgroundSelectedColor = .systemBlue
button.borderWidth = 1
button.borderColor = .separator
button.addActionHandlers { sender in
    // sender is PTActionLayoutButton; keep the existing selection semantics.
}
```

`PTLayoutButtonStyle` 保持原名称、case 顺序和 raw value，并直接声明在 `PTActionLayoutButton.swift`。旧的 UIButton-only 依赖不能强转为 `PTActionLayoutButton`。

## 富文本标题与 Cell 局部重配

需要不同字体/颜色的标题和副标题时，使用 `PTRichText` 作为当前 state 的渲染值，不再依赖旧按钮的 subtitle 私有存储：

```swift
let title = PTRichText("Title", .foreground(.label), .font(.appfont(size: 14)))
    + "\n"
    + PTRichText("Subtitle", .foreground(.secondaryLabel), .font(.appfont(size: 12)))
button.setAtt(title, state: .normal)
```

`PTBaseNormalCell` 的 `prepareForReuse` 先取消 `PTReusableTaskBag` 和图片请求，再清理子类内容；`PTBaseSwipeCell` 额外关闭并移除两侧 action。`PTFusionContentView.configure` 按 layout、text、image、accessory dirty signature 局部提交，模型引用始终先更新以保证 callback 不指向旧模型。

## 验收边界

本阶段已完成源码静态检查、Swift frontend parse、迁移符号检查和 Python contract tests。Xcode target build、真机视觉/交互、性能、Archive 与 signing 由 Jax 单独验证，未在此文档中伪造 PASS。
