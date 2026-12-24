# PT601-V1 阶段 E 状态｜全模块健壮性、Swift 6、场景与性能

- 计划范围：PT601-V1-086～112
- 阶段结果：CODE_DONE 10、NO_CHANGE_VERIFIED 17、TODO 0、BLOCKED 0
- 累计代码闭环：116/128
- P0 剩余：5
- sourceRevision：`9194bed5b854db037aab1812ce176667c1f73cc5`
- 工作树：未创建提交；本阶段变更继续保留在当前工作树，提交/合并/tag 由 Jax 决定。

## 实施结果

| 任务 | 结论 | 主要证据 |
|---|---|---|
| 086 | CODE_DONE | 新增 Swift 6/lifecycle 风险 inventory，记录文件、行号、owner、分类和 follow-up；467 条记录是审计项数量，不是缺陷数量 |
| 087 | NO_CHANGE_VERIFIED | C7 camera lifecycle gate、Network/actor boundary 与 Core lock primitives 已存在；本阶段不批量移除合法 `@unchecked Sendable` |
| 088 | NO_CHANGE_VERIFIED | `PTLoadGenerationCoordinator`、Network lifecycle 和 Search task owner 已覆盖 stale-result/cancellation 主路径 |
| 089 | NO_CHANGE_VERIFIED | `PTCompletionGate`、Permission callback gate、Photo/Media continuation guard 已提供 exactly-once 基础契约 |
| 090 | CODE_DONE | Inspector timer-like operation 改为真正 asynchronous MainActor Operation；C7 video 增加显式 display-link stop，Camera stop 路径收口 |
| 091 | CODE_DONE | `PTUIKitSceneResolver.activeWindow(in:)` 成为低层 canonical resolver，`PTSceneContext` 委派同一实现；AutoScale 优先使用活动 scene window bounds |
| 092 | CODE_DONE | 移除 `MainThreadOperation` 的 `DispatchQueue.main.sync` 阻塞/死锁路径，Operation 以 KVO 正确结束 |
| 093 | NO_CHANGE_VERIFIED | `PTCollectionUpdateCoordinator` 已串行化结构更新、合并内容刷新并带 completion gate；既有 List tests 保持覆盖 |
| 094 | NO_CHANGE_VERIFIED | TabBar selection coordinator 已统一 tap/drag/water/Viscous/普通模式的 selection state；运行时视觉仍待 Jax 真机 |
| 095 | NO_CHANGE_VERIFIED | NavigationBar 状态按 navigation stack/scene 保存，已有 scene disconnect 清理与 transition state 隔离 |
| 096 | CODE_DONE | Banner 继续使用 cancellable auto-scroll coordinator，reload 期间暂停并按 stable row identity 保留页面；未添加第二套 timer |
| 097 | NO_CHANGE_VERIFIED | Overlay/Modal 现有 host/lifecycle/scene context 和 SnapKit sizing 已覆盖 present/dismiss/cancel 边界 |
| 098 | NO_CHANGE_VERIFIED | Search task coordinator 已按 key 取消并使用 generation；Input/Form 保留 composition、paste、clear 的宿主回调边界 |
| 099 | NO_CHANGE_VERIFIED | MessageKit 已有 receipt/cursor/anchor/closure tests；本阶段不虚构 server ACK contract |
| 100 | NO_CHANGE_VERIFIED | PhotoPicker 已有 selection policy、媒体回调和 temporary resource contract tests |
| 101 | NO_CHANGE_VERIFIED | ImageEditor/FilterCamera 已有 lifecycle/capture generation 与资源释放路径，未引入新 camera protocol |
| 102 | NO_CHANGE_VERIFIED | VideoEditor/MediaViewer 已有 export/cancel/player observer 边界；完整 AV runtime 仍需宿主验证 |
| 103 | NO_CHANGE_VERIFIED | BLE/Device/Motion/Location 已有权限、delegate、generation 或 session owner；硬件断线必须由真机确认 |
| 104 | NO_CHANGE_VERIFIED | RichText cache key 已包含 font/theme/locale/width/scale/content-size，保持 SnapKit/native layout 分工 |
| 105 | NO_CHANGE_VERIFIED | Storage/DB/Configuration 已有 atomic write、cache budget、account/config scope；没有无授权删除数据的改动 |
| 106 | NO_CHANGE_VERIFIED | Router/route host 已使用 typed deep-link/notification request，保持一次消费和 scene target 规则 |
| 107 | NO_CHANGE_VERIFIED | Extension/widget/app-intent target 继续使用 extension-safe boundary；未把 UIApplication-only API 引入共享 Core |
| 108 | CODE_DONE | 由当前 SPM graph 生成 170 个 product row：167 library + 3 executable，字段覆盖 public/dependency/lifecycle/scene/privacy/resource/boundary/tests |
| 109 | CODE_DONE | PTLayoutCore 超过 2000 行后按明确的 engine ownership 拆出 `PTLayoutEngine.swift`；不改变 public API，只保留同一 SwiftPM target |
| 110 | CODE_DONE | 复用 `PTClosureClock`、transport/mock/generation primitives，并新增 Core 性能/异步确定性测试入口 |
| 111 | CODE_DONE | 新增 6 个性能 fixture、同设备/同构建/预热/迭代协议，以及 `PTPerformanceSampleSet` median/P95 计算契约 |
| 112 | CODE_DONE | 新增 `PTPerformanceComparator` 回归阈值与 rollback recommendation；未伪造任何设备数据，实际优化决策保留给 trace 结果 |

