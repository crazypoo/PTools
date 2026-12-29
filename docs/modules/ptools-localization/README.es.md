---
module: "PToolsLocalization"
module_id: "ptools-localization"
language: "es"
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

`PToolsLocalization` es el propietario Foundation-only del String Catalog de
PTools. Incluye normalización de idioma, fallback explícito por región y
script chino, claves tipadas y el bundle de recursos del módulo sin importar
UIKit.

## Instalación

```swift
import PToolsLocalization
```

El producto se distribuye mediante Swift Package Manager y no depende del
target paraguas `ptools`.

## Límite de runtime

Usa `PTLocalizationCore` para la selección determinista de idioma y
`PTLocalizationResourceBundle.bundle` para localizar el catálogo del módulo.
La observación UIKit y la actualización de vistas pertenecen al adaptador de
la aplicación.

## Concurrencia

Los valores son seguros para cruzar límites de concurrencia. El estado mutable
de idioma debe vivir en el propietario de la aplicación y publicar un snapshot
completo de idioma, locale y revisión.
