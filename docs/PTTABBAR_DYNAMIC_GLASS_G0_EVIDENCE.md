# PTTabBar Dynamic Glass — G0 evidence / TAB-001 & TAB-027

- Baseline: `bb78c8d60575354ac9e523d9f0ca5ce23ab2cf10` (master, plan commit; parent ec4eef6ac50fa9fca13a908aa6028928fcb6d011; diff is only docs/PTTABBAR_DYNAMIC_GLASS_UPGRADE_PLAN.md).
- Branch: `feature/pttabbar-dynamic-overflow`.
- Scope: baseline inventory and existing container feasibility probe only. No production implementation, API changes, deployment changes, renderer change, or later tasks.
- Overall: **G0 BLOCKED pending iOS runtime evidence**. No claim of build success. Do not start G1/G2 until both P0 gates are satisfied.

## TAB-001 — baseline inventory

Verified from pinned source, not inferred from product names. All Base paths below are under `PooToolsSource/Base/`.

| Source / approximate lines | Existing contract and migration boundary |
|---|---|
| PTTabBarView.swift 17–70 | PTTabBarLayoutStyle normal/centerRaised; @MainActor PTTabBarItemContent view/setSelected/systemImage/systemSelectedImage with optional defaults; PTTabBarItemConfig title/content/viewController/contentInsets/contentOffset and existing default arguments. Preserve initializers. |
| PTTabBarView.swift 73–165, 212–233, 415–515 | Public items array, shouldSelectIndex/willSelectIndex/didSelectIndex/didDoubleTapIndex/didTapCenter/badgeDragRemoveIndex; centerTitle/currentBarLayoutStyle/adaptiveAxis/hasCenterAction; appearanceSnapshot and both initializers; setup(configs:layoutStyle:centerContent:), setAdaptiveAxis. items and tags are real config indices, not visual slots. Keep layoutStyle semantics. |
| PTTabBarView.swift 266–379, 518–695 | Glass container uses PTVisualStyleResolver; left/right stacks; centerRaised reserves centerButton. Horizontal normalCaseStack puts every item into left stack. No trailing independent action yet. |
| PTTabBarView.swift 696–838 | Both badge overloads (including existing anumationType spelling), removeBadge, drag callback, hitTest, toggleMinimize; actual content views are reparented when minimized. No fake items or shared UIView ownership. |
| PTTabBarView.swift 884–1024 | Public extension reloadData/reloadItem(at Int and IndexPath)/invalidateLayout/refreshLocalization/reloadLanguage(with configs or titles, centerTitle, animated); language reload expects matching count and title structure; preserve Badge/content/selection instances. |
| PTTabBarSelectionCoordinator.swift 17–132 | select(_:) and select(_:userInitiated:), synchronizeSelection(to:), selection mask frame; new selection should→will→UI→did→inside callback; repeated selection does did/inside, not should/will; programmatic synchronization emits no custom callbacks. Do not change during G0. |
| PTTabBarState.swift | currentIndex, layoutStyle; currently no overflow state. |
| PTTabBarItemView.swift | Public UIControl, itemImageSize, imageContent, isSelectedItem, restoreIconLayout; preserves per-item media sizing and badge hit tests. |
| PTTabBarMediaContent.swift | PTTabBarImageContent(normal:selected:appearance:), Lottie/raster handling, generation and Reduce Motion; no duplicate media pipeline. |
| PTTabBarLayoutEngine.swift | Item width currently divides by supplied itemCount; selectionFrame/contentSize/fittedSize/verticalItemLength. Separate slot projection from real indices later. |
| PTBaseTabBarViewController.swift 16–208 | UITabBarController subclass; ptCustomBar, adaptiveBarConfiguration/policy/minimumTouchTarget/geometry/debug overlay, centerRaisedSet, accessoryContainerView, didScrollStateChange, selectedIndex/selectedViewController observers, setViewControllers, restoreVisibilityState, configViewController. |
| PTBaseTabBarViewController.swift 213–246, 422–484 | setupTabBar hides system rendering by alpha, registers internal index callback, configure(items:) assigns ALL original VCs; native vertical renderer may merge legacy center action with a real tab. New trailing action must not inherit this behavior. |
| PTBaseTabBarViewController.swift 486–662, 663–959 | Navigation manager ownership, currentContentViewController, synchronizeCustomSelection, scroll/minimize, setTabBar(hidden:animated:), accessory refresh. Preserve visible controller / navigation stack and generations. |
| PTBaseTabBarViewController+Support.swift | PTTabBarVisibilityProtocol and associated-object properties, PTAccessoryContainerView touch passthrough. |
| PTBaseTabBarViewController+SystemTabs.swift | iOS 18+ configTab/configTabGroup and UITabBarControllerDelegate bridges; native renderer compatibility boundary. |
| PTAdaptiveBarLayoutContext.swift / PTAdaptiveBarPresentationPolicy.swift | Geometry carries visible/overflow IDs and scene traits, including guarded iOS 27.1 APIs; configuration is per-host. |
| PTAdaptiveBarCoordinator.swift / PTAdaptiveBarLayoutResolver.swift | Signature-based geometry; horizontal returns all IDs; vertical selects visible IDs by length, selected preservation. Do not introduce a competing geometry owner. |
| PTAdaptiveBarOverflowController.swift | UITableViewController of identifiers, onSelect callback; not yet the new dynamic horizontal glass menu. |
| PTAppBaseConfig.swift | Legacy tab26Mode, tabBarVisualStyle, tabSelectedMetailStyle, tabbarMiniSize, accessory height/spacing and adaptive policy. Old defaults untouched. |

