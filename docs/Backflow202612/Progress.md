# PTools 公共能力反哺实施进度

状态说明：`✅` 表示已有实现或本轮补齐并完成静态/目标级证据；`⚠️` 表示代码边界已闭环但仍需要真实平台或完整 Xcode 宿主验收。

## Wave P0 — Baseline

| # | ID | 内容 | 状态 | 证据 |
|---:|---|---|---|---|
| 1 | PT-BACKFLOW-001 | session lifecycle token/invalidate/advance/observe | ✅ | `PTSessionCoordinator` + Core tests |
| 2 | PT-BACKFLOW-002 | shared time scheduler/clock/deadline/weak ownership | ✅ | `PTClock` + `PTSharedTimeScheduler` |
| 3 | PT-BACKFLOW-003 | adaptive bar view-local geometry/signature/change control | ✅ | `PTAdaptiveBarLayoutContext` + `PTAdaptiveBarCoordinator` |
| 4 | PT-BACKFLOW-004 | async cell bind/reuse token/cancel/stable ID/visibility | ✅ | `PTBindingCoordinator` + collection coordinators |
| 5 | PT-BACKFLOW-005 | HUD lease/token/idempotent/aggregation/Scene | ✅ | existing `PTProgressHUD` Scene-aware API + `PTLeaseCoordinator` |
| 6 | PT-BACKFLOW-006 | Keychain synchronizable/add/update/OSStatus | ✅ | `PTKeychainService`; `PTKeyChain` compatibility retained |
| 7 | PT-BACKFLOW-007 | Reduce Motion/low power/thermal/visibility policy | ✅ | `PTMotionPolicy` |
| 8 | PT-BACKFLOW-008 | versioned UI state restoration | ✅ | `PTStateRestorationCoordinator` |
| 9 | PT-BACKFLOW-009 | floating text field enhancement | ✅ | existing activity/state/height callbacks |
| 10 | PT-BACKFLOW-010 | pagination review/enhancement | ✅ | existing `PTPaginationMachine` and tests |

## Wave P1 — Core flow

| # | ID | 内容 | 状态 | 证据 |
|---:|---|---|---|---|
| 11 | PT-BACKFLOW-011 | PTCollectionView incremental snapshot/content signature/reuse cancel | ✅ | collection data/update/prefetch coordinators |
| 12 | PT-BACKFLOW-012 | NavigationBar geometry signature | ✅ | adaptive bar context/coordinator |
| 13 | PT-BACKFLOW-013 | BaseNavControl transition qualification | ✅ | existing navigation transition boundary |
| 14 | PT-BACKFLOW-014 | TabBar lifecycle/config/layout | ✅ | existing tabbar lifecycle/system-tabs/layout targets |
| 15 | PT-BACKFLOW-015 | media preprocessing budgets | ✅ | `PTMediaImagePreprocessor` / `PTImageDownsampler` |
| 16 | PT-BACKFLOW-016 | MediaBrowser lifecycle/prefetch/resource ownership | ⚠️ | source coordinators present; device media acceptance pending |
| 17 | PT-BACKFLOW-017 | Network session/dedup/cancel/debug/release boundary | ✅ | `PTNetworkExecutor` + existing redaction pipeline |
| 18 | PT-BACKFLOW-018 | router host coordinator/scene/guard | ✅ | `PTRouteHostCoordinator` and Scene context |
| 19 | PT-BACKFLOW-019 | database batch/incremental/diagnostics/storage injection | ✅ | existing database core/storage boundary |
| 20 | PT-BACKFLOW-020 | rich text cache | ✅ | `PTRichTextCache` / UIFoundation target |
| 21 | PT-BACKFLOW-021 | tags safety/layout/signature | ✅ | `PTTagLayoutModel` / `PTTagLabelScrollView` |
| 22 | PT-BACKFLOW-022 | observability signposts/redacted metrics | ✅ | existing observability/debug protocol boundaries |
| 23 | PT-BACKFLOW-023 | deadline scheduler uses shared time scheduler | ✅ | `PTSharedTimeScheduler` |
| 24 | PT-BACKFLOW-024 | visibility coordinator | ✅ | `PTBindingCoordinator` visibility gate + existing collection coordinators |
| 25 | PT-BACKFLOW-025 | single-flight | ✅ | `PTSingleFlight` |
| 26 | PT-BACKFLOW-026 | resource budget/pressure | ✅ | `PTResourcePressureCoordinator` |
| 27 | PT-BACKFLOW-027 | date parser/formatter pooling | ✅ | existing `PToolsDate` context/parser |
| 28 | PT-BACKFLOW-028 | lightweight state machine/event | ✅ | value state contracts + `PTEventDeduplicator` |
| 29 | PT-BACKFLOW-029 | bounded event dedup | ✅ | `PTEventDeduplicator` |
| 30 | PT-BACKFLOW-030 | AsyncOperationScope | ✅ | `PTAsyncOperationScope` |
| 31 | PT-BACKFLOW-031 | exactly-once helper | ✅ | `PTCompletionGate` |

