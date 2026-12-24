# PT601-V2 阶段 B 实施状态（017～033）

本阶段目标是把 SwiftPM canonical owner、旧源码兼容边界和公共 API 迁移关系固定下来。处理原则是：能证明不可达才删除；直接源码宿主仍需要的 fallback 不做破坏性删除；SnapKit、PhoneNumberKit、IQKeyboardManager 和 Demo 直接使用的 CryptoSwift 不按“看起来旧”强行移除。

## 进度

| 任务 | 状态 | 实施结果 |
|---|---|---|
| PT601-V2-017 | CODE_DONE | PermissionCore 在 split flag 或 `PToolsPermissionCore` 可导入时走 canonical 类型；无 standalone module 的直接源码宿主仍保留 fallback。 |
| PT601-V2-018 | CODE_DONE | PermissionUI 的 custom case 条件与 canonical module 对齐，未删除 embed/platform fallback。 |
| PT601-V2-019 | CODE_DONE | `PTAssociatedObjectStore`、URL parser、scene bridge 的重复实现只在 canonical module 不可用时启用；`PTLayerExports` 保持 re-export。 |
| PT601-V2-020 | NO_CHANGE_VERIFIED | `PTJSONValue` 合法 alias 保留；内部 JSON bridge 使用明确的 `PToolsModelCore.PTJSONValue` / `PToolsCore.PTCoreJSONValue`。 |
| PT601-V2-021 | CODE_DONE | `PTNetworkModelBridge` 在 SwiftPM 或两个 canonical module 均可用时采用模块限定实现；直接 legacy source fallback 保留。 |
| PT601-V2-022 | CODE_DONE | 删除无声明、无 consumer、无 build phase 的 `PTTabBarDynamicCore.swift` 和 `PTSnapKitEX.swift`，同步移除 Xcode group 引用；SnapKit 本身保持。 |
| PT601-V2-023 | NO_CHANGE_VERIFIED | Debug/DebugNetwork 的 SwiftPM re-export facade 仍是有效公开兼容入口，未误删。 |
| PT601-V2-024 | AUDIT_DONE | 建立 704 条 `#if SWIFT_PACKAGE` 条件行的治理清单；当前含反向/复合条件的总行数为 709，NetworkModelBridge 的 2 条 bridge 已改为 module-aware 复合条件，其余不批量删除。 |
| PT601-V2-025 | NO_CHANGE_VERIFIED | 复核 availability 与 platform guard，未发现可安全批量移除的有效保护；新系统 API 保护保持。 |
| PT601-V2-026 | CODE_DONE | 移除 `PlatterView.traitCollectionDidChange` 废弃 override，保留现有唯一 `registerForTraitChanges` 入口。 |
| PT601-V2-027 | AUDIT_DONE | 复用 deprecated ledger 区分真正退役 API、不可用 coder initializer 与仍需保留的 public facade。 |
| PT601-V2-028 | NO_CHANGE_VERIFIED | Router/theme/model 的 Legacy 名称存在真实引用，保留为 public compatibility facade，不进行名称式删除。 |
| PT601-V2-029 | NO_CHANGE_VERIFIED | PhoneNumberKit/IQKeyboardManager 仍是 root optional declarations，未强制注入 PTools target，符合宿主按需安装策略。 |
| PT601-V2-030 | NO_CHANGE_VERIFIED | CryptoSwift 仅被 Demo `PTSwiftViewController` 直接使用，PTools runtime 不新增密码学依赖。 |
| PT601-V2-031 | AUDIT_DONE | SnapKit 真实 UI target edge 保留；Foundation-only/Core 产品继续保持独立。 |
| PT601-V2-032 | AUDIT_DONE | Podfile 已明确 PTools 通过 repository Swift package 接入，CocoaPods 仅管理 Demo 的第三方 host pods。 |
| PT601-V2-033 | CODE_DONE | 新增 `getImagePointColor`、`pt_setWebImage`、`scrollToLeftAnimation`、`addGlobalRouter` canonical 入口；旧拼写/旧命名保留兼容 bridge，并对 typo 标记迁移方向。 |

## 自动化门禁

```text
Scripts/CI/validate_pt601_v2_phase_b.py
```

门禁覆盖 canonical owner、fallback guard、stub 删除、Xcode path reference、trait API、依赖 ownership、CryptoSwift Demo 使用和 SwiftPM 条件编译总量/分类。当前门禁只做 source/manifest 静态证据，不冒充 Xcode consumer build 或真机证据。

## 尚待 Jax 验证

- Xcode Demo 与各 SwiftPM product 的完整编译；
- 消费者工程编译、Archive、签名和真机运行；
- Permission UI、Router、图片取色/Kingfisher、动态 trait 的运行时行为；
- SnapKit 与 PToolsConstraintLayout 的视觉/约束回归；
- 完整 CI 和性能数据。
