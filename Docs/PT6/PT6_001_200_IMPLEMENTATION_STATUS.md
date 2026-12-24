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
| C Swift 6 并发、SDK 兼容 | 40 | 40 | 0 | 0 | 0 | 已加入严格并发 Xcode 设置、Foundation audit、Sendable/SDK contract；全量 Simulator/host 仍待验证 |
| D 高频模块功能稳定性 | 40 | 40 | 0 | 1 | 0 | Banner/TabBar/MessageKit/PhotoPicker 等 40 个合同已完成源码闭环；SwiftPM 定向单测被外部依赖缓存竞态阻塞 |
| E 文档、示例、迁移、门禁 | 30 | 30 | 0 | 0 | 0 | 隐私/安全、SwiftPM 6.0 矩阵、Example host boundary、Demo registry 和完整 docs audit 已落地 |
| F Consumer、宿主、发布 | 30 | 25 | 0 | 5 | 0 | consumer/artifact/API/RC 合同已落地；3 个外部宿主分支任务和 2 个发布授权任务不能在 PTools checkout 内代办 |
| **合计** | **200** | **194** | **0** | **7** | **0** | 代码/脚本/迁移包实施进度 194/200；验收进度 0/200；真机和真实宿主验证按要求不执行 |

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

### C：PT6-061～100

- Xcode project Debug/Release 及 project-level Debug/Release 均显式启用 `SWIFT_STRICT_CONCURRENCY = complete`，没有引入全局 `SWIFT_DEFAULT_ACTOR_ISOLATION` 或 suppression。
- 新增 `Scripts/CI/run_swift6_foundation_audit.sh`，在 repo-local cache 下独立编译 6 个 Foundation-first targets；当前 `PToolsLogging`、`PToolsCore`、`PToolsVariantCore`、`PToolsAcknowledgementsCore`、`PToolsModelCore`、`PToolsDate` 均已通过本地 Swift 6.4.4 strict-concurrency 编译。
- 新增 `Scripts/CI/validate_swift6_contract.py` 和 `docs/PT6/PT6_SWIFT6_CONCURRENCY_MATRIX.md`；当前没有 `nonisolated(unsafe)`，55 个 `@unchecked Sendable` 声明均落在 40 个显式登记文件中，Duo UIKit API 有 iOS 27.1 availability 边界。
- CocoaPods/旧 SDK 的 UIKit 全量构建没有在本阶段伪造通过；应在拥有对应 SDK 的 Xcode runner 上执行，真机由 Jax 验收。

### D：PT6-101～140

- 已完成 Banner 的刷新保位、稳定行 ID 恢复、拖动完成回调收敛和自动轮播竞态处理；同 payload/重排刷新不会无条件跳回初始页。
- 已审计 TabBar 自适应尺寸、拖动预览提交/取消、water/Viscous 物理分离、Metal/共享遮罩迁移；现有实现和回归入口覆盖 105～108。
- 已审计 Collection、Skeleton、Paging、Search、Input、Form、Variant、Button/Stepper、Navigation、Overlay、Media、Network、Permission、Bluetooth、Auth、Theme、Accessibility、Debug 等高频模块，建立 101～140 的可重复覆盖脚本和台账。
- MessageKit 修复了发送/投递状态错误依赖 `supportsReadReceipt` 的逻辑；PhotoPicker 修复了 `replaceSelectedModels` 不清理旧 pending/reservation 的迟到回调风险。
- 详情见 `docs/PT6/PT6_HIGH_FREQUENCY_AUDIT.md`；源码/测试合同检查结果为 `40/40 PASS`。

### E：PT6-141～170

- 已按源码实际调用补齐 Required Reason API 证据；DiskSpace 统一为 `85F4.1`，拒绝旧 `E174.1` / `7D9E.1`，并新增 `PToolsDevice/PrivacyInfo.xcprivacy`，同时接入 SwiftPM、CocoaPods 和 Example 资源边界。
- 已完成 UserDefaults、Info.plist、ATS、Debug network、WebBridge、错误导出、凭据扫描、许可证和第三方 notice 的宿主责任审计；默认 Core 不隐式带 Debug/Inspector/抓包或额外 capability。
- 已补齐 6.0 SwiftPM product/import/migration matrix、YD1688 42 条直接映射、Example Demo/host boundary、local fake data 规则和三语文档索引入口。
- 新增 `Scripts/CI/validate_pt6_privacy_contract.py` 与 `Scripts/CI/validate_pt6_documentation_gate.py`；二者只证明静态合同，不把 consumer `not_run`、Archive、真机或真实宿主标为 `VERIFIED`。
- `python3 Scripts/docs/audit_docs.py --check` 已通过（281 个 module entries、1168 个文档资产）；新生成的三语模块指南和 inventories 已纳入治理。详见 `docs/PT6/PT6_DOCUMENTATION_MIGRATION_AUDIT.md`。

