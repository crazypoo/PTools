<!--
AUTO-GENERATED FILE.
DO NOT EDIT MANUALLY.

Generator: Scripts/generate_dependency_matrix.rb
Source revision: 0d5ce4e08f4aded18204974372897353a710fa3f
Generated at: 2026-12-23T04:26:22Z
Version source: 6.0.0-dev
-->

# SwiftPM Direct Dependency Matrix

This matrix records direct dependencies from the current SwiftPM target graph only. Transitive dependencies remain owned by the resolved package graph.

| Target | Direct internal dependencies | Direct third-party dependencies | Can remove | 6.0 decision |
| --- | --- | --- | --- | --- |
| `PTAcknowledgementsGenerator` | `PToolsAcknowledgementsCore` | — | No direct third-party dependency | Keep; review direct drift |
| `PTBluetoothPermission` | `PToolsPermissionCore` | — | No direct third-party dependency | Keep; review direct drift |
| `PTCalendarPermission` | `PToolsPermissionCore` | — | No direct third-party dependency | Keep; review direct drift |
| `PTCameraPermission` | `PToolsPermissionCore` | — | No direct third-party dependency | Keep; review direct drift |
| `PTContactsPermission` | `PToolsPermissionCore` | — | No direct third-party dependency | Keep; review direct drift |
| `PTFaceIDPermission` | `PToolsPermissionCore` | — | No direct third-party dependency | Keep; review direct drift |
| `PTHealthPermission` | `PToolsPermissionCore` | — | No direct third-party dependency | Keep; review direct drift |
| `PTLocationPermission` | `PToolsPermissionCore` | — | No direct third-party dependency | Keep; review direct drift |
| `PTMediaPermission` | `PToolsPermissionCore` | — | No direct third-party dependency | Keep; review direct drift |
| `PTMicPermission` | `PToolsPermissionCore` | — | No direct third-party dependency | Keep; review direct drift |
| `PTModelBenchmark` | `PToolsModel` | — | No direct third-party dependency | Keep; review direct drift |
| `PTModelLegacyKakaJSONFixture` | `PToolsModelLegacyKakaJSON` | `KakaJSON` | Review before removal | Keep behind the declared SwiftPM boundary |
| `PTModelLegacySmartCodableFixture` | `PToolsModelLegacySmartCodable` | `SmartCodable` | Review before removal | Keep behind the declared SwiftPM boundary |
| `PTModelMixedLegacyFixture` | `PToolsModelLegacyKakaJSON`, `PToolsModelLegacySmartCodable` | — | No direct third-party dependency | Keep; review direct drift |
| `PTModelOnlyFixture` | `PToolsModel` | — | No direct third-party dependency | Keep; review direct drift |
| `PTMotionPermission` | `PToolsPermissionCore` | — | No direct third-party dependency | Keep; review direct drift |
| `PTNotificationPermission` | `PToolsPermissionCore` | — | No direct third-party dependency | Keep; review direct drift |
| `PTRemindersPermission` | `PToolsPermissionCore` | — | No direct third-party dependency | Keep; review direct drift |
| `PTSiriPermission` | `PToolsPermissionCore` | — | No direct third-party dependency | Keep; review direct drift |
| `PTSpeechPermission` | `PToolsPermissionCore` | — | No direct third-party dependency | Keep; review direct drift |
| `PTTrackingPermission` | `PToolsPermissionCore` | — | No direct third-party dependency | Keep; review direct drift |
| `PToolsAccessibility` | `PToolsUIFoundation` | — | No direct third-party dependency | Keep; review direct drift |
| `PToolsAcknowledgements` | `PToolsAcknowledgementsCore` | `SnapKit` | Review before removal | Keep behind the declared SwiftPM boundary |
| `PToolsAcknowledgementsCore` | — | — | No direct third-party dependency | Keep; review direct drift |
| `PToolsActivities` | — | — | No direct third-party dependency | Keep; review direct drift |
| `PToolsAppIntegrity` | — | — | No direct third-party dependency | Keep; review direct drift |
| `PToolsAppIntents` | `PToolsRouteCore` | — | No direct third-party dependency | Keep; review direct drift |
| `PToolsApplicationLinks` | — | — | No direct third-party dependency | Keep; review direct drift |
| `PToolsAudio` | `PTMicPermission` | — | No direct third-party dependency | Keep; review direct drift |
| `PToolsAuth` | `PToolsAuthCore`, `PToolsStorage`, `PToolsStorageCore` | — | No direct third-party dependency | Keep; review direct drift |
| `PToolsAuthCore` | — | — | No direct third-party dependency | Keep; review direct drift |
| `PToolsBackgroundTasks` | — | — | No direct third-party dependency | Keep; review direct drift |
| `PToolsBluetooth` | — | — | No direct third-party dependency | Keep; review direct drift |
| `PToolsConfiguration` | `PToolsStorage`, `PToolsStorageCore` | — | No direct third-party dependency | Keep; review direct drift |
| `PToolsConnectivity` | — | — | No direct third-party dependency | Keep; review direct drift |
| `PToolsConstraintLayout` | — | — | No direct third-party dependency | Keep; review direct drift |
| `PToolsContentState` | `PToolsAccessibility`, `PToolsConnectivity`, `PToolsTheme`, `ptools` | `SnapKit` | Review before removal | Keep behind the declared SwiftPM boundary |
| `PToolsCore` | — | — | No direct third-party dependency | Keep; review direct drift |
| `PToolsDatabase` | `PToolsDatabaseCore` | — | No direct third-party dependency | Keep; review direct drift |
| `PToolsDatabaseCore` | — | — | No direct third-party dependency | Keep; review direct drift |
| `PToolsDate` | — | — | No direct third-party dependency | Keep; review direct drift |
| `PToolsDebugConsoleCore` | — | — | No direct third-party dependency | Keep; review direct drift |
| `PToolsDebugConsoleUI` | `PToolsOverlay` | `SnapKit` | Review before removal | Keep behind the declared SwiftPM boundary |
| `PToolsDebugCore` | `PToolsDebugConsoleCore` | — | No direct third-party dependency | Keep; review direct drift |
| `PToolsDebugInspectorCore` | `PToolsStudioProtocolCore` | — | No direct third-party dependency | Keep; review direct drift |
| `PToolsDebugInspectorLegacyUI` | `PToolsCore`, `PToolsOverlay`, `PToolsSymbols`, `PToolsUIFoundation`, `ptools` | `SnapKit` | Review before removal | Keep behind the declared SwiftPM boundary |
| `PToolsDebugInspectorUI` | — | — | No direct third-party dependency | Keep; review direct drift |
| `PToolsDebugInventoryCore` | — | — | No direct third-party dependency | Keep; review direct drift |
| `PToolsDebugMetricsCore` | — | — | No direct third-party dependency | Keep; review direct drift |
| `PToolsDebugMetricsUI` | — | — | No direct third-party dependency | Keep; review direct drift |
| `PToolsDebugNetworkCore` | — | — | No direct third-party dependency | Keep; review direct drift |
| `PToolsDebugStorageCore` | `PToolsDebugInventoryCore` | — | No direct third-party dependency | Keep; review direct drift |
| `PToolsDebugStudioBridge` | `PToolsDebugInspectorCore`, `PToolsDebugInspectorUI`, `PToolsDebugNetworkCore`, `PToolsDebugStorageCore`, `PToolsStudioProtocolCore`, `PooToolsDEBUG` | — | No direct third-party dependency | Keep; review direct drift |
| `PToolsDeepLink` | `PToolsRouteCore` | — | No direct third-party dependency | Keep; review direct drift |
| `PToolsDevice` | — | — | No direct third-party dependency | Keep; review direct drift |
| `PToolsDocuments` | `PooToolsPDF` | `SnapKit` | Review before removal | Keep behind the declared SwiftPM boundary |
| `PToolsFeedback` | `PToolsCore` | — | No direct third-party dependency | Keep; review direct drift |
| `PToolsFontCatalogCore` | — | — | No direct third-party dependency | Keep; review direct drift |
| `PToolsForm` | `PToolsAccessibility`, `PToolsContentState`, `PToolsCore`, `PToolsTheme`, `PooToolsCheckBox`, `PooToolsInput`, `PooToolsPicker`, `PooToolsSlider`, `PooToolsStepper`, `ptools` | `SnapKit` | Review before removal | Keep behind the declared SwiftPM boundary |
| `PToolsHTTPFilePortal` | `PToolsHTTPServer` | — | No direct third-party dependency | Keep; review direct drift |
| `PToolsHTTPServer` | — | — | No direct third-party dependency | Keep; review direct drift |
| `PToolsLogging` | — | — | No direct third-party dependency | Keep; review direct drift |
| `PToolsMap` | `PToolsMapCore` | — | No direct third-party dependency | Keep; review direct drift |
| `PToolsMapCore` | — | — | No direct third-party dependency | Keep; review direct drift |
| `PToolsModel` | `PToolsModelCore`, `PToolsModelMacroPlugin` | — | No direct third-party dependency | Keep; review direct drift |
| `PToolsModelCombine` | — | — | No direct third-party dependency | Keep; review direct drift |
| `PToolsModelCore` | — | — | No direct third-party dependency | Keep; review direct drift |
| `PToolsModelLegacyKakaJSON` | — | `KakaJSON` | Review before removal | Keep behind the declared SwiftPM boundary |
| `PToolsModelLegacySmartCodable` | — | `SmartCodable` | Review before removal | Keep behind the declared SwiftPM boundary |
| `PToolsModelMacroPlugin` | — | `SwiftCompilerPlugin`, `SwiftSyntax`, `SwiftSyntaxBuilder`, `SwiftSyntaxMacros` | Review before removal | Keep behind the declared SwiftPM boundary |
| `PToolsModelUIKit` | `PToolsModelCore` | — | No direct third-party dependency | Keep; review direct drift |
| `PToolsNetworkModelCore` | `PToolsCore`, `PToolsModelCore`, `PToolsModelLegacyKakaJSON`, `PToolsModelLegacySmartCodable` | — | No direct third-party dependency | Keep; review direct drift |
| `PToolsNotifications` | `PTNotificationPermission`, `PToolsRouteCore` | — | No direct third-party dependency | Keep; review direct drift |
| `PToolsObservability` | `PToolsLogging`, `PToolsObservabilityCore` | — | No direct third-party dependency | Keep; review direct drift |
| `PToolsObservabilityCore` | `PToolsCore` | — | No direct third-party dependency | Keep; review direct drift |
| `PToolsOverlay` | `PToolsCore`, `PToolsLogging`, `PToolsUIFoundation` | — | No direct third-party dependency | Keep; review direct drift |
| `PToolsPermissionCore` | — | — | No direct third-party dependency | Keep; review direct drift |
| `PToolsPermissionUI` | `PToolsPermissionCore`, `PToolsUIFoundation` | — | No direct third-party dependency | Keep; review direct drift |
| `PToolsRealtime` | `PToolsRealtimeCore`, `PooToolsSocketKit` | — | No direct third-party dependency | Keep; review direct drift |
| `PToolsRealtimeCore` | — | — | No direct third-party dependency | Keep; review direct drift |
| `PToolsRouteCore` | — | — | No direct third-party dependency | Keep; review direct drift |
| `PToolsSimulation` | `PToolsBluetooth`, `PToolsConnectivity`, `PToolsCore`, `PToolsDevice`, `PToolsSimulationCore` | — | No direct third-party dependency | Keep; review direct drift |
| `PToolsSimulationCore` | — | — | No direct third-party dependency | Keep; review direct drift |
| `PToolsStorage` | `PToolsStorageCore`, `PooToolsKeyChain` | — | No direct third-party dependency | Keep; review direct drift |
| `PToolsStorageCore` | — | — | No direct third-party dependency | Keep; review direct drift |
| `PToolsStoreKit` | — | — | No direct third-party dependency | Keep; review direct drift |
| `PToolsStudioProtocolCore` | — | — | No direct third-party dependency | Keep; review direct drift |
| `PToolsSymbols` | — | — | No direct third-party dependency | Keep; review direct drift |
| `PToolsSync` | `PToolsConnectivity`, `PToolsDatabase`, `PToolsDatabaseCore`, `PToolsSyncCore` | — | No direct third-party dependency | Keep; review direct drift |
| `PToolsSyncCore` | — | — | No direct third-party dependency | Keep; review direct drift |
| `PToolsTheme` | `PToolsUIFoundation` | — | No direct third-party dependency | Keep; review direct drift |
| `PToolsTransfer` | `PToolsTransferCore` | — | No direct third-party dependency | Keep; review direct drift |
| `PToolsTransferCore` | — | — | No direct third-party dependency | Keep; review direct drift |
| `PToolsUIFoundation` | `PToolsCore` | `SnapKit` | Review before removal | Keep behind the declared SwiftPM boundary |
| `PToolsVariantCore` | — | — | No direct third-party dependency | Keep; review direct drift |
| `PToolsWeb` | `PToolsWebBridge` | `SnapKit` | Review before removal | Keep behind the declared SwiftPM boundary |
| `PToolsWebBridge` | `PToolsWebCore` | — | No direct third-party dependency | Keep; review direct drift |
| `PToolsWebCore` | — | — | No direct third-party dependency | Keep; review direct drift |
| `PToolsWidgetCore` | `PToolsDeepLink`, `PToolsRouteCore`, `PToolsStorage`, `PToolsStorageCore` | — | No direct third-party dependency | Keep; review direct drift |
| `PooToolsBankCard` | `ptools` | — | No direct third-party dependency | Keep; review direct drift |
| `PooToolsBanner` | `PToolsCore`, `PToolsLogging`, `PToolsOverlay`, `PToolsSymbols` | `SnapKit` | Review before removal | Keep behind the declared SwiftPM boundary |
| `PooToolsBioID` | `PTFaceIDPermission`, `PooToolsKeyChain`, `ptools` | — | No direct third-party dependency | Keep; review direct drift |
| `PooToolsCalendar` | `PTCalendarPermission`, `PTRemindersPermission`, `ptools` | — | No direct third-party dependency | Keep; review direct drift |
| `PooToolsCheckBox` | — | — | No direct third-party dependency | Keep; review direct drift |
| `PooToolsCheckDirtyWord` | — | — | No direct third-party dependency | Keep; review direct drift |
| `PooToolsCheckUpdate` | `PooToolsHud`, `PooToolsLoading`, `PooToolsNetwork`, `ptools` | `SwiftJWT` | Review before removal | Keep behind the declared SwiftPM boundary |
| `PooToolsChinesePinyin` | `ptools` | — | No direct third-party dependency | Keep; review direct drift |
| `PooToolsCircle` | `ptools` | — | No direct third-party dependency | Keep; review direct drift |
| `PooToolsCodeView` | `ptools` | — | No direct third-party dependency | Keep; review direct drift |
| `PooToolsContact` | `PTContactsPermission`, `ptools` | — | No direct third-party dependency | Keep; review direct drift |
| `PooToolsCountry` | `ptools` | — | No direct third-party dependency | Keep; review direct drift |
| `PooToolsCustomerLabel` | `ptools` | `SnapKit` | Review before removal | Keep behind the declared SwiftPM boundary |
| `PooToolsDEBUG` | `PToolsBackgroundTasks`, `PToolsConnectivity`, `PToolsDebugConsoleUI`, `PToolsDebugCore`, `PToolsDebugInspectorLegacyUI`, `PToolsDebugInventoryCore`, `PToolsDebugMetricsCore`, `PToolsDebugMetricsUI`, `PToolsDebugNetworkCore`, `PToolsDebugStorageCore`, `PToolsDeepLink`, `PToolsNotifications`, `PToolsOverlay`, `PToolsRouteCore`, `PToolsStorage`, `PToolsSymbols`, `PooToolsNetwork`, `PooToolsPDF`, `PooToolsSearchBar`, `PooToolsShare`, `ptools` | `SnapKit` | Review before removal | Keep behind the declared SwiftPM boundary |
| `PooToolsDEBUGTrackingEyes` | `PTCameraPermission`, `PooToolsDEBUG`, `ptools` | — | No direct third-party dependency | Keep; review direct drift |
| `PooToolsSecurity` | — | CryptoKit / Security.framework | Canonical 6.0 security product | Use `PTSecurity`; CryptoSwift is Demo-only SwiftPM |
| `PooToolsFilterCamera` | `PTCameraPermission`, `PToolsSymbols`, `PooToolsHarbethKit`, `PooToolsImageEditor`, `PooToolsMediaViewer`, `ptools` | `SnapKit` | Review before removal | Keep behind the declared SwiftPM boundary |
| `PooToolsGuide` | `PooToolsPageControl`, `ptools` | `SnapKit` | Review before removal | Keep behind the declared SwiftPM boundary |
| `PooToolsHandSign` | `ptools` | `SnapKit` | Review before removal | Keep behind the declared SwiftPM boundary |
| `PooToolsHarbethKit` | `PTCameraPermission`, `PToolsSymbols`, `PooToolsHud`, `PooToolsLoading`, `PooToolsMediaViewer`, `ptools` | `Harbeth`, `SnapKit` | Review before removal | Keep behind the declared SwiftPM boundary |
| `PooToolsHeartRate` | `PTCameraPermission`, `ptools` | `Lottie`, `SnapKit` | Review before removal | Keep behind the declared SwiftPM boundary |
| `PooToolsHud` | `PooToolsProgressBar`, `ptools` | `SnapKit` | Review before removal | Keep behind the declared SwiftPM boundary |
| `PooToolsImageEditor` | `PToolsCore`, `PToolsSymbols`, `PooToolsHarbethKit`, `PooToolsMediaCore`, `PooToolsPhotoPicker`, `ptools` | `Harbeth`, `SnapKit` | Review before removal | Keep behind the declared SwiftPM boundary |
| `PooToolsImagePicker` | `PTCameraPermission`, `ptools` | `SnapKit` | Review before removal | Keep behind the declared SwiftPM boundary |
| `PooToolsInput` | `PToolsCore`, `PToolsUIFoundation`, `ptools` | `PhoneNumberKit`, `SnapKit` | Review before removal | Keep behind the declared SwiftPM boundary |
| `PooToolsInstructions` | `PToolsOverlay` | `SnapKit` | Review before removal | Keep behind the declared SwiftPM boundary |
| `PooToolsKeyChain` | `ptools` | — | No direct third-party dependency | Keep; review direct drift |
| `PooToolsKeyboard` | `ptools` | `SnapKit` | Review before removal | Keep behind the declared SwiftPM boundary |
| `PooToolsLaunchTimeProfiler` | `ptools` | `SnapKit` | Review before removal | Keep behind the declared SwiftPM boundary |
| `PooToolsLayout` | `ptools` | — | No direct third-party dependency | Keep; review direct drift |
| `PooToolsLivePhoto` | `ptools` | — | No direct third-party dependency | Keep; review direct drift |
| `PooToolsLoading` | `ptools` | `SnapKit` | Review before removal | Keep behind the declared SwiftPM boundary |
| `PooToolsLocation` | `PTLocationPermission`, `PToolsStorage`, `PToolsStorageCore`, `ptools` | — | No direct third-party dependency | Keep; review direct drift |
| `PooToolsMediaCore` | — | — | No direct third-party dependency | Keep; review direct drift |
| `PooToolsMediaViewer` | `PToolsUIFoundation`, `PooToolsLivePhoto`, `PooToolsMediaCore`, `PooToolsPageControl`, `PooToolsProgressBar`, `ptools` | `SnapKit` | Review before removal | Keep behind the declared SwiftPM boundary |
| `PooToolsMessageKit` | `PToolsSymbols`, `PooToolsCustomerLabel`, `PooToolsNetwork`, `PooToolsProgressBar`, `ptools` | `SnapKit` | Review before removal | Keep behind the declared SwiftPM boundary |
| `PooToolsMotion` | `PTMotionPermission`, `ptools` | — | No direct third-party dependency | Keep; review direct drift |
| `PooToolsNetwork` | `PToolsConnectivity`, `PToolsCore`, `PToolsModelCore`, `PToolsModelLegacyKakaJSON`, `PToolsModelLegacySmartCodable`, `PToolsNetworkModelCore`, `PToolsTransferCore`, `PooToolsLoading`, `ptools` | `Alamofire` | Review before removal | Keep behind the declared SwiftPM boundary |
| `PooToolsNetworkSpeedTest` | `ptools` | — | No direct third-party dependency | Keep; review direct drift |
| `PooToolsOSSKitSpeech` | `PTSpeechPermission`, `ptools` | — | No direct third-party dependency | Keep; review direct drift |
| `PooToolsPDF` | `ptools` | `SnapKit` | Review before removal | Keep behind the declared SwiftPM boundary |
| `PooToolsPageControl` | `PToolsCore`, `ptools` | — | No direct third-party dependency | Keep; review direct drift |
| `PooToolsPagingControl` | `ptools` | `SnapKit` | Review before removal | Keep behind the declared SwiftPM boundary |
| `PooToolsPhoneInfo` | — | — | No direct third-party dependency | Keep; review direct drift |
| `PooToolsPhotoPicker` | `PTCameraPermission`, `PToolsCore`, `PToolsSymbols`, `PToolsUIFoundation`, `PooToolsImagePicker`, `PooToolsLoading`, `PooToolsMediaCore`, `ptools` | `SnapKit` | Review before removal | Keep behind the declared SwiftPM boundary |
| `PooToolsPicker` | `PToolsCore`, `ptools` | `SnapKit` | Review before removal | Keep behind the declared SwiftPM boundary |
| `PooToolsPing` | `ptools` | `SnapKit` | Review before removal | Keep behind the declared SwiftPM boundary |
| `PooToolsPopover` | `PToolsCore`, `PToolsOverlay`, `PToolsSymbols` | — | No direct third-party dependency | Keep; review direct drift |
| `PooToolsProgressBar` | `ptools` | `SnapKit` | Review before removal | Keep behind the declared SwiftPM boundary |
| `PooToolsRateView` | `ptools` | `SnapKit` | Review before removal | Keep behind the declared SwiftPM boundary |
| `PooToolsRouter` | `PToolsDeepLink`, `PToolsRouteCore`, `ptools` | — | No direct third-party dependency | Keep; review direct drift |
| `PooToolsSVG` | `ptools` | `Kingfisher`, `PocketSVG` | Review before removal | Keep behind the declared SwiftPM boundary |
| `PooToolsScanQRCode` | `PTCameraPermission`, `PToolsCore`, `PooToolsImagePicker`, `PooToolsPhotoPicker`, `ptools` | `SnapKit` | Review before removal | Keep behind the declared SwiftPM boundary |
| `PooToolsScrollBanner` | `PToolsUIFoundation`, `PooToolsPageControl`, `ptools` | `SnapKit` | Review before removal | Keep behind the declared SwiftPM boundary |
| `PooToolsSearch` | `PToolsCore`, `PToolsUIFoundation`, `PooToolsSearchBar`, `ptools` | `SnapKit` | Review before removal | Keep behind the declared SwiftPM boundary |
| `PooToolsSearchBar` | `ptools` | — | No direct third-party dependency | Keep; review direct drift |
| `PooToolsSecurity` | — | — | No direct third-party dependency | Keep; review direct drift |
| `PooToolsSegmented` | `ptools` | `SnapKit` | Review before removal | Keep behind the declared SwiftPM boundary |
| `PooToolsShare` | `PooToolsCustomerLabel`, `ptools` | `SnapKit` | Review before removal | Keep behind the declared SwiftPM boundary |
| `PooToolsSlider` | — | `SnapKit` | Review before removal | Keep behind the declared SwiftPM boundary |
| `PooToolsSmartScreenshot` | `ptools` | — | No direct third-party dependency | Keep; review direct drift |
| `PooToolsSocketKit` | `PToolsLogging`, `PooToolsNetwork`, `ptools` | — | No direct third-party dependency | Keep; review direct drift |
| `PooToolsSpeedPanel` | `ptools` | — | No direct third-party dependency | Keep; review direct drift |
| `PooToolsSplitView` | `ptools` | — | No direct third-party dependency | Keep; review direct drift |
| `PooToolsStepCount` | `PTHealthPermission`, `ptools` | — | No direct third-party dependency | Keep; review direct drift |
| `PooToolsStepper` | `ptools` | `SnapKit` | Review before removal | Keep behind the declared SwiftPM boundary |
| `PooToolsTelephony` | `ptools` | — | No direct third-party dependency | Keep; review direct drift |
| `PooToolsTipsView` | `PToolsOverlay`, `ptools` | — | No direct third-party dependency | Keep; review direct drift |
| `PooToolsVideoEditor` | `PToolsCore`, `PToolsSymbols`, `PooToolsHarbethKit`, `PooToolsLoading`, `PooToolsMediaCore`, `PooToolsProgressBar`, `ptools` | `Harbeth`, `SnapKit` | Review before removal | Keep behind the declared SwiftPM boundary |
| `PooToolsVision` | `ptools` | — | No direct third-party dependency | Keep; review direct drift |
| `PooToolsWebKit` | `ptools` | — | No direct third-party dependency | Keep; review direct drift |
| `PooToolsWhatsNewsKit` | `PToolsUIFoundation`, `ptools` | `SnapKit` | Review before removal | Keep behind the declared SwiftPM boundary |
| `PooToolsiOS17Tips` | `ptools` | `SnapKit` | Review before removal | Keep behind the declared SwiftPM boundary |
| `ptools` | `PToolsApplicationLinks`, `PToolsConstraintLayout`, `PToolsCore`, `PToolsDate`, `PToolsDevice`, `PToolsFontCatalogCore`, `PToolsLogging`, `PToolsPermissionCore`, `PToolsSymbols`, `PToolsTransferCore`, `PToolsUIFoundation` | `IQKeyboardManagerSwift`, `Kingfisher`, `Lottie`, `SnapKit` | Review before removal | Keep behind the declared SwiftPM boundary |

## Review rules

- A dependency is removable only after public API, runtime behavior and consumer evidence are verified.
- Third-party entries must not leak through new public API types.
- This matrix intentionally has no PTools CocoaPods column because the 6.x distribution is SwiftPM-only.
