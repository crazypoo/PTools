# PT6-141～170 文档、示例、迁移与门禁审计

状态：代码侧、静态证据和完整文档治理已完成；真实宿主、Archive、consumer build 和真机仍按发布清单验收。本文不把 `not_run` 标记成通过。

## 阶段结果

| ID | 落地内容 | 状态 |
| --- | --- | --- |
| PT6-141 | Required Reason API → source owner → manifest 的证据表与静态扫描 | CODE_DONE |
| PT6-142 | DiskSpace 按实际源码使用，统一 `85F4.1`，拒绝 `E174.1` / `7D9E.1` | CODE_DONE |
| PT6-143 | UserDefaults / suite defaults 证据；App Group、MDM、AC6B.1 不在 PTools 源码内假设 | CODE_DONE |
| PT6-144 | 新增 `PToolsDevice/PrivacyInfo.xcprivacy` | CODE_DONE |
| PT6-145 | Storage / Device / Debug target 资源所有权审计；只有 Device 有独立 Required Reason API | CODE_DONE |
| PT6-146 | umbrella 与 standalone manifest 的 category / resource 合并规则 | CODE_DONE |
| PT6-147 | Info.plist、entitlement、usage description 明确为宿主责任 | CODE_DONE |
| PT6-148 | 默认 Core 不带 Debug/Inspector/抓包能力；Example ATS 例外占位已移除 | CODE_DONE |
| PT6-149 | Debug capture / log / metrics 的敏感字段脱敏与默认策略 | CODE_DONE |
| PT6-150 | URL/file/network 错误只输出 bounded、脱敏上下文 | CODE_DONE |
| PT6-151 | tracked source / fixture / docs credential pattern 扫描 | CODE_DONE |
| PT6-152 | TLS、WebBridge、文件/ZIP 导入安全边界和 ATS 不放宽 | CODE_DONE |
| PT6-153 | LICENSE、third-party notice、构建期 acknowledgements 责任说明 | CODE_DONE |
| PT6-154 | dependency freeze / module registry / package matrix 的 source-of-truth 关系 | CODE_DONE |
| PT6-155 | public API freeze → `report/current/public_api.json` baseline 关系 | CODE_DONE |
| PT6-156 | README、Modules、SwiftPM 6.0 安装入口；保留 5.69 CocoaPods 维护线说明 | CODE_DONE |
| PT6-157 | 5.69 compatibility / Git install / 6.0 SwiftPM-only migration 入口 | CODE_DONE |
| PT6-158 | CHANGELOG、ROADMAP、MIGRATION_6 的行为变化表与回退说明 | CODE_DONE |
| PT6-159 | zh-Hans / en / es 文档索引和模块指南入口 | CODE_DONE |
| PT6-160 | 旧示例导入与 canonical API 规则 | CODE_DONE |
| PT6-161 | Demo Scene / Navigation / TabBar / Banner host boundary | CODE_DONE |
| PT6-162 | PhotoPicker / media / permission host boundary | CODE_DONE |
| PT6-163 | Network / Storage / MessageKit 使用 deterministic local fake data | CODE_DONE |
| PT6-164 | SwiftPM consumer fixture 与 product/import 规则；不靠 Pods 掩盖缺依赖 | CODE_DONE |
| PT6-165 | Demo coverage registry、factory 和 report 入口 | CODE_DONE |
| PT6-166 | bundle、resource、Metal、localization 由实际 target 负责 | CODE_DONE |
| PT6-167 | 6.0 product/import matrix 与 YD1688 42 条直接 subspec mapping | CODE_DONE |
| PT6-168 | App Intents / Widget / BLE / extension capability 归属宿主 target | CODE_DONE |
| PT6-169 | docs links、icons、release metadata 和 third-party notice 入口 | CODE_DONE |
| PT6-170 | PT6 文档/架构/governance source gate 与未运行证据的明确区分 | CODE_DONE；full docs gate PASS |

## 已新增或修订的证据

- `Docs/PT6/PT6_PRIVACY_SECURITY_EVIDENCE.md`
- `Docs/PT6/PT6_SPM_PRODUCT_IMPORT_MATRIX_6.md`
- `Docs/PT6/PT6_EXAMPLE_HOST_BOUNDARY.md`
- `Scripts/CI/validate_pt6_privacy_contract.py`
- `Scripts/CI/validate_pt6_documentation_gate.py`
- `PToolsSource/PToolsDevice/PrivacyInfo.xcprivacy`
- `Package.swift` / `PooTools.podspec` 的 PToolsDevice resource ownership
- `PooTools/PooTools-Info.plist` 的 empty ATS exception block 移除

既有 `Docs/guides/SPM_PRODUCT_MODULE_IMPORT_MATRIX.md`、`Docs/Migration/MIGRATION_6.md`、README、CHANGELOG、ROADMAP 和阶段台账同步加入 6.0 SwiftPM 主线规则。

## Gate 结果

已执行或可重复执行：

```sh
python3 Scripts/CI/validate_pt6_privacy_contract.py
python3 Scripts/CI/validate_pt6_documentation_gate.py
python3 Scripts/CI/check_yd1688_spm_products.py
python3 Scripts/Example/validate_demo_coverage.py --check
```

这些检查只证明源码、manifest、resource、静态文档和映射合同；它们不把 Xcode consumer 编译、真机、Archive 或真实宿主业务路径标记为 `VERIFIED`。

## 验收边界

当前基线的完整文档审计：

```sh
python3 Scripts/Docs/audit_docs.py --check
```

当前结果为 `PASS: documentation governance (281 module entries, 1168 documents)`。本阶段已用 canonical generator 重建 registry、三语模块指南、文档/脚本/数据/测试 inventories，并保留原有模块专属 API 说明，避免生成过程丢失既有迁移事实。

`report/spm/spm_product_matrix.csv` 中的 product consumer 状态仍是 `not_run`，需要 F 阶段提供可用的 iOS Xcode consumer host 后才能取得构建证据；这不是 E 文档治理失败，而是明确的后续构建验收边界。

