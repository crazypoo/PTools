# PTools 反哺 V2.1 公共 API Manifest

| API | 模块 | 平台 | 默认/线程/取消语义 | 旧入口 |
|---|---|---|---|---|
| `PTSessionContext` / `PTSessionToken` / `PTSessionCoordinator` | PToolsCore | iOS 17+/watchOS/visionOS/macOS | Sendable 值；状态由锁保护；旧无参会话入口保留 | `PTSessionCoordinator.begin()` / `advance()` |
| `PTClock` / `PTDeadline` / `PTWallDeadline` | PToolsCore | iOS 17+/watchOS/visionOS/macOS | 单调 interval 与墙钟 deadline 分离；无效时间立即/饱和 | 原 scheduler API |
| `PTSharedTimeScheduler` / `PTTimeSchedulerDiagnostics` | PToolsCore | iOS 17+/watchOS/visionOS/macOS | actor；registration cancel；one-shot 自动回收；fixedDelay/fixedPeriod | 现有调度包装器 |
| `PTEventCoalescer` | PToolsCore | iOS 17+/watchOS/visionOS/macOS | actor；flush/cancel；有界 pending | 无删除，新增可选入口 |
| `PTResourceDiagnostics` / `PTResourceDiagnosticsSnapshot` | PToolsCore | iOS 17+/watchOS/visionOS/macOS | actor；仅计数/成本；可释放 owner | 现有 resource budget 入口 |
| `PTNonIdempotentAdmission` | PToolsCore | iOS 17+/watchOS/visionOS/macOS | actor；in-flight/completed/unknown；未知结果必须确认 | 无删除，新增可选入口 |
| `PTFieldMergePolicy` / `PTFieldCandidate` | PToolsCore | iOS 17+/watchOS/visionOS/macOS | Sendable 纯值；missing/null/value 明确 | 无删除，新增可选入口 |
| `PTDecimalSafety` / `PTDecimalError` | PToolsCore/Category | iOS 17+/watchOS/visionOS/macOS | 无效输入抛错；除零不返回伪值 | `Decimal+PTEX` 兼容方法 |
| `PTChatMessageIdentity` / `PTChatMessageMerger` | PooToolsMessageKit | iOS 17+ | Sendable 纯值；稳定 ID、attempt 单调 | 旧 `PTChatListModel` 适配 |
| `PTChatPageToken` / `PTChatMessagePersistence` | PooToolsMessageKit | iOS 17+ | opaque token；事务错误/取消显式抛出 | 旧 history callback |
| `PTChatCustomMessageRegistry` / `PTChatCustomMessageContext` | PooToolsMessageKit | iOS 17+ | 注册冲突可诊断；回调读取当前 stable ID | `customerCellHandler` 兼容 |
| `PTMediaBrowserConfig.Snapshot` / `PTMediaResourceScope` | PooToolsMediaViewer/Core | iOS 17+ | MainActor 配置快照；资源 owner 显式转移/释放 | `.share` 与旧 init |
| `PTRichTextRenderContext` / `PTRichTextCacheKey` | PToolsUIFoundation | iOS 17+ | MainActor UIKit context；key 含主题、语言、字号和尺寸 | 旧 rich text rendering |
| `PTRichTextHTMLParser` / `PTRichTextHTMLImporter` | PToolsUIFoundation | iOS 17+ | parser 可纯值使用；importer 主线程；失败/取消有状态 | 无删除，新增可选入口 |
| `PTCollectionSkeletonRequestToken` / coordinator token API | Base/UIFoundation | iOS 17+ | MainActor；旧 tokenless show/hide 保留；过期 hide 不影响新代次 | `showSkeleton()` / `hideSkeleton()` |

## 接入示例

```swift
let token = skeleton.beginSkeletonSession()
// 请求完成后只提交真实的非空 snapshot，并传回 token。
_ = skeleton.commitSkeleton(requestToken: token)
```

```swift
let admission = PTNonIdempotentAdmission<String>()
switch await admission.admit("operation-key") {
case .admitted(let token):
    // 请求成功、失败、取消或未知结果时显式 resolve。
    _ = await admission.resolve("operation-key", token: token, result: .success)
case .rejectedInFlight, .rejectedUnknownResult, .rejectedCompleted:
    break
}
```