### Existing caller baseline
- `PooTools/PTTestTabbarViewController.swift` lines 37–86, 131–137: configures controller array, then setup(configs:layoutStyle:.centerRaised,centerContent:), Badge 0/1, centerRaisedSet=true; public callbacks include didSelectIndex setting host.selectedIndex, should/will/double/center callbacks. This means callback reentrancy is a compatibility requirement; G0 does not deduplicate it.
- `Tests/PToolsUIFoundationTests/PTTabBarAndGradientTests.swift`: media system images, selection insets, independent content sizing.
- `Tests/PToolsUIFoundationTests/PTAdaptiveBarLayoutTests.swift`: rail overflow selection, geometry ownership, resize, reserved regions, accessory passthrough, multi-scene.
- YD1688 external call-site exhaustive review is not performed here; do not declare cross-repo API freeze closed. Confirm its current YD26Tabbar and any subclasses before G1.

### Distribution/build baseline
- Package.swift: iOS 17, products ptools and PooToolsTabbar both point at target ptools, Base included in target sources; existing PToolsUIFoundationTests target depends on ptools and PooToolsPagingControl.
- PooTools.podspec: iOS 17, Core owns Base glob, Tabbar depends on Core, POOTOOLS_TABBAR / POOTOOLS_COCOAPODS conditions. Preserve membership and public API; do not split target.
- Existing shared example scheme: PooTools-Example. Existing quality workflow: .github/workflows/quality.yml, macOS runners, pull_request/master push/workflow_dispatch; Scripts/CI/quality_gate.sh tests currently runs selected foundation tests and cross-compiles other test targets, **does not run this UIKit suite**. SPM matrix: Scripts/CI/run_spm_onepass_audit.sh; existing full-module matrix workflow.
- The baseline includes iOS 27.1 SDK symbols behind availability guards; SDK must actually expose these declarations to compile. Availability is not compile-time symbol shielding.
- Previous SPM build confirmation is not G0 build evidence. This execution environment is Linux (Swift available, xcodebuild absent).

### Video baseline — qualitative, not geometry measurements
Reference supplied by user: 1280×720, 29.97 fps, 22.36 s. Sampled at approximately 1-second intervals (20-frame contact sheet, first ~20 seconds); perspective and fingers obscure exact geometry.
- ~0–3 s: bottom horizontal pill, multiple icon slots, separate circular trailing control, selection movement.
- ~4–5 s: expanded vertical menu rises from bottom group.
- ~6 s: collapses back to horizontal bar.
- ~7 s: expanded list visible again; ~8 s: collapsed.
- ~9–10 s: accessory/compact controls above the pill.
- ~11–19 s: wider camera angle, repeated content navigation; exact state changes not measured.
- User's authoritative capacity rule: without action max 5 slots (4+overflow when >5); with independent action max 4 (3+overflow when >4). Video is reference for appearance, not proof of capacity algorithm.
- Pending: record actual legacy PooTools-Example screenshots/recording on same device and theme; compare closed, selection, existing center action, accessory and minimize. Do not infer motion duration or corner geometry from this coarse sample.

