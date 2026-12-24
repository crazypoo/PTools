# PT6-V5 发布收尾与候选冻结说明（历史）

> 本文件保留 V5 时间线和阻塞记录；当前 6.0.0 cleanup 与 release handoff 以
> [`PT6_V6_001_088_IMPLEMENTATION_STATUS.md`](PT6_V6_001_088_IMPLEMENTATION_STATUS.md) 和
> [`PT6_V6_RELEASE_CONTRACT.md`](PT6_V6_RELEASE_CONTRACT.md) 为准。

版本：`PTools 6.0.0`  
计划：`PT6-V5-001～144`  
策略：代码侧闭环可以完成，RC/GA 仍必须等待 Consumer、宿主、Archive 和 Jax 真机证据。

## 当前冻结规则

- 只接受同一 `sourceRevision`、同一 `sourceInputsDigest` 的 report/evidence。
- `CODE_DONE` 和 `NO_CHANGE_VERIFIED` 只表示代码/静态治理已处理，不表示运行时通过。
- `NOT_RUN`、`BLOCKED_ENV`、`PENDING_JAX` 和 dirty tree 不得转换为 release pass。
- 本次不创建 commit、tag、GitHub release 或修改外部宿主仓库。
- 正式 `6.0.0` tag/release 只能由 Jax 在确认最终 exact SHA 后明确授权。

## 已知阻塞

1. `PT6-V5-002`：88 个 tracked `Docs/` 大小写路径仍需在可写 Git index 中完成两步 `git mv`。
2. `PT6-V5-004`：3 个旧 `PooToolsNetWork` case-only consumer 路径仍需在可写 Git index 中清理。
3. Consumer build、XCTest/集成测试、Archive、宿主回归和真机证据仍由 Jax 执行。

## 解除顺序

1. Jax 在 PTools Demo 完成 clean Debug/Release 编译、Archive 和真机包检查。
2. Jax 在 YD1688、NeonOcean_iOS、CrazyDashboard 的隔离分支完成宿主迁移和专项回归。
3. 回填 `PT6_V5_JAX_DEVICE_VALIDATION_CHECKLIST.md` 对应日志、`.xcresult`、设备和 SHA。
4. 在同一 SHA 上重新生成 `report/pt6-v5/task-evidence.json`、`Data/pt6-v5-status.json` 和状态文档。
5. 由 Jax 明确决定是否建立 `6.0.0-rc.N` 或 `6.0.0` tag；未授权时保持候选冻结，不发布。
