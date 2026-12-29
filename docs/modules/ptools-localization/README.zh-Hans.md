---
module: "PToolsLocalization"
module_id: "ptools-localization"
language: "zh-Hans"
status: "stable"
minimum_ios: "17.0"
swift: "6+"
swiftpm_product: "PToolsLocalization"
cocoapods_subspec: "null"
source: "PooToolsSource/PToolsLocalization"
category: "localization-foundation"
last_reviewed: "2026-12-29"
canonical: true
canonical_source: "self"
product_version_source: "repository:VERSION"
document_schema_version: 1
---

# PToolsLocalization

`PToolsLocalization` 是 PTools 的 Foundation-only String Catalog 资源 owner，
负责语言标准化、明确的中文脚本/地区 fallback、typed key 以及模块资源
Bundle，不引入 UIKit。

## 安装

```swift
import PToolsLocalization
```

该产品通过 Swift Package Manager 提供，并且不依赖 `ptools` umbrella target。

## 运行时边界

使用 `PTLocalizationCore` 进行确定性的语言匹配，使用
`PTLocalizationResourceBundle.bundle` 查找模块自有 catalog。UIKit 的观察和
视图刷新由宿主/UI 适配层负责。

## 并发

其中的值类型可以安全跨并发边界传递。可变语言状态应由应用 owner 保存，
然后一次性发布完整的 language、locale 和 revision snapshot。
