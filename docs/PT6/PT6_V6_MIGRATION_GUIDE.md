# PT6 V6 migration guide

## Model

将旧 model codec 类型改为 `Codable` 或 `PTCodableModelProtocol` value model。普通嵌套对象直接使用嵌套 Codable 类型；只有服务端字段确实是 JSON 字符串时，才使用显式 `PTStringifiedValue`/`@PTStringified` 语义。缺省、lossy、key/path、transform、validate 和 extras 通过 PTModel 的显式 API 配置。

## Network

使用 `PTNetworkResponseDecoder<Model>.ptModel(Model.self)` 解析 root，或显式传入 `PTJSONPath` 解析 envelope 内的字段。普通 Codable 兼容场景使用 `.codable(Model.self)`。旧版 legacy decoder facade、第三方 codec import 和 `PooToolsNetWork` 拼写不再迁移。

## Consumer

重新生成 `Tests/SPMConsumerFixtures` 和 `Tests/SPMConsumerHost`，只从 live `swift package dump-package` 取得产品列表。Consumer fixture 的 `not_run` 只表示待独立 Xcode 构建，不等于构建通过。
