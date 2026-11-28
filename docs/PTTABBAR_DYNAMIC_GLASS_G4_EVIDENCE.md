# G4 — release-readiness evidence / no-go

Base 50e0231176c06ea6197f60ddfa9f1c749762b099. Branch feature/pttabbar-dynamic-overflow. Scope TAB-017, 018, 028, 036–040.

G0 has no attached-window More runtime proof; G1–G3 remain staged and production PTTabBarView does not install the dynamic renderer. No existing workflow run/status for base was returned. No live public dynamicConfiguration activation exists. **NO-GO for release or merge.**

| Task | Change / evidence | Status |
|---|---|---|
| TAB-017 | Base in ptools SwiftPM source list, Core pod glob owns Base; public compile fixture and iOS test target in CI | IN_PROGRESS; Swift 6 iOS build, CocoaPods and consumer build unverified |
| TAB-018 | Legacy TabBar/Gradient and adaptive layout XCTest in simulator gate; public API regression | IN_PROGRESS; screenshot and legacy performance baseline missing |
| TAB-028 | G1 capacity suite + G0 6/7/12 real VC tests + legacy public fixture | IN_PROGRESS; XCTest execution pending |
| TAB-036 | 30 items × 100 staged surface/selection cycles; CPU projection timing attachment | IN_PROGRESS; no device frame P95, release comparative timing or memory graph |
| TAB-037 | Existing app example unchanged | BLOCKED; interactive dynamic example page requires host integration |
| TAB-038 | Correct Tabbar documentation generator and three guides to product PooToolsTabbar / import ptools; public API fixture | IN_PROGRESS; generated reports and isolated product build pending |
| TAB-039 | Existing CI test gate invokes iOS XCTest runner and records SDK, SHA, simulator and xcresult | IN_PROGRESS; workflow and Pods gates not run; no live rollback switch yet |
| TAB-040 | Final review decision: NO-GO | BLOCKED; all P0 review/evidence and user device acceptance pending |

## Execute on macOS
- bash Scripts/CI/test_tabbar_dynamic.sh (override PTTABBAR_TEST_SCHEME and PTTABBAR_SIMULATOR_UDID if necessary)
- bash Scripts/CI/quality_gate.sh concurrency
- bash Scripts/CI/quality_gate.sh pods
- bash Scripts/CI/quality_gate.sh xcode
- bash Scripts/CI/run_spm_onepass_audit.sh --build-all --configurations Debug,Release
- python3 Scripts/Docs/audit_docs.py --write-all
- python3 Scripts/Docs/audit_docs.py --check

The older ProductImportMatrix and report inventory do not list PooToolsTabbar; regenerate against actual manifest, do not mark pass by hand. Add public fixture to an isolated iOS consumer linked only to PooToolsTabbar. It is not yet compiled by that host. Generated outputs beyond scoped Tabbar guides/metadata need regeneration.

## Preview and performance acceptance
Existing visual/lifecycle tests and new stress test are component fixtures, not the requested interactive Example page. After G0 passes, integrate actual row/action/mask/VC binding and add controls for 0/1/4/5/6/12/30 tabs, action placement, theme, Badge, media and accessory. Record legacy and dynamic video on the same device, Release build, same data/theme. Capture Instruments frame P95 <=16.7ms at 60Hz (8.3ms target at 120Hz), layout P95 regression <=10%, allocations and retained instances after 100 cycles. CPU timings do not establish FPS. Record device, OS, SDK, SHA, trace, count and reviewer.

## Rollback and final acceptance
Disabled is the default and legacy route remains unchanged. Once activated, prove .disabled removes overlay/gesture/animator, restores legacy renderer and selection without dropping VCs. Material fallback must be independently selectable. If unavailable, revert feature commits in reverse order. No master merge/release/tag or app migration. Require G0–G4 full matrix, live integration, approved P1 status, review and user device acceptance. No Xcode compilation, runtime or benchmark result is claimed.

## Compile correction: shared dynamic declarations
User reported unresolved PTTabBarProjectionInput, PTTabBarSlotProjection and PTTabBarDynamicSelectionTransaction in existing Base files. The previous HEAD defines all three in PTTabBarDynamicCore.swift; Package.swift and the Core podspec glob already include Base. A stale local compile-source list is consistent with the symptom but not directly inspected. Move the unchanged dynamic declarations into PTTabBarState.swift, an already compiled file, and leave the old file as an intentionally empty compatibility placeholder for generated projects. No duplicate symbols or new public access levels. Regenerate CocoaPods source membership with `pod install` or refresh the SwiftPM checkout if other newly added files are missing. Xcode build is still required to confirm resolution.

## Device screenshot follow-up
User confirmed compilation/device launch at the previous correction, and screenshot of demo at a38e7a0d103dba96a0ddafa6c3089f6a7215633b shows real index 3 (收藏) and all seven business tabs in the legacy capsule; this is partial device evidence, not a G0 full pass. This patch enables a real opt-in horizontal projection in PTTabBarView, reuses existing item instances and shared mask, connects the G2 surface/menu to real-index selection and accessory suppression, and enables .automatic/.morphingGlass/.trailing in the existing Demo. Shared helpers are co-located in previously compiled source files to avoid stale generated membership. Legacy default remains disabled. Center-raised dynamic action, extreme-width compact fallback, vertical rail, keyboard/scroll lifecycle, policy-specific .menu rendering, and full G0 6/7/12 routing and animation/performance proof remain open. No claim of Xcode build after this patch.

## Device recording follow-up — menu and independent action
The 2026-11-28 device recording shows the horizontal overflow renderer active, but the open menu has large blank top space, multiline badges, incomplete visible rows and an empty trailing glass button. Corrected automatic scroll inset adjustment, aligned row content in reusable cells, derived the menu height from the same per-row metric, clipped the list separately from the stable bottom row, and mounted the original action content in a foreground control independent of the glass compositor. Preserve original selected visual and pending remote Lottie load; use explicit content sizing constraints. Added a four-row layout and action-content geometry regression test; not yet executed on Xcode. Device visual confirmation remains required. No merge/release authorization.

## Overflow indicator customization
Added instance-level `PTTabBarOverflowIndicatorAppearance` on `PTTabBarView.overflowIndicatorAppearance`. The two UIImage values are used independently in collapsed/expanded states; nil hides the corresponding indicator. Size and physical X/Y offsets (points relative to the default top-trailing position) and tint are configurable. Visual changes apply to the existing representative without rebuilding tabs or controllers. The aggregate badge keeps its own anchor. The Sendable projection configuration remains unchanged; UI-only UIImage/UIColor remain MainActor-isolated. Demo demonstrates X = -2, Y = 2; default values 0,0 preserve the prior position. Added a regression test for state-specific images, nil, size and nonfinite values; Xcode execution remains pending.
