# PTools Backflow Release Candidate

## 基线

- 版本：`5.69.0`（本计划不自动改版本、不创建 6.0 tag）
- 提交：`5dca2f58c`
- 计划：`PT-BACKFLOW-2026.12`
- 目标：Foundation-first 公共能力反哺、Core 统一入口、平台边界闭环。

## 通过条件

- [x] Core 新增能力位于 `PooToolsSource/PToolsCore`，无 UIKit/业务模型依赖。
- [x] Keychain typed adapter 位于 Security feature target，保留旧兼容类。
- [x] Core contract test target 复用 `PToolsCoreTests`，未增加测试 target。
- [x] `validate_core_source_contract.sh` 已登记新增 Core 文件。
- [x] 计划交付文档和进度清单已落地。
- [x] PTools Example / CocoaPods 完整 Debug、Release Simulator 构建：arm64 generic iOS Simulator、iOS 17 deployment target、Xcode 27.2；Debug 与 Release 均通过。
- [x] `PToolsCoreTests` target 构建通过；直接运行 `PTCoreContractTests`，18 个用例 0 失败。
- [ ] watchOS、visionOS、macOS feature UI 的真实运行视觉验收：需按平台宿主工程完成。

## 当前阻断

SwiftPM 全量 `swift test` 会尝试构建包含 UIKit 的 macOS feature target；当前在既有 `PooToolsCheckBox` 的 `import UIKit` 处阻断。这是仓库既有跨平台 target 配置问题，不是 `PToolsCore` 新代码错误。目标级 `PToolsCore`、`PooToolsCoreTests`、`PooToolsKeyChain` 构建以及 CocoaPods iOS Simulator Debug/Release 构建均已通过。

Release 示例工程最初因 Demo 的 Studio 配对 SwiftUI 视图仅在 Debug 编译而失败；已将该入口收敛为 Debug 专属视图、Release 安全提示页，并完成 Release 复验。

## 清理规则

验收结束后只删除本轮生成的 `.build`、临时 Consumer、Generated 测试目录、`report/*.xcresult` 和临时日志；不删除用户已有修改，也不删除仓库跟踪的报告或文档。