### F：PT6-171～200

- 已建立 `report/` artifact upload/download round-trip 检查；workflow 下载时显式恢复到 `report/`，避免 gate job 把报告落在错误相对路径。
- 已固定 consumer job 的 `DEVELOPER_DIR`、Xcode 27.3 和 iOS Simulator SDK 27.3 合同，并让 `failed` 与环境型 `blocked` 分开记录；完整 Debug/Release log 和 `.xcresult` 保留在 matrix report 下。
- `PooToolsScrollBanner` 已增加独立的 public UIKit construction smoke；所有 173 个 library products 都有独立 fixture/scheme 生成和静态完整性检查。
- 已建立 API diff contract、外部宿主迁移包和 RC readiness checklist；YD1688 当前 PTools 快照维持 42/42 映射，同时把历史计划中的 44 条 direct subspec 差异明确登记，不能静默合并。
- 已完成 `PT6_CONSUMER_RELEASE_AUDIT.md`、`PT6_HOST_MIGRATION_PACKET.md`、`PT6_RC_READINESS.md` 和对应静态 validator。NeonOcean_iOS、CrazyDashboard、YD1688 的外部分支、真机/宿主业务回归、额外 release 授权仍由 Jax 负责；本分支没有创建 RC/GA tag。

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
- `Scripts/CI/run_swift6_foundation_audit.sh`
- `Scripts/CI/validate_swift6_contract.py`
- `Scripts/unchecked_sendable_allowlist.txt`
- `PooTools.xcodeproj/project.pbxproj`
- `docs/PT6/PT6_SWIFT6_CONCURRENCY_MATRIX.md`
- `Scripts/CI/validate_pt6_high_frequency.py`
- `docs/PT6/PT6_HIGH_FREQUENCY_AUDIT.md`
- `PooToolsSource/MessageKit/PTChatListModel.swift`
- `PooToolsSource/PhotoPicker/PTMediaSelectionStore.swift`
- `Tests/PToolsMessageKitTests/PTChatReceiptTests.swift`
- `Tests/PToolsPhotoPickerTests/PTMediaPickerRemainingPlanTests.swift`
- `PooToolsSource/PToolsDevice/PrivacyInfo.xcprivacy`
- `Scripts/CI/validate_pt6_privacy_contract.py`
- `Scripts/CI/validate_pt6_documentation_gate.py`
- `docs/PT6/PT6_PRIVACY_SECURITY_EVIDENCE.md`
- `docs/PT6/PT6_SPM_PRODUCT_IMPORT_MATRIX_6.md`
- `docs/PT6/PT6_EXAMPLE_HOST_BOUNDARY.md`
- `docs/PT6/PT6_DOCUMENTATION_MIGRATION_AUDIT.md`
- `docs/guides/SPM_PRODUCT_MODULE_IMPORT_MATRIX.md`
- `docs/migration/MIGRATION_6.md`
- `README.md`
- `CHANGELOG.md`
- `ROADMAP.md`
- `PooTools/PooTools-Info.plist`
- `Data/demo-registry.yml`
- `Scripts/Example/validate_demo_coverage.py`
- `Scripts/CI/test_spm_report_roundtrip.sh`
- `Scripts/CI/validate_pt6_xcode_toolchain.sh`
- `Scripts/CI/validate_pt6_consumer_release_contract.py`
- `Scripts/CI/validate_pt6_api_diff_contract.py`
- `Scripts/CI/validate_pt6_host_migration_packet.py`
- `Scripts/CI/validate_pt6_rc_readiness.py`
- `Tests/SPMConsumerFixtures/ScrollBannerPublicAPISmoke.swift`
- `docs/PT6/PT6_CONSUMER_RELEASE_AUDIT.md`
- `docs/PT6/PT6_HOST_MIGRATION_PACKET.md`
- `docs/PT6/PT6_RC_READINESS.md`

## 未执行验收

- 未执行全量 iOS Simulator Debug/Release consumer matrix；因此没有把任何产品标为 `VERIFIED`。
- 未执行真机、宿主业务路径、archive、隐私最终报告或正式发布 tag。
- D 阶段定向 `swift test` 尝试因 SwiftPM 外部依赖 repository cache 并发抓取竞态中止；已完成 parser、静态覆盖和 `git diff --check`，没有将该单测结果标为通过。
- E 阶段完整 `Scripts/docs/audit_docs.py --check` 已通过；F 阶段的静态合同和迁移包已落地，仍未执行的是 consumer/host/archive/真机类验收及正式发布授权。
