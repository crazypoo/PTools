---
module: "PToolsInspectorFontRuntime"
module_id: "ptools-inspector-font-runtime"
language: "en"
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

`PToolsInspectorFontRuntime` is the UIKit-facing font discovery adapter used
by Inspector. Font descriptors remain owned by `PToolsFontCatalogCore`; this
product supplies the runtime lookup without depending on the `ptools` umbrella.

## Installation

```swift
import PToolsInspectorFontRuntime
```

The direct dependency is `PToolsFontCatalogCore`. Keep UIKit runtime discovery
out of the Foundation-only catalog target.
