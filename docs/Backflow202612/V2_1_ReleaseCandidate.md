# PTools 反哺 V2.1 Candidate 交付记录

## 交付范围

- 计划：`PTools_02_Backflow_Master_Plan_V2_1.md`
- 当前版本：`5.69.0`（本轮不修改版本号）
- 基线 HEAD：`89b751a33e311014dbc258253a10660b0c33dfed`
- 工作树：包含本轮反哺代码、回归 fixture 和 V2.1 文档；未创建提交或 tag。
- 第三方依赖：未升级、未修改 Pods 源码；通过 `pod install --no-repo-update` 重新生成 PTools 自身 source index。

## 已取得证据

| 检查 | 结果 | 备注 |
|---|---|---|
| `git diff --check` | PASS | 无空白错误 |
| `swift package dump-package` | PASS | PToolsCore/ObservabilityCore 依赖图一致 |
| `Scripts/validate_backflow.sh` | PASS | Core source contract、manifest、unsafe gate 通过 |
| SwiftPM iOS Simulator build | PASS | PToolsCore、PToolsUIFoundation、PooToolsMessageKit、PooToolsMediaViewer、PToolsDatabaseCore |
| Xcode CocoaPods Debug Simulator | PASS | `PooTools-Example`，generic iOS Simulator，签名关闭 |
| Xcode CocoaPods Release Simulator | PASS | `PooTools-Example`，generic iOS Simulator，签名关闭 |
| SwiftPM iOS `swift test` | BLOCKED | 测试源码已进入编译；SwiftPM testing helper 在 macOS 直接 dlopen iOS test bundle，signal 5 |
| Core/macOS 全量 `swift test --filter PToolsCoreTests` | BLOCKED | 包图当前仍会编译既有 `PooToolsCheckBox` 的 UIKit target |
| 真机、PIP、多 scene、视觉、Instruments | NOT RUN | 需要宿主工程/设备条件，不能以 Simulator 编译替代 |

## 已知警告与边界

- 外部 Pods 有 deprecated API、Swift 版本、工具链搜索路径和脚本输出警告；本轮未修改 Pods 源码。
- PTools 既有 `PTTabBarSelectionCoordinator`、Debug SwiftUI、`UIView+PTEX` 等警告已独立保留，不能宣称全仓零 warning。
- SwiftPM manifest 仍报告仓库既有 broad source layout 的 unhandled files；不影响本轮目标级 build。
- `Scripts/validate_quality_scans.sh` 当前因仓库既有 2 个未登记的超 2000 行 Swift 文件返回失败；本轮没有修改这些文件，也不伪报质量门禁通过。
- iOS test bundle 的运行需要 Xcode Simulator test runner 或独立 host；本轮只记录 SwiftPM runner 的实际阻断，不伪报自动测试通过。

## 清理与交接

- 本轮生成的 `.build`、`/tmp/PTools-backflow-*`、`/tmp/PTools-backflow-deriveddata` 在最终交接前删除。
- 不删除用户已有的 `report/`、Tests、Generated 或其他工作树修改。
- 无版本发布、无 tag；后续由宿主项目完成真机/性能验收后再决定候选冻结。
