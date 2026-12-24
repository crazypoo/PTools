# PT6 V6 retirement map

| Retired surface | 6.0.0 replacement | Consumer action |
| --- | --- | --- |
| `PToolsModelLegacySmartCodable` / `SmartCodable` | `PToolsModel` + `PTCodableModelProtocol` + `PTModelDecoder` | Replace protocol/property wrappers with Codable fields and explicit PTModel annotations |
| `PToolsModelLegacyKakaJSON` / `KakaJSON` | `PToolsModel` + `PTStaticCodec` | Replace `Convertible`/KakaJSON hooks with Codable or `PTStaticModel` |
| `PToolsNetworkLegacyAdapters` | `PooToolsNetwork` typed facade | Use `PTNetworkResponseDecoder.ptModel` or `.codable` |
| `PTNetworkDecoderKind.smartCodable` / `.kakaJSON` | `.ptModel` / `.codable` | Remove decoder-kind branching |
| `PTModelLegacy*Fixture` products | `PTModelOnlyFixture` and generated library consumer fixtures | Regenerate consumer matrix from live manifest |
| `PooToolsNetWork` spelling | `PooToolsNetwork` | Rename import/product/scheme on a case-sensitive checkout |

Historical V1～V5 documents may mention the removed names for traceability. They are not active package products, source imports, or release gate exceptions.
