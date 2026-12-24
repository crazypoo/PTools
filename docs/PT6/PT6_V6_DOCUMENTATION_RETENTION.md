# PT6 V6 文档保留与治理规则

## 当前事实

以下文件是 6.0.0 当前事实的 owner：

- `VERSION`：版本号唯一来源。
- `README.md`、`ROADMAP.md`、`CHANGELOG.md`：仓库入口、路线和变更历史。
- `docs/PT6/PT6_V6_*`：V6 release contract、迁移、架构、隐私、能力矩阵、状态和交接证据。
- `docs/model/PTMODEL_GUIDE.md`：当前 PTModel/Codable 使用指南。
- `docs/modules/`、`docs/index/`、`docs/_meta/`：由 `Scripts/Docs/audit_docs.py` 根据 live manifest 生成。
- `report/`、`Data/`：带 revision/provenance 的一次性扫描、清单和状态台账，不替代当前规则。

## 历史资料

旧的 PT6-P0/P1/V3/V5、5.x migration、benchmark 和 deprecated 文档保留用于时间线与迁移追溯。
它们必须满足以下规则：

1. 明确标注历史状态或 superseded 关系。
2. 不得被 workflow、quality gate、active registry 或 current consumer matrix 读取为发布输入。
3. 不得作为 6.0.0 可用 product/import/API 清单。
4. 旧产品删除后的替代关系以 [V6 退役映射](PT6_V6_RETIREMENT_MAP.md) 为准。

## 生成资产

模块指南、三语模块索引、`docs/_meta` 和文档 inventory 只通过以下命令重建：

```sh
python3 Scripts/Docs/audit_docs.py --write-all
python3 Scripts/Docs/audit_docs.py --check
```

生成报告必须记录当前 `VERSION`、source revision 和输入摘要。不要手工编辑生成的模块指南；
若 manifest 发生变化，先更新 `Package.swift`/registry，再重建生成资产。

## 6.0.0 cleanup 边界

SmartCodable、KakaJSON 和 `PToolsNetworkLegacyAdapters` 的旧 module guide 不再是 active docs。
它们的迁移关系由 V6 migration/retirement 文档记录；新的模块索引不应再次生成这些名称。
