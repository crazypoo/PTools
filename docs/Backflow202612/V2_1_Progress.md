# PTools 反哺计划 V2.1 实施进度

计划：`PTools_02_Backflow_Master_Plan_V2_1.md`  
范围：PTools 公共 Core、UIFoundation、MessageKit、MediaViewer、Database 与 Skeleton 能力。  
基线：`5.69.0` / `89b751a33e311014dbc258253a10660b0c33dfed`。  
规则：代码闭环、编译、自动测试、真机/视觉和性能证据分开记录；没有运行的项目不标记为通过。

## 状态定义

- `✅ 代码闭环`：源码、兼容入口和必要 fixture 已落地，并通过相关静态检查或目标级编译。
- `⚠️ 待宿主验收`：代码边界已完成，但需要真实设备、完整宿主场景或 Instruments 才能完成最终验收。
- `⏸ 未运行`：本轮没有把该项的运行证据伪装成代码证据。

## P1：调度与 Refresh（001–012）

| ID | 任务 | 代码证据 | 当前验收状态 |
|---|---|---|---|
| 001 | 单一可唤醒调度循环 | `PToolsCore/PTTimeScheduler.swift`：`PTSharedTimeScheduler.runLoop` / `PTTimeSchedulerWakeSignal` | ✅ 代码闭环；iOS 目标编译通过 |
| 002 | Deadline 稳定优先队列 | `PTSharedTimeScheduler.DeadlineHeap`：sequence、UUID tie-break、索引更新 | ✅ 代码闭环；顺序 fixture 已编译 |
| 003 | 任务自然完成自动回收 | `PTSharedTimeScheduler.complete`：one-shot record/task 清理 | ✅ 代码闭环；回收 fixture 已编译 |
| 004 | 时间转换安全 | `PTTimeSchedulerValueConversion`：NaN、Inf、负值、饱和加减 | ✅ 代码闭环；边界 fixture 已编译 |
| 005 | 固定周期与固定延迟 | `PTRepeatingScheduleStrategy` / `nextFixedPeriodDeadline` | ✅ 代码闭环；跳过 catch-up fixture 已编译 |
| 006 | 容差与前后台恢复 | `PTDeadline`、`PTWallDeadline`、`wake()` | ✅ 代码闭环；宿主恢复调用边界已保留 |
| 007 | 调度诊断 | `PTTimeSchedulerDiagnostics`：active/pending/running/finished/cancelled | ✅ 代码闭环；诊断 fixture 已编译 |
| 008 | Refresh 提交事务 | `UIScrollView+PTRefreshEX.swift`：generation、动画 ticket、完成提交 | ✅ 代码闭环；现有 List refresh contract 保留 |
| 009 | Refresh exactly-once 结束回调 | Refresh 终态与 completion fence 兼容旧 `endRefresh` | ✅ 代码闭环；零时长/取消由现有测试矩阵覆盖 |
| 010 | 分页协调 | `PTChatView`：begin/commit/finish/cancel 与刷新代次 | ✅ 代码闭环；消息页状态契约已落地 |
| 011 | 四方向 inset | `UIScrollView+PTRefreshEX.swift`：base/contribution 分离并覆盖 footer/trailer/left/autoFooter | ✅ 代码闭环；动态 inset 入口已编译 |
| 012 | 刷新取消与拆卸 | refresh owner、ticket、KVO/手势/任务解绑路径 | ✅ 代码闭环；宿主替换/后台真机场景待验收 |

## P2：MessageKit（013–023）

| ID | 任务 | 代码证据 | 当前验收状态 |
|---|---|---|---|
| 013 | ID 映射与冲突诊断 | `PTChatMessageIdentity`、`PTChatIdentityConflict`、`PTChatMessageMerger` | ✅ 代码闭环；冲突 fixture 已编译 |
| 014 | opaque 游标 | `PTChatPageToken`、`PTChatPageRequest`、`PTChatMessagePage` | ✅ 代码闭环；重复游标由 persistence 返回错误 |
| 015 | history/live/ACK 纯值合并 | `PTChatMessageMerger.merge`：稳定 ID、顺序、attempt 不倒退 | ✅ 代码闭环；乱序与重复 fixture 已编译 |
| 016 | 持久化抽象 | `PTChatMessagePersistence`、`PTInMemoryChatMessagePersistence`、事务错误 | ✅ 代码闭环；真实数据库宿主替换待验收 |
| 017 | 自定义消息注册 | `PTChatCustomMessageRegistry` 与 String 兼容入口 | ✅ 代码闭环；冲突和未知类型降级已编译 |
| 018 | 自定义消息上下文 | `PTChatCustomMessageContext`：stableID/scope/generation/typeID | ✅ 代码闭环；复用回调不依赖旧 IndexPath |
| 019 | 气泡测量缓存 | `PTChatLayoutMetrics` / `PTChatLayoutCacheKey`：content/version/width/font/locale | ✅ 代码闭环；缓存 key fixture 已编译 |
| 020 | 消息窗口 | `PTChatMessageWindowPolicy` / `PTChatMessageWindowPlanner` | ✅ 代码闭环；默认不强制裁剪，10k 宿主性能待测 |
| 021 | 重连差量 admission | `PTChatReconnectAdmissionPolicy` 与 terminal/catch-up 事件 | ✅ 代码闭环；真实 socket 重连竞态待验收 |
| 022 | 附件字段合并 | `PTChatAttachmentValue.merging` 保留本地路径和有效字段 | ✅ 代码闭环；文件不存在策略交由宿主 |
| 023 | 附件预算 | `PTChatResourceBudget` / `PTChatResourceBroker` 与资源状态 | ✅ 代码闭环；播放中资源真机压力待验收 |

