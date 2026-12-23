# PT6-DEPRECATED D03 类型、产品与编译旗标迁移

> **历史记录，已被 `PT6-V3-001～060` supersede。** 本文件记录旧产品/旧类型在迁移阶段的
> 决策，不代表这些兼容入口仍存在于 6.0.0 manifest。

D03（PT6-DEPRECATED-021～030）完成 canonical 类型、SwiftPM product/module 和旧编译旗标的归一化。需要破坏外部调用的历史入口没有直接删除，而是明确收敛为兼容边界并记录保留理由。

## 已实施

| 旧入口/问题 | canonical 入口 | 处理结果 |
| --- | --- | --- |
| `PTCoreUserDefultsWrapper` | `PTCoreUserDefaultsWrapper` | 实现类已改为 canonical 名称；旧拼写为 deprecated typealias。 |
| `gobal_drop` | `drop` | 增加 compiler rename fix-it，旧入口继续转发。 |
| `pullDismissThreshod` | `pullDismissThreshold` | canonical storage 保持唯一，旧属性只做 deprecated computed adapter。 |
| `NetWorkStatus` / `NetWorkEnvironment` / `NetWorkStatusBlock` | `NetworkStatus` / `NetworkEnvironment` / `NetworkStatusBlock` | canonical 类型作为真实定义，旧类型别名保留 rename fix-it。 |
| `PooToolsNetWork` / `NetWork` | `PooToolsNetwork` / `Network` | canonical target/module 已建立；旧 module 变成只重导出 canonical module 的兼容 target。内部源码和 YD1688 probe 已迁移。 |
| `BilogyID` | `BioID` | canonical product/subspec 已确认，旧 CocoaPods subspec 只保留兼容转发。 |
| `MeidaPermission` | `MediaPermission` | canonical product/subspec 已确认，旧 CocoaPods subspec 只保留兼容转发。 |
| `ZipArchine` / `MXMerric` | `ZipArchive` / `MXMetricManagerKit` | 作为历史 compile-flag debt 记录；实际旧 flag 已从 Package.swift 和 podspec 移除。 |
| `ObjFetchFaild` | — | 这是公开错误 case，当前没有无损的外部兼容替代；按 `RETAIN_REQUIRED` 保留，并记录为后续宿主评估项。 |
| `PooToolsTabbar` / `PooToolsFlag` / `PooToolsNotificationBanner` | 现有 canonical targets | 审核为 dependency-only compatibility product：分别映射 `ptools`、`ptools`、`PooToolsBanner`，不复制源码。 |

## 静态契约

- 校验器：`Scripts/Governance/validate_deprecated_d03_types_products.py`
- canonical Network product/module：`PooToolsNetwork`
- legacy Network product/module：`PooToolsNetWork`，实现为 `@_exported import PooToolsNetwork`
- internal `PooToolsSource` 不再直接 import `PooToolsNetWork`
- `POOTOOLS_BILOGYID`、`POOTOOLS_ZIPARCHINE`、`POOTOOLS_MXMERRICKITMANAGER` 不再出现在 Package.swift 或 podspec 的 active compilation conditions 中
- 公开 API 报告已按当前源码重建：`13917` 条 declaration 与 `13917` 条 classification 一一对应，`validate_public_api_freeze.py` 已通过

