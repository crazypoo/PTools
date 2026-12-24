# PT601-V1 阶段 D 状态｜Network / Model / Permission / Application Links

- 计划范围：PT601-V1-069～085
- 阶段结果：CODE_DONE 8、NO_CHANGE_VERIFIED 9、TODO 0、BLOCKED 0
- 累计代码闭环：89/128
- P0 剩余：5
- sourceRevision：`9194bed5b854db037aab1812ce176667c1f73cc5`
- 工作树：未创建提交；本阶段变更继续保留在当前工作树，提交/合并/tag 由 Jax 决定。

## 实施结果

| 任务 | 结论 | 主要证据 |
|---|---|---|
| 069 | NO_CHANGE_VERIFIED | 已完成 Network facade、NetworkCore、model bridge、cache/download/upload 与 lifecycle 的边界盘点，未发现需要重写的所有权冲突 |
| 070 | CODE_DONE | `PTNetworkExecutor` 新增可选 `PTNetworkTransport` 注入 seam；默认仍走既有 `Network` facade |
| 071 | CODE_DONE | 新增公开 `PTNetworkRequestIdentity`，规范化 method/body/header/response type，并保护 token、cookie、locale 等语义请求头 |
| 072 | NO_CHANGE_VERIFIED | 既有 `PTNetworkAuthRefreshCoordinator` 已实现单 refresh 协调；`PTRetryPolicy` 已阻止无幂等键的 unsafe method 重试 |
| 073 | NO_CHANGE_VERIFIED | 下载、上传、缓存和 request lifecycle 已由既有扩展分层负责，未把 UI 或缓存策略混入 headless transport |
| 074 | NO_CHANGE_VERIFIED | `PToolsNetworkCore` 保持 Foundation-only 传输边界；UIKit/Alamofire 不进入该 target |
| 075 | CODE_DONE | 新增 `PTNetworkJSONValueBridge`，显式区分精确 `PTJSONValue` 与历史 `PTCoreJSONValue` 数值语义 |
| 076 | CODE_DONE | 网络 model bridge 提供 named encode/decode 入口，避免调用点依赖同名 alias |
| 077 | NO_CHANGE_VERIFIED | response path selection 保持显式路径与 typed error，不恢复 `data/result/payload` 猜测分支 |
| 078 | NO_CHANGE_VERIFIED | canonical permission implementation 仍归 `PToolsPermissionCore`，旧 PermissionCore 仅保留兼容边界 |
| 079 | CODE_DONE | `PTPermission.requestStatus()` 增加 MainActor-owned single-flight，合并并发系统权限请求 |
| 080 | CODE_DONE | `PTApplicationCatalogValidator` 与 `PTApplicationCatalog.validationIssues` 建立内置目录结构校验入口 |
| 081 | CODE_DONE | scheme 必须符合结构约束，fallback URL 必须具备 scheme；不宣称设备已安装或可打开 |
| 082 | CODE_DONE | 目录 identifier 重复会报告 issue，路径 query item 继续按 key 确定性排序 |
| 083 | NO_CHANGE_VERIFIED | `PTDebugSessionOwnerLedger` 已保证首个 owner 激活、最后 owner 释放共享诊断资源 |
| 084 | NO_CHANGE_VERIFIED | `PTStudioPrivacyGate` 与 `PTStudioDiagnosticAgent` 已保持脱敏、opt-in，并限制在 DEBUG/iOS 诊断边界 |
| 085 | NO_CHANGE_VERIFIED | UI foundation 继续作为轻量 UIKit/Scene 适配层，不承载 Network/Permission 状态 |

## 修改文件

- `PooToolsSource/NetWork/PTNetworkArchitecture.swift`
  - 添加 SwiftPM 条件下的 Foundation-only transport 注入路径，保留旧 facade 默认行为。
- `PooToolsSource/NetWork/NetworkTypes.swift`
  - 添加公开、可 Hashable/Sendable 的 `PTNetworkRequestIdentity`，并让旧 `RequestKey` 复用同一规范化逻辑。
- `PooToolsSource/NetWork/PTNetworkModelBridge.swift`
  - 添加 `PTNetworkJSONValueBridge`，明确精确模型 JSON 与 Core JSON 的边界。
- `PooToolsSource/PToolsPermissionCore/PTPermissionCore.swift`
  - 添加并发权限请求 single-flight。
- `PooToolsSource/PToolsAppz/PTApplicationLink.swift`
  - 添加目录 issue 类型、结构校验和 scheme/fallback policy。
- `PooToolsSource/PToolsAppz/PTApplicationCatalog+All.swift`
  - 暴露内置 catalog 的 `validationIssues`。
- `Tests/PToolsNetworkTests/PTNetworkPhaseDTests.swift`
  - 覆盖 transport seam、request identity 和 JSON bridge。
- `Tests/PToolsApplicationLinksTests/PTApplicationLinksContractTests.swift`
  - 覆盖 catalog structural validation 与 native→web fallback 顺序。
- `Tests/PToolsPermissionTests/PTPermissionQualityTests.swift`
  - 增加并发请求只触发一次系统 prompt 的契约测试。
- `Data/pt601-v1-network-model-permission-links-fixtures.json`
  - 登记 069～085 共 17 个确定性 fixture；运行时/消费者/真机证据保持 `PENDING_JAX`。
- `Scripts/CI/validate_pt601_v1_phase_d_contract.py`
  - 新增阶段 D 静态契约 gate。

## 已运行检查

```text
PASS: xcrun --sdk macosx swiftc -typecheck PToolsApplicationLinks source set
PASS: xcrun --sdk macosx swiftc -typecheck PToolsPermissionCore source set
PASS: xcrun --sdk macosx swiftc -typecheck PToolsNetworkCore source set
PASS: xcrun --sdk iphonesimulator swiftc -parse 阶段 D Swift source set
PASS: python3 -m py_compile Scripts/CI/validate_pt601_v1_phase_d_contract.py
PASS: python3 Scripts/CI/validate_pt601_v1_phase_d_contract.py
PASS: git diff --check
```

`swift build` 的完整 SwiftPM manifest/模块缓存路径在当前受限环境被 sandbox 拒绝，因此没有把 host build 结果冒充成功；完整 Network target、UIKit/Xcode、消费者工程、Archive、真机和性能对照仍为 `PENDING_JAX`。

## 真机检查清单（待 Jax）

1. 注入 transport 与旧 Network facade 的请求超时、状态码、取消和错误映射。
2. token/cookie/locale 变化时缓存与请求去重不能串账号；unsafe method 只在具备幂等键时重试。
3. 大整数 JSON 在 ModelCore 与旧 Core 路径的业务解码结果。
4. 并发申请相机、通知、麦克风等权限时只出现一次系统弹窗，所有调用方收到相同结果。
5. 应用目录 native scheme、App Store 提示和 web fallback 的真实设备行为。
6. Debug 诊断关闭、Release 构建和隐私脱敏路径。
