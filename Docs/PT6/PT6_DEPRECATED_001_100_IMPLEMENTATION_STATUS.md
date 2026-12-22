# PT6-DEPRECATED-001～100 实施状态

目标版本：PTools 6.0.0  
原始版本：5.69.0  
原始基线：`13b576ad62c9d5cd5ff165ce54f0b8387cbb2ad3`  
计划来源：`PTools_PT6_001_200_DEPRECATED_001_100_Master_Plan_V1(2).md`

本文件只记录代码、清单、治理脚本和文档的实施状态。真机验证、宿主工程回归、Archive/发布验证由 Jax 另行完成，不在这里伪造为已验证。

## 阶段进度

| 阶段 | 任务范围 | CODE_DONE | VERIFIED | RETAINED_APPROVED | BLOCKED | TODO | 当前状态 |
| --- | --- | ---: | ---: | ---: | ---: | ---: | --- |
| D01 | PT6-DEPRECATED-001～010 | 10 | 0 | 0 | 0 | 0 | 已完成：建立权威台账与证据基线，未删除 API |
| D02 | PT6-DEPRECATED-011～020 | 0 | 0 | 0 | 0 | 10 | 待实施 |
| D03 | PT6-DEPRECATED-021～030 | 0 | 0 | 0 | 0 | 10 | 待实施 |
| D04 | PT6-DEPRECATED-031～040 | 0 | 0 | 0 | 0 | 10 | 待实施 |
| D05 | PT6-DEPRECATED-041～050 | 0 | 0 | 0 | 0 | 10 | 待实施 |
| D06 | PT6-DEPRECATED-051～060 | 0 | 0 | 0 | 0 | 10 | 待实施 |
| D07 | PT6-DEPRECATED-061～070 | 0 | 0 | 0 | 0 | 10 | 待实施 |
| D08 | PT6-DEPRECATED-071～080 | 0 | 0 | 0 | 0 | 10 | 待实施 |
| D09 | PT6-DEPRECATED-081～090 | 0 | 0 | 0 | 0 | 10 | 待实施 |
| D10 | PT6-DEPRECATED-091～100 | 0 | 0 | 0 | 0 | 10 | 待实施 |
| 合计 | PT6-DEPRECATED-001～100 | 10 | 0 | 0 | 0 | 90 | D01 已闭环，后续阶段按证据推进 |

## D01 已完成项

| 任务 | 状态 | 实施结果 |
| --- | --- | --- |
| PT6-DEPRECATED-001 | CODE_DONE | 固化原始版本 `5.69.0`、原始 SHA、411 条 freeze 基线、9 条 removal manifest、15 条 naming debt、3 条编译旗标别名和 292 条生成字体记录。 |
| PT6-DEPRECATED-002 | CODE_DONE | 重新扫描 `@available deprecated/renamed`、public typealias 和兼容声明，形成 qualified symbol 证据。 |
| PT6-DEPRECATED-003 | CODE_DONE | 扫描 SwiftPM product/target alias、旧编译旗标和重复导出入口。 |
| PT6-DEPRECATED-004 | CODE_DONE | 将 292 条生成字体兼容记录单独归类为 `generated_font/RETAIN_REQUIRED`。 |
| PT6-DEPRECATED-005 | CODE_DONE | 以 `qualifiedSymbol|path|line|module` 作为去重键，并保留合并后的来源 provenance。 |
| PT6-DEPRECATED-006 | CODE_DONE | 为每条记录保存 canonical replacement、证据位置、语义风险和当前分类。 |
| PT6-DEPRECATED-007 | CODE_DONE | 扫描 PTools 源码、Example、Tests、Scripts/manifest 和 Docs 的调用证据，不以单一 grep 结果作删除结论。 |
| PT6-DEPRECATED-008 | CODE_DONE | NeonOcean_iOS、CrazyDashboard、YD1688 不在当前 checkout，统一保留为 `unknown_outside_checkout`。 |
| PT6-DEPRECATED-009 | CODE_DONE | 完成 `SAFE_REMOVE/MIGRATE_FIRST/RETAIN_REQUIRED/ALREADY_REMOVED/REVIEW` 分类；D01 没有直接删除审批。 |
| PT6-DEPRECATED-010 | CODE_DONE | 生成权威逐项台账，并记录当前 429 条 freeze 记录相对原始 411 条的 +18 漂移。 |

## D01 产物与静态校验

- 权威台账：`Scripts/deprecated_6_authoritative_ledger.json`
- 不可变基线：`Scripts/deprecated_6_audit_baseline.json`
- D01 报告：`Docs/PT6/PT6_DEPRECATED_D01_AUDIT.md`
- 审计生成器：`Scripts/Governance/generate_deprecated_audit.py`
- 审计校验器：`Scripts/Governance/validate_deprecated_audit.py`
- 关键结果：`884` 条去重后的 qualified-symbol 记录，`1314` 条原始审计记录，`429` 条当前 freeze 记录，`292` 条生成字体记录。
- 当前分类：`MIGRATE_FIRST=133`、`RETAIN_REQUIRED=741`、`REVIEW=6`、`ALREADY_REMOVED=4`、`SAFE_REMOVE=0`。
- 已通过：D01 audit、deprecated manifest、deprecated freeze、PT6 documentation gate、documentation governance、`git diff --check`。
- `validate_public_api_freeze.py` 当前仍报告历史未分类 public API；这不是 D01 新增删除造成的失败，后续 D09/D10 需单独处理并保留基线差异。

