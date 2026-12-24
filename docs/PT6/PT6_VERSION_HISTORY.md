# PTools 6.0.0 版本历史唯一入口

本文件是 PT6 V6 期间的当前版本历史入口。版本号唯一来源是仓库根目录
[`VERSION`](../../VERSION)，完整历史变更仍保留在根目录 [`CHANGELOG.md`](../../CHANGELOG.md)；
两者不重复维护另一套版本号。

## 6.0.0

- PT6-V6-001～088：收口 `PToolsModel` 原生 `Codable/PTModel` 能力、Demo、Network typed facade、
  SwiftPM consumer fixture、模块文档和 release evidence。
- 退役 SmartCodable、KakaJSON、`PToolsNetworkLegacyAdapters`、旧 Network 拼写和相关 fixture；
  active manifest、Xcode Demo、registry、consumer matrix 只保留 canonical product。
- 真机、签名、Archive、外部宿主和最终 Xcode consumer build 不在本地静态实施者权限内，统一由 Jax
  按 [V6 真机交接清单](PT6_V6_DEVICE_HANDOFF.md) 验证。
- 本轮不自动创建 commit、tag、GitHub release 或 push；发布授权见 [V6 release contract](PT6_V6_RELEASE_CONTRACT.md)。

## 历史版本

5.x 的详细条目只在根目录 `CHANGELOG.md` 和对应历史文档中保留。历史文档用于追溯迁移背景，
不代表其中的旧产品、旧依赖或旧兼容入口仍属于 6.0.0 active API。

相关入口：

- [5.x → 6.0.0 当前迁移指南](../migration/MIGRATION_6.md)
- [V6 退役映射](PT6_V6_RETIREMENT_MAP.md)
- [V6 文档保留规则](PT6_V6_DOCUMENTATION_RETENTION.md)
