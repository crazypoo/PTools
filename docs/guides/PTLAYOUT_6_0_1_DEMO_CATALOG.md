# PTLayout 6.0.1 V1 Demo Catalog

PTLayout 的当前 Demo 入口由 `PooTools/PTDemoCatalog.swift` 和
`PooTools/PTLayoutLabViewController.swift` 共同维护。旧的 5.67.x 目录保留为历史证据，
不再作为当前任务的 source of truth。

## Stable routes

| Route | 重点 |
| --- | --- |
| `ui.layout.snapkit-compatibility` | 首次 `updateConstraints` 与 SnapKit 兼容语义 |
| `ui.layout.missing-superview-no-crash` | 缺少父视图的 typed failure |
| `ui.layout.size-only-without-parent` | 独立宽高约束 |
| `ui.layout.cross-tree-error` | 跨层级引用拒绝 |
| `ui.layout.safe-remake` | 非法替换保留旧约束 |
| `ui.layout.update-mismatch` | 不匹配 update 不隐式新增 |
| `ui.layout.safe-area-keyboard-rtl` | Safe Area、键盘指南与 RTL |
| `ui.layout.inactive-priority` | inactive group 更新 priority 后仍保持 inactive |
| `ui.layout.orphan-guide` | 孤立 `UILayoutGuide` 的明确失败 |
| `ui.layout.same-group-isolation` | 不同 owner 的同名 group 隔离 |
| `ui.layout.invalid-handle` | 失效 handle 返回 `PTL010` |
| `ui.layout.atomic-rollback` | batch/remake 失败原子回滚 |
| `ui.layout.profile-compare` | 仅展示操作计数，不虚构跨引擎性能 |
| `ui.layout.duo-adaptation` | 容器尺寸变化与安全区 |
| `ui.layout.lifecycle-reuse` | remove/remake/reuse 生命周期 |

每个场景都在界面显示预期与实际 `PTLayoutResult`，错误场景不依赖控制台才能判断。
Demo 继续保留 SnapKit 兼容入口；`PToolsConstraintLayout` 不承诺在本版本替代 SnapKit。

## Static and device boundary

```text
python3 Scripts/CI/validate_pt601_v1_layout_contract.py
bash Scripts/CI/run_ptlayout_differential_tests.sh
```

以上命令只证明源码、fixture 和支持的 type-check 门禁。Xcode host、Simulator runtime、
SnapKit 对照、视觉、unsatisfiable-constraint 日志、真机和 Archive 由 Jax 在目标环境验证，
保持 `PENDING_JAX`。
