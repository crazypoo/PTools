# 历史基线：PT6 V6 baseline（6.0.0）

> 当前 6.0.1 V1 不覆盖或篡改本历史 baseline；当前证据见 `docs/PT601/`。

本文件是 `PT6-V6-001` 的人工可审计入口；机器可读数据见 `Data/pt6-v6-baseline.json`。

- 版本来源：`VERSION`
- 计划：`PT6-V6-001～088`
- 当前版本：`6.0.0`
- 实施基线：以 baseline JSON 中的 `sourceRevision` 和 `sourceInputsDigest` 为准。
- 真机、签名、Archive、权限弹窗和外部 consumer build：`PENDING_JAX`。
- 发布、tag、push：必须单独授权，本轮不自动执行。

## 证据分层

静态源码、manifest、registry、文档和脚本门禁由实施阶段记录；SwiftPM/Xcode consumer build、真机运行和审核相关行为由 Jax 在目标环境中验证。任何 `NOT_RUN`、`BLOCKED_ENV` 或 `PENDING_JAX` 都不表示通过。
