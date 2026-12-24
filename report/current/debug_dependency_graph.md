<!--
Current report metadata.
AUTO-GENERATED FILE.
Repository: crazypoo/PTools
Branch: master
Source revision: 9194bed5b854db037aab1812ce176667c1f73cc5
Source version: 6.0.1
Source inputs digest: 2f67a6c8c47314660e0f589c6dc44f9efabc03879667518f53a9b8ea9378f20a
Generator version: 1
Generator: Scripts/report_current_summaries.rb
Generated at: 2026-12-24T12:27:23Z
-->

# PTools 当前 Debug 依赖图

本报告从当前 SwiftPM manifest 过滤 Debug、Console、Inspector、Instrument 相关节点；它不复用旧 milestone 的静态数字。

## SwiftPM

| Target | Path | Internal dependencies |
| --- | --- | --- |
| `PToolsDebugConsoleCore` | `PooToolsSource/PToolsDebugCore` | — |
| `PToolsDebugConsoleCoreTests` | `Tests/PToolsDebugConsoleCoreTests` | `PToolsDebugConsoleCore` |
| `PToolsDebugConsoleUI` | `PooToolsSource/PToolsDebugConsoleUI` | `PToolsOverlay` |
| `PToolsDebugCore` | `PooToolsSource/PToolsDebugCore` | `PToolsDebugConsoleCore` |
| `PToolsDebugCoreTests` | `Tests/PToolsDebugCoreTests` | `PToolsDebugCore`, `PToolsDebugMetricsCore` |
| `PToolsDebugInspectorCore` | `PooToolsSource/PToolsDebugInspectorCore` | `PToolsStudioProtocolCore` |
| `PToolsDebugInspectorCoreTests` | `Tests/PToolsDebugInspectorCoreTests` | `PToolsDebugInspectorCore`, `PToolsStudioProtocolCore` |
| `PToolsDebugInspectorLegacyUI` | `PooToolsSource/Inspector` | `PToolsCore`, `PToolsOverlay`, `PToolsSymbols`, `PToolsUIFoundation`, `ptools` |
| `PToolsDebugInspectorUI` | `PooToolsSource/PToolsDebugInspectorUI` | — |
| `PToolsDebugInventoryCore` | `PooToolsSource/PToolsDebugInventoryCore` | — |
| `PToolsDebugInventoryCoreTests` | `Tests/PToolsDebugInventoryCoreTests` | `PToolsDebugInventoryCore` |
| `PToolsDebugMetricsCore` | `PooToolsSource/PToolsDebugMetricsCore` | — |
| `PToolsDebugMetricsUI` | `PooToolsSource/PToolsDebugMetricsUI` | — |
| `PToolsDebugNetworkCore` | `PooToolsSource` | — |
| `PToolsDebugNetworkCoreTests` | `Tests/PToolsDebugNetworkCoreTests` | `PToolsDebugNetworkCore` |
| `PToolsDebugStorageCore` | `PooToolsSource/Debug` | `PToolsDebugInventoryCore` |
| `PToolsDebugStorageCoreTests` | `Tests/PToolsDebugStorageCoreTests` | `PToolsDebugStorageCore` |
| `PToolsDebugStudioBridge` | `PooToolsSource/DebugStudioBridge` | `PToolsDebugInspectorCore`, `PToolsDebugInspectorUI`, `PToolsDebugNetworkCore`, `PToolsDebugStorageCore`, `PToolsStudioProtocolCore`, `PToolsUIFoundation`, `PooToolsDEBUG` |
| `PToolsDebugStudioBridgeTests` | `Tests/PToolsDebugStudioBridgeTests` | `PToolsDebugStudioBridge`, `PooToolsDEBUG` |
| `PToolsDebugTests` | `Tests/PToolsDebugTests` | `PToolsDebugConsoleUI`, `PToolsDebugMetricsUI`, `PooToolsDEBUG`, `PooToolsDEBUGTrackingEyes` |
| `PooToolsDEBUG` | `PooToolsSource` | `PToolsBackgroundTasks`, `PToolsConnectivity`, `PToolsDebugConsoleUI`, `PToolsDebugCore`, `PToolsDebugInspectorLegacyUI`, `PToolsDebugInventoryCore`, `PToolsDebugMetricsCore`, `PToolsDebugMetricsUI`, `PToolsDebugNetworkCore`, `PToolsDebugStorageCore`, `PToolsDeepLink`, `PToolsNotifications`, `PToolsOverlay`, `PToolsRouteCore`, `PToolsStorage`, `PToolsSymbols`, `PooToolsNetwork`, `PooToolsPDF`, `PooToolsSearchBar`, `PooToolsShare`, `ptools` |
| `PooToolsDEBUGTrackingEyes` | `PooToolsSource/WhereIsMyEye` | `PTCameraPermission`, `PooToolsDEBUG`, `ptools` |

Debug 运行时是否创建窗口、采样器、sink 或 observer，仍需通过真实宿主回归确认。
