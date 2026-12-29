# PT601-V10-001～064 实施状态

本文件记录 V10 当前源码和静态合同进度。Xcode 完整编译、Archive、真机、宿主消费者和视觉/性能验收由 Jax 执行，不在这里伪记为通过。

## 当前候选

- 计划：`PT601-V10-001..064`
- 版本：`6.0.1`
- 基线 commit：`0cec99d634abfb9493741a666462171d1a726bd2`
- 基线 tree：`a5875dbc7e131900356617fb192a16122df4c7f7`
- 保护 tag：`4eb621ff583cb9ffb6f12a5a605ef81a31e18888`
- commit / push / tag / Actions：本轮不执行
- 外部证据：`PENDING_JAX`

## Phase A：PT601-V10-001～009

已完成源码/静态合同：

- 建立 64 项 V10 task ledger，保留 source/static/unit/consumer/archive/device/external 分层状态。
- 建立 V9 19 项未闭环任务到 V10 的 continuation routing；历史 V9 ledger 不被改写。
- 新增当前 V10 release gate，绑定 candidate SHA、HEAD tree、source digest，区分 FAIL、BLOCKED_ENV、PENDING_JAX。
- 外部证据必须提供 status、sha256、log、sdk、target、capturedAt，并与同一 candidate SHA/tree/digest 匹配；静态字段不能冒充运行结果。
- 修复 Demo coverage 的 verify-only 路径，gate 检查不再改写 tracked reports。
- 增加当前 215 个 Swift 源目录、1456 个 Swift 文件的静态风险 inventory，并把 V9/V10 数据纳入 provenance 输入。
- 修复当前 Debug/Instruments、logging 与 P1 boundary 脚本的 owner/path 漂移：运行时采样统一指向 `PooToolsSource/PToolsDebugRuntime`，Network 边界统一指向 `PToolsNetworkCore`；历史 ledger/旧审计报告保持原始证据不改写。
- 统一入口 `Scripts/CI/validate_pt601_release_gate.py` 现在转发到 V10 gate；历史 gate 仍保留为历史检查脚本。
- API diff contract 纳入当前 gate；UIKit 的合法 unavailable coder/availability 保护不作机械删除。

## 已执行命令

```text
PASS [PT601_V10_CONTRACT] tasks=64 version=6.0.1 protectedTag=true
PASS [PT601_V10_INVENTORY] directories=215 swiftFiles=1456
PASS [PT601_SPM_GRAPH] targets=214 acyclic=true foundation-boundaries=true
PASS [PT601_FOUNDATION_PRODUCTS] products=5 source-only registry
PASS Demo registry / Factory Gate
PASS PT601 V9 behavior crosswalk (routes exist; execution remains NOT_RUN)
PASS PT6 public API diff contract
git diff --check: PASS
```

当前 V10 gate 的静态检查已通过，结果仍为 `PENDING_JAX`，因为工作树有本轮改动，且 consumer/Archive/runtime/device 证据尚未由 Jax 提供。

## Phase B：PT601-V10-010～025

已完成源码/静态合同：

- Inspector 本机入口现在启动显式 scene-scoped Runtime；`ViewHierarchyRoot` 调用同一 bounded collector，并与本机 typed adapter 共用 registry。
- registry 记录 `ObjectIdentifier`、父节点、session 生命周期，非法 frame/截断节点不会被认领；本机 alpha/hidden 编辑复用同一 typed mutation contract。
- Snapshot 图校验、预算/privacy fail-closed、stable signature、Studio wire signature 分离、高亮 owner token 和 scene 过滤已落地。
- Inspector-only Core/Runtime/UI 已移除 `ptools` 直接和传递依赖；224 个历史 umbrella import 已清零，改为显式模块或 Inspector-local owner；新增 Inspector 自有菜单、logger 和 `Bundle.module` 资源边界。
- LegacyUI package/target、旧 consumer host target、旧 scheme 和旧 Inspector export shell 已移除；consumer fixture 已重生成。

Inspector owner 与扩展语义审计已完成源码/静态闭环：

- 新增 `Data/pt601-v10-inspector-owner-audit.json`，对当前 306 个 Inspector Swift 文件逐文件给出 owner、保留/内部化决定和 rationale；历史 V9 的 315 行审计不被改写。
- 历史 41 个 `@retroactive` signal 已全部移除；UIKit/MapKit 选项列表集中到 `InspectorUIKitOptionCatalog`，Inspector-only framework extension 已内部化，当前 Inspector 没有 `import ptools` 或 framework `public extension` 残留。
- V10-025 的本机/Studio行为测试、独立 consumer 编译和视觉验证仍由 Jax 执行；这属于外部验证边界，不再作为源码 owner 审计的未完成项。

## Phase C：PT601-V10-026～032

源码/静态合同已完成：Auth session/credential epoch 与 bounded state stream、Calendar checked continuation/权限结果、NFC session generation、Ping monotonic timing、DocumentPicker exact-once lifecycle 均已更新。对应 unit、Xcode、Archive、真机证据仍为 `PENDING_JAX`。

## Phase D：PT601-V10-033～047

源码/静态合同已完成：LivePhoto/AVFoundation callback gate、图片/GIF/时间/数值预算、AppIntegrity continuation gate、HeartRate late-frame generation fence 和系统服务边界已处理。未把外部设备行为写成 PASS。

## Phase E：PT601-V10-048～057

源码/静态合同已完成：

- state stream 使用有限 latest buffer；Database、Transfer、Sync、Realtime/WebSocket ordered event 在 overflow 时显式结束订阅或要求 resync，不静默伪造完整事件序列。
- DebugNetwork 默认入口保持 lossless，bounded UI/Studio 入口限制上界并回读 authoritative snapshot；Observability duplicate durable ID 明确拒绝。
- Dictionary 唯一性全表已补 invariant/duplicate rejection；continuation/detached 静态审计结果为 `checked=75, unsafe=0, detached=46, unchecked=82`。
- V9 behavior crosswalk 通过，已完成的 V8 QR/refresh/media/map/crash 路径没有重复改写。

## Phase F：PT601-V10-058～064

源码/静态交接已完成：Demo registry/factory gate、SPM consumer fixture、LegacyUI 清理、统一 release gate、Inspector semantic evidence 和独立 V10 handoff 已更新。新增 `Data/pt601-v10-v9-closure-evidence.json`，对 V9 19 个历史 `IN_PROGRESS` 项逐项指向 V10 successor，19/19 已完成 source/static closure，且历史 V9 ledger 保持不变。V10-058/059/062 的宿主、长 CJK、Gallery 视觉和完整消费矩阵由 Jax 验证。

## 当前验证边界

已执行并通过：

```text
PT601_V10_CONTRACT
PT601_SPM_GRAPH (targets=214, acyclic=true, foundation-boundaries=true)
PT601_FOUNDATION_PRODUCTS
Demo registry / Factory Gate
PT601 V9 behavior crosswalk
PT601 V10 semantic evidence (Inspector owner + V9 closure)
PT6 public API diff contract
audit_spm_symbol_ownership.py --strict
Debug/Instruments, logging migration/dependency and P1 boundary contracts
git diff --check
```

SwiftPM target build 在当前受限环境被 `PackageDescription` ModuleCache `Operation not permitted` 阻塞，不能作为源码失败结论；Xcode 全量编译、Archive、consumer matrix、运行时和真机验证保持 `PENDING_JAX`。不执行 commit、push、tag 或 GitHub Actions。
