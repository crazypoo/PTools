# PT6 V6 当前证据索引

| 领域 | 当前入口 | 证据/责任 |
| --- | --- | --- |
| 版本与基线 | `VERSION`, `Data/pt6-v6-baseline.json` | `PT6-V6-001`; source revision/input digest |
| 状态台账 | `Data/pt6-v6-status.json` | `PT6-V6-001～088`; 未运行项不计通过 |
| 文档治理 | `Scripts/Docs/audit_docs.py` | `report/docs/DOCUMENT_INVENTORY.*` |
| Model capability | `docs/PT6/PT6_V6_PTMODEL_CAPABILITY_MATRIX.md` | `PT6-V6-016～035` |
| Active release contract | `docs/PT6/PT6_V6_RELEASE_CONTRACT.md` | `validate_pt6_v6_contract.py` |
| Network/privacy | `docs/PT6/PT6_V6_PRIVACY_SECURITY.md` | privacy contract + source ownership |
| API diff | `report/current/public_api.json` | `api-baseline/removals_6.0.0-dev.txt` 与 API diff contract |
| Consumer | `Tests/SPMConsumerFixtures`, `Tests/SPMConsumerHost` | live manifest、one-pass inventory；Xcode build 由 Jax 执行 |
| Demo | `docs/PT6/PT6_V6_DEMO_GUIDE.md` | target/import/host 责任边界 |
| Final scan | `Scripts/CI/final_pt6_v6_scan.py` | active source/manifest/docs/security final scan；case-only index blocker 单独分类 |
| 宿主与真机 | `docs/PT6/PT6_V6_DEVICE_HANDOFF.md` | Jax 维护设备、签名、Archive 与 runtime 证据 |
| 外部宿主迁移 | `docs/PT6/PT6_V6_HOST_MIGRATION_PACKET.md` | NeonOcean_iOS、CrazyDashboard、YD1688 canonical migration |

`report/` 是带输入摘要的扫描结果；`docs/` 是长期规则与当前入口；`Data/` 是机器可读状态。
历史阶段的报告不覆盖当前 V6 结论。
