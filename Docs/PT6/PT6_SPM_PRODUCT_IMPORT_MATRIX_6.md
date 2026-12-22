# PTools 6.0 SwiftPM Product / Module / Migration Matrix

本文是 `PT6-154～167` 的 6.0 主线补充矩阵。动态产品清单以 `Package.swift` 和已提交的 `report/spm/onepass/manifest.json` 为事实源，不以旧的 CocoaPods 聚合可见性推断 SwiftPM import。

## 1. Current snapshot

| Artifact | Snapshot |
| --- | ---: |
| SwiftPM products in one-pass manifest | 179 |
| SwiftPM targets in one-pass manifest | 213 |
| Generated library consumer entries | 179 |
| YD1688 direct CocoaPods → SwiftPM mapping | 42 / 42 |
| Consumer matrix runtime/build status | `not_run` until an iOS Xcode consumer host is supplied |

`not_run`、`not_applicable` 和静态 fixture 生成都不是编译通过证据。独立 consumer 必须在 Xcode host 中逐 product 执行 Debug / Release；本仓库的 CocoaPods Example 不能替代隔离 consumer。

## 2. Import rules

| Use case | Product | Swift import | Rule |
| --- | --- | --- | --- |
| Default Core | `ptools` | `ptools` | 仅在调用 Core / Category 聚合入口时使用 |
| Foundation Core | `PToolsCore` | `PToolsCore` | Foundation-first 类型和协议 |
| Device | `PToolsDevice` | `PToolsDevice` | 独立 DiskSpace privacy resource；宿主负责权限/能力 |
| Overlay | `PToolsOverlay` | `PToolsOverlay` | 显式声明 overlay target 依赖 |
| Banner | `PooToolsBanner` | `PooToolsBanner` | 不依赖 `PooToolsAll` 的传递可见性 |
| Network | `PooToolsNetwork` | `PooToolsNetwork` | canonical product/module；旧 `PooToolsNetWork` 仅作兼容重导出 |
| Debug | `PooToolsDEBUG` | `PooToolsDEBUG` | 可选诊断 product，不进入默认 Core |
| Compatibility aggregate | `PooToolsAll` | 不可直接 import | 只作为完整聚合 product；新代码按实际模块拆分 |

每个 target 必须在 `Package.swift` 直接声明它源码使用的 product/target。示例：

```swift
import ptools
import PToolsCore
```

不得因为 CocoaPods 的 umbrella module 可以看到符号，就省略 SwiftPM 的直接依赖。

## 3. YD1688 direct migration map

`Scripts/CI/yd1688_spm_products.json` 维护 42 条一对一映射，并由 `check_yd1688_spm_products.py` 校验 pod subspec、SwiftPM product、target、import module 和 source ownership。关键兼容项如下：

| CocoaPods subspec | SwiftPM product / target | Import |
| --- | --- | --- |
| `Core` | `ptools` / `ptools` | `ptools` |
| `NetWork` | `PooToolsNetwork` / `PooToolsNetwork` | `PooToolsNetwork` |
| `Acknowledgements` | `PToolsAcknowledgements` / `PToolsAcknowledgements` | `PToolsAcknowledgements` |
| `Date` | `PToolsDate` / `PToolsDate` | `PToolsDate` |
| `WebBridge` | `PToolsWebBridge` / `PToolsWebBridge` | `PToolsWebBridge` |
| `ScrollBanner` | `PooToolsScrollBanner` / `PooToolsScrollBanner` | `PooToolsScrollBanner` |
| `PhotoPicker` | `PooToolsPhotoPicker` / `PooToolsPhotoPicker` | `PooToolsPhotoPicker` |
| `DEBUG` | `PooToolsDEBUG` / `PooToolsDEBUG` | `PooToolsDEBUG` |

历史 alias `Tabbar`、`Flag`、`NotificationBanner` 和 `VideoCache` 不创建重复源码 target；它们由显式 alias product 指向唯一 owner。

## 4. Matrix governance

- `Scripts/module_registry.json`：模块 owner、source path、direct dependency、资源和 category。
- `Scripts/dependency_freeze.json`：依赖决策、owner、宿主所有权、替代实现和 6.0 删除前置条件。
- `Scripts/public_api_freeze.json` + `report/current/public_api.json`：canonical / compatibility / internal / experimental API 分类与 baseline。
- `Scripts/CI/yd1688_spm_products.json`：YD1688 业务宿主迁移映射。
- `Tests/SPMConsumerFixtures/ProductImportMatrix.json`：从 manifest 生成的 product/import fixture；`not_run` 不会被转成 pass。

未知 product、target、source path、dependency 或 import drift 必须阻断 release，并先补 registry / matrix / migration 记录。

