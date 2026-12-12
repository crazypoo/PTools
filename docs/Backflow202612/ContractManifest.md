# PTools 公共能力反哺契约清单

计划：`PT-BACKFLOW-2026.12`（阶段 4）  
基线：`5.69.0` / `5dca2f58c`  
范围：PTools `PooTools.podspec` 默认 Core 及其可选、跨平台能力。

## 约束

- Core 只承载 Foundation、值类型、并发、缓存、时间和安全边界；UIKit、AVFoundation、Vision、Security 的平台对象只能由适配层承载。
- 不引入 YD1688 的业务模型、订单、Token、接口参数或业务单例。
- 不修改第三方源码和依赖版本；不新增 XCTest target。
- Swift 6 strict concurrency：跨 actor 只传不可变 `Sendable` 值；不得新增业务级 `@unchecked Sendable`、`nonisolated(unsafe)`、`as!`、`try!`。
- iOS 17+ 为主目标，同时保持 watchOS、visionOS、macOS 的 Foundation-only 目标边界；UIKit 能力由平台条件编译隔离。

## C01–C10

| 契约 | 唯一入口 | 交付证据 |
|---|---|---|
| C01 会话 | `PTSessionCoordinator` / `PTAsyncOperationScope` | `PToolsCore` + Core contract tests |
| C02 时间 | `PTClock` / `PTSharedTimeScheduler` | 可注入时钟、取消注册、重复任务 |
| C03 几何与可见性 | `PTAdaptiveBarLayoutContext` / `PTAdaptiveBarCoordinator` / `PTBindingCoordinator` | UIKit local geometry、稳定 ID、reuse cancel |
| C04 HUD | `PTProgressHUD` / `PTHudView` 的现有 Scene-aware 入口 | 现有多 Scene UI 入口，Core 不持有 UIWindow |
| C05 分页 | `PTPaginationMachine` / `PTSearchPaginationAdapter` | 过期回包、失败重试、取消测试 |
| C06 输入与凭证 | `PTFloatingPlaseholderTextField` / `PTKeychainService` | 输入状态、动态高度、OSStatus、同步 Keychain |
| C07 媒体与预算 | `PTMediaImagePreprocessor` / `PTImageDownsampler` / `PTResourcePressureCoordinator` | 字节预算、压力决策、取消路径 |
| C08 恢复与路由 | `PTStateRestorationCoordinator` / `PTSceneContext` / `PTRouteHostCoordinator` | schema、anchor、Scene host 适配 |
| C09 网络与存储 | `PTNetworkExecutor` / `RequestDeduplicator` / `PTMemoryCacheStore` | typed request、single-flight、TTL/namespace |
| C10 渲染与观测 | `PTMotionPolicy` / `PTEventDeduplicator` / 现有 observability | Reduce Motion、事件去重、脱敏指标 |

## Core 新增契约

- `PTSessionScope.swift`：会话 token、推进、观察和失效。
- `PTTimeScheduler.swift`：可注入时钟、deadline 和重复调度。
- `PTAsyncUtilities.swift`：异步作用域、exactly-once gate、有界任务和租约。
- `PTSingleFlight.swift`：按 Key 合并并发任务，最后一个等待者取消底层任务。
- `PTEventDeduplicator.swift`：容量和 TTL 有界去重。
- `PTMotionPolicy.swift`：动效、低电量、温度和可见性策略。
- `PTStateRestoration.swift`：版本化、anchor-aware 的值快照。
- `PTResourceBudget.swift`：资源压力快照、预算和观察。
- `PTBindingCoordinator.swift`：列表 Cell 稳定 ID、generation、visible 和 task cancel。