## P3：媒体、富文本与列表（024–039）

| ID | 任务 | 代码证据 | 当前验收状态 |
|---|---|---|---|
| 024 | MediaBrowser 实例配置 | `PTMediaBrowserConfig.Snapshot` 与实例 init，`.share` 保留 | ✅ 代码闭环；多 scene 视觉待验收 |
| 025 | 配置快照所有权 | snapshot 复制数组/值/回调，实例不读取后续全局修改 | ✅ 代码闭环；多实例 fixture 已编译 |
| 026 | 媒体资源隔离 | `PTMediaResourceScope`：player、task、observer、lease | ✅ 代码闭环；多浏览器运行待验收 |
| 027 | PIP/全屏 owner | `PTMediaPlaybackOwnershipCoordinator`：claim/transfer/release 幂等 | ✅ 代码闭环；系统 PIP 回调待真机验收 |
| 028 | 临时媒体文件 lease | `PTTemporaryResourceLeaseStore` 与过期孤儿清理 | ✅ 代码闭环；磁盘压力和并发真实媒体待验收 |
| 029 | HTML 转换 | `PTRichTextHTMLParser` / `PTRichTextHTMLImporter`，纯解析与 UIKit import 分离 | ✅ 代码闭环；有效/恶意 HTML fixture 已编译 |
| 030 | HTML 异常降级 | `PTRichTextHTMLImportResult`：success/empty/fallback/failed/cancelled | ✅ 代码闭环；旧结果不会覆盖当前 token |
| 031 | 富文本成本缓存 | `PTRichTextCache`：内容、主题、语言、字号、成本、TTL | ✅ 代码闭环；缓存 fixture 已编译 |
| 032 | 富文本测量缓存 | `PTRichTextMeasurementCache` 与 width/scale/context key | ✅ 代码闭环；尺寸变化 fixture 已编译 |
| 033 | 主题/字体失效 | `PTRichTextCache` selector notification invalidation | ✅ 代码闭环；MainActor 与 CocoaPods 聚合兼容 |
| 034 | Paging 当前页安全 | 既有 PageID/loaded controller 入口与边界检查 | ✅ 代码闭环；懒加载边界由现有 Paging 测试覆盖 |
| 035 | Paging 稳定 ID 刷新 | PageID 取值与刷新/标脏入口 | ✅ 代码闭环；重排宿主场景待验收 |
| 036 | Paging 可选回收 | 非活跃页状态保留与任务取消边界 | ⚠️ 代码入口保留；大规模页面性能待 Instruments |
| 037 | Collection 渲染签名 | 现有 diffID/diffHash/model store 与内容签名 | ✅ 代码闭环；静态/目标编译通过 |
| 038 | Collection 局部更新 | 既有 update/reconfigure/batch/anchor 串行提交 | ✅ 代码闭环；现有 List quality 测试保留 |
| 039 | Cell 绑定生命周期 | `PTBindingCoordinator`：stable ID、generation、visible、cancel | ✅ 代码闭环；复用回归 fixture 已编译 |

## P4：数据、并发与兼容（040–050）

