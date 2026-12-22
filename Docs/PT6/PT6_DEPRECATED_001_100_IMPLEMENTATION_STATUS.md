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
| D02 | PT6-DEPRECATED-011～020 | 10 | 0 | 0 | 0 | 0 | 已完成：canonical 命名迁移与内部引用清理 |
| D03 | PT6-DEPRECATED-021～030 | 10 | 0 | 4 | 0 | 0 | 已完成：类型/product canonical 化，兼容边界已登记 |
| D04 | PT6-DEPRECATED-031～040 | 10 | 0 | 0 | 0 | 0 | 已完成：typed Network/Model、WebSocket 和 Security/Keychain 兼容边界闭环 |
| D05 | PT6-DEPRECATED-041～050 | 0 | 0 | 0 | 0 | 10 | 待实施 |
| D06 | PT6-DEPRECATED-051～060 | 0 | 0 | 0 | 0 | 10 | 待实施 |
| D07 | PT6-DEPRECATED-061～070 | 0 | 0 | 0 | 0 | 10 | 待实施 |
| D08 | PT6-DEPRECATED-071～080 | 0 | 0 | 0 | 0 | 10 | 待实施 |
| D09 | PT6-DEPRECATED-081～090 | 0 | 0 | 0 | 0 | 10 | 待实施 |
| D10 | PT6-DEPRECATED-091～100 | 0 | 0 | 0 | 0 | 10 | 待实施 |
| 合计 | PT6-DEPRECATED-001～100 | 40 | 0 | 4 | 0 | 60 | D01～D04 已闭环，后续阶段按证据推进 |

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
| PT6-DEPRECATED-010 | CODE_DONE | D01 完成时记录 434 条 freeze 记录相对原始 411 条的 +23 漂移；D04 新增的显式兼容边界已纳入当前再生结果。 |

## D02 已完成项

| 任务 | 状态 | 实施结果 |
| --- | --- | --- |
| PT6-DEPRECATED-011 | CODE_DONE | `Network.gobalUrl` 的内部 canonical 入口统一为 `globalURL`，旧入口只保留 deprecated 转发。 |
| PT6-DEPRECATED-012 | CODE_DONE | `Network.socketGobalUrl` 的内部 canonical 入口统一为 `socketGlobalURL`，旧入口只保留 deprecated 转发。 |
| PT6-DEPRECATED-013 | CODE_DONE | `PTBaseNavControl.GobalNavControl` 只保留到 `globalNavControl` 的兼容转发。 |
| PT6-DEPRECATED-014 | CODE_DONE | Base/Debug 图片加载入口统一到 `webImageLoadOptions`，旧入口补齐 rename fix-it。 |
| PT6-DEPRECATED-015 | CODE_DONE | ActionSheet 主 initializer 使用 `highlightColor`，旧 `heightlightColor` 参数转为 deprecated convenience adapter。 |
| PT6-DEPRECATED-016 | CODE_DONE | `netRequsetTime` 的内部存储已由 `requestTimeout` 独占。 |
| PT6-DEPRECATED-017 | CODE_DONE | `downloadRequsetTime` 的内部存储已由 `downloadRequestTimeout` 独占。 |
| PT6-DEPRECATED-018 | CODE_DONE | `downloadEndTime` 的内部存储已由 `resourceTimeout` 独占。 |
| PT6-DEPRECATED-019 | CODE_DONE | `networkCacheEXPTime` 的内部存储已由 `networkCacheExpiration` 独占。 |
| PT6-DEPRECATED-020 | CODE_DONE | `networkDudupOption` 的内部存储已由 `networkDedupOption` 独占。 |

## D02 产物与静态校验

- D02 报告：`Docs/PT6/PT6_DEPRECATED_D02_NAMING.md`
- D02 校验器：`Scripts/Governance/validate_deprecated_d02_naming.py`
- 旧拼写在产品源码中仅剩兼容适配器；Example、Tests、Macros 无旧拼写调用。

