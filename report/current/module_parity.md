<!--
Current report metadata.
AUTO-GENERATED FILE.
Repository: crazypoo/PTools
Branch: master
Source revision: 9194bed5b854db037aab1812ce176667c1f73cc5
Source version: 6.0.1
Source inputs digest: 2f67a6c8c47314660e0f589c6dc44f9efabc03879667518f53a9b8ea9378f20a
Generator version: 1
Generator: Scripts/CI/generate_pt6_v6_module_parity.py
Generated at: 2026-12-24T12:27:23Z
-->

# PT6 V6 SwiftPM Module Ownership

6.0.0 的 current module report 只读取 live SwiftPM manifest 与 canonical docs metadata；
CocoaPods parity 和旧 codec 产品只保留在 historical reports，不进入 active release gate。

- SwiftPM products: `170`
- SwiftPM library products: `167`
- SwiftPM targets: `212`
- Canonical documentation modules: `167`
- Retired codec products in active manifest: `0`

## Current source

- `Package.swift` is the product/target source of truth.
- `docs/_meta/modules.yml` is generated from the live manifest.
- Consumer and device validation are separate status axes and are not inferred from this report.
