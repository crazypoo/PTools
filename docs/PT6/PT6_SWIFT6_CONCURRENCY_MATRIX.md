# PT6 Swift 6 并发与 SDK 兼容矩阵

适用范围：PT6-061～100。此文件只记录源码和可重复的 host/Foundation 证据；iOS Simulator、真机、archive 和宿主业务回归仍按台账保持 `pending`，不在这里宣称通过。

## 工具链基线

由 `Scripts/CI/run_swift6_foundation_audit.sh` 写入 `report/pt6/swift6/toolchain.txt`：

- SwiftPM：Swift tools 6.0、语言模式 `.v6`、iOS 17+。
- Xcode 工程：Swift 6.0，Debug/Release 均显式 `SWIFT_STRICT_CONCURRENCY = complete`。
- Foundation-first 产品：`PToolsLogging`、`PToolsCore`、`PToolsVariantCore`、`PToolsAcknowledgementsCore`、`PToolsModelCore`、`PToolsDate`。
- UIKit/SDK 产品：必须使用 Xcode/iOS SDK 的实际编译门禁；不会在 macOS host `swift test` 强行编译 UIKit。

## SDK 兼容策略

iOS 27.1 的 UIKit vertical-bar API（`UIVerticalBarBehavior`、`UIVerticalBarCompressionBehavior` 及相关 selector）只在 `@available(iOS 27.1, *)` / `#available(iOS 27.1, *)` 边界内使用。iOS 17 运行时继续走现有 classic/custom fallback。`validate_swift6_contract.py` 会对直接符号引用进行静态检查；旧 SDK 的完整 UIKit 编译必须使用拥有这些声明的 Xcode SDK，不能把旧 SDK 的“未知符号”误报成业务并发错误。

## 并发边界审计

| PT6 | 当前代码证据 | 状态 |
| --- | --- | --- |
| 067～072 | `report/pt6/swift6/concurrency.json`、`sendable_exceptions.json`、`swift6_contract.json`；无 `nonisolated(unsafe)`，所有 `@unchecked Sendable` 文件均落在 40 个显式登记文件中 | CODE_DONE |
| 068～070 | UI 类保持 `@MainActor` 或 UIKit actor；跨 actor 使用 `Sendable` 快照/窄包装，未把 UIKit 对象放进 Foundation core | CODE_DONE |
| 073～075 | 现有 MainActor bridge、PTGCDManager、Task cancellation/lifecycle 扫描；`Task.detached` 仅保留在明确后台/系统边界，后续新增代码由门禁审查 | CODE_DONE |
| 076～080 | `PTLoadGenerationCoordinator`、`PTSessionCoordinator`、`PTSingleFlight`、Network/Socket/Transfer 的现有状态机和取消契约已纳入审计报告 | CODE_DONE |
| 081～090 | Permission/PhotoKit/AVFoundation/Storage/Collection/Overlay 的现有生命周期实现列入模块审查清单；UIKit 行为回归留给 simulator/真机 | CODE_DONE |
| 091～096 | Navigation/TabBar/Banner/Debug/MetricKit/extension 边界保留窄 API；不把 UIApplication 或 UIView 跨 extension/actor 传递 | CODE_DONE |
| 097～100 | Foundation audit 可重复，严格并发和 SDK 缺失分别记录；全量 Xcode consumer matrix 尚未执行 | CODE_DONE / pending verification |

## 可重复入口

```bash
bash Scripts/CI/run_swift6_foundation_audit.sh
python3 Scripts/CI/validate_swift6_contract.py \
  --report-dir report/pt6/swift6 \
  --source-root PooToolsSource \
  --allowlist Scripts/unchecked_sendable_allowlist.txt
```

审计脚本会将编译日志、工具链版本和当前 HEAD 写入 `report/pt6/swift6/`；它不下载或修改用户共享 SwiftPM cache，也不覆盖外部 checkout。
