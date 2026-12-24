# PT601-V2 阶段 F 实施状态（083～097）

阶段 F 收口证据路径、逐项 ledger、provenance、SwiftPM manifest 边界、CI 状态边界、文档治理、产品覆盖、隐私/发布静态检查和维护路线。它不把历史快照当作当前 live 结果，也不把未执行的消费者工程、Archive 或真机验证标成通过。

## 进度

| 任务 | 状态 | 静态结论 |
| --- | --- | --- |
| PT601-V2-083 | CODE_DONE | V1 ledger 保持只读历史；V2 阶段 F validator 对 V1 evidence path 和历史不可变性 fail-closed 检查。 |
| PT601-V2-084 | CODE_DONE | V2 ledger 为 001～097 每项记录 sourceFiles、sourceFileDigests、evidence、proof 和外部验证边界。 |
| PT601-V2-085 | CODE_DONE | 新增严格 validator：重复 ID、缺失路径、过期 digest、错误计数和 false-green 外部状态都会失败。 |
| PT601-V2-086 | CODE_DONE | 新增 provenance，绑定 base revision、当前 HEAD/worktree、受保护 6.0.0 tag 和 canonical input digest。 |
| PT601-V2-087 | CODE_DONE | live manifest capture 已实际返回 170 products / 212 targets 并与历史快照匹配；结果记录为 `CAPTURED_MATCH_NOT_RELEASE_EVIDENCE`，历史 manifest 仍仅作 `HISTORICAL_REFERENCE_ONLY`。 |
| PT601-V2-088 | NO_CHANGE_VERIFIED | CI 结果不从 workflow 文本推断；queued/cancelled/skipped/toolchain 不匹配均不能形成绿色证据，最终结果保留 `PENDING_JAX`。 |
| PT601-V2-089 | CODE_DONE | 保留 symbol ownership audit 作为静态 owner 证据，不把正则扫描冒充 Swift 编译证明。 |
| PT601-V2-090 | CODE_DONE | 5.x 文档按历史/迁移语义处理，6.0.1 active entry points 保持 canonical。 |
| PT601-V2-091 | NO_CHANGE_VERIFIED | SwiftPM product、Demo 第三方 Pod、resource/privacy ownership 维持分离边界。 |
| PT601-V2-092 | CODE_DONE | Privacy/release 静态契约保持；权限同意、链接、Archive 和宿主运行时证据不被伪造。 |
| PT601-V2-093 | CODE_DONE | 产品覆盖和 target graph 继续按真实 product/target 行记录，别名不折叠成虚假覆盖通过。 |
| PT601-V2-094 | NO_CHANGE_VERIFIED | 平台声明、extension-safe source boundary 和不支持的平台边界保持显式。 |
| PT601-V2-095 | CODE_DONE | 性能样本/策略解码继续做有限值与证据量保护，不足样本不能变成 performance pass。 |
| PT601-V2-096 | CODE_DONE | 6.0.1 低风险维护项与兼容性破坏提案分开，SnapKit 兼容入口按既定边界保留。 |
| PT601-V2-097 | CODE_DONE | 97 项统一状态、provenance、CHANGELOG/RELEASE/ROADMAP 边界已建立；正式 tag 仍需 Jax 决策。 |

## 机器证据

```text
Data/pt601-v2-phase-f-fixtures.json
Data/pt601-v2-status.json
Data/pt601-v2-provenance.json
Data/pt601-v2-live-manifest-evidence.json
Scripts/CI/generate_pt601_v2_status.py
Scripts/CI/validate_pt601_v2_phase_f.py
Scripts/CI/capture_pt601_v2_live_manifest.py
```

`Data/pt601-v2-status.json` 是当前工作树生成的 V2 ledger；`Data/pt601-v2-provenance.json` 明确记录了历史 manifest 与当前 live manifest 的不同语义。当前 live capture 只证明 manifest 捕获/对比成功，不证明消费者工程、Archive、签名或真机发布通过；历史 `report/spm/onepass/manifest.json` 不会被覆盖。

## 验证边界

- 当前环境无法替代 Xcode iOS target type-check/link、完整 SwiftPM consumer matrix、Demo Debug/Release、Archive、签名或真机运行。
- live `dump-package` 若缺少可用 Apple toolchain、权限或依赖缓存，脚本返回 `BLOCKED_ENV`；不会用旧报告自动刷新或 promote。
- Xcode consumer、Archive、真机、视觉、内存、FPS、P50/P95、CI 最新 run 和正式 `6.0.1` tag 由 Jax 在目标环境完成，统一保持 `PENDING_JAX`。
