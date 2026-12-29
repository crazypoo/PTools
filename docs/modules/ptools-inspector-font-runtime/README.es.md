---
module: "PToolsInspectorFontRuntime"
module_id: "ptools-inspector-font-runtime"
language: "es"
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

`PToolsInspectorFontRuntime` es el adaptador UIKit de descubrimiento de fuentes
que utiliza Inspector. Los descriptores siguen siendo propiedad de
`PToolsFontCatalogCore`; este producto realiza la búsqueda runtime sin depender
del umbrella `ptools`.

## Instalación

```swift
import PToolsInspectorFontRuntime
```

La dependencia directa es `PToolsFontCatalogCore`. El descubrimiento UIKit debe
permanecer fuera del catálogo Foundation-only.
