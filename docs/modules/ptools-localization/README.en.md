---
module: "PToolsLocalization"
module_id: "ptools-localization"
language: "en"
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

`PToolsLocalization` is the Foundation-only owner for PTools String Catalog
resources. It provides language normalization, explicit Chinese script/region
fallback, typed keys and the module resource bundle without importing UIKit.

## Installation

```swift
import PToolsLocalization
```

The product is Swift Package Manager-only and is intentionally independent of
the `ptools` umbrella target.

## Runtime boundary

Use `PTLocalizationCore` for deterministic language matching and
`PTLocalizationResourceBundle.bundle` for the module-owned catalog. UIKit
observation and view updates belong to the host/UI adapter, not this target.

## Concurrency

The value types are safe to pass across concurrency boundaries. Keep mutable
language state in the UI or application owner and publish one complete
language/locale/revision snapshot to observers.
