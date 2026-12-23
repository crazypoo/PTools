# PT6-DEPRECATED D01 清单重建与证据审计

D01（PT6-DEPRECATED-001～010）只建立 qualified-symbol 权威台账，不执行 API 删除。外部宿主不在本 checkout 内，因此宿主引用统一记录为 unknown。

- base revision: `6d5dc15ebd01a75a767c7eb47bc5ca0f5d024a7d`
- source tree digest: `65a32a1f63bd9bda544f5a13b5dbdad39db7a9a6dd71690a9878f36f17a29101`
- current audit entries: `885`
- dedupe key: `qualifiedSymbol|path|line|module`
- current freeze records: `434`（基线 `411`，漂移 `23`）
- generated font records: `292`
- external hosts: `unknown_outside_checkout`（NeonOcean_iOS / CrazyDashboard / YD1688）

## 原始基线与当前扫描

| 项目 | D01 前基线 | 当前源码/清单 | 漂移 |
| --- | ---: | ---: | ---: |
| removal manifest | 9 | 9 | 0 |
| freeze manifest | 411 | 434 | 23 |
| naming debt | 15 | 15 | 0 |
| compile flag aliases | 3 | 3 | 0 |
| generated font records | 292 | 292 | 0 |

## 分类统计

| kind | count |
| --- | ---: |
| availability | 1 |
| compile_flag_alias | 3 |
| freeze_entry | 134 |
| generated_font | 292 |
| product_alias | 4 |
| public_typealias | 447 |
| removal_manifest | 4 |

| classification | count |
| --- | ---: |
| ALREADY_REMOVED | 4 |
| MIGRATE_FIRST | 137 |
| RETAIN_REQUIRED | 739 |
| REVIEW | 5 |

## 判定规则

- `ALREADY_REMOVED` 只表示当前没有找到原 manifest 的声明，不表示可以删除证据记录。
- `MIGRATE_FIRST` 表示已有 canonical 方向，但必须先清理内部引用并取得宿主证据。
- `RETAIN_REQUIRED` 用于生成字体和未被 deprecated 证据证明可以删除的公共 typealias。
- `REVIEW` 用于 product alias 或无法由静态扫描证明语义等效的入口。
- 本阶段没有 `SAFE_REMOVE` 审批；删除必须在后续 D09/D10 且有 qualified API diff 和宿主证据后进行。

完整逐项台账：`Scripts/deprecated_6_authoritative_ledger.json`。
