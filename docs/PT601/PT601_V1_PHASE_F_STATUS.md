# PT601-V1 阶段 F 状态｜文档、脚本、CI、发布闭环

- 计划范围：`PT601-V1-113～124`，共 12 项
- 基线：`master@9194bed5b854db037aab1812ce176667c1f73cc5`
- 目标版本：`6.0.1`；保护 tag：`6.0.0@4eb621ff583cb9ffb6f12a5a605ef81a31e18888`
- 阶段结果：`CODE_DONE 10` / `NO_CHANGE_VERIFIED 2` / `TODO 0` / `BLOCKED 0`
- 累计实施结论：`128/128`
- P0 剩余：`0`（设备、Archive、性能和正式发布仍不计入静态代码结论）

## 任务矩阵

| ID | 状态 | 实施结论 |
|---|---|---|
| 113 | CODE_DONE | 建立 current/history 文档边界；5.x Layout 资料保留为历史证据，PT601 文档成为当前入口。 |
| 114 | CODE_DONE | 新增 6.0.1 Layout 指南和 Demo catalog，旧 5.67 文件加历史标识并更新 current references。 |
| 115 | CODE_DONE | 保留旧 6.0.0 ledger，不篡改历史结果；新增 6.0.1 machine-readable status ledger 和 source provenance。 |
| 116 | CODE_DONE | 新增 live manifest capture/comparison，先执行 `dump-package`，product/target drift 明确失败。 |
| 117 | CODE_DONE | baseline/status/live-manifest 使用 working-tree source digest、revision、生成时间和环境策略。 |
| 118 | NO_CHANGE_VERIFIED | 既有 quality gate 已区分 Foundation host tests 与 iOS Simulator UIKit targets；补充 `host-test`、`blocked_env`、`not_run` 非绿色分类。 |
| 119 | NO_CHANGE_VERIFIED | 既有 workflow 已分离 DerivedData、`.xcresult` 和 report artifact，并保留 Xcode/SDK pin 与上游失败归因。 |
| 120 | CODE_DONE | 延续 9194bed 的通用脚本治理，新增 PT601 gate 注册，不恢复 5.x executable 或 CocoaPods release 入口。 |
| 121 | CODE_DONE | 生成 128 条唯一任务 ledger，每条含 scope、source files、revision/digest、evidence、静态状态和 `PENDING_JAX`。 |
| 122 | CODE_DONE | 固化 170 products（167 library + 3 executable）覆盖矩阵与现有 API/consumer/Demo 静态契约。 |
| 123 | CODE_DONE | `VERSION`、README、ROADMAP、CHANGELOG、RELEASE 和当前文档入口同步到 6.0.1；6.0.0 tag SHA 未变。 |
| 124 | CODE_DONE | 输出 tracking、阶段状态、最终 checklist 和 Jax 验证边界；不自动 commit、push、tag 或发布。 |

## 已落地文件

- `Scripts/CI/capture_pt601_v1_live_manifest.py`
- `Scripts/CI/generate_pt601_v1_baseline.py`
- `Scripts/CI/generate_pt601_v1_status.py`
- `Scripts/CI/validate_pt601_v1_status_ledger.py`
- `Scripts/CI/validate_pt601_v1_phase_f_contract.py`
- `Data/pt601-v1-status.json`
- `docs/PT601/PT601_V1_TRACKING.md`
- `docs/guides/PTLAYOUT_6_0_1_CONSTRAINT_LAYOUT_GUIDE.md`
- `docs/guides/PTLAYOUT_6_0_1_DEMO_CATALOG.md`

## 已运行/待运行

实施阶段会运行并记录：

```text
python3 -m py_compile Scripts/CI/capture_pt601_v1_live_manifest.py \
  Scripts/CI/generate_pt601_v1_baseline.py \
  Scripts/CI/generate_pt601_v1_status.py \
  Scripts/CI/validate_pt601_v1_status_ledger.py \
  Scripts/CI/validate_pt601_v1_phase_f_contract.py
python3 Scripts/CI/validate_pt601_v1_status_ledger.py
python3 Scripts/CI/validate_pt601_v1_phase_f_contract.py
python3 Scripts/CI/capture_pt601_v1_live_manifest.py \
  --snapshot report/spm/onepass/manifest.json
```

若当前环境无法提供 SwiftPM/Xcode SDK，live gate 必须输出 `BLOCKED_ENV`；它不能被当作
静态 PASS。Xcode、consumer、Archive、真机、视觉和性能仍由 Jax 执行并在同一 revision
补充证据。
