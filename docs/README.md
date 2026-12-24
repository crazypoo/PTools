# PTools 文档导航

当前版本来源于根目录 `VERSION`。文档、模块、脚本、数据资产和测试清单的唯一治理入口是
[三语文档索引](index/README.zh-Hans.md) 与 `Scripts/Docs/audit_docs.py`。

## 使用者

- [模块选择与安装](guides/MODULES.md)
- [三语文档索引](index/README.zh-Hans.md)
- [三语模块索引](index/MODULES.zh-Hans.md)
- [5.17 UI Components / Utility 结账清单](ui/UI_COMPONENTS_5_17.md)
- [5.36 P2 Modern Extensions 指南](guides/PTOOLS_P2_MODERN_EXTENSIONS.md)
- [Example 页面与回归入口](guides/EXAMPLE.md)
- [5.x 到 6.0 迁移](migration/MIGRATION_6.md)
- [PT601-V1 实施追踪与证据分层](PT601/PT601_V1_TRACKING.md)
- [PT601-V1 阶段 F 发布收口](PT601/PT601_V1_PHASE_F_STATUS.md)
- [6.0.0 版本历史唯一入口](PT6/PT6_VERSION_HISTORY.md)
- [V6 release contract](PT6/PT6_V6_RELEASE_CONTRACT.md)
- [V6 模块指南边界](PT6/PT6_V6_MODULE_GUIDES.md)
- [V6 文档保留规则](PT6/PT6_V6_DOCUMENTATION_RETENTION.md)
- [5.61.0 Runtime Safety / Scene / Concurrency](architecture/PTOOLS_5_61_RUNTIME_SAFETY.md)
- [5.61.0 SplitView 指南](splitview/PTSplitViewController_Guide.md)
- [5.61.0 Storage 指南](storage/PTStorage_5_61.md)
- [5.62.0 应用基础设施指南](guides/PTOOLS_APPLICATION_INFRASTRUCTURE_5_62.md)
- [5.62.1 TabBar 与渐变迁移说明](migration/5.62.1_TABBAR_CONTENT_SELECTION.md)
- [PT-TABBAR-DRAG-MEDIA-001～080 实施说明](guides/PT_TABBAR_DRAG_MEDIA_001_080.md)
- [PTCollectionView Diffable 更新指南](guides/PTCOLLECTIONVIEW_UPDATE_GUIDE.md)
- [PTCollectionView 运行时 Layout 切换指南](guides/PTCOLLECTIONVIEW_LAYOUT_SWITCH_GUIDE.md)
- [UIControl 原生菜单与 Selection Menu](guides/PTCONTROL_MENU_GUIDE.md)
- [iPhone Duo 自适应 Navigation / TabBar](guides/PTIPHONE_DUO_ADAPTIVE_BARS.md)

## 架构

- [当前架构](architecture/ARCHITECTURE.md)
- [P2 现代系统扩展架构](architecture/PTOOLS_P2_MODERN_EXTENSIONS.md)
- [Swift 6 并发边界](architecture/CONCURRENCY.md)
- [Debug 与 PTInstruments](architecture/DEBUG_AND_INSTRUMENTS.md)
- [依赖与模块边界](architecture/DEPENDENCIES.md)
- [CocoaPods / SwiftPM 包矩阵](architecture/PACKAGE_MATRIX.md)
- [直接依赖矩阵](architecture/DEPENDENCY_MATRIX.md)

## 维护者

- [发布流程](maintainers/RELEASE.md)
- [质量与验收方法](maintainers/QUALITY.md)
- [测试矩阵](maintainers/TEST_MATRIX.md)
- [模块结账清单](maintainers/MODULE_CHECKLIST.md)
- [测试架构治理](maintainers/TEST_GOVERNANCE.md)
- [文档与仓库资产治理](maintenance/DOCUMENTATION_AND_ASSET_GOVERNANCE.md)
- [Public API baseline](../api-baseline/README.md)

## 项目入口

- [路线图](../ROADMAP.md)
- [变更记录](../CHANGELOG.md)
- [6.x 路线图](PT6/PT6_V6_ROADMAP.md)

文档只保留一个事实 Owner：长期规则写在 `docs/`，一次扫描、构建或基准结果写在 `report/`。
