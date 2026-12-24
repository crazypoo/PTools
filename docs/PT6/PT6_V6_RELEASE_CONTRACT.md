# 历史基线：PT6 V6 release contract（6.0.0）

> 本文件保留受保护的 6.0.0 release boundary 证据。当前 6.0.1 V1 的实施状态、版本和
> 发布待办以 [PT601-V1 tracking](../PT601/PT601_V1_TRACKING.md) 及其 status ledger 为准。

6.0.0 的 active release contract 只有一套 canonical model/network 入口：

- `PToolsModelCore` / `PToolsModel`
- `PToolsNetworkModelCore` / `PToolsNetworkCore` / `PooToolsNetwork`
- `PTModelDecoder`、`PTModelEncoder`、`PTStaticCodec`
- `PTNetworkResponseDecoder.ptModel` 与 `.codable`

SmartCodable、KakaJSON、`PToolsNetworkLegacyAdapters` 以及旧 Network 拼写不再是可发布产品。历史文档可以保留迁移背景，但不得进入 active Package、Xcode Demo、Consumer matrix 或治理 allowlist。
