# PT6-101～140 高频模块闭环审计

本文件对应 `PTools_PT6_001_200_DEPRECATED_001_100_Master_Plan_V1(1).md` 的第 D 阶段，只覆盖 `PT6-101～140`。`PT6-DEPRECATED-001～100` 不在本阶段范围内。

## 结论

第 D 阶段的 40 个源码合同已经完成代码闭环，状态为 `CODE_DONE 40/40`。其中：

- Banner 的刷新保位、拖动完成回调收敛和自动轮播竞态已在 `b8de94ca` 完成。
- MessageKit 的发送/投递状态不再错误依赖回执展示能力；对应回归用例已加入 `PTChatReceiptTests`。
- PhotoPicker 的全量选择替换会清除旧请求的 pending/reservation，迟到回调不能重新占用容量或写回已移除资源；对应回归用例已加入 `PTMediaPickerRemainingPlanTests`。
- TabBar、Collection、Navigation、Overlay、Media、Network、Permission、Debug 等其余合同均已按现有源码和测试入口逐项建立审计锚点；没有凭空创建新的高层 API。
- 真机、宿主业务路径和视觉/物理效果验证按 Jax 的要求保持 pending，不在本阶段伪造 `VERIFIED`。

可重复运行的覆盖检查：

```bash
python3 Scripts/CI/validate_pt6_high_frequency.py
```

当前结果：`PASS: PT6 high-frequency contract coverage (40/40)`。

## ID 台账

