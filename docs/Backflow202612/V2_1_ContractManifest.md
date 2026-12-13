# PTools 反哺 V2.1 契约映射

基线：`5.69.0` / `89b751a33e311014dbc258253a10660b0c33dfed`  
实施版本：不改版本号、不创建 6.0 tag。  
平台边界：iOS 17+；Foundation-only 契约同时保持 watchOS、visionOS、macOS 的可编译边界。

| 契约 | 唯一公共入口 | 所有者 | 兼容/线程边界 |
|---|---|---|---|
| C01 会话 | `PTSessionContext` / `PTSessionCoordinator` / `PTAsyncOperationScope` | `PToolsCore` | Sendable 值；account/conversation scope；旧无参 begin/advance 保留 |
| C02 调度 | `PTClock` / `PTDeadline` / `PTSharedTimeScheduler` | `PToolsCore` | actor + 单调时钟；墙钟仅由调用方重算；注册可取消 |
| C03 Refresh | `UIScrollView` Refresh transaction/generation | UIFoundation/Category | UIKit 主线程；旧 endRefresh 保留；过期回包不能终结新代次 |
| C04 IM | `PTChatMessageIdentity` / `PTChatMessageMerger` / `PTChatMessagePersistence` | MessageKit | 纯值跨 actor；服务器游标由宿主提供；不猜协议 |
| C05 渲染 | `PTBindingCoordinator` / layout signature / stable ID | Core + UIFoundation/MessageKit | Cell 回调不捕获旧 IndexPath；复用取消旧任务 |
| C06 媒体 | `PTMediaBrowserConfig.Snapshot` / `PTMediaResourceScope` | MediaViewer + Core | 实例级配置与所有权；`.share` 只作为兼容默认值 |
| C07 数据库 | typed value / keyset page / atomic transaction / field merge | DatabaseCore/Database/Core | 不依赖 FMDB；失败保留旧快照；字段缺失不覆盖本地有效值 |
| C08 交易与防重 | `PTNonIdempotentAdmission` / `PTDecimalSafety` | `PToolsCore` | 未知结果显式确认；不自动重试非幂等请求；Decimal 无浮点猜测 |
| C09 富文本 | `PTRichTextHTMLParser` / `PTRichTextHTMLImporter` / cache keys | UIFoundation | 纯解析与 UIKit importer 分离；主线程 UI 更新；外部资源默认受限 |
| C10 Skeleton/诊断 | `PTCollectionSkeletonRequestToken` / `commitSkeleton` / `PTResourceDiagnostics` | Base/Core | overlay 不改真实 snapshot；token 仲裁；诊断不含业务正文/凭证 |

## 统一约束

- Core 不依赖 UIKit、FMDB 或业务模型；平台对象仅在适配层出现。
- CocoaPods 聚合 target 与 SwiftPM 分层 target 共用源文件时使用条件导入，避免 aggregate module 名称泄漏。
- 新增 API 保留旧入口或兼容包装器；没有把 `Any`、`Progress`、UIKit 对象或第三方模型带入并发核心。
- 诊断只记录计数、owner、成本、token/代次等必要元数据，不记录 token、聊天正文、地址、身份或支付数据。