## 修改文件

- `PooToolsSource/Inspector/MainThreadOperation.swift`
  - 改为真正的异步 `Operation`，closure 在 MainActor 执行，避免后台同步阻塞主队列；保留原内部初始化方式。
- `PooToolsSource/Inspector/MainThreadAsyncOperation.swift`
  - 复用新的生命周期实现，不再重复创建无完成状态的 Task。
- `PooToolsSource/C7Collector/C7CollectorVideo.swift`
  - display link 改为按需创建，增加显式 `stop()` 并释放 RunLoop 所有权。
- `PooToolsSource/C7Collector/C7CollectorCamera.swift`
  - `stopRunning()` 收口 video collector 停止路径。
- `PooToolsSource/PToolsUIFoundation/PTUIKitSceneResolver.swift`
  - 增加 canonical `activeWindow(in:)`。
- `PooToolsSource/PToolsConstraintLayout/PTLayoutEngine.swift`
  - 承载 PTLayout prepare/activate/update/resolve/rollback engine，避免 Core 单文件超过 hard-limit；内部 ownership 仅提升到 module-internal，不新增 public API。
- `PooToolsSource/PToolsConstraintLayout/PTLayoutCore.swift`
  - 保留 public contracts、reference、transaction 和 store 类型；与 engine 仍处于同一 SwiftPM product。
- `PooToolsSource/Core/PTUtils+SceneConcurrency.swift`
  - `PTSceneContext` 优先委派低层 scene resolver。
- `PooToolsSource/Category/AutoScale+PTEX.swift`
  - 无 view 参数的兼容缩放 API 优先使用活动 scene window，再回退到主屏幕元数据。
- `PooToolsSource/ScrollBanner/PTBannerView.swift`
  - 保持单一 cancellable auto-scroll owner；reload/切回页面继续沿 stable row identity 恢复 anchor。
- `PooToolsSource/PToolsCore/PTPerformanceBaseline.swift`
  - 新增确定性的样本、median/P95、阈值比较和回退建议 value API。
- `Tests/PooToolsCoreTests/PTPerformanceBaselineTests.swift`
  - 覆盖样本统计、通过和 P95 回归判定。
- `Scripts/CI/generate_pt601_v1_risk_inventory.py`
  - 生成风险记录和 source digest。
- `Scripts/CI/generate_pt601_v1_product_coverage.py`
  - 从 SPM graph 生成 170 product coverage rows。
- `Scripts/CI/validate_pt601_v1_phase_e_contract.py`
  - 阶段 E 静态契约 gate。
- `Data/pt601-v1-risk-inventory.json`
  - 当前 1444 个 Swift 文件、467 条分类审计记录；不把记录数量当 bug 数。
- `Data/pt601-v1-product-coverage.json`
  - 167 library + 3 executable 的静态覆盖矩阵。
- `Data/pt601-v1-performance-fixtures.json`
  - 冷启动、滚动、布局、图像、相机、MessageKit 六类性能 fixture，全部等待 `PENDING_JAX` 证据。

## 已运行检查

```text
PASS: python3 -m py_compile 阶段 E 生成器和 validator
PASS: python3 Scripts/CI/generate_pt601_v1_risk_inventory.py
PASS: python3 Scripts/CI/generate_pt601_v1_product_coverage.py
PASS: python3 Scripts/CI/validate_pt601_v1_phase_e_contract.py
PASS: python3 Scripts/Example/validate_demo_coverage.py --check
PASS: python3 Scripts/CI/validate_pt601_v1_layout_contract.py
PASS: python3 Scripts/CI/validate_pt601_v1_tree_picker_contract.py
PASS: xcrun --sdk iphonesimulator swiftc -parse 阶段 E 变更的 Swift source set
PASS: PToolsCore performance contract source/type checks（具体 test execution 仍以 Xcode/SwiftPM host 为准）
PASS: git diff --check
```

完整 SwiftPM manifest、UIKit target、consumer matrix、Xcode、Archive、真机和性能数据没有在当前受限环境中冒充通过；性能 fixture 的六组 `baseline/current` 均保持 `null`/`PENDING_JAX`，必须由 Jax 在同设备同构建条件下填写。

## 真机检查清单（待 Jax）

1. Inspector 操作队列在后台添加、主线程执行、取消和连续操作时不提前标记完成、不死锁。
2. C7 相机停止、录制完成、播放预览反复进入/退出，display link 不残留，视频预览不被意外提前停止。
3. 多 scene、iPad split、旋转和外屏下 AutoScale/Overlay/Debug/Navigation/Picker 取到正确 window。
4. Banner 手动拖动、自动轮播、刷新、切回首页、数据重排后的稳定 anchor。
5. 逐一执行 6 个 performance fixture，记录 Xcode/SDK/device/OS/build/iterations/P50/P95/memory；若 comparator 判定 regression，再决定回退或继续调整。
