# Compatibility Matrix

| 能力层 | iOS 17+ | macOS 14+ | watchOS 10+ | visionOS 1+ | 说明 |
|---|---:|---:|---:|---:|---|
| `PToolsCore` 并发/时间/状态/预算 | ✅ | ✅ | ✅ | ✅ | Foundation-only |
| `PTKeychainService` | ✅ | ✅ | ✅ | ✅ | Security API；系统差异由调用方处理 |
| `PTAdaptiveBarLayoutContext` | ✅ | — | — | ✅* | UIKit 适配层；按平台条件编译 |
| `PTCollectionView` / Base | ✅ | — | — | ✅* | UIKit；必须通过 `PToolsUIFoundation`/Base target |
| Network typed executor | ✅ | ✅ | ✅ | ✅ | URLSession/值类型边界 |
| Media/Image/Video adapters | ✅ | 部分 | 部分 | 部分 | AVFoundation/Photos 权限和功能按平台登记 |
| Debug/Instrument UI | ✅ | 部分 | — | — | 仅宿主平台提供 UI |

`✅*` 表示代码边界可编译或有 UIKit 条件适配；不等于本轮已完成每个平台的真实设备视觉验收。

## Build boundary

- PToolsCore 的验证使用 `swift build --target PToolsCore`，不把 UIKit feature targets 强行编译为 macOS。
- CocoaPods 继续由 `PToolsCore` subspec 和原有 `Core` 聚合 subspec 提供兼容入口。
- SwiftPM feature target 必须显式声明其依赖；本轮没有把 PToolsCore 反向依赖 UIKit。

