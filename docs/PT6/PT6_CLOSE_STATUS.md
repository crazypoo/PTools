# PT6-CLOSE-001～100 实施状态（历史）

> **历史记录，已被 `PT6-V6-001～088` supersede。** 本文件保留 close 阶段的审计轨迹；其中描述
> 的旧 Pod、旧兼容入口和“下一阶段”不代表 PTools 6.0.0 当前状态。当前状态以
> `PT6_V6_001_088_IMPLEMENTATION_STATUS.md` 和 `Data/pt6-v6-status.json` 为准。

基线：`master` / `0d5ce4e08f4aded18204974372897353a710fa3f`  
当前阶段：已完成历史阶段 A；后续已由 PT6-V3-001～060 收口
更新时间：2026-12-23（UTC+8）

## A 阶段：基线、政策与审计证据

已完成 10/10 个代码/文档工作包。`PT6-CLOSE-001` 的远端 fetch 受当前托管沙箱禁止写入 `.git/FETCH_HEAD` 影响，因此该项的验证状态保留为 `BLOCKED`；本地 `master`、`origin/master`、HEAD、工作区状态和最近提交已完成读取核对。

| ID | code_status | verification_status | 结果 |
| --- | --- | --- | --- |
| 001 | CODE_DONE | BLOCKED | 已核对本地 refs；fetch 受沙箱 `.git` 写权限限制 |
| 002 | CODE_DONE | STATIC_PASS | 发布政策改为 SwiftPM-only，CocoaPods 仅历史回滚资料 |
| 003 | CODE_DONE | STATIC_PASS | 新状态台账拆分 code / verification，不把旧台账当运行证明 |
| 004 | CODE_DONE | STATIC_PASS | close audit 固化 Package、lock、Podfile、project 和旧台账证据 |
| 005 | CODE_DONE | STATIC_PASS | 审计脚本分类 Podspec、Podfile、旧宏、脚本和 workflow 引用 |
| 006 | CODE_DONE | STATIC_PASS | 保留 885/434 旧审计记录为证据，不将其当删除 allowlist |
| 007 | CODE_DONE | STATIC_PASS | 由 `swift package dump-package` 生成产品/target/依赖证据 |
| 008 | CODE_DONE | STATIC_PASS | 记录 Demo import、直接 PTools Pod 声明和工程包引用状态 |
| 009 | CODE_DONE | STATIC_PASS | 记录 Xcode 27.3、Swift 6.4.4、iOS 17 package floor |
| 010 | CODE_DONE | STATIC_PASS | scope 固定为 PTools 分发、Demo PTools 迁移和相关门禁 |

## 已落地文件

- `Data/pt6-close-status.json`：PT6-CLOSE 新任务状态源。
- `Scripts/CI/generate_pt6_close_audit.py`：可再生 close audit，不会把未运行项目标记为通过。
- `report/pt6-close/PT6_CLOSE_AUDIT.json`：本阶段生成的机器证据。
- `docs/PT6/PT6_RELEASE_POLICY.md`、`docs/PT6/PT6_RC_READINESS.md`：SwiftPM-only 当前政策。

## 历史基线事实

- 本阶段开始时仍发现根 `PooTools.podspec`、Demo 的 PTools Pod 声明、Podfile.lock 中的 PTools 记录，以及 Package.swift 中的 `POOTOOLS_COCOAPODS` 宏。
- Demo 工程尚未接入本地 Swift Package，现有 scheme 仍引用 Pods aggregate；B/C 阶段会修复，其他第三方 Pods 保留。
- 原 `PT6-001～200` 与 `PT6-DEPRECATED-001～100` 的历史状态没有被自动改成 VERIFIED。

下一阶段：B/C（PT6-CLOSE-011～030），切换 Demo 的 PTools 依赖、补充明确 imports、保持现有 Demo 功能并固化 package graph。