| ID | 闭环范围 | 代码锚点 | 回归/审计锚点 | 状态 |
| --- | --- | --- | --- | --- |
| PT6-101 | Banner 拖动方向、循环边界、完成回调 | `PTBannerView`、`PTCollectionScrollIntegration` | `PTCollectionScrollContractTests`、`PTBannerCollectionAdapterTests` | CODE_DONE |
| PT6-102 | Banner 刷新保留稳定行与逻辑页 | `PTCollectionView`、`PTCollectionScrollIntegration`、`PTBannerView` | `testRefreshPreservesVisibleLogicalRowWhenInfiniteDataIsReplaced` | CODE_DONE |
| PT6-103 | Banner 前后台与自动轮播计时器 | `PTCollectionAutoScrollCoordinator`、`PTBannerView` | `PTBannerQueueTests` | CODE_DONE |
| PT6-104 | 小数页、旋转与 RTL 页面计算 | `PTCollectionScrollIntegration`、`PTCycleScrollView` | `PTBannerCollectionAdapterTests` | CODE_DONE |
| PT6-105 | TabBar 自适应尺寸与小屏滚动兜底 | `PTTabBarLayoutEngine`、`PTTabBarView` | `PTTabBarG4StressTests`、`PTTabBarSelectionIntegrationTests` | CODE_DONE |
| PT6-106 | TabBar 拖动预览、提交与取消 | `PTTabBarSelectionCoordinator`、`PTTabBarItemView`、`PTTabBarDynamicPanDriver` | `PTTabBarSelectionIntegrationTests` | CODE_DONE |
| PT6-107 | water/Viscous 分离与回退策略 | `PTTabBarSelectionCoordinator`、`PTTabBarView` | `PTTabBarAndGradientTests` | CODE_DONE |
| PT6-108 | Metal/共享遮罩宿主迁移 | `PTTabBarView`、`PTTabBarDynamicSurface` | `PTTabBarSelectionIntegrationTests` | CODE_DONE |
| PT6-109 | Navigation safe-area 与内容行 | `PTNavigationContentRowResolver`、`PTNavigationConfiguration` | `PTNavigationContentRowResolverTests`、`PTNavigationLargeTitleIntegrationTests` | CODE_DONE |
| PT6-110 | push/pop、交互取消与回退 | `PTRouteHostCoordinator`、`PTRouterNavigator`、`PTRouter` | `PTNavigationRegressionTests`、`PTNavigationRendererReconciliationTests` | CODE_DONE |
| PT6-111 | Scene-aware Overlay 宿主 | `PTOverlayPresentation`、`PTOverlayCore`、`PTOverlayLifecycle` | 源码审计；无独立 XCTest 锚点 | CODE_DONE |
| PT6-112 | Overlay 堆叠、dismiss 与 mask | `PTOverlayCore`、`PTOverlayInteraction`、`PTTipsOverlayIntegration` | 源码审计；无独立 XCTest 锚点 | CODE_DONE |
| PT6-113 | Collection 稳定身份与 snapshot | `PTCollectionIdentifiers`、`PTCollectionModelStore`、`PTCollectionUpdateCoordinator` | `PTCollectionScrollContractTests` | CODE_DONE |
| PT6-114 | Skeleton 无数据、空态、错误、刷新 | `PTCollectionSkeletonCoordinator`、`PTCollectionSkeletonTypes`、`PTCollectionViewSkeleton` | `PTCollectionSkeletonBackflowTests` | CODE_DONE |
| PT6-115 | Paging 生命周期与可取消预取 | `PTCollectionPrefetchCoordinator`、`PTCollectionRefreshCoordinator` | `PTCollectionScrollContractTests` | CODE_DONE |
| PT6-116 | Search debounce、清空、最新 query | `PTSearchTaskCoordinator`、`PTSearchViewController`、`PTSearchSnapshot` | 源码审计；无独立 XCTest 锚点 | CODE_DONE |
| PT6-117 | AutoFill、IME 与 exactly-once 输入事件 | `PTTextField`、`PTInputBoxView` | 源码审计；无独立 XCTest 锚点 | CODE_DONE |
| PT6-118 | Form 必填、密码、清空、异步取消 | `PTForm`、`PTFormValidation`、`PTFormView` | `PTFormDocumentsFeedbackTests` | CODE_DONE |
| PT6-119 | Variant 组合、冲突与不可用项 | `PTVariantSelectionEngine` | `PToolsVariantCore` consumer smoke | CODE_DONE |
| PT6-120 | Button/Stepper 状态与无障碍 | `PTBaseButton`、`PTStepper`、`PTStepperView` | API/兼容入口 + 源码审计 | CODE_DONE |
| PT6-121 | MessageKit 身份、顺序、回执游标 | `PTChatMessageStore`、`PTChatStateTransaction`、`PTChatListModel` | `PTChatReceiptTests`、`PTChatBackflowTests` | CODE_DONE |
| PT6-122 | MessageKit 历史分页终态 | `PTChatView`、`PTChatMessageStore` | `PTChatReceiptTests`、`PTChatUpgradeTests` | CODE_DONE |
| PT6-123 | 文本、媒体、语音、重试宿主 | `PTChatResourceBroker`、`PTChatMediaCell`、`PTChatVoiceCell` | `PTChatClosureTests` | CODE_DONE |
| PT6-124 | PhotoPicker 实例配置、相册、权限 | `PTMediaPickerSession`、`PTMediaAlbumRepository`、`PTMediaRequestCoordinator` | `PTMediaSelectionPolicyTests` | CODE_DONE |
| PT6-125 | 选择提交、取消、迟到回调 | `PTMediaSelectionStore`、`PTMediaSubmissionCoordinator` | `PTMediaPickerRemainingPlanTests`、`PTMediaSelectionProjectionTests` | CODE_DONE |
| PT6-126 | MediaViewer 图片/GIF/视频/手势释放 | `PTMediaBrowserController`、`PTMediaBrowserCell`、`PTMediaBrowserModel` | `PTMediaBrowserPresentationTests`、`PTMediaQualityTests` | CODE_DONE |
| PT6-127 | VideoEditor 所有权与导出取消 | `PTVideoEditorToolsViewController`、`Exporter` | `PTMediaBackflowTests` + 源码审计 | CODE_DONE |
| PT6-128 | MediaSave 权限、失败、重试 | `PTMediaSaveService`、`PTMediaSaveUI` | `PTMediaBackflowTests` | CODE_DONE |
| PT6-129 | 图片降采样、缓存、复用、取消 | `PTMediaCache`、`PTMediaImagePreprocessor`、`PTMediaCoreContracts` | `PTMediaQualityTests` | CODE_DONE |
| PT6-130 | Storage schema、缓存上限、损坏恢复 | `PTStorageCore`、`PTStorage` | `PTDebugStorageCoreTests`、`PTDebugStorageFacadeCompatibilityTests` | CODE_DONE |
| PT6-131 | Typed network error、重试、去重 | `NetworkTypes`、`Network+TypedRequest`、`PTNetworkArchitecture` | `PTNetworkQualityTests`、`PTNetworkModelPathTests` | CODE_DONE |
| PT6-132 | WebBridge 来源与 payload 校验 | `PTWebBridge`、`PTWebCore` | Web/socket contract 入口 + 源码审计 | CODE_DONE |
| PT6-133 | Scheme/deep link 与重复导航 | `PTRouteCore`、`PTRouteHostCoordinator`、`PTRouter` | `PTNavigationRegressionTests` | CODE_DONE |
| PT6-134 | Permission 状态与 Settings 恢复 | `PTPermissionAuthorizationState`、`PTPermissionCore`、`PTPermission` | `PTPermissionQualityTests` | CODE_DONE |
| PT6-135 | Bluetooth 重连、超时、订阅所有权 | `PTBluetooth`、`PTPermissionBluetooth` | `PTBluetoothRequestRegistryTests` | CODE_DONE |
| PT6-136 | LocalAuth/Keychain 状态与错误映射 | `PTAuthCore`、`PTAuth` | `PToolsAuthCore` consumer smoke + 源码审计 | CODE_DONE |
| PT6-137 | Theme、颜色、字体、语言、RTL | `PTTheme`、`PTThemeProvider` | `PToolsTheme` consumer smoke + 源码审计 | CODE_DONE |
| PT6-138 | VoiceOver、Dynamic Type、Reduce Motion | `PTAccessibility`、`PTBaseButton` | `PToolsAccessibility` consumer smoke + 源码审计 | CODE_DONE |
| PT6-139 | 诊断关联、脱敏、opt-in | `PTLogger`、`PTLogTypes`、`PTNetworkRedactor` | `PTLoggingFoundationTests`、`PTDebugNetworkCoreTests` | CODE_DONE |
| PT6-140 | 启动/FPS/内存/媒体预算仪表 | `PTDebugPerformanceToolKit`、`PTFPSTool`、`PTLogger` | `PTLoggingPerformanceTests`、`PTMediaQualityTests` | CODE_DONE |

## 已执行检查

| 检查 | 结果 |
| --- | --- |
| `python3 Scripts/CI/validate_pt6_high_frequency.py` | PASS，40/40 源码/测试合同存在 |
| `git diff --check` | PASS |
| `xcrun swiftc -frontend -parse`（本阶段 4 个修改源码/测试文件） | PASS |
| MessageKit/PhotoPicker 定向 `swift test` | BLOCKED：SwiftPM 同时抓取多个外部依赖时，`Kingfisher` repository cache 目录被并发 fetch 清理，出现 `cannot change to .../.build/pt6-swiftpm/cache/repositories/Kingfisher-...`；不是源码编译错误 |
| 真机、宿主业务、视觉/物理效果 | 按要求交给 Jax，不在本阶段执行 |

## 阶段边界

`CODE_DONE` 只表示代码合同、回归入口和审计台账已经落地；不把未执行的 Simulator、真机、宿主业务、archive 或正式发布过程标记为 `VERIFIED`。后续 E/F 阶段继续处理文档迁移门禁、consumer 矩阵和发布入口。
