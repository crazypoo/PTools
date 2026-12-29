---
module: "PToolsInspectorFontRuntime"
module_id: "ptools-inspector-font-runtime"
language: "zh-Hans"
status: "stable"
minimum_ios: "17.0"
swift: "6+"
swiftpm_product: "PToolsInspectorFontRuntime"
cocoapods_subspec: "null"
source: "PooToolsSource/Font"
category: "font-runtime"
last_reviewed: "2026-12-29"
canonical: true
canonical_source: "self"
product_version_source: "repository:VERSION"
document_schema_version: 1
---

# PToolsInspectorFontRuntime

`PToolsInspectorFontRuntime` 是 Inspector 使用的 UIKit 字体发现适配器。
字体描述仍由 `PToolsFontCatalogCore` 管理；该产品提供运行时查找能力，
不依赖 `ptools` umbrella。

## 安装

```swift
import PToolsInspectorFontRuntime
```

直接依赖为 `PToolsFontCatalogCore`。UIKit 的运行时发现逻辑不进入
Foundation-only 字体 catalog。
