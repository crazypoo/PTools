# MessageKit host integration boundary

This is a PTools-only migration guide; no YD1688, Android or server source has been changed. No event code or wire field is assumed.


## MessageKit 已读与状态管理（增量 API）

原有 `PTChatConfig.share`、`chatDataArr`、`isRead`、`viewReloadData` 继续兼容。默认显示仍是 legacyAll；新模式显式使用 outgoingOnly 或 lastOutgoingOnly。unknown 不是未读；旧 isRead getter 为 false，显式赋值 false 为 unread。Arrived 只是原有发送确认；不能推断对方已送达或阅读。时间统一 Unix 秒。

```swift
let config = PTChatConfig()
config.imOwnerId = currentUserID
config.readStatusVisibility = .outgoingOnly
config.readStatusDisplayMode = .iconAndText
config.managesSendTimeouts = true
config.skipsUnchangedMessageReconfigure = true
config.useReadStatusLanguage("zh-Hans")
let chat = PTChatView(configuration: config)
let model = PTChatListModel(diffIdentifier: localID)
model.msgId = remoteMessageID
model.creatorId = currentUserID
chat.appendMessages([model])
let result = chat.applyReadReceipts([
    remoteMessageID: PTChatReadReceipt(status: .read, readAt: Date().timeIntervalSince1970)
])
// Reconcile result.missing and result.ambiguous in the host.
```

`applyReadReceipts` 区分 changed、unchanged、missing、ambiguous、ineligible。默认合并不降级已读；显式 authoritative 仍拒绝旧版本。发送重试用 beginSendAttempt 的代次，并通过 updateSendStatus 校验。回执只更新状态区域，不自动请求服务器；visibleMessagesHandler 只返回可见候选，切换账号/会话时调用 resetVisibilityTracking。自定义 Cell 可继续使用旧完整高度回调，或使用 customerCellContentHeightHandler 及配置的 messageHeight helper。实例配置变化调用 applyConfiguration，仅回执外观变化调用 refreshReadStatusConfiguration。真实协议、身份认证、存储及跨设备同步由业务层负责。UIKit 真机和性能验收仍需执行。


## Future YD1688 mapping (not implemented in YD1688)

| Existing area | Future host responsibility |
| --- | --- |
| YDIMSettingModel.showReadStatus | Map server feature switch to config; default off until confirmed |
| YDChatWebSocketModel | Decode agreed remote receipt into PTChatReadReceipt; never treat code 99 as read |
| YDChatHistoryModel / YDChatHistoryRenderSnapshot | Preserve unknown/explicit unread/read and stable message mapping |
| YDFMDB / YDFMDBSyncManager | Version-aware persistence and merge; account/conversation isolation |
| YDIMInboundMessageCoordinator | Validate actual authenticated reader and conversation; pass receipt batches |
| YDChatViewController | Opt into outgoingOnly, use content-only sizing or readStatusHeight for custom cards |

Unmatched or ambiguous IDs are returned to the host for reconciliation. Do not persist or transmit a receipt simply because the message becomes visible. Server protocol, reader identity, group policy, and history compensation must be decided separately. The framework never accesses YD1688's database or socket.


## Width-aware status and scoped history (additive update)

Set `readStatusWrapsText = true` for long localized receipt labels. Dynamic Type opt-in also wraps text. Custom content-only sizing may pass the actual container width and traits to `messageHeight(for:contentHeight:isLastOutgoing:containerWidth:traits:)` and `readStatusHeight(for:isLastOutgoing:containerWidth:traits:)`. Legacy callers can omit them; when wrapping is enabled, custom full-height callbacks must supply an appropriate height themselves.

For modern pagination, capture both `currentStateScope` and the generation from `beginPagination()` when issuing a host request. After success, call `commitHistoryPage(_:generation:scope:hasMore:completion:)` instead of inserting separately. Stale and duplicate commits return false; the accepted path filters overlapping stable and external IDs and finishes the pagination lifecycle after the list submission. Failure remains `finishPagination(generation:hasMore:succeeded:)`. On account/conversation change call `resetMessageScope()` then replace the message array before accepting new scoped transactions or visibility events. Old data is not implicitly cleared. No server request or receipt transmission is performed by MessageKit.
