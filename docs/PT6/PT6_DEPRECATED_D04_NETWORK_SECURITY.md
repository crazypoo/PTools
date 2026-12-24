# PT6-DEPRECATED D04 Network、Model、Socket、Security 迁移

> **历史记录，已被 `PT6-V3-001～060` supersede。** 本文件中的 retained/deprecated facade 结论
> 属于 5.x 迁移阶段；6.0.0 已切换到 `PooToolsNetwork`、`PooToolsSecurity`、`PooToolsKeyChain`
> 和 `PooToolsSocketKit` 的 canonical API。

D04（PT6-DEPRECATED-031～040）完成类型化模型、网络执行、进度/响应元数据、WebSocket 和安全存储边界的代码闭环。已有的旧入口没有被无证据硬删除，而是收敛为明确标注的 compatibility boundary；可无损迁移的存储路径已经切到 `PTSecurity`。

| 任务 | 状态 | 实施结果 |
| --- | --- | --- |
| PT6-DEPRECATED-031 | CODE_DONE | `PTCodableModelProtocol` 与 `PTDiffableModel` 分离职责；`PTModelProtocol` 保留为 deprecated bridge，模型解码和列表 identity 不再混在新协议中。 |
| PT6-DEPRECATED-032 | CODE_DONE | `PTNetworkRequest`、`PTNetworkResponse`、`PTNetworkExecutor` 和 `requestPTModel` 提供 typed/Sendable 路径；Any/KakaJSON 仅留在 `Network+LegacyCompatibility.swift`。 |
| PT6-DEPRECATED-033 | CODE_DONE | 旧 `requestApi`/`requestBodyAPI` 明确标记 deprecated，新的 `requestCodableApi`/`requestPTModel` 使用 async throws 和 typed error/response。 |
| PT6-DEPRECATED-034 | CODE_DONE | 上传跨 actor 传递 `PTProgressSnapshot`；旧 `Progress` 只在兼容 API 的边界转换，不再作为内部并发状态。 |
| PT6-DEPRECATED-035 | CODE_DONE | `PTResponseMetadata` 作为不可变 Sendable metadata contract；旧动态响应只在 legacy adapter 内转换。 |
| PT6-DEPRECATED-036 | CODE_DONE | `PTNetworkHUDPlugin` 作为 UI 注入协议；`Network.hudShow`/`hudHide` 标记为 deprecated，运输层不再新增 UI 持有入口。 |
| PT6-DEPRECATED-037 | CODE_DONE | `PTWebSocketClient` actor 为 canonical socket 实现；`PTSocketManager`/delegate 只保留 5.x 兼容 façade 并显式 deprecated。 |
| PT6-DEPRECATED-038 | CODE_DONE | 已核对 Package、Podspec、Network/Socket/Security 源码，没有 active `SocketRocket` 依赖或实现引用。 |
| PT6-DEPRECATED-039 | CODE_DONE | `PTKeychainStorage` 已从旧 `PTKeyChain` 直接调用迁移到 canonical `PTKeychainService`；保留 service/account/accessGroup，旧 base64 payload 与历史 account Data 查询兼容。 |
| PT6-DEPRECATED-040 | CODE_DONE | `PTSecurity` 成为新的原生安全入口；`PTDataEncryption` 明确 deprecated 但继续保留 CBC/ECB/DES 旧密文能力。BioID 的 `LAContext`/状态回调入口暂保留 `PTKeyChain`，没有强行替换为语义不等价 API。 |

## D04 关键代码边界

- `PTKeychainService` 的 Keychain query 同时识别 canonical String account 和历史 UTF-8 Data account；更新时优先复用已有记录，避免迁移过程中复制出第二份钥匙串数据。
- `PTKeychainStorage` 继续用 base64 字符串承载 `Data`，因此旧 `PTKeyChain` 保存的数据可以无损读取；新写入统一经过 `PTKeychainService`。
- `PToolsStorage` 继续依赖唯一的 `PooToolsKeyChain` target，但不再直接调用旧 `PTKeyChain`；`PTSecurity` 保持独立的 CryptoKit/Security 原生加密入口。
- `PTSocketManager`、Any/KakaJSON request、HUD 和 `PTDataEncryption` 仍是兼容边界，不代表它们已经获得 6.0 最终删除批准；最终删除要等 D09 的宿主/API diff 审批。

## 静态契约

- 校验器：`Scripts/Governance/validate_deprecated_d04_network_security.py`
- 校验器覆盖：model protocol split、typed request、snapshot/metadata、HUD plugin、WebSocket façade、SocketRocket absence、Keychain dependency migration 和 legacy encryption retention。
- 真机、宿主工程、Archive 和真实 Keychain/网络/WebSocket 回归按计划交由 Jax 处理，本阶段不将其标记为 VERIFIED。
