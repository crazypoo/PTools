# PTLayout 6.0.1 V1 原生约束引擎指南

<!-- English: PTLayout is a native, typed Auto Layout product; it is not a SnapKit replacement promise. -->
<!-- Español: PTLayout es un producto nativo y tipado de Auto Layout; no promete reemplazar SnapKit. -->
<!-- 中文：PTLayout 是原生、类型化的 Auto Layout 产品；本版本不承诺替代 SnapKit。 -->

## 定位

`PToolsConstraintLayout` 是独立的 SwiftPM UIKit product，使用 `NSLayoutConstraint`，不依赖 `ptools` umbrella，也不依赖 SnapKit。PTools 既有 `.snp` 消费者保持不变；宿主可以按 ownership boundary 逐步选择 `ptLayout`，不需要全仓机械迁移。

PTLayout 的可见失败路径返回 `PTLayoutResult.failure(PTLayoutIssue)`，而不是为非法目标、失效句柄、孤立 `UILayoutGuide` 或不匹配的 update 静默创建约束。

## 6.0.1 V1 事务契约

- `updateConstraints` 保留首次调用时的兼容创建语义；后续 update 必须匹配 owner、target、axis、relation、multiplier 和 identifier。
- `updateIfExists` 不会隐式创建；`upsertConstraints` 只在全部匹配或全部创建时提交，部分匹配返回 typed failure。
- `remakeConstraints` 先准备并验证替换组，失败时保留原 owner 的约束、active mask 和 autoresizing-mask 状态；外部 UIKit/SnapKit 约束不在 PTLayout ownership 内。
- priority rebuild 和 `update(priority:)` 保存每条原生约束原来的 `isActive`；更新 inactive group 不会将其意外激活。
- `NaN`、无穷大、非法 priority、零除 multiplier 和孤立 `UILayoutGuide` 在安装前拒绝。
- 命名 group 以 owner identity 隔离。同一 owner 的重复名字不会静默覆盖；需要替换时使用 `remakeConstraints(group:)`。
- PTLayout 的 autoresizing-mask 默认策略只处理 PTLayout 管理的起点 View；需要保留宿主控制权时使用 `.preserve`。

## Batch、动画和 profiler

`ptLayoutGroup.distribute` / `equalSizes` 会在安装前检查重复 View、祖先/后代混排、有限 spacing 和共同祖先。`PTLayoutAnimation` 拒绝非有限或负 duration，并在 Reduce Motion 开启时使用零时长；失败结果仍通过 completion 反映。

`PTLayoutProfiler` 的 `make/update/remake/prepare` 是操作次数，`installedConstraintCount` 只统计真正从 inactive 变为 active 的原生约束。它不是 FPS、内存或跨引擎性能结论；性能数据需要同设备、同 build、同输入的 Jax 真机记录。

## 验证入口

```text
python3 Scripts/CI/validate_pt601_v1_layout_contract.py
env CLANG_MODULE_CACHE_PATH=/tmp/pt601-v1-module-cache \
  xcrun --sdk iphonesimulator swiftc -typecheck -swift-version 6 \
  -target arm64-apple-ios17.0-simulator \
  -sdk "$(xcrun --sdk iphonesimulator --show-sdk-path)" \
  -module-name PToolsConstraintLayout \
  PooToolsSource/PToolsConstraintLayout/PTLayoutCore.swift \
  PooToolsSource/PToolsConstraintLayout/PTLayoutGrouping.swift \
  PooToolsSource/PToolsConstraintLayout/PTLayoutPerformance.swift
bash Scripts/CI/run_ptlayout_differential_tests.sh
```

`Data/pt601-v1-constraint-layout-fixtures.json` 记录每个 case 的静态预期。Simulator/Xcode、SnapKit 对照、视觉结果、unsatisfiable-constraint 日志、真机和 Archive 证据仍标记为 `PENDING_JAX`，不能由静态脚本代替。

