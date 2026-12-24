# PTools 6.0 PT6-001～200 基线

状态：实施分支基线（不是 GA 或真机验收报告）  
日期：2026-12-22  
执行分支：`pt6-001-200-swiftpm`  
计划来源：`PTools_PT6_001_200_DEPRECATED_001_100_Master_Plan_V1(1).md`

## Git 基线

| 项目 | 结果 |
| --- | --- |
| 最新 master HEAD | `408f26a289acd1c11b5d830ced898b2482c8c88e` |
| 计划文档引用的旧基线 | `b5ff8a9739543465d0c45bcd2b6c9c8009fc9452` |
| 实施分支起点 | `408f26a289acd1c11b5d830ced898b2482c8c88e` |
| 工作树 | 原始 `/Users/jax/ST/PTools` 在核对时干净；实施副本由本分支独立维护 |
| 5.69.x tag | 当前本地 refs 未发现 `5.69*` tag |
| `release/5.69` | 当前 refs 未发现；本轮不擅自创建或推送发布分支 |
| 发布远端 | 不在本轮创建 tag、发布或推送 |

原始仓库位于当前执行环境的只读边界之外，因此分支和后续提交先落在执行副本；原始目录没有被改写。把提交迁回原仓库前需要在可写的 PTools checkout 中执行 `git cherry-pick` 或重新建立同名分支。

## Package.swift 现状

`swift package dump-package`（使用本分支的 repo-local SwiftPM scratch/cache）得到：

| 项目 | 数量/结果 |
| --- | ---: |
| SwiftPM products | 174 |
| library products | 168 |
| targets | 212 |
| test targets | 39 |
| macro targets | 1 |
| Swift source ownership entries | 1550 |
| source ownership anomalies | 0 |
| dependency cycles | 0 |
| declared platforms | iOS 17、macOS 14、tvOS 17、watchOS 10、visionOS 1 |
| Package tools version | Swift tools 6.0 |

机器报告位于 `report/spm/inventory/`、`report/spm/audits/` 和 `report/spm/onepass/`。`not_run` 只表示尚未执行对应 consumer build，不是通过。

## 工具链

| 工具 | 当前执行环境 |
| --- | --- |
| Xcode | 27.3 (`27C47`) |
| Swift | 6.4.4 |
| iOS Simulator SDK | 27.3 |
| 最低 iOS | 17.0 |
| `VERSION` | 6.0.0-dev（6.0 SwiftPM-only 开发基线） |

## 并发编译策略

- 已核对 `Package.swift`：Swift tools 6.0；已启用 `StrictConcurrency` 的 target 按 manifest 逐项审计。
- 新增 `Scripts/CI/pt6_swiftpm_env.sh` 与 `pt6_swiftpm.py`，将 SwiftPM cache、scratch、Clang module cache 和 Swift module cache 固定到 `.build/pt6-swiftpm/`。
- 当前受限执行环境默认使用 `--disable-sandbox` 仅为使 Package manifest/audit 可重现；在正常 CI 上可设置 `PT6_SWIFTPM_DISABLE_SANDBOX=0` 恢复 SwiftPM sandbox。

## 明确未完成

- iOS Simulator Debug/Release 全量 consumer matrix 尚未作为本轮基线通过。
- 真机、宿主回归、archive、隐私报告和正式发布 tag 按 Jax 要求留待后续验收。
- PT6-DEPRECATED-001～100 不属于本轮请求，保持独立台账，不以 PT6-001～200 进度代替。
