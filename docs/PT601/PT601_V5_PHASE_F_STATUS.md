# PT601-V5 Phase F status

Plan range: `PT601-V5-060..069`  
Implementation status: `CODE_DONE` (10/10)  
Static status: `STATIC_PASS`  
External validation: `PENDING_JAX`

Phase F closes the legacy/API/dependency/inventory hand-off:

- Removed active PTModel legacy aliases and the legacy WebBridge prompt/policy
  surface. The canonical typed model/default-provider and reply-handler paths
  remain in place.
- Removed the duplicate SwiftPM permission implementation branch and changed
  layer exports to an explicit SwiftPM boundary. `Bundle.module` remains the
  package resource owner; the framework fallback is marked platform-required.
- Added continuation/detached-task owner inventory, frozen public-API removal
  comparison, dependency policy, 214-directory source inventory and a
  performance/accessibility measurement registry.
- The V5 release gate runs all six phase validators, the exact API diff
  contract and the static consumer-release contract. It is fail-closed and
  reports consumer build, Archive, runtime and real-device evidence as
  `PENDING_JAX`; it never creates or approves a tag.

The static fixtures do not claim Xcode consumer compilation, Archive, runtime,
real-device, visual, accessibility or performance success. Those remain Jax's
validation and release decision.
