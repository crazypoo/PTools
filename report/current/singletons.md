<!--
Current report metadata.
AUTO-GENERATED FILE.
Repository: crazypoo/PTools
Branch: master
Source revision: de8b0879687cee5db346a64d1dd734302fd3bf60
Source version: 6.0.1
Source inputs digest: 6a1b33ce0eb256c2725a34c725be56fa0c06da8419bbc7a9dd925c7095eb8ba5
Generator version: 1
Generator: Scripts/report_singletons.rb
Generated at: 2026-12-25T07:23:43Z
-->

# PTools 当前单例范围盘点

本报告用于后续 DI 迁移；它不会自动改变现有单例生命周期。

- .shared / .share 调用文本计数：**1503**
- 单例声明计数：**139**

| 位置 | 名称 | 分类 | 声明 | 迁移建议 |
| --- | --- | --- | --- | --- |
| PooToolsSource/ActionsheetAndAlert/PTAlertConfig.swift:15 | shared | D Shared mutable UI or scene state | public static let shared = PTAlertConfig() | 按 Scene 或控制器实例保存；保留兼容入口 |
| PooToolsSource/ActionsheetAndAlert/PTAlertManager.swift:159 | shared | D Shared mutable UI or scene state | public static let shared = PTAlertManager() | 按 Scene 或控制器实例保存；保留兼容入口 |
| PooToolsSource/ApplicationFunction/PTLaunchAdMonitor.swift:102 | share | D Shared mutable UI or scene state | public static let share = PTLaunchAdMonitor() | 按 Scene 或控制器实例保存；保留兼容入口 |
| PooToolsSource/Banner/PTBannerPresenter.swift:413 | shared | C Shared mutable service | public static let shared = PTBannerCenter() | 提供可实例化入口，shared/share 仅作为默认兼容入口 |
| PooToolsSource/Base/PTAppBaseConfig.swift:18 | share | D Shared mutable UI or scene state | public static let share = PTAppBaseConfig() | 按 Scene 或控制器实例保存；保留兼容入口 |
| PooToolsSource/Base/PTAudioCache.swift:47 | shared | B Thread-safe shared cache or resource | public static let shared = PTAudioCacheFileManager() | 保留共享入口，但必须有容量、过期和清理策略 |
| PooToolsSource/Base/PTAudioCache.swift:237 | shared | B Thread-safe shared cache or resource | public static let shared = PTAudioService() | 保留共享入口，但必须有容量、过期和清理策略 |
| PooToolsSource/Base/PTCollectionSkeletonTemplateRegistry.swift:14 | shared | C Shared mutable service | public static let shared = PTCollectionSkeletonTemplateRegistry() | 提供可实例化入口，shared/share 仅作为默认兼容入口 |
| PooToolsSource/Base/PTNavigationBarManager.swift:9 | shared | D Shared mutable UI or scene state | public static let shared = PTNavigationBarManager() | 按 Scene 或控制器实例保存；保留兼容入口 |
| PooToolsSource/Base/PTVideoCoverCache.swift:57 | shared | B Thread-safe shared cache or resource | public static let shared = PTVideoManager() | 保留共享入口，但必须有容量、过期和清理策略 |
| PooToolsSource/Base/PTVideoCoverCache.swift:162 | shared | B Thread-safe shared cache or resource | static let shared = PTVideoFileDownloadCoordinator() | 保留共享入口，但必须有容量、过期和清理策略 |
| PooToolsSource/Base/PTVideoCoverCache.swift:181 | shared | B Thread-safe shared cache or resource | public static let shared = PTVideoFileCache() | 保留共享入口，但必须有容量、过期和清理策略 |
| PooToolsSource/BioID/PTBiologyID.swift:27 | shared | C Shared mutable service | public static let shared = PTBiometricsManager() | 提供可实例化入口，shared/share 仅作为默认兼容入口 |
| PooToolsSource/BluetoothPermission/PTPermissionBluetoothHandler.swift:25 | shared | C Shared mutable service | @MainActor static let shared: PTPermissionBluetoothHandler = .init() | 提供可实例化入口，shared/share 仅作为默认兼容入口 |
| PooToolsSource/C7Collector/C7CameraConfig.swift:23 | share | D Shared mutable UI or scene state | public static let share = C7CameraConfig() | 按 Scene 或控制器实例保存；保留兼容入口 |
| PooToolsSource/C7Collector/PTCameraFilterConfig.swift:44 | share | D Shared mutable UI or scene state | public static let share = PTCameraFilterConfig() | 按 Scene 或控制器实例保存；保留兼容入口 |
| PooToolsSource/C7Collector/PTHarBethFilter.swift:29 | share | C Shared mutable service | public static let share = PTHarBethFilter(name: "", type: .cigaussian) | 提供可实例化入口，shared/share 仅作为默认兼容入口 |
| PooToolsSource/CallMessageMail/PTCallMessageMailFunction.swift:26 | share | C Shared mutable service | public static let share = PTCallMessageMailFunction() | 提供可实例化入口，shared/share 仅作为默认兼容入口 |
| PooToolsSource/CallMessageMail/PTPhoneBlock.swift:24 | shared | C Shared mutable service | public static let shared = PTPhoneBlock() | 提供可实例化入口，shared/share 仅作为默认兼容入口 |
| PooToolsSource/Category/UIScrollView+PTRefreshEX.swift:76 | shared | C Shared mutable service | public static let shared = PTRefreshConfig() | 提供可实例化入口，shared/share 仅作为默认兼容入口 |
| PooToolsSource/CheckDirtyWord/PTCheckFWords.swift:15 | share | C Shared mutable service | @MainActor public static let share = PTCheckFWords() | 提供可实例化入口，shared/share 仅作为默认兼容入口 |
| PooToolsSource/CheckUpdate/PTCheckUpdateFunction.swift:344 | share | C Shared mutable service | @MainActor public static let share = PTCheckUpdateFunction() | 提供可实例化入口，shared/share 仅作为默认兼容入口 |
| PooToolsSource/Contact/PTContact.swift:55 | share | C Shared mutable service | public static let share = PTContact() | 提供可实例化入口，shared/share 仅作为默认兼容入口 |
| PooToolsSource/Core/PTAppUserdefault.swift:45 | shared | C Shared mutable service | public static let shared = PTCoreUserDefaultsWrapper() | 提供可实例化入口，shared/share 仅作为默认兼容入口 |
| PooToolsSource/Core/PTGCDManager.swift:49 | shared | C Shared mutable service | public static let shared = PTGCDManager() | 提供可实例化入口，shared/share 仅作为默认兼容入口 |
| PooToolsSource/Core/PTMediaCache.swift:62 | shared | B Thread-safe shared cache or resource | public static let shared = PTMediaCache() | 保留共享入口，但必须有容量、过期和清理策略 |
| PooToolsSource/Core/PTUtils+SceneConcurrency.swift:255 | shared | A Stateless convenience or immutable utility | public static let shared = PTMemoryWarningCoordinator() | 优先保留；有可变状态时迁移为实例配置 |
| PooToolsSource/Core/PTUtils.swift:298 | share | A Stateless convenience or immutable utility | public static let share = PTUtils() | 优先保留；有可变状态时迁移为实例配置 |
| PooToolsSource/Country/PTCountryCodes.swift:19 | share | C Shared mutable service | @MainActor public static let share = PTCountryCodes() | 提供可实例化入口，shared/share 仅作为默认兼容入口 |
| PooToolsSource/DEBUGLocation/PTDebugLocationKit.swift:17 | shared | C Shared mutable service | static let shared = PTDebugLocationKit() | 提供可实例化入口，shared/share 仅作为默认兼容入口 |
| PooToolsSource/DarkMode/PTDrakModeOption.swift:107 | shared | D Shared mutable UI or scene state | static let shared = PTDarkModeScheduleMonitor() | 按 Scene 或控制器实例保存；保留兼容入口 |
| PooToolsSource/DarkMode/PTThemeProvider.swift:450 | shared | D Shared mutable UI or scene state | public static let shared = LegacyThemeProvider() | 按 Scene 或控制器实例保存；保留兼容入口 |
| PooToolsSource/Debug/PTDebugFunction.swift:103 | shared | C Shared mutable service | public static let shared = PTDebugPreferences() | 提供可实例化入口，shared/share 仅作为默认兼容入口 |
| PooToolsSource/Debug/PTDebugFunction.swift:347 | shared | C Shared mutable service | public static let shared = PTDebugManager() | 提供可实例化入口，shared/share 仅作为默认兼容入口 |
| PooToolsSource/Debug/PTDebugFunction.swift:464 | shared | C Shared mutable service | static let shared = PTDebugPluginManager() | 提供可实例化入口，shared/share 仅作为默认兼容入口 |
| PooToolsSource/Debug/PTDebugFunction.swift:490 | shared | C Shared mutable service | public static let shared = PTDebugWindowCoordinator() | 提供可实例化入口，shared/share 仅作为默认兼容入口 |
| PooToolsSource/Debug/PTDebugHookRegistry.swift:30 | shared | C Shared mutable service | public static let shared = PTDebugHookRegistry() | 提供可实例化入口，shared/share 仅作为默认兼容入口 |
| PooToolsSource/Debug/PTDevFunction.swift:18 | share | C Shared mutable service | public static let share = PTDevFunction() | 提供可实例化入口，shared/share 仅作为默认兼容入口 |
| PooToolsSource/Debug/PTInstruments.swift:777 | shared | C Shared mutable service | static let shared = PTTraceRuntime() | 提供可实例化入口，shared/share 仅作为默认兼容入口 |
| PooToolsSource/Debug/PTInstruments.swift:1123 | shared | C Shared mutable service | public static let shared = PTInstrumentRecorder() | 提供可实例化入口，shared/share 仅作为默认兼容入口 |
| PooToolsSource/Debug/StdoutCapture.swift:17 | shared | C Shared mutable service | private static let shared = StdoutCapture() | 提供可实例化入口，shared/share 仅作为默认兼容入口 |
| PooToolsSource/DebugColor/PTColorPickPlugin.swift:28 | share | D Shared mutable UI or scene state | public static let share = PTColorPickPlugin() | 按 Scene 或控制器实例保存；保留兼容入口 |
| PooToolsSource/DebugColor/PTColorPickPlugin.swift:277 | share | D Shared mutable UI or scene state | static let share = PTColorPickWindow() | 按 Scene 或控制器实例保存；保留兼容入口 |
| PooToolsSource/DebugCrash/PTCrashHandler.swift:139 | shared | C Shared mutable service | @MainActor public static let shared = PTCrashHandler() | 提供可实例化入口，shared/share 仅作为默认兼容入口 |
| PooToolsSource/DebugFile/PTFileBrowser.swift:18 | shared | A Stateless convenience or immutable utility | public static let shared = PTFileBrowser() | 优先保留；有可变状态时迁移为实例配置 |
| PooToolsSource/DebugNetwork/PTCustomHTTPProtocol.swift:252 | shared | C Shared mutable service | public static let shared = PTNetworkSpeedMonitor() | 提供可实例化入口，shared/share 仅作为默认兼容入口 |
| PooToolsSource/DebugNetwork/PTHttpDatasource.swift:17 | shared | C Shared mutable service | static let shared = PTHttpDatasource() | 提供可实例化入口，shared/share 仅作为默认兼容入口 |
| PooToolsSource/DebugNetwork/PTNetworkCaptureStore.swift:8 | shared | C Shared mutable service | public static let shared = PTNetworkCaptureStore() | 提供可实例化入口，shared/share 仅作为默认兼容入口 |
| PooToolsSource/DebugNetwork/PTNetworkCaptureStore.swift:187 | shared | C Shared mutable service | public static let shared = PTNetworkCaptureCenter() | 提供可实例化入口，shared/share 仅作为默认兼容入口 |
| PooToolsSource/DebugNetwork/PTNetworkDebugSupport.swift:86 | shared | C Shared mutable service | public static let shared = PTDebugHookRegistryStore() | 提供可实例化入口，shared/share 仅作为默认兼容入口 |
| PooToolsSource/DebugNetwork/PTNetworkHelper.swift:20 | shared | C Shared mutable service | static let shared = PTNetworkHelper() | 提供可实例化入口，shared/share 仅作为默认兼容入口 |
| PooToolsSource/DebugPerformance/PTDebugPerformanceToolKit.swift:17 | shared | C Shared mutable service | static let shared = PTDebugPerformanceToolKit.init() | 提供可实例化入口，shared/share 仅作为默认兼容入口 |
| PooToolsSource/DebugPerformance/PTFPSTool.swift:17 | shared | C Shared mutable service | public static let shared = PTFPSTool.init() | 提供可实例化入口，shared/share 仅作为默认兼容入口 |
| PooToolsSource/DebugRuler/PTViewRulerPlugin.swift:20 | share | D Shared mutable UI or scene state | public static let share = PTViewRulerPlugin.init() | 按 Scene 或控制器实例保存；保留兼容入口 |
| PooToolsSource/DebugStudioBridge/PTStudioBonjourDiscovery.swift:156 | shared | C Shared mutable service | public static let shared = PTStudioAutoConnectionManager() | 提供可实例化入口，shared/share 仅作为默认兼容入口 |
| PooToolsSource/DebugStudioBridge/PTStudioBridge.swift:51 | shared | C Shared mutable service | public static let shared = PTStudioBridge() | 提供可实例化入口，shared/share 仅作为默认兼容入口 |
| PooToolsSource/DebugStudioBridge/PTStudioDiagnosticAgent.swift:47 | shared | C Shared mutable service | public static let shared = PTStudioDiagnosticAgent() | 提供可实例化入口，shared/share 仅作为默认兼容入口 |
| PooToolsSource/HealthKit/PTHealthKit.swift:23 | share | C Shared mutable service | public static let share = PTHealthKit() | 提供可实例化入口，shared/share 仅作为默认兼容入口 |
| PooToolsSource/ImageEditor/PTImageEditorConfig.swift:36 | share | D Shared mutable UI or scene state | public static let share = PTImageEditorConfig() | 按 Scene 或控制器实例保存；保留兼容入口 |
| PooToolsSource/Inspector/ViewHierarchy.swift:14 | shared | C Shared mutable service | static let shared = ViewHierarchy(application: .shared) | 提供可实例化入口，shared/share 仅作为默认兼容入口 |
| PooToolsSource/Instructions/PTInstructionCoordinator.swift:600 | shared | C Shared mutable service | public static let shared = PTInstructionSessionRegistry() | 提供可实例化入口，shared/share 仅作为默认兼容入口 |
| PooToolsSource/Instructions/PTInstructionCoordinator.swift:639 | shared | C Shared mutable service | public static let shared = PTInstructionCenter() | 提供可实例化入口，shared/share 仅作为默认兼容入口 |
| PooToolsSource/Instructions/PTInstructionPersistence.swift:25 | shared | C Shared mutable service | public static let shared = PTUserDefaultsInstructionStore() | 提供可实例化入口，shared/share 仅作为默认兼容入口 |
| PooToolsSource/Instructions/PTInstructionTargetRegistry.swift:12 | shared | C Shared mutable service | public static let shared = PTInstructionTargetRegistry() | 提供可实例化入口，shared/share 仅作为默认兼容入口 |
| PooToolsSource/KeyChain/PTKeychainService.swift:42 | shared | C Shared mutable service | public static let shared = PTKeychainService() | 提供可实例化入口，shared/share 仅作为默认兼容入口 |
| PooToolsSource/Language/PTLanguage.swift:286 | share | C Shared mutable service | public static let share = PTLanguage() | 提供可实例化入口，shared/share 仅作为默认兼容入口 |
| PooToolsSource/LaunchTimeProfiler/PTLaunchProfiler.swift:25 | shared | D Shared mutable UI or scene state | public static let shared = PTLaunchProfiler() | 按 Scene 或控制器实例保存；保留兼容入口 |
| PooToolsSource/LaunchTimeProfiler/PTLaunchProfiler.swift:200 | shared | D Shared mutable UI or scene state | public static let shared = LaunchVisualizer() | 按 Scene 或控制器实例保存；保留兼容入口 |
| PooToolsSource/LaunchTimeProfiler/PTLaunchProfiler.swift:267 | share | D Shared mutable UI or scene state | static let share = EntryWindow() | 按 Scene 或控制器实例保存；保留兼容入口 |
| PooToolsSource/LivePhoto/PTLivePhoto.swift:93 | shared | C Shared mutable service | public static let shared = PTLivePhoto() | 提供可实例化入口，shared/share 仅作为默认兼容入口 |
| PooToolsSource/Loading/PTHudView.swift:54 | share | D Shared mutable UI or scene state | public static let share = PTHudConfig() | 按 Scene 或控制器实例保存；保留兼容入口 |
| PooToolsSource/LocalConsole/LocalConsole.swift:301 | shared | D Shared mutable UI or scene state | public static let shared = LocalConsole() | 按 Scene 或控制器实例保存；保留兼容入口 |
| PooToolsSource/LocalConsole/ResizeController.swift:20 | shared | D Shared mutable UI or scene state | public static let shared = ResizeController() | 按 Scene 或控制器实例保存；保留兼容入口 |
| PooToolsSource/LocalConsole/SystemReport.swift:15 | shared | D Shared mutable UI or scene state | @MainActor public static let shared = SystemReport() | 按 Scene 或控制器实例保存；保留兼容入口 |
| PooToolsSource/Location/PTGetGPSData.swift:26 | share | C Shared mutable service | public static let share = PTGetGPSData() | 提供可实例化入口，shared/share 仅作为默认兼容入口 |
| PooToolsSource/LocationPermission/PTPermissionLocationAlwaysHandler.swift:75 | shared | C Shared mutable service | static var shared: PTPermissionLocationAlwaysHandler? | 提供可实例化入口，shared/share 仅作为默认兼容入口 |
| PooToolsSource/LocationPermission/PTPermissionLocationWhenInUseHandler.swift:83 | shared | C Shared mutable service | @MainActor static var shared: PTPermissionLocationWhenInUseHandler? | 提供可实例化入口，shared/share 仅作为默认兼容入口 |
| PooToolsSource/Log/PTLogFileManager.swift:15 | shared | C Shared mutable service | public static let shared = PTLogFileManager() | 提供可实例化入口，shared/share 仅作为默认兼容入口 |
| PooToolsSource/MXMetricKitManager/MetricsManager.swift:15 | shared | C Shared mutable service | public static let shared = MetricsManager() | 提供可实例化入口，shared/share 仅作为默认兼容入口 |
| PooToolsSource/MediaViewer/PTMediaBrowserConfig.swift:40 | share | C Shared mutable service | public static let share = PTMediaBrowserConfig() | 提供可实例化入口，shared/share 仅作为默认兼容入口 |
| PooToolsSource/MessageKit/PTChatConfig.swift:77 | share | C Shared mutable service | public static let share = PTChatConfig() | 提供可实例化入口，shared/share 仅作为默认兼容入口 |
| PooToolsSource/MessageKit/PTChatResourceBroker.swift:6 | shared | C Shared mutable service | public static let shared = PTChatResourceBudget(maximumCost: 12) | 提供可实例化入口，shared/share 仅作为默认兼容入口 |
| PooToolsSource/Motion/PTMotion.swift:90 | shared | C Shared mutable service | public static let shared = PTMotion() | 提供可实例化入口，shared/share 仅作为默认兼容入口 |
| PooToolsSource/NFC/PTNFCToolKit.swift:51 | shared | C Shared mutable service | public static let shared = PTNFCToolKit() | 提供可实例化入口，shared/share 仅作为默认兼容入口 |
| PooToolsSource/NetWork/NetworkSupport.swift:23 | shared | C Shared mutable service | public static let shared = NetworkReachability() | 提供可实例化入口，shared/share 仅作为默认兼容入口 |
| PooToolsSource/NetWork/NetworkSupport.swift:62 | shared | C Shared mutable service | public static let shared = PTNetWorkStatus() | 提供可实例化入口，shared/share 仅作为默认兼容入口 |
| PooToolsSource/NetWork/NetworkSupport.swift:259 | shared | B Thread-safe shared cache or resource | static let shared = NetworkCache() | 保留共享入口，但必须有容量、过期和清理策略 |
| PooToolsSource/NetWork/NetworkTypes.swift:414 | shared | C Shared mutable service | public static let shared = RequestDeduplicator() | 提供可实例化入口，shared/share 仅作为默认兼容入口 |
| PooToolsSource/NetWork/PTNetworkArchitecture.swift:217 | shared | C Shared mutable service | public static let shared = PTNetworkExecutor(network: .share) | 提供可实例化入口，shared/share 仅作为默认兼容入口 |
| PooToolsSource/NetworkSpeedTest/PTNetworkSpeedTestFunction.swift:83 | shared | C Shared mutable service | public static let shared = PTNetworkSpeedTester() | 提供可实例化入口，shared/share 仅作为默认兼容入口 |
| PooToolsSource/NetworkSpeedTest/PTNetworkSpeedTestFunction.swift:235 | shared | C Shared mutable service | public static let shared = PTNetworkSpeedTestFunction() | 提供可实例化入口，shared/share 仅作为默认兼容入口 |
| PooToolsSource/OSSKit/OSSSpeech.swift:209 | shared | C Shared mutable service | public static let shared = OSSSpeech() | 提供可实例化入口，shared/share 仅作为默认兼容入口 |
| PooToolsSource/Overlay/PTOverlayCore.swift:205 | shared | C Shared mutable service | public static let shared = PTOverlayDiagnostics() | 提供可实例化入口，shared/share 仅作为默认兼容入口 |
| PooToolsSource/Overlay/PTOverlayCore.swift:246 | shared | C Shared mutable service | public static let shared = PTOverlayRegistryStore() | 提供可实例化入口，shared/share 仅作为默认兼容入口 |
| PooToolsSource/Overlay/PTOverlayGeometry.swift:37 | shared | C Shared mutable service | public static let shared = PTAnchorRegistry() | 提供可实例化入口，shared/share 仅作为默认兼容入口 |
| PooToolsSource/PToolsAccessibility/PTAccessibility.swift:97 | shared | C Shared mutable service | public static let shared = PTAccessibilityFocusCoordinator() | 提供可实例化入口，shared/share 仅作为默认兼容入口 |
| PooToolsSource/PToolsAppIntents/PTAppIntents.swift:38 | shared | C Shared mutable service | public static let shared = PTAppIntentRouteBridge() | 提供可实例化入口，shared/share 仅作为默认兼容入口 |
| PooToolsSource/PToolsAudio/PTAudio.swift:84 | shared | C Shared mutable service | public static let shared = PTAudioSessionCoordinator() | 提供可实例化入口，shared/share 仅作为默认兼容入口 |
| PooToolsSource/PToolsAudio/PTAudio.swift:200 | shared | C Shared mutable service | public static let shared = PTAudioSessionCoordinator() | 提供可实例化入口，shared/share 仅作为默认兼容入口 |
| PooToolsSource/PToolsBackgroundTasks/PTBackgroundTasks.swift:102 | shared | C Shared mutable service | public static let shared = PTBackgroundTasks() | 提供可实例化入口，shared/share 仅作为默认兼容入口 |
| PooToolsSource/PToolsBluetooth/PTBluetooth.swift:804 | shared | C Shared mutable service | public static let shared = PTBluetoothCentral() | 提供可实例化入口，shared/share 仅作为默认兼容入口 |
| PooToolsSource/PToolsConnectivity/PTConnectivity.swift:102 | shared | C Shared mutable service | public static let shared = PTConnectivityMonitor() | 提供可实例化入口，shared/share 仅作为默认兼容入口 |
| PooToolsSource/PToolsCore/PTFeedbackCenter.swift:26 | shared | C Shared mutable service | public static let shared = PTFeedbackCenter() | 提供可实例化入口，shared/share 仅作为默认兼容入口 |
| PooToolsSource/PToolsDebugConsoleUI/PTConsoleWindow.swift:15 | shared | C Shared mutable service | public static let shared = PTConsoleWindow() | 提供可实例化入口，shared/share 仅作为默认兼容入口 |
| PooToolsSource/PToolsDebugCore/PTDebugEvents.swift:31 | shared | C Shared mutable service | public static let shared = PTDebugEventCenter() | 提供可实例化入口，shared/share 仅作为默认兼容入口 |
| PooToolsSource/PToolsDocuments/PTDocuments.swift:166 | shared | C Shared mutable service | public static let shared = PTDocumentPickerCoordinator() | 提供可实例化入口，shared/share 仅作为默认兼容入口 |
| PooToolsSource/PToolsFeedback/PTFeedback.swift:76 | shared | C Shared mutable service | public static let shared = PTHapticEngine() | 提供可实例化入口，shared/share 仅作为默认兼容入口 |
| PooToolsSource/PToolsNotifications/PTNotifications.swift:240 | shared | C Shared mutable service | public static let shared = PTNotificationCenter() | 提供可实例化入口，shared/share 仅作为默认兼容入口 |
| PooToolsSource/PToolsSecurityCore/PTSecurityKeychainQuery.swift:45 | shared | C Shared mutable service | public static let shared = PTSecurityKeychainEngine() | 提供可实例化入口，shared/share 仅作为默认兼容入口 |
| PooToolsSource/PToolsSimulation/PTSimulation.swift:23 | shared | C Shared mutable service | public static let shared = PTSimulationRuntime(environment: .init()) | 提供可实例化入口，shared/share 仅作为默认兼容入口 |
| PooToolsSource/PToolsTheme/PTTheme.swift:283 | shared | C Shared mutable service | public static let shared = PTThemeRegistry() | 提供可实例化入口，shared/share 仅作为默认兼容入口 |
| PooToolsSource/PToolsTransferCore/PTTransferFileDownloadService.swift:33 | shared | C Shared mutable service | public static let shared = PTTransferFileDownloadService() | 提供可实例化入口，shared/share 仅作为默认兼容入口 |
| PooToolsSource/PToolsUIFoundation/PTRichTextCache.swift:151 | shared | B Thread-safe shared cache or resource | public static let shared = PTRichTextCache() | 保留共享入口，但必须有容量、过期和清理策略 |
| PooToolsSource/PToolsUIFoundation/PTRichTextCache.swift:286 | shared | B Thread-safe shared cache or resource | public static let shared = PTRichTextMeasurementCache() | 保留共享入口，但必须有容量、过期和清理策略 |
| PooToolsSource/PToolsWidgetCore/PTWidgetCore.swift:94 | shared | C Shared mutable service | public static let shared = PTWidgetReloadCoordinator() | 提供可实例化入口，shared/share 仅作为默认兼容入口 |
| PooToolsSource/PermissionCore/PTPermissionViewController.swift:18 | share | C Shared mutable service | public static let share = PTPermissionStatic() | 提供可实例化入口，shared/share 仅作为默认兼容入口 |
| PooToolsSource/PhotoPicker/PTMediaLibConfig.swift:268 | share | D Shared mutable UI or scene state | public static let share = PTMediaLibConfig() | 按 Scene 或控制器实例保存；保留兼容入口 |
| PooToolsSource/PhotoPicker/PTMediaLibConfig.swift:434 | share | D Shared mutable UI or scene state | public static let share = PTMediaLibUIConfig() | 按 Scene 或控制器实例保存；保留兼容入口 |
| PooToolsSource/Picker/PTBasePickerView.swift:187 | shared | D Shared mutable UI or scene state | public static var shared = PTPickerStyle() | 按 Scene 或控制器实例保存；保留兼容入口 |
| PooToolsSource/Ping/PTPingActivityIndicator.swift:17 | shared | C Shared mutable service | static let shared = PTPingActivityIndicator() | 提供可实例化入口，shared/share 仅作为默认兼容入口 |
| PooToolsSource/Popover/PTPopover.swift:205 | shared | C Shared mutable service | public static let shared = PTPopoverCenter() | 提供可实例化入口，shared/share 仅作为默认兼容入口 |
| PooToolsSource/Protocol/PTProtocol.swift:96 | shared | A Stateless convenience or immutable utility | public static let shared = PTAdapterConfig() | 优先保留；有可变状态时迁移为实例配置 |
| PooToolsSource/Protocol/PTProtocol.swift:122 | share | A Stateless convenience or immutable utility | public static let share = PTNumberValueAdapter() | 优先保留；有可变状态时迁移为实例配置 |
| PooToolsSource/Rotation/PTRotationManager.swift:34 | shared | D Shared mutable UI or scene state | public static let shared = PTRotationManager() | 按 Scene 或控制器实例保存；保留兼容入口 |
| PooToolsSource/Router/PTRouteHostCoordinator.swift:13 | shared | C Shared mutable service | public static let shared = PTRouteHostCoordinator() | 提供可实例化入口，shared/share 仅作为默认兼容入口 |
| PooToolsSource/Router/PTRouteRouter.swift:28 | shared | C Shared mutable service | public static let shared = PooToolsRouter() | 提供可实例化入口，shared/share 仅作为默认兼容入口 |
| PooToolsSource/Router/PTRouterDynamicParamsMapping.swift:23 | shared | C Shared mutable service | static let shared: PTRouterDynamicParamsMapping = { | 提供可实例化入口，shared/share 仅作为默认兼容入口 |
| PooToolsSource/Router/PTRouterServiceManager.swift:32 | shared | C Shared mutable service | public static let shared = PTRouterServiceManager() | 提供可实例化入口，shared/share 仅作为默认兼容入口 |
| PooToolsSource/Router/PTRouterServiceManager.swift:178 | shared | C Shared mutable service | public static let shared = PTServiceActionMapper() | 提供可实例化入口，shared/share 仅作为默认兼容入口 |
| PooToolsSource/ScrollBanner/PTBannerMediaManager.swift:19 | shared | C Shared mutable service | static let shared = PTBannerVideoManager() | 提供可实例化入口，shared/share 仅作为默认兼容入口 |
| PooToolsSource/ScrollBanner/PTBannerMediaManager.swift:55 | shared | C Shared mutable service | public static let shared = PTBannerPlayerManager() | 提供可实例化入口，shared/share 仅作为默认兼容入口 |
| PooToolsSource/ScrollBanner/PTBannerView.swift:41 | shared | D Shared mutable UI or scene state | public static let shared = PTBannerScheduler() | 按 Scene 或控制器实例保存；保留兼容入口 |
| PooToolsSource/Speech/PTSpeech.swift:25 | share | C Shared mutable service | public static let share = PTSpeech() | 提供可实例化入口，shared/share 仅作为默认兼容入口 |
| PooToolsSource/StatusBar/StatusBarManager.swift:35 | shared | D Shared mutable UI or scene state | public static let shared = StatusBarManager() | 按 Scene 或控制器实例保存；保留兼容入口 |
| PooToolsSource/VideoEditor/PTVideoEditorConfig.swift:19 | share | C Shared mutable service | public static let share = PTVideoEditorConfig() | 提供可实例化入口，shared/share 仅作为默认兼容入口 |
| PooToolsSource/Vision/PTVision.swift:124 | share | C Shared mutable service | public static var share: PTVision { | 提供可实例化入口，shared/share 仅作为默认兼容入口 |
| PooToolsSource/WhereIsMyEye/PTFaceEye.swift:22 | share | C Shared mutable service | public static let share = PTFaceEye() | 提供可实例化入口，shared/share 仅作为默认兼容入口 |
| PooToolsSource/iCloud/PTiCloudFileManager.swift:16 | shared | C Shared mutable service | public static let shared = PTiCloudFileManager() | 提供可实例化入口，shared/share 仅作为默认兼容入口 |
| PooToolsSource/iOS17Tips/PTTip.swift:117 | shared | C Shared mutable service | public static let shared = PTTip() | 提供可实例化入口，shared/share 仅作为默认兼容入口 |
