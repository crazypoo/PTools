# PT6 V6 PTModel 能力矩阵

本矩阵是 `PT6-V6-016～035` 的当前 6.0.0 证据索引。V6 的目标是收敛并冻结原生 `Codable/PTModel` 能力，不再为 SmartCodable 或 KakaJSON 保留兼容产品。

| 能力 | canonical 实现 | 证据 | 状态 |
| --- | --- | --- | --- |
| Data / String / PTJSONValue | `PToolsModelCore/PTJSONValue.swift`、`PTModelCodec.swift` | `PTModelCoreTests` | `NO_CHANGE_VERIFIED` |
| 精度与 number raw representation | `PTJSONNumber.swift`、`PTModelCodec.swift` | strict/compatible decode tests | `NO_CHANGE_VERIFIED` |
| missing / null / invalid / default | `PTModelPolicy.swift`、`PTFieldRecovery` | policy and macro golden tests | `NO_CHANGE_VERIFIED` |
| key / path / alias / collision | `PTModelSchema.swift`、`PTJSONPath.swift` | key/path macro tests | `NO_CHANGE_VERIFIED` |
| flat model | `PTStaticFieldScanner.swift`、`PTModelSchema.swift` | `PTFlat` macro fixture | `NO_CHANGE_VERIFIED` |
| typed / stringified value | `PTModelFeatures.swift` | nested stringified tests | `NO_CHANGE_VERIFIED` |
| inheritance / generic | `PTModelSchema.swift`、`PTStaticClassModel` | subclass and generic fixtures | `NO_CHANGE_VERIFIED` |
| recursive collections | `PTModelCodec.swift` | nested object/array/dictionary tests | `NO_CHANGE_VERIFIED` |
| lossy collections | `PTModelCodec.swift`、`PTLossyCollectionStrategy` | lossy array tests | `NO_CHANGE_VERIFIED` |
| Foundation codecs | `PTModelFoundationCodecs.swift` | Foundation codec tests | `NO_CHANGE_VERIFIED` |
| transform / validate lifecycle | `PTModelSchema.swift`、`PTModelAnnotationProvider` | annotation macro tests | `NO_CHANGE_VERIFIED` |
| polymorphism / extras | `PTModelAdvanced.swift`、`PTModelRuntime.swift` | extras and registry tests | `NO_CHANGE_VERIFIED` |
| update / patch / diff / migration | `PTModelRuntime.swift` | patch/diff property tests | `NO_CHANGE_VERIFIED` |
| macro / Codable interop | `PToolsModelMacros/PTModelMacros.swift` | macro golden tests | `NO_CHANGE_VERIFIED` |
| Swift 6 Sendable | all ModelCore public sessions are value/sendable based | concurrent session tests | `NO_CHANGE_VERIFIED` |
| streaming / limits | `PTModelStreaming.swift`、`PTJSONScanner.swift`、`PTJSONByteSink.swift` | chunk and sink tests | `NO_CHANGE_VERIFIED` |
| performance evidence | `Benchmarks/PTModel/Runner`、`Benchmarks/PTModel/manifest.json` | deterministic benchmark entry | `NO_CHANGE_VERIFIED` |
| Network typed facade | `PTNetworkModelBridge.swift`、`Network+TypedRequest.swift` | root/path/list network tests | `NO_CHANGE_VERIFIED` |

## V6 边界

- `PToolsModelCore` 不依赖 UIKit、第三方 codec 或 runtime reflection。
- `PToolsNetworkModelCore` 只依赖 `PToolsCore` 与 `PToolsModelCore`。
- Demo 与 Consumer 只使用 `Codable`、`PTCodableModelProtocol`、`PTModelDecoder` 和 `PTNetworkResponseDecoder`。
- 真机、Archive、权限弹窗、签名和外部 consumer build 不在本矩阵中自动宣称通过，由 Jax 验证。
