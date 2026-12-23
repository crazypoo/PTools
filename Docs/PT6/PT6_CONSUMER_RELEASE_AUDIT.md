# PT6-171～185 Consumer / Archive Static Audit

> **历史审计，已由 `PT6-V3-001～060` supersede。** 当前产品图为 PTools 6.0.0，YD1688 映射为 44/44；旧 `PooToolsTabbar` 示例产品已移除，TabBar consumer 应链接 `ptools`。本文件保留原有 consumer/archive 证据格式。

本文件收口 F 阶段前半段。它把 consumer matrix、artifact、资源、隐私和 API diff 的“怎么证明”固定下来，但不把没有执行的 Xcode 构建标成通过。

## 已落地的执行入口

| 任务 | 入口/证据 | 当前含义 |
| --- | --- | --- |
| PT6-171 | `Scripts/CI/test_spm_report_roundtrip.sh` | 用 tar 模拟 artifact upload/download，要求 `report/spm/...` 相对路径不变 |
| PT6-172 | `.github/workflows/spm-full-module-matrix.yml` 的 `path: report` | consumer matrix、完整日志和 `.xcresult` 都留在 `report/`；缺报告直接失败 |
| PT6-173 | `Scripts/CI/validate_pt6_xcode_toolchain.sh` + workflow env | 固定 `DEVELOPER_DIR`、Xcode 27.3、iOS Simulator SDK 27.3；`failed` 与环境型 `blocked` 分开 |
| PT6-174 | `Tests/SPMConsumerFixtures/ScrollBannerPublicAPISmoke.swift` | `PooToolsScrollBanner` 有独立 public UIKit construction smoke 和独立 scheme |
| PT6-175 | `Tests/SPMConsumerHost` 的 `PooToolsAll`/umbrella fixture | umbrella Debug/Release 仍走独立 consumer target，不把 Example 当作 product 证据 |
| PT6-176～178 | `Scripts/CI/build_spm_consumer_matrix.sh` | Foundation、UIKit 和所有保留 library products 的 Debug/Release 运行入口统一保存 log/xcresult |
| PT6-179 | `Scripts/CI/yd1688_spm_products.json` + `check_yd1688_spm_products.py` | 42 条当前 YD1688 映射和历史 alias 保持显式；alias 不创建第二份 Swift module |
| PT6-180～181 | consumer host matrix / XCTest release checklist | 本仓库只准备入口；Foundation unit test、Simulator XCTest 尚未执行 |
| PT6-182 | `validate_swift6_contract.py`、`validate_pt6_high_frequency.py`、`validate_pt6_documentation_gate.py` | 静态并发、架构、文档、示例门禁已有证据；实际 consumer/Simulator 证据仍单独记录 |
| PT6-183～184 | `validate_pt6_privacy_contract.py` + `PToolsDevice/PrivacyInfo.xcprivacy` | 资源和隐私 manifest 的静态边界已固定；真实 archive footprint 尚未执行 |
| PT6-185 | `Scripts/CI/validate_pt6_api_diff_contract.py` | current API、classification、6.0 removal manifest 和迁移文档必须同时存在；未经批准的差异不能被静默接受 |

## Consumer 运行命令

```sh
# 单独定位 ScrollBanner 的第一个 Debug 编译错误
bash Scripts/CI/build_spm_consumer_matrix.sh \
  --product PooToolsScrollBanner \
  --configurations Debug

# 先跑 Foundation/基础模块，再扩展到 UIKit，最后跑完整矩阵
bash Scripts/CI/build_spm_consumer_matrix.sh \
  --product PToolsLogging,PToolsCore,PToolsVariantCore,PToolsAcknowledgementsCore,PToolsModelCore,PToolsDate \
  --configurations Debug,Release
bash Scripts/CI/build_spm_consumer_matrix.sh \
  --product PToolsUIFoundation,PooToolsScrollBanner,PooToolsBanner,ptools \
  --configurations Debug,Release
bash Scripts/CI/build_spm_consumer_matrix.sh \
  --configurations Debug,Release \
  --require-build
```

每一行 matrix 都必须绑定同一个 SHA、版本、Xcode/SDK、dependency hash、source hash、log path 和 xcresult path。`not_run`、`failed`、`blocked` 都不能进入正式 release gate 的通过状态。

## 当前边界

- 本轮没有执行全量 iOS Simulator consumer matrix、archive 或宿主业务流程；这是按 Jax 的要求保留给后续验收的部分。
- 真机、BLE、权限、资源最终打包、localization、内存/启动/scroll 性能不由本静态 audit 冒充完成。
- PTools 仓库不会因为 F 阶段自动修改 NeonOcean_iOS、CrazyDashboard 或 YD1688，也不会自动生成 RC/GA tag。
