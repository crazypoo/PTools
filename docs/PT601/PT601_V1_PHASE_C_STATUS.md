# PT601-V1 阶段 C 状态｜PTTreePickerView 长名称完整展示

- 计划范围：PT601-V1-051～068
- 阶段结果：CODE_DONE 17、NO_CHANGE_VERIFIED 1、TODO 0、BLOCKED 0
- 累计代码闭环：72/128
- P0 剩余：5
- sourceRevision：`9194bed5b854db037aab1812ce176667c1f73cc5`
- 工作树：未创建提交；本阶段变更继续保留在当前工作树，提交/合并/tag 由 Jax 决定。

## 实施结果

| 任务 | 结论 | 主要证据 |
|---|---|---|
| 051～052 | CODE_DONE | Tree-only overflow policy；默认 `wrapThenExpand`，禁止默认尾部省略，超长末级提供完整路径入口 |
| 053～054 | CODE_DONE | 有界文字测量、列宽分配、水平内边距扣除、动态 row height 与最大行高配置 |
| 055 | CODE_DONE | `onFullNameRequested` 宿主回调和默认完整路径阅读 Alert |
| 056 | CODE_DONE | 独立 `PTTreePickerRowView` 每次重用重置文字、字体、行数、缩放和 accessibility label |
| 057～058 | CODE_DONE | 保留 `PTPickerResult.originalModel/value/index`；父级切换和重测量恢复有效 selection |
| 059 | CODE_DONE | 新增字段仅为 TreePicker 增量 style；普通/日期 Picker 仍使用既有 `pickerLabel` 与 row height |
| 060～062 | CODE_DONE | 容器内布局、Dynamic Type/trait 缓存失效、RTL/英文/中文/emoji 文本与 accessibility 支持 |
| 063～065 | CODE_DONE | 空树/无子节点/最大深度保护、采样上限、回调与 accessibility 标识 |
| 066 | NO_CHANGE_VERIFIED | 普通/日期 Picker 渲染路径未改；静态契约确认旧入口保持不变 |
| 067 | CODE_DONE | `PTFuncNameViewController` Demo 增加四级省市区、长短名称交替及完整路径示例 |
| 068 | CODE_DONE | 新增 `PToolsPickerTests` target 与列宽边界测试；运行能力仍以 iOS/Xcode 环境为准 |

## 修改文件

- `PooToolsSource/Picker/PTBasePickerView.swift`
  - 新增 `PTTreePickerTextOverflowPolicy`。
  - `PTPickerStyle` 增加 TreePicker 专用可选配置：文本策略、最大行数、最小可读缩放、列宽/间距/内边距、采样上限、最大深度、最大行高以及可本地化的完整名称按钮文案。
  - 新增有界测量、列宽分配、完整名称辅助入口、selection-preserving reload 和复用 row view。
  - 基类只增加 `pickerStyleDidChange()` hook，不改变普通/日期 Picker 的既有渲染实现。
- `PooToolsSource/Picker/PTTreePickerLayoutMetrics.swift`
  - 提供 `PTTreePickerColumnAllocator` 和 `PTTreePickerTextMetrics`，避免业务数据被改写。
- `Tests/PToolsPickerTests/PTTreePickerLayoutMetricsTests.swift`
  - 覆盖三列可用宽度分配、四列零宽边界，以及长文本行高/完整名称判定。
- `PooTools/PTFuncNameViewController.swift`
  - 扩展 TreePicker Demo 的四级路径和超长名称样例。
- `Package.swift`
  - 注册 `PToolsPickerTests`。
- `Data/pt601-v1-tree-picker-fixtures.json`
  - 登记 051～068 共 18 个确定性 fixture；runtime/SnapKit 实机对照保持 `PENDING_JAX`。
- `Scripts/CI/validate_pt601_v1_tree_picker_contract.py`
  - 新增静态契约 gate。
- `Data/registry.yml`、`docs/_meta/scripts.yml`
  - 登记 fixture 和 validator 的 canonical ownership。

## 已运行检查

```text
PASS: python3 -m py_compile Scripts/CI/validate_pt601_v1_tree_picker_contract.py
PASS: python3 Scripts/CI/validate_pt601_v1_tree_picker_contract.py
PASS: python3 Scripts/Example/validate_demo_coverage.py --check
PASS: xcrun --sdk iphonesimulator swiftc -parse PooToolsSource/Picker/PTBasePickerView.swift PooToolsSource/Picker/PTTreePickerLayoutMetrics.swift PooTools/PTFuncNameViewController.swift
PASS: iOS Simulator SDK swiftc -typecheck PTTreePickerLayoutMetrics.swift
PASS: git diff --check（本阶段文件）
```

`swiftc -parse` 仅证明语法解析；TreePicker 完整 target 的 UIKit/SnapKit/Xcode 构建不在本阶段静态结果中冒充通过。用户侧 Xcode、消费者工程、真机、Archive、动态字体/RTL/嵌入与 SnapKit 视觉对照仍为 `PENDING_JAX`。

## 真机检查清单（待 Jax）

1. 三列省市区、天河区超长名称、四级路径以及长短名称交替。
2. 超长名称不能只剩尾部省略；点击“查看完整名称”可读完整路径。
3. 英文、RTL、emoji、Dynamic Type、窄屏/横屏、嵌入与弹出场景。
4. 快速切换父级、长短 row reuse、确认回调中的 `originalModel` 身份。
5. 与现有 SnapKit 布局对照，确认没有约束冲突、遮挡或视觉回归。

