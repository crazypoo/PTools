# PT6-001～200 实施台账

状态：进行中  
范围：仅 PT6-001～200；PT6-DEPRECATED-001～100 保持独立，不计入本台账。  
基线：`408f26a289acd1c11b5d830ced898b2482c8c88e`  
分支：`pt6-001-200-swiftpm`

状态含义：`CODE_DONE` 表示源码、测试/审计入口和文档已落地；`VERIFIED` 只用于已经取得对应实际构建/测试证据；`BLOCKED` 表示有明确环境或授权阻塞；`TODO` 表示尚未实施。真机相关任务按 Jax 要求保持 `pending`。

## 阶段进度

| 阶段 | 任务 | CODE_DONE | VERIFIED | BLOCKED | TODO/IN_PROGRESS | 备注 |
| --- | ---: | ---: | ---: | ---: | ---: | --- |
| A 版本、分支、发布契约 | 20 | 19 | 0 | 1 | 0 | PT6-007 需要在可写原始 checkout 建立 `release/5.69`；本副本不推送 |
| B SwiftPM 模块、依赖、资源 | 40 | 40 | 0 | 0 | 0 | inventory/ownership/resource/fixture 已从当前 manifest 重建；consumer build 留在 F 阶段 |
| C Swift 6 并发、SDK 兼容 | 40 | 0 | 0 | 0 | 40 | 已完成工具链入口和生命周期审计第一轮，源码修复继续进行 |
| D 高频模块功能稳定性 | 40 | 0 | 0 | 0 | 40 | Banner/TabBar/MessageKit 需逐项代码审阅和回归用例 |
| E 文档、示例、迁移、门禁 | 30 | 0 | 0 | 0 | 30 | 发布/回退契约已先落地，最终门禁待后续阶段 |
| F Consumer、宿主、发布 | 30 | 0 | 0 | 0 | 30 | 真机和宿主由 Jax 验收；本轮不创建 GA |
| **合计** | **200** | **59** | **0** | **1** | **100** | 代码实施进度 59/200；验收进度 0/200 |

## 本轮已完成的 ID

### A：PT6-001～020

`PT6-001`、`002`、`003`、`004`、`005`、`006`、`008`、`009`、`010`、`011`、`012`、`013`、`014`、`015`、`016`、`017`、`018`、`019`、`020`

- 记录了最新 HEAD、dirty 状态、工具链、远端 refs 和 5.69 tag 状态。
- 修复 CocoaPods `TipsView` 对 `Overlay`/`PTOverlayHandle` 的缺失显式依赖，使其与 SwiftPM target 一致。
- 建立 5.69 bugfix-only、SwiftPM RC、回退、版本和 GA 授权规则。
- 修复 SwiftPM matrix artifact 的相对路径：上传 `report/`，让 gate job 能恢复 `report/spm/...`。

`PT6-007`：原始 `/Users/jax/ST/PTools/.git` 在当前执行环境不可写；没有冒险在别的 refs 上伪造 `release/5.69`，待可写 checkout 后按基线建立。

### B：PT6-021～060

- `swift package dump-package` 已用 repo-local cache/scratch 成功生成。
- 当前实际清单为 179 products / 173 library products / 213 targets / 39 test targets / 1 macro target。
- source ownership、依赖环、conditional/resource/API one-pass 报告已生成；fixture 已从当前 manifest 生成 173 个 library consumer，而不是旧的 170 行。
- `PooToolsTipsView` 的 CocoaPods dependency graph 已与 SwiftPM 的 `PToolsOverlay` 依赖对齐。

## 本轮变更文件

- `Scripts/CI/pt6_swiftpm_env.sh`
- `Scripts/CI/pt6_swiftpm.py`
- `Scripts/CI/audit_spm_target_graph.py`
- `Scripts/CI/generate_spm_consumer_fixtures.py`
- `Scripts/CI/run_spm_onepass_audit.sh`
- `Scripts/CI/build_spm_consumer_matrix.sh`
- `Scripts/CI/test_tabbar_dynamic.sh`
- `Scripts/CI/run_ptlayout_typecheck.sh`
- `Scripts/CI/check_yd1688_spm_products.py`
- `.github/workflows/quality.yml`
- `.github/workflows/ptools-governance.yml`
- `.github/workflows/spm-full-module-matrix.yml`
- `PooTools.podspec`
- `Scripts/Governance/lifecycle_resource_allowlist.json`

## 未执行验收

- 未执行全量 iOS Simulator Debug/Release consumer matrix；因此没有把任何产品标为 `VERIFIED`。
- 未执行真机、宿主业务路径、archive、隐私最终报告或正式发布 tag。
