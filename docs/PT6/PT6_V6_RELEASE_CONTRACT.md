# PT6 V6 release contract

6.0.0 的 active release contract 只有一套 canonical model/network 入口：

- `PToolsModelCore` / `PToolsModel`
- `PToolsNetworkModelCore` / `PToolsNetworkCore` / `PooToolsNetwork`
- `PTModelDecoder`、`PTModelEncoder`、`PTStaticCodec`
- `PTNetworkResponseDecoder.ptModel` 与 `.codable`

SmartCodable、KakaJSON、`PToolsNetworkLegacyAdapters` 以及旧 Network 拼写不再是可发布产品。历史文档可以保留迁移背景，但不得进入 active Package、Xcode Demo、Consumer matrix 或治理 allowlist。
