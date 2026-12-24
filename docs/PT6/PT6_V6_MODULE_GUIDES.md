# PT6 V6 模块指南边界

6.0.0 的模块指南以 live `Package.swift` 为唯一产品来源，并由
`Scripts/Docs/audit_docs.py` 生成三语入口。模块指南只说明当前可安装的 SwiftPM product；
历史 CocoaPods 字段仅用于追溯，不构成 6.0.0 分发入口。

## 当前模型与网络入口

| 能力 | SwiftPM product | Swift module / API | 责任 |
| --- | --- | --- | --- |
| Foundation 模型 | `PToolsModelCore` | `PTModelDecoder`, `PTModelEncoder`, `PTStaticCodec` | consumer 负责模型字段策略和错误处理 |
| PTModel macro / UIKit model | `PToolsModel` / `PToolsModelUIKit` | `PTModel`, `PTSubclass`, `PTCodableModelProtocol` | consumer 负责 target membership 与 UI 生命周期 |
| 网络模型契约 | `PToolsNetworkModelCore` | typed response payload / metadata | consumer 负责 endpoint、认证和脱敏 |
| 网络执行 | `PToolsNetworkCore` / `PooToolsNetwork` | `PTNetworkRequest`, `PTNetworkExecutor`, `PTNetworkResponseDecoder` | consumer 负责签名、权限、网络环境和重试策略 |

## 依赖和验证责任

- 每个 consumer target 必须直接声明它使用的 product，不依赖 `ptools` umbrella 的传递可见性。
- Foundation-only model/network consumer 可以由 headless fixture 做静态和 API 证据；UIKit、媒体、权限、
  相机、音频、BLE、Face ID 和多 Scene 行为必须由宿主或真机验证。
- `NOT_RUN`、`BLOCKED_ENV` 和 `PENDING_JAX` 是事实状态，不得被模块指南改写为通过。
- 产品列表、target 依赖和三语模块索引不手工维护；变更后运行文档 inventory 和 V6 contract gate。

## 退役入口

SmartCodable、KakaJSON、`PToolsNetworkLegacyAdapters`、旧 Network 拼写以及对应 executable fixture
已从 live manifest 与 consumer matrix 移除。需要迁移时请使用
[PT6 V6 migration guide](PT6_V6_MIGRATION_GUIDE.md) 和 [retirement map](PT6_V6_RETIREMENT_MAP.md)，
不要重新引入兼容产品。
