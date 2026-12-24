# PT601-V1 阶段 A 实施状态

- 计划范围：`PT601-V1-001～017`、`PT601-V1-125～128`
- 基线：`master@9194bed5b854db037aab1812ce176667c1f73cc5`
- 保护 tag：`6.0.0@4eb621ff583cb9ffb6f12a5a605ef81a31e18888`
- 版本文件：仍为 `6.0.0`；`6.0.1` 版本值留到阶段 F
- 验证边界：Xcode、consumer build、Archive、真机和性能由 Jax 验证，本文件不将其记为通过

## 汇总

| 结果 | 数量 |
| --- | ---: |
| CODE_DONE | 14 |
| NO_CHANGE_VERIFIED | 7 |
| TODO | 0 |
| BLOCKED | 0 |

阶段 A 的代码闭环为 **21/21**；全计划累计为 **21/128**。阶段 A P0 剩余 **28** 项，主要位于 ConstraintLayout、TreePicker 及发布门禁阶段。

## 关键修改

- `PTHTTPFilePortal`：token 先做长度/有效期预算校验，再做不窄化的 constant-time bytes 比较；保留 query token 只用于 index bootstrap。
- `PToolsUIFoundation`：新增 `PTUIKitSceneResolver`，集中维护 scene 排序和 persistentIdentifier tie-break。
- `PTSceneContext`：保留原公开 facade，委托给窄 UIKit owner；Overlay 和 DebugStudioBridge 不再隐式导入 `ptools`。
- `PToolsAudio`：显式依赖 `PToolsLogging`，录音/播放错误使用 `.media` + `.privateData` 日志策略，cleanup/identity guard 不变。
- `PooToolsInput`：不再强制 PhoneNumberKit；`ptools` 不再强制 IQKeyboardManagerSwift；SnapKit 保持不变。
- 移除已确认无 Swift source/target consumer 的 `swift-protobuf` package pin；CryptoSwift 保留为 Demo 直接使用的 host dependency。
- 新增 HTTP token policy XCTest fixture、阶段 A 静态 contract 和 6.0.1 V1 baseline generator。

## 静态证据

- `python3 Scripts/CI/generate_pt601_v1_baseline.py`：PASS，live SwiftPM `products=170`、`targets=210`。
- `python3 Scripts/CI/audit_spm_target_graph.py --strict`：PASS，`targets=210 products=170 sources=1539 anomalies=0 cycles=0`。
- `ruby Scripts/report_spm_dependency_graph.rb`：PASS，当前 target dependency graph 已刷新。
- `python3 Scripts/CI/audit_spm_symbol_ownership.py --strict`：PASS，`open=0`。
- `python3 Scripts/CI/validate_pt601_v1_phase_a.py`：PASS，portal/optional dependencies/scene owner/audio logging/ownership 均闭环。
- `python3 -m py_compile Scripts/CI/generate_pt601_v1_baseline.py Scripts/CI/validate_pt601_v1_phase_a.py`：PASS。
- HTTP token policy fixture 已加入 `Tests/PToolsHTTPFilePortalTests/`，尚未由本环境执行完整 Xcode/iOS consumer build。

## 未执行与限制

- 未执行 Xcode scheme、iOS Simulator/UIKit host、Archive、签名、真机和性能验证。
- 当前受限环境不能创建 `.git/refs`，因此没有建立本地 `pt601-v1` 分支，也没有 commit/tag/push。
- 现有工作树仍由实施变更组成，保护的 `6.0.0` tag 未移动。

## 任务矩阵

| 任务 | 实施 | 静态 | 证据 |
| --- | --- | --- | --- |
| PT601-V1-001 | CODE_DONE | PASS | `Data/pt601-v1-baseline.json` 与生成器 |
| PT601-V1-002 | CODE_DONE | PASS | bounded token comparator |
| PT601-V1-003 | CODE_DONE | PASS | validate-before-compare 顺序与预算 |
| PT601-V1-004 | NO_CHANGE_VERIFIED | PASS | route authorization contract |
| PT601-V1-005 | NO_CHANGE_VERIFIED | PASS | expiry/cookie/stop lifecycle review |
| PT601-V1-006 | NO_CHANGE_VERIFIED | PASS | normalized path/symlink/atomic upload review |
| PT601-V1-007 | CODE_DONE | PASS | HTTP token policy XCTest fixture |
| PT601-V1-008 | CODE_DONE | PASS | live target/product/dependency graph |
| PT601-V1-009 | CODE_DONE | PASS | PooToolsInput target edge removed |
| PT601-V1-010 | CODE_DONE | PASS | ptools IQKeyboardManager target edge removed |
| PT601-V1-011 | CODE_DONE | PASS | optional host integration documentation |
| PT601-V1-012 | NO_CHANGE_VERIFIED | PASS | SnapKit declarations/imports preserved |
| PT601-V1-013 | NO_CHANGE_VERIFIED | PASS | CryptoSwift remains Demo-only direct use |
| PT601-V1-014 | CODE_DONE | PASS | unused swift-protobuf pin removed |
| PT601-V1-015 | NO_CHANGE_VERIFIED | PASS | Demo direct dependency validator |
| PT601-V1-016 | NO_CHANGE_VERIFIED | PASS | active SwiftPM fallback scan |
| PT601-V1-017 | CODE_DONE | PASS | baseline/API/product/target snapshot |
| PT601-V1-125 | CODE_DONE | PASS | DebugStudioBridge direct UIFoundation ownership |
| PT601-V1-126 | CODE_DONE | PASS | shared scene resolver owner |
| PT601-V1-127 | CODE_DONE | PASS | PToolsAudio recording logger edge |
| PT601-V1-128 | CODE_DONE | PASS | PToolsAudio playback logger edge + strict audit |