## D03 产物与静态校验

- D03 报告：`Docs/PT6/PT6_DEPRECATED_D03_TYPES_PRODUCTS.md`
- D03 校验器：`Scripts/Governance/validate_deprecated_d03_types_products.py`
- 已审核保留：`ObjFetchFaild` 和三个 dependency-only product alias；它们不复制实现源码。

## D01 产物与静态校验

- 权威台账：`Scripts/deprecated_6_authoritative_ledger.json`
- 不可变基线：`Scripts/deprecated_6_audit_baseline.json`
- D01 报告：`Docs/PT6/PT6_DEPRECATED_D01_AUDIT.md`
- 审计生成器：`Scripts/Governance/generate_deprecated_audit.py`
- 审计校验器：`Scripts/Governance/validate_deprecated_audit.py`
- 关键结果：`885` 条去重后的 qualified-symbol 记录，`1314` 条原始审计记录，`434` 条当前 freeze 记录，`292` 条生成字体记录。
- 当前分类：`MIGRATE_FIRST=133`、`RETAIN_REQUIRED=741`、`REVIEW=6`、`ALREADY_REMOVED=4`、`SAFE_REMOVE=0`。
- 已通过：D01 audit、deprecated manifest、deprecated freeze、public API freeze、PT6 documentation gate、documentation governance、`git diff --check`。

## D04 已完成项

| 任务 | 状态 | 实施结果 |
| --- | --- | --- |
| PT6-DEPRECATED-031 | CODE_DONE | 已确认并固化 Codable 与 Diffable 的协议拆分，旧混合协议只作 deprecated bridge。 |
| PT6-DEPRECATED-032 | CODE_DONE | 已确认 typed request/response/executor 为新路径，动态 Any/KakaJSON 仅在 legacy adapter 中存在。 |
| PT6-DEPRECATED-033 | CODE_DONE | 已确认 `requestApi`/`requestBodyAPI` 与 typed async API 的边界及 deprecation message。 |
| PT6-DEPRECATED-034 | CODE_DONE | 已确认上传内部通过 `PTProgressSnapshot` 跨 actor，旧 `Progress` 仅做外部兼容转换。 |
| PT6-DEPRECATED-035 | CODE_DONE | 已确认 `PTResponseMetadata` 是统一 response metadata value type。 |
| PT6-DEPRECATED-036 | CODE_DONE | 已确认 `PTNetworkHUDPlugin` 为 UI 注入契约，旧 HUD 调用已 deprecated。 |
| PT6-DEPRECATED-037 | CODE_DONE | 已将 `PTSocketManager`/delegate 标为 deprecated compatibility façade，底层明确由 `PTWebSocketClient` actor 驱动。 |
| PT6-DEPRECATED-038 | CODE_DONE | 已核对 active source/package/podspec，无 SocketRocket 依赖。 |
| PT6-DEPRECATED-039 | CODE_DONE | 已将 `PTKeychainStorage` 迁移至 canonical `PTKeychainService`，加入 accessGroup 和历史 account/data 查询兼容，保留原 base64 数据格式。 |
| PT6-DEPRECATED-040 | CODE_DONE | 已将 `PTDataEncryption` 标为 deprecated；新安全 API 使用 `PTSecurity`，BioID 的旧 `PTKeyChain` 因回调/LAContext 语义差异保留。 |

## D04 产物与静态校验

- D04 报告：`Docs/PT6/PT6_DEPRECATED_D04_NETWORK_SECURITY.md`
- D04 校验器：`Scripts/Governance/validate_deprecated_d04_network_security.py`
- SwiftPM Storage 继续只依赖 `PooToolsKeyChain`，但实现已改为通过 `PTKeychainService` 访问；`PTSecurity` 保持独立原生加密入口，避免形成第二套 Storage Keychain backend。
- 本阶段保留的 compatibility surfaces 需要在 D09 结合宿主引用与 API diff 再决定最终删除，不提前伪造为 6.0 已删除。