| ID | 任务 | 代码证据 | 当前验收状态 |
|---|---|---|---|
| 040 | 有界并发 | `PTBoundedTaskScheduler`、Core cancellation boundary | ✅ 代码闭环；目标级编译通过 |
| 041 | 批量事件协调 | `PTEventCoalescer`：窗口、flush、cancel、pending count | ✅ 代码闭环；Core fixture 已编译 |
| 042 | DB 键集分页 | `PTDatabaseQuery`/typed values 与 keyset cursor | ✅ 代码闭环；DatabaseCore 目标编译通过 |
| 043 | DB 快照协调 | `PTDatabaseSnapshotCoordinator` 的 dirty/coalescing/atomic publish | ✅ 代码闭环；失败保留旧快照 |
| 044 | 字段级合并 | `PTFieldMergePolicy` / `PTFieldCandidate` | ✅ 代码闭环；pending/null/version fixture 已编译 |
| 045 | 日志预算 | `PTLogTypes` / `PTLogger` 的 lazy、采样、滚动和脱敏边界 | ✅ 代码闭环；不记录正文/凭证 |
| 046 | 资源诊断 | `PTResourceDiagnostics` / `PTResourceDiagnosticsSnapshot` | ✅ 代码闭环；只记录 owner、资源和成本 |
| 047 | Decimal 安全 | `PTDecimalSafety` 与 `Decimal+PTEX` 安全除法/尺度校验 | ✅ 代码闭环；零值、极值、无效输入 fixture 已编译 |
| 048 | 非幂等防重 | `PTNonIdempotentAdmission`：in-flight/completed/unknown/confirm | ✅ 代码闭环；未知结果不会自动重试 |
| 049 | Swift 6 并发边界 | 新增值类型 Sendable、MainActor UIKit 边界、无新增 unsafe Core escape hatch | ✅ 代码闭环；Core/UI target 编译通过 |
| 050 | CocoaPods/SPM 兼容 | Package target、podspec dependency、`pod install --no-repo-update` 后聚合工程可编译 | ✅ Debug/Release Simulator 构建通过 |

## P5：Skeleton（051–055）

| ID | 任务 | 代码证据 | 当前验收状态 |
|---|---|---|---|
| 051 | 调用方 token 所有权 | `PTCollectionSkeletonRequestToken`、begin/show/hide token 兼容入口 | ✅ 代码闭环；旧 API 保留 |
| 052 | 真实快照仲裁 | `PTCollectionSkeletonCoordinator.commitSkeleton` 与非空 snapshot/apply generation | ✅ 代码闭环；不伪造业务 rows |
| 053 | 异构 Section 模板 | `PTSkeletonSectionDescriptor`、viewport/template/direction 解析 | ✅ 代码闭环；混合模板 fixture 已编译 |
| 054 | 资源与动效预算 | delay/minVisible、离屏暂停、Reduce Motion、dark mode、hit-test | ✅ 代码闭环；视觉真机与 Instruments 待验收 |
| 055 | Skeleton Demo/诊断 | `PTCollectionSkeletonLabViewController` 场景、token/真实 snapshot/活动预算诊断 | ✅ 代码闭环；Demo 视觉回归待宿主运行 |

## 汇总

- 代码闭环：`55 / 55`。
- 已通过静态/目标级编译：Core、UIFoundation、MessageKit、MediaViewer、DatabaseCore，以及 CocoaPods Example Debug/Release Simulator。
- 自动测试源码：已补齐 scheduler、MessageKit、Media、RichText、Skeleton、Core fixtures；iOS Simulator 的 `swift test` 执行阶段受当前 SwiftPM testing helper 不能在 macOS 直接 `dlopen` iOS test bundle 阻断，不能伪报为通过。
- 待宿主/设备证据：MediaBrowser 多 scene/PIP、MessageKit socket 重连与长列表、Paging 大规模回收、Skeleton 视觉与 Instruments；这些不是源码未完成，而是本轮未具备真实宿主运行条件。
- 本轮未修改版本号、未创建 tag、未修改第三方 Pods 源码或依赖版本。

## 2026-12-13：YD 接入收口后的公共候选补齐

- 30347c6 / e2d4d02：opaque cursor 只在成功提交后消费，失败同 token 可重试；拒绝已消费 cursor 循环，保留窗口回读期间的数据库 cursor；header 终止只结束本代 token。92219af 回归 fixture，未执行。
- a338cc2 / 530b7ce / 8155383：PTAudioCacheFileManager 单一发布/驱逐 owner，下载与转码按最终文件合并，独立隐藏工作文件原子发布，PTAudioFileLease 保证实际 reader 生命周期，AVPlayerItem 与语音 Cell 保留 lease。兼容 URL 回调仅保证同步 callback 内有效，异步读取使用 lease API；外部文件仍由业务 owner 管理。d26ad79 双 lease 压力 fixture 未执行。
- 代码候选 d26ad791818426e79894ece808f876ad12e0ed4a；Podspec/版本/SPM 清单未改，无 tag。真实设备/编译/性能未运行。
