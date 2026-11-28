# PTTABBAR_DYNAMIC_GLASS_UPGRADE_PLAN — G1 implementation evidence

Base: b7d3eb7d5a6bfe767866bc43136e71463ce04de5. Branch: feature/pttabbar-dynamic-overflow.

## Scope and gate
G0 evidence is still BLOCKED (TAB-001 package/demo and TAB-027 UIKit More runtime); the branch has no associated PR workflow runs or combined status entries at inspection. User requested G1, so this commit implements the isolated data/transaction layer only. No live renderer, VC containment, legacy selection dispatch, or new trailing-button UI is enabled. Do not treat this as permission to start G2 or merge/release.

## Implementation ledger
| ID | Code / evidence | Status |
|---|---|---|
| TAB-002 | Shared pure slot projection; existing layout engine and adaptive resolver staging entry points | IN_PROGRESS; UIKit wrapper compilation/runtime pending |
| TAB-003 | Value reducer, hidden/minimized/menu phases, generation, stale completion rejection; optional transaction in existing PTTabBarState | IN_PROGRESS; pure core verified, live lifecycle not wired |
| TAB-019 | automatic 5/4, disabled, custom positive cap; 0–30, two placements, width constraints and compact fallback | VERIFIED (isolated Swift core only; review pending) |
| TAB-020 | ordered regular and overflow partitions, single representative, compact fallback flag | IN_PROGRESS; adaptive menu data consumer not yet wired |
| TAB-021 | action configuration presence drives capacity, not transient view visibility; center/trailing placement value | IN_PROGRESS; actual action host later |
| TAB-022 | stable config ID or VC identity, current real index, slot lookup; reject duplicates atomically | IN_PROGRESS; UI gesture/badge closures and delegate mapping pending |
| TAB-023 | first/selected/last representative, removal or reordering fallback, silent sync | VERIFIED (isolated Swift core only; view rendering pending) |
| TAB-026 | atomic reconcile; preserve identity, nearest surviving selection, empty config, invalid input rejection | IN_PROGRESS; actual item/VC reuse, Badge and media not changed |
| TAB-030 | should/will/apply/did/inside, veto keeps menu, repeat semantics, feedback, reentrant queue, same-ID ack suppression, stale index guard | IN_PROGRESS; actual UIKit delegate and existing callback bridge pending |

## Evidence
The exact standalone Swift source blob 323f024e833c029989b9954618ffe6b1765e178f was typechecked with Swift 6 on Linux, then compiled together with a standalone assertion harness. Result: PASS: 620 capacity cases + geometry/state/selection assertions. Matrix = 31 counts × 2 action states × 2 placements × 5 policies. The harness additionally checked narrow/compact width, representative retention and reorder, duplicate/invalid capacity atomic rejection, stale menu generations, hidden/minimized state, empty selection, veto/repeat/silent sync, same-ID callback recursion and callback mutation invalidation. The iOS XCTest file is added but not built or run; source wrapper typechecking, iOS packaging/governance gates, legacy regression and native More integration are not established by Linux evidence.

## Decisions
- New value-type config defaults disabled. No public live dynamicConfiguration property yet. Existing setup/select/configure initializers and legacy flow unchanged; additive identifier overload permits stable business IDs, fallback uses current VC identity. Empty explicit strings are currently treated as ordinary explicit IDs; duplicate IDs are rejected.
- Custom positive cap counts tab slots, excludes action. In automatic mode normal width is 5/4; extreme width returns explicit compact fallback (no tiny fake slot). Fallback rendering belongs to future UI work. Both action positions count as one configured action; no runtime action inference or fake VC.
- Nearest surviving previous ID when selected item is removed; if no old ID survives, use clamped previous index. Identity reconcile is silent. A reentrant selection transaction coalesces pending requests by ID and limits cycles to one visit per ID per dispatch; callbacks invalidated by configuration change do not send stale indices. This is proposed behavior, not a new legacy delegate contract.
- Adaptive vertical/system rendering is deliberately unchanged; no geometry owner replacement. Stage helper is not called by setup or configure. G0 remains a hard release/activation gate.

## Remaining
Run G0 iOS More tests, then compile these sources and run PTTabBarOverflowProjectionTests and existing UIKit suites using the real package scheme. Wire a single live owner only after G0; review public API additions and governance baseline. Record reviewer, SHA, xcresult and runtime traces before marking DONE. No master merge.
