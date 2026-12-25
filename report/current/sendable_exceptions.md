<!--
Current report metadata.
AUTO-GENERATED FILE.
Repository: crazypoo/PTools
Branch: master
Source revision: de8b0879687cee5db346a64d1dd734302fd3bf60
Source version: 6.0.1
Source inputs digest: 6a1b33ce0eb256c2725a34c725be56fa0c06da8419bbc7a9dd925c7095eb8ba5
Generator version: 1
Generator: Scripts/report_sendable_exceptions.rb
Generated at: 2026-12-25T07:23:43Z
-->

# Swift 6 Sendable 例外清单

本文件由 `Scripts/report_sendable_exceptions.rb` 生成；它只记录现状，不把 `@unchecked Sendable` 视为无条件安全。

| 类型/声明位置 | 行号 | 声明 | 白名单 | 处理原则 |
| --- | ---: | --- | --- | --- |
| `PooToolsSource/C7Collector/C7Collector.swift` | 23 | `private struct PTSystemTextureBox: @unchecked Sendable {` | yes | 兼容边界；不得新增业务共享状态 |
| `PooToolsSource/C7Collector/C7Collector.swift` | 27 | `private struct PTSystemImageBox: @unchecked Sendable {` | yes | 兼容边界；不得新增业务共享状态 |
| `PooToolsSource/C7Collector/C7CollectorCamera.swift` | 24 | `private struct PTSystemPixelBufferBox: @unchecked Sendable {` | yes | 兼容边界；不得新增业务共享状态 |
| `PooToolsSource/C7Collector/C7CollectorCamera.swift` | 34 | `private final class PTCaptureSessionLifecycleGate: @unchecked Sendable {` | yes | 兼容边界；不得新增业务共享状态 |
| `PooToolsSource/C7Collector/PTC7VideoExportService.swift` | 20 | `private struct PTC7FilterBox: @unchecked Sendable {` | yes | 兼容边界；不得新增业务共享状态 |
| `PooToolsSource/C7Collector/PTC7VideoExportService.swift` | 24 | `private final class PTC7VideoCompositionInstruction: AVMutableVideoCompositionInstruction, @unchecked Sendable {` | yes | 兼容边界；不得新增业务共享状态 |
| `PooToolsSource/C7Collector/PTC7VideoExportService.swift` | 49 | `private final class PTC7VideoFilterCompositor: NSObject, AVVideoCompositing, @unchecked Sendable {` | yes | 兼容边界；不得新增业务共享状态 |
| `PooToolsSource/Calendar/PTEventOnCalendar.swift` | 17 | `private struct PTSendableEventStoreBox: @unchecked Sendable {` | yes | 兼容边界；不得新增业务共享状态 |
| `PooToolsSource/Calendar/PTEventOnCalendar.swift` | 21 | `public struct PTSendableEventArrayBox: @unchecked Sendable {` | yes | 兼容边界；不得新增业务共享状态 |
| `PooToolsSource/Calendar/PTEventOnCalendar.swift` | 29 | `public struct PTSendableReminderArrayBox: @unchecked Sendable {` | yes | 兼容边界；不得新增业务共享状态 |
| `PooToolsSource/Category/AVExport+PTEX.swift` | 13 | `public struct PTAssetExportResult: @unchecked Sendable {` | yes | 兼容边界；不得新增业务共享状态 |
| `PooToolsSource/Category/PHAsset+PTEX.swift` | 21 | `public struct PTSendableAVAsset: @unchecked Sendable {` | yes | 兼容边界；不得新增业务共享状态 |
| `PooToolsSource/Category/PHAsset+PTEX.swift` | 51 | `private struct PTSendableExportSession: @unchecked Sendable {` | yes | 兼容边界；不得新增业务共享状态 |
| `PooToolsSource/Category/PTVideoThumbnailService.swift` | 37 | `private struct PTVideoAssetSendableBox: @unchecked Sendable {` | yes | 兼容边界；不得新增业务共享状态 |
| `PooToolsSource/Core/OSSVoice.swift` | 161 | `public class OSSVoice: AVSpeechSynthesisVoice, @unchecked Sendable {` | yes | 兼容边界；不得新增业务共享状态 |
| `PooToolsSource/Core/PTMediaSaveService.swift` | 243 | `private struct PTSystemCGImageBox: @unchecked Sendable {` | yes | 兼容边界；不得新增业务共享状态 |
| `PooToolsSource/DebugCrash/PTCrashHandler.swift` | 19 | `private struct PTSafeExceptionBox: @unchecked Sendable {` | yes | 诊断/运行时兼容边界，待诊断目标隔离 |
| `PooToolsSource/DebugNetwork/PTCustomHTTPProtocol.swift` | 31 | `final class PTCustomHTTPProtocol: URLProtocol, @unchecked Sendable {` | yes | 诊断/运行时兼容边界，待诊断目标隔离 |
| `PooToolsSource/DebugStudioBridge/PTStudioTransport.swift` | 77 | `final class PTStudioCertificatePinDelegate: NSObject, URLSessionDelegate, @unchecked Sendable {` | yes | 诊断/运行时兼容边界，待诊断目标隔离 |
| `PooToolsSource/HeartRate/PTHeartRateViewController.swift` | 24 | `private struct PTHeartRateSampleBufferBox: @unchecked Sendable {` | yes | 兼容边界；不得新增业务共享状态 |
| `PooToolsSource/Inspector/MainThreadAsyncOperation.swift` | 15 | `final class MainThreadAsyncOperation: MainThreadOperation, @unchecked Sendable {}` | yes | 诊断/运行时兼容边界，待诊断目标隔离 |
| `PooToolsSource/Inspector/MainThreadOperation.swift` | 15 | `class MainThreadOperation: Operation, @unchecked Sendable {` | yes | 诊断/运行时兼容边界，待诊断目标隔离 |
| `PooToolsSource/KeyChain/PTKeychainService.swift` | 41 | `public final class PTKeychainService: @unchecked Sendable {` | yes | 兼容边界；不得新增业务共享状态 |
| `PooToolsSource/LivePhoto/PTLivePhoto.swift` | 24 | `private final class AVContext: @unchecked Sendable {` | yes | 兼容边界；不得新增业务共享状态 |
| `PooToolsSource/LivePhoto/PTLivePhoto.swift` | 44 | `private struct PTAVSendableBox: @unchecked Sendable {` | yes | 兼容边界；不得新增业务共享状态 |
| `PooToolsSource/LivePhoto/PTLivePhoto.swift` | 51 | `private final class ProgressState: @unchecked Sendable {` | yes | 兼容边界；不得新增业务共享状态 |
| `PooToolsSource/MXMetricKitManager/MetricsManager.swift` | 13 | `public final class MetricsManager: NSObject, MXMetricManagerSubscriber, @unchecked Sendable {` | yes | 兼容边界；不得新增业务共享状态 |
| `PooToolsSource/MediaViewer/PTMediaBrowserController.swift` | 26 | `public class PTMediaBrowserController: PTBaseViewController, @unchecked Sendable {` | yes | 兼容边界；不得新增业务共享状态 |
| `PooToolsSource/Motion/PTMotion.swift` | 88 | `public class PTMotion: NSObject, @unchecked Sendable,CMHeadphoneMotionManagerDelegate {` | yes | 兼容边界；不得新增业务共享状态 |
| `PooToolsSource/NFC/PTNFCToolKit.swift` | 14 | `private struct PTNFCSessionAndTagSendableBox: @unchecked Sendable {` | yes | 兼容边界；不得新增业务共享状态 |
| `PooToolsSource/NFC/PTNFCToolKit.swift` | 19 | `private struct PTNFCSessionSendableBox: @unchecked Sendable {` | yes | 兼容边界；不得新增业务共享状态 |
| `PooToolsSource/NFC/PTNFCToolKit.swift` | 23 | `private struct PTNFCSessionAndNDEFSendableBox: @unchecked Sendable {` | yes | 兼容边界；不得新增业务共享状态 |
| `PooToolsSource/NetWork/Network.swift` | 164 | `public final class Network: @unchecked Sendable {` | yes | 兼容边界；不得新增业务共享状态 |
| `PooToolsSource/NetWork/NetworkSupport.swift` | 22 | `public final class NetworkReachability: @unchecked Sendable {` | yes | 兼容边界；不得新增业务共享状态 |
| `PooToolsSource/NetWork/NetworkSupport.swift` | 61 | `public final class PTNetWorkStatus: @unchecked Sendable {` | yes | 兼容边界；不得新增业务共享状态 |
| `PooToolsSource/OSSKit/OSSSpeech.swift` | 136 | `public class OSSSpeech: NSObject, @unchecked Sendable {` | yes | 兼容边界；不得新增业务共享状态 |
| `PooToolsSource/OSSKit/OSSSpeech.swift` | 412 | `final class ConverterState: @unchecked Sendable {` | yes | 兼容边界；不得新增业务共享状态 |
| `PooToolsSource/OSSKit/OSSUtterance.swift` | 27 | `public class OSSUtterance: AVSpeechUtterance, @unchecked Sendable {` | yes | 兼容边界；不得新增业务共享状态 |
| `PooToolsSource/PToolsActivities/PTActivities.swift` | 88 | `private final class PTActivityKitSendableBox<Value>: @unchecked Sendable {` | yes | 兼容边界；不得新增业务共享状态 |
| `PooToolsSource/PToolsBackgroundTasks/PTBackgroundTasks.swift` | 61 | `private final class PTBackgroundTaskCompletionGate: @unchecked Sendable {` | yes | 兼容边界；不得新增业务共享状态 |
| `PooToolsSource/PToolsDatabase/PTDatabase.swift` | 39 | `private final class PTSQLiteHandle: @unchecked Sendable {` | yes | 兼容边界；不得新增业务共享状态 |
| `PooToolsSource/PToolsHTTPServer/PTHTTPServer.swift` | 68 | `private final class PTHTTPNetworkConnectionTransport: @unchecked Sendable {` | yes | 兼容边界；不得新增业务共享状态 |
| `PooToolsSource/PToolsHTTPServer/PTHTTPServer.swift` | 399 | `private final class PTHTTPBodyLease: @unchecked Sendable {` | yes | 兼容边界；不得新增业务共享状态 |
| `PooToolsSource/PToolsHTTPServer/PTHTTPTypes.swift` | 336 | `public struct PTTLSIdentity: @unchecked Sendable {` | yes | 兼容边界；不得新增业务共享状态 |
| `PooToolsSource/PToolsHTTPServer/PTHTTPTypes.swift` | 342 | `public enum PTHTTPTLSConfiguration: @unchecked Sendable {` | yes | 兼容边界；不得新增业务共享状态 |
| `PooToolsSource/PToolsSecurityCore/PTSecurityKeychainQuery.swift` | 44 | `public final class PTSecurityKeychainEngine: @unchecked Sendable {` | yes | 兼容边界；不得新增业务共享状态 |
| `PooToolsSource/PToolsStorage/PTStorage.swift` | 206 | `private final class PTStorageUndoLog: @unchecked Sendable {` | yes | 兼容边界；不得新增业务共享状态 |
| `PooToolsSource/PToolsStorage/PTStorage.swift` | 240 | `private final class PTStorageChangedKeyLog: @unchecked Sendable {` | yes | 兼容边界；不得新增业务共享状态 |
| `PooToolsSource/PToolsTransfer/PTTransferDownloadController.swift` | 13 | `final class PTTransferDownloadController: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {` | yes | 兼容边界；不得新增业务共享状态 |
| `PooToolsSource/PToolsUIFoundation/PTRichTextCache.swift` | 15 | `final class PTTextMatcherCache: @unchecked Sendable {` | yes | 兼容边界；不得新增业务共享状态 |
| `PooToolsSource/PToolsWebBridge/PTWebBridge.swift` | 11 | `private final class PTWebBridgeContinuationGate<Value: Sendable>: @unchecked Sendable {` | yes | 兼容边界；不得新增业务共享状态 |
| `PooToolsSource/PToolsWebBridge/PTWebBridge.swift` | 77 | `private final class PTWebBridgeCancellationBox<Value: Sendable>: @unchecked Sendable {` | yes | 兼容边界；不得新增业务共享状态 |
| `PooToolsSource/PhotoPicker/PTMediaLibManager.swift` | 19 | `private struct PTSafeMediaBox<T>: @unchecked Sendable {` | yes | 系统媒体对象窄边界，继续用快照或生命周期保护 |
| `PooToolsSource/QRCodeScan/PTScanQRController.swift` | 75 | `private struct PTScanCGImageBox: @unchecked Sendable {` | yes | 兼容边界；不得新增业务共享状态 |
| `PooToolsSource/Security/PTSecurity.swift` | 78 | `internal final class PTSecurityKeychainClientStore: @unchecked Sendable, PTSecurityKeychainClient {` | yes | 兼容边界；不得新增业务共享状态 |
| `PooToolsSource/SocketKit/PTWebSocketClient.swift` | 382 | `private final class PTURLSessionWebSocketDelegateProxy: NSObject, URLSessionWebSocketDelegate, URLSessionTaskDelegate, @unchecked Sendable {` | yes | 兼容边界；不得新增业务共享状态 |
| `PooToolsSource/VideoEditor/CompositionInstruction.swift` | 11 | `class CompositionInstruction: AVMutableVideoCompositionInstruction, @unchecked Sendable {` | yes | 系统媒体对象窄边界，继续用快照或生命周期保护 |
| `PooToolsSource/VideoEditor/Compositor.swift` | 15 | `public final class Compositor: NSObject, AVVideoCompositing, @unchecked Sendable {` | yes | 系统媒体对象窄边界，继续用快照或生命周期保护 |
| `PooToolsSource/VideoEditor/Exporter.swift` | 19 | `struct PTSystemAVAssetBox: @unchecked Sendable {` | yes | 系统媒体对象窄边界，继续用快照或生命周期保护 |
| `PooToolsSource/VideoEditor/PTVideoEditorToolsTrimControl.swift` | 16 | `private struct PTSafeMediaBox<T>: @unchecked Sendable {` | yes | 系统媒体对象窄边界，继续用快照或生命周期保护 |
| `PooToolsSource/VideoEditor/PTVideoEditorToolsViewController.swift` | 1539 | `private struct PTC7SafeBox:@unchecked Sendable {` | yes | 系统媒体对象窄边界，继续用快照或生命周期保护 |
| `PooToolsSource/VideoEditor/VideoConverter.swift` | 15 | `private final class PTVideoExportCancellationState: @unchecked Sendable {` | yes | 系统媒体对象窄边界，继续用快照或生命周期保护 |
| `PooToolsSource/VideoEditor/VideoConverter.swift` | 69 | `private struct PTSafeAudioExportBox: @unchecked Sendable {` | yes | 系统媒体对象窄边界，继续用快照或生命周期保护 |
| `PooToolsSource/Vision/PTVision.swift` | 31 | `private struct PTObservationBox: @unchecked Sendable {` | yes | 兼容边界；不得新增业务共享状态 |
| `PooToolsSource/Vision/PTVision.swift` | 35 | `private struct PTVisionTextPayload: @unchecked Sendable {` | yes | 兼容边界；不得新增业务共享状态 |
| `PooToolsSource/Vision/PTVision.swift` | 40 | `private final class PTVisionOnce<Value: Sendable>: @unchecked Sendable {` | yes | 兼容边界；不得新增业务共享状态 |
| `PooToolsSource/Vision/PTVision.swift` | 70 | `private final class PTVisionRequestCancellationBox: @unchecked Sendable {` | yes | 兼容边界；不得新增业务共享状态 |
| `PooToolsSource/Vision/PTVisionRectangleDetection.swift` | 175 | `private struct PTVisionCGImageBox: @unchecked Sendable {` | yes | 兼容边界；不得新增业务共享状态 |

## 版本门槛

- 新业务模型不得新增 `@unchecked Sendable`。
- 新的系统对象包装器必须在 `Scripts/unchecked_sendable_allowlist.txt` 登记，并说明保护方式与替代版本。
- `nonisolated(unsafe)` 不得用于业务共享状态。
