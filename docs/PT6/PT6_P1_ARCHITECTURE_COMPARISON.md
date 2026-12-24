# PT6 P1 架构边界对比证据

- 生成时间：`2026-12-23T22:32:52+08:00`（Asia/Shanghai）
- source revision：`cf460c81864b6fd0a1c7bbc843239cf228518250`
- sourceInputsDigest：`f2e5ee1f689f7bdc7ab5089ea251346876af4485df488e53bbdced6186b86ffa`

## 当前闭环

| 区域 | P1 目标 | 当前实现 |
| --- | --- | --- |
| Network model | typed core 不依赖旧 codec | `PToolsNetworkModelCore` 只保留 `PToolsCore` / `PToolsModelCore`；旧适配器位于 `PooToolsNetwork` |
| PhotoPicker | 实例配置、唯一终态、资源回调隔离 | `PTMediaPickerOutcomeStatus` + `operationID` + exactly-once 终态门；控制器提供实例级资源回调 |
| Security | 统一查询规则、错误与并发边界 | `PToolsSecurityCore` 提供共享 query builder；两个门面各自串行保护 Security 操作 |
| Debug / Release | Debug 工具不进入 Release | FLEX / InAppViewDebugger / LookinServer 仅 Debug；`PooToolsAll` 的开发聚合策略已显式记录 |
| Stability | deterministic tests and existing lifecycle guards | Network fixture/race tests、PhotoPicker policy/outcome tests、Banner/TabBar/MessageKit existing regression suites remain registered |

## 验证边界

本报告只记录源代码和静态架构证据。SwiftPM/Xcode 编译、Archive、权限弹窗、PhotoKit/iCloud、Face ID、真实网络和多 Scene 真机行为由 Jax 执行。