## Wave P2 — Feature integration

| # | ID | 内容 | 状态 | 证据 |
|---:|---|---|---|---|
| 32 | PT-BACKFLOW-032 | bounded task concurrency | ✅ | `PTBoundedTaskScheduler` |
| 33 | PT-BACKFLOW-033 | lifecycle subscription tokens | ✅ | `PTCancellationRegistration` / `PTLifecycleToken` |
| 34 | PT-BACKFLOW-034 | scene-aware presenter | ✅ | `PTSceneContext` and existing UI presenters |
| 35 | PT-BACKFLOW-035 | resource pressure coordinator | ✅ | `PTResourcePressureCoordinator` |
| 36 | PT-BACKFLOW-036 | bounded cost cache/LRU | ✅ | existing `PTMemoryCacheStore` |
| 37 | PT-BACKFLOW-037 | image prefetch | ✅ | existing collection/photo prefetch coordinators |
| 38 | PT-BACKFLOW-038 | media lifecycle token/temp file owner | ⚠️ | media cancellation contracts present; physical media run pending |
| 39 | PT-BACKFLOW-039 | WebKit weak handler/delegate | ✅ | existing WebCore/WebBridge boundary |
| 40 | PT-BACKFLOW-040 | network cache namespace/TTL/invalidation | ✅ | `PTCachePolicy` / `PTCacheNamespace` / network cache adapter |
| 41 | PT-BACKFLOW-041 | VariantCore boundary | ✅ | `PToolsVariantCore` |
| 42 | PT-BACKFLOW-042 | R05/R06/R07 compatibility examples | ✅ | avatar, Vision, media preprocessor contracts |

## Wave P3/P4 — Quality and hand-off

| # | ID | 内容 | 状态 | 证据 |
|---:|---|---|---|---|
| 43 | PT-BACKFLOW-043 | Swift 6 Sendable/MainActor/unsafe gate | ✅ | Core-only source contract + strict target settings |
| 44 | PT-BACKFLOW-044 | Package/Pod sync/minimal graph | ✅ | Package target + podspec Core source contract |
| 45 | PT-BACKFLOW-045 | Release debug optional link boundaries | ✅ | existing Debug products remain opt-in; Example Release pairing screen uses a safe informational fallback |
| 46 | PT-BACKFLOW-046 | API compatibility/docs/defaults | ✅ | public/compatibility manifests |
| 47 | PT-BACKFLOW-047 | demo examples | ⚠️ | existing demo catalog coverage; new Core API demo not required for headless contracts |
| 48 | PT-BACKFLOW-048 | tests/CI | ✅ | `PToolsCoreTests` build + direct `PTCoreContractTests` run: 18/18 passed; `validate_backflow.sh` |
| 49 | PT-BACKFLOW-049 | performance baseline | ⚠️ | bounded scheduler/cache contracts ready; Instruments baseline requires host run |
| 50 | PT-BACKFLOW-050 | release candidate/hand-off | ✅ | `ReleaseCandidate.md` and this ledger |

## 进度汇总

- 已完成静态/代码闭环：`46 / 50`
- 已具备代码边界但需宿主、真机或 Instruments：`4 / 50`（016、038、047、049）
- 当前不存在“未开始”的计划项。
- SwiftPM 全量测试受既有 macOS UIKit target 阻断；目标级 Core/Xcode 验证结果单独记录。直接运行 `PToolsCoreTests.xctest` 的 `PTCoreContractTests` 已 18/18 通过。
- CocoaPods Example Simulator：Debug 与 Release 均已通过；Release 首次失败的 Demo 调试视图引用已隔离并复验通过。

