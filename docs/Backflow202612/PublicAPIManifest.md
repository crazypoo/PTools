# Public API Manifest

## New Foundation-only APIs

| API | 用途 | 平台边界 |
|---|---|---|
| `PTSessionToken` / `PTSessionCoordinator` | 生命周期会话和过期结果拒绝 | Foundation；iOS/watchOS/visionOS/macOS |
| `PTClock` / `PTSystemClock` / `PTClosureClock` | 可测试时间源 | Foundation；iOS/watchOS/visionOS/macOS |
| `PTSharedTimeScheduler` | deadline、重复任务、取消 | Foundation；iOS/watchOS/visionOS/macOS |
| `PTAsyncOperationScope` | session + generation + lifecycle 组合 | Foundation；iOS/watchOS/visionOS/macOS |
| `PTCompletionGate` | exactly-once 完成 | Foundation；iOS/watchOS/visionOS/macOS |
| `PTBoundedTaskScheduler` | 有界结构化并发 | Foundation；iOS/watchOS/visionOS/macOS |
| `PTLeaseCoordinator` | 资源租约上限 | Foundation；iOS/watchOS/visionOS/macOS |
| `PTSingleFlight` | 相同 Key 请求合并 | Foundation；iOS/watchOS/visionOS/macOS |
| `PTEventDeduplicator` | 事件 TTL/容量去重 | Foundation；iOS/watchOS/visionOS/macOS |
| `PTMotionPolicy` | 动效策略值计算 | Foundation；由各 UI 平台适配环境 |
| `PTStateRestorationCoordinator` | schema + anchor 状态恢复 | Foundation；UI 适配层负责导航 |
| `PTResourcePressureCoordinator` | 内存、磁盘、任务压力 | Foundation；系统通知由适配层转换 |
| `PTBindingCoordinator` | 可复用列表异步绑定 | Foundation；UIKit Cell 只传稳定 ID |
| `PTKeychainService` | typed Security CRUD、同步和 OSStatus | Security target；不进入 PToolsCore |

## Compatibility policy

- 现有 `PTLoadGenerationCoordinator`、`PTPaginationMachine`、`PTMainActorBridge`、`PTMemoryCacheStore`、`PTAdaptiveBarLayoutContext` 等符号保留，不删除、不改公开签名。
- `PTKeyChain` 继续作为旧 CocoaPods/SwiftPM 兼容适配器；新代码优先使用 `PTKeychainService`。
- 新 API 没有把 `Any`、`Progress`、UIKit 对象或第三方模型带入 Core。

