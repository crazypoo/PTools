# PT601-V12 实施状态（001～050）

## 约束

- 计划来源：`PTools_6.0.1_V12_String_Catalog_Localization_Architecture_Release_Closure_Master_Plan.md`
- 版本：`6.0.1`
- 保护 tag：`6.0.0`（由 V12 contract 校验）
- 当前候选基线：`Data/pt601-v12-task-ledger.json` 的 `basedOn`
- 真机、archive、外部 consumer 和运行时 Metal 验证：`PENDING_JAX`
- 本轮不自动 commit、push、tag 或触发 GitHub Actions。

## 阶段进度

| 阶段 | 任务 | 代码/静态状态 | 外部验证 |
| --- | --- | --- | --- |
| A | V12-001～008 | CODE_DONE / PASS | Jax 自测 |
| B | V12-009～018 | CODE_DONE / PASS | Jax 自测 |
| C | V12-019～028 | CODE_DONE / PASS | Jax 自测 |
| D | V12-029～038 | CODE_DONE / PASS | Jax 自测 |
| E | V12-039～045 | CODE_DONE / PASS | Jax 自测 |
| F | V12-046～050 | CODE_DONE / PASS | Jax 自测 |

## 交接说明

V12 的 provenance 脚本会独立计算当前 candidate 的 SHA、tree、工作区状态和绑定文件 digest；不要把它写回历史 V10/V11 ledger。最终 tag 由 Jax 根据真机和 archive 结果决定。
