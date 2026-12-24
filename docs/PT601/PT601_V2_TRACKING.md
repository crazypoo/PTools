# PTools 6.0.1 V2 实施追踪

本页是 `PT601-V2-001～097` 的人工入口；逐项机器状态见 [`Data/pt601-v2-status.json`](../../Data/pt601-v2-status.json)，来源与证据绑定见 [`Data/pt601-v2-provenance.json`](../../Data/pt601-v2-provenance.json)。版本唯一来源仍为根目录 [`VERSION`](../../VERSION)，当前版本为 `6.0.1`。

## 总进度

| 阶段 | 任务范围 | 任务数 | 实施结果 | 静态边界 |
| --- | --- | ---: | --- | --- |
| A | 001～016 | 16 | 已完成 | `STATIC_PASS` |
| B | 017～033 | 17 | 已完成 | `STATIC_PASS` |
| C | 034～047 | 14 | 已完成 | `STATIC_PASS` |
| D | 048～062 | 15 | 已完成 | `STATIC_PASS` |
| E | 063～082 | 20 | 已完成 | `STATIC_PASS` |
| F | 083～097 | 15 | 已完成 | `PENDING_JAX` 明确边界；live manifest 为非发布证据 |
| 合计 | 001～097 | 97 | 代码与静态证据闭环 | 外部验证待 Jax |

`NO_CHANGE_VERIFIED` 表示源码审计和静态证据确认既有实现已满足对应计划约束，不表示遗漏。`BLOCKED_ENV` 表示当前执行环境不能安全取得所需 live 证据；`PENDING_JAX` 表示必须由消费者工程、Apple toolchain、真机或发布流程提供的证据。

## 阶段证据

- [阶段 A：安全、崩溃、数据边界](PT601_V2_PHASE_A_STATUS.md)
- [阶段 B：SwiftPM-only、legacy 和 dependency ownership](PT601_V2_PHASE_B_STATUS.md)
- [阶段 C：ConstraintLayout、TreePicker、Scene/UI foundation](PT601_V2_PHASE_C_STATUS.md)
- [阶段 D：Network、Model、Storage、Router、Service](PT601_V2_PHASE_D_STATUS.md)
- [阶段 E：UIKit、媒体、动画和生命周期](PT601_V2_PHASE_E_STATUS.md)
- [阶段 F：证据、发布边界和治理](PT601_V2_PHASE_F_STATUS.md)

## 证据政策

- V1 ledger 和 V1 阶段文档是历史记录，本轮不改写为 V2 结果。
- 历史 manifest 只用于比较背景；当前 live manifest 必须由 `capture_pt601_v2_live_manifest.py` 在目标 Apple toolchain 中重新执行。
- Xcode consumer、Archive、签名、真机、视觉、内存、FPS、P50/P95、最新 CI run 和正式 tag 均不从静态扫描推断。
- 本轮不创建 commit、push 或 tag；是否合并和创建正式 `6.0.1` tag 由 Jax 在外部验证完成后决定。
