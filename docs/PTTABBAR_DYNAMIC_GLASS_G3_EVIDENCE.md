# G3 — staged lifecycle and adaptation evidence

Base: 3dc313a4e2bb04c29776fabb2ad589e4a3f65db0. Branch: feature/pttabbar-dynamic-overflow. Scope: TAB-007, 011–013, 015–016, 029, 031–035.
No PR-triggered workflow run was returned for the base. G0 UIKit More runtime gate remains BLOCKED; G1/G2 live integration is still pending. This commit connects the staged transaction/surface through an internal host adapter, not the production PTBaseTabBarViewController. All twelve tasks are IN_PROGRESS, not DONE.

| ID | Implementation | Remaining |
|---|---|---|
| TAB-007 | Opt-in horizontal pan driver, stable-ID preview and end commit, long-press/scroll/accessibility exclusion | Actual anchor wiring, selection mask preview, Badge drag and content gestures on device |
| TAB-011 | Reuse PTAccessoryContainerView via weak host reference; suppress while menu active, owner callback resolves current accessory | Bind current VC and actual accessory lifecycle |
| TAB-012 | Latest scroll minimize intent deferred until menu close; transaction guards illegal states | Bind existing KVO and minimize view rendering |
| TAB-013 | Host-local safe area/keyboardLayoutGuide and reserved rect menu limits; dismiss shield only while open | Actual host keyboard/rotation and hit tests, compact entry |
| TAB-015 | Rail projection reserves one overflow slot via available length, not horizontal 5/4 cap | Real custom rail menu/geometry and iPad/27.1 devices |
| TAB-016 | Staged selection feedback uses existing PTFeedbackCenter once via successful transaction | Device feedback and UIKit delegate deduplication |
| TAB-029 | Renderer decision preserves legacy when disabled; active dynamic policy proposes custom horizontal/rail or compact fallback | Actual single renderer ownership transition, no native center merge |
| TAB-031 | Escape, modal menu semantics, entry expanded/collapsed value, focus events | VoiceOver/Switch Control manual navigation |
| TAB-032 | Menu multiline text, automatic row heights, existing material refresh and RTL geometry | Connect live notifications, actual accessibility and Dynamic Type sizing |
| TAB-033 | Refresh row data by stable identity without replacing VC; localization identity test | Bind reloadLanguage and translations, long title runtime |
| TAB-034 | Per-host adapter, layout signature and scene-local keyboard guide; explicit presentation invalidation | Connect scene/rotation/background callbacks and dual-scene runtime |
| TAB-035 | Explicit detach/gesture removal, weak callbacks, media generation cancellation and suspension API | Bind visibility to media, verify image pipeline cancellation and Instruments |

Tests: PTTabBarDynamicLifecycleTests adds four XCTest cases (obstruction geometry, transaction isolation/deferred minimize, localized row identity, recognizer install/remove). Not compiled or run here. No iOS SDK execution or device result is claimed. The host must own adapter and call attach/detach, layout, refreshMaterial, refreshRows, scrollMinimize, setHidden and invalidatePresentation; it must wire gestures to ordinary visible anchors and use transaction selection, and supply a current accessory resolver and actual minimized rendering. The adapter does not alter system tabs, selectedIndex, or VC containment. The keyboard guide is sampled from the host layout pass; real notifications and scene integration remain. Localized strings currently use NSLocalizedString with English fallback; translations and actual app localization integration are pending. No new dependencies; no master merge.

Follow-up static review: accessibility environment refresh is routed through the lifecycle coordinator so an in-flight menu is settled before changing material when Reduce Motion/Transparency is enabled. A hidden host must not restore a suppressed accessory. Host notification wiring and runtime proof remain pending.