## TAB-027 — existing UIKit feasibility

Static path: configure(items:) assigns all VCs → PTTabBarView.select(real index) → didSelectInsideIndex → selectedIndex → UIKit; inverse selectedIndex/selectedViewController observers → synchronizeSelection(to:). Hiding native tabBar by alpha does **not** establish that UIKit never uses More. Existing layout engine is not the owner of VC containment.

Added `Tests/PToolsUIFoundationTests/PTTabBarSelectionIntegrationTests.swift` in the existing test target. Cases: 6/7/12 real controllers each with/without existing centerRaised, every index via custom select and both UIKit setters, per-controller push/switch/revisit/pop, exact index and VC identity, actual visible view attached to host window, More exclusion, tabBarController reverse lookup, and legacy 4-tab callback/veto/reselect/center action. The center case is legacy only, not a test of the unimplemented trailing button. Test runner without an attached scene may need an app host; a failure to attach is not proof of a More routing defect.

### Execution instructions on macOS
Use Xcode that supports the SDK symbols in the pinned baseline; capture the real environment, do not guess the generated package scheme.
```bash
git switch feature/pttabbar-dynamic-overflow
git rev-parse HEAD
xcodebuild -version
xcodebuild -showsdks
xcodebuild -list -json
xcrun simctl list devices available
# Select the actual package scheme containing PToolsUIFoundationTests
# and a bootable installed iOS simulator UDID.
xcodebuild -scheme "$PACKAGE_SCHEME" -destination "platform=iOS Simulator,id=$SIMULATOR_UDID" \
  -only-testing:PToolsUIFoundationTests/PTTabBarSelectionIntegrationTests \
  -resultBundlePath /tmp/PTTabBar-G0.xcresult test
# Also run existing suite, SPM matrix and example/CocoaPods checks separately.
bash Scripts/CI/run_spm_onepass_audit.sh --build-all --configurations Debug,Release
bash Scripts/CI/quality_gate.sh pods
bash Scripts/CI/quality_gate.sh xcode
```
Use a new result bundle path for each run. Attach xcresult, screenshots, device/OS/SDK, exact SHA, pass/fail by case. Test iPhone on supported iOS 17/26/27 families where available; at least one actual device and an iPad/native renderer regression before marking G0 done. Run same routes by physical UI on the example/fixture (overflow menu itself is not implemented); repeat push/pop and confirm no visible system More list. If package test scheme cannot host UIKit, add an application-hosted test target or execute same fixture in example; keep gate blocked until window evidence is available.

### Failure decision
1. If any >5 selection or view/stack ownership assertion fails with an attached window, capture index, selected VC, More VC and visible stack; classify exact OS and entry route.
2. Try public UIKit APIs only and rerun all legacy and >5 tests. Do not truncate VC arrays, use KVC/private API, or fake selectedIndex. Do not silently replace UITabBarController.
3. If public UIKit routing is not sufficient, propose separately approved opt-in independent content host. Evaluate inherited selectedIndex/selectedViewController, UITabBarControllerDelegate, child.tabBarController, navigation manager ownership, accessory/visibility, native adaptation and lifecycle compatibility. No production fix without empirical evidence and approval.
4. Gate closure requires runtime pass on the supported matrix or approved public API adapter plus evidence. A green parse or compilation alone is insufficient.

## Evidence ledger

| Gate | Evidence | Status |
|---|---|---|
| TAB-001 source baseline and public API inventory | pinned source and this document | PASS (static only) |
| TAB-001 video baseline | 1-second sample, qualitative | PASS (qualitative only) |
| TAB-001 legacy screenshots and package build | Xcode/simulator unavailable; external consumer scan pending | OPEN |
| TAB-027 executable probes | test source added, not compiled/run | OPEN |
| TAB-027 6/7/12 real VC routing and navigation | no iOS runtime result | BLOCKED |
| G0 | both tasks require full evidence | BLOCKED; no later tasks |

Design defaults from plan (opt-in, last representative retention, accessory precedence, small-width reduction, badge aggregation, vertical rail policy and animation metrics) remain proposals. No changes to them in G0. No master merge.
