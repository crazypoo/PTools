<!--
Current report metadata.
AUTO-GENERATED FILE.
Repository: crazypoo/PTools
Branch: master
Source revision: 9194bed5b854db037aab1812ce176667c1f73cc5
Source version: 6.0.1
Source inputs digest: 2f67a6c8c47314660e0f589c6dc44f9efabc03879667518f53a9b8ea9378f20a
Generator version: 1
Generator: current-report-normalizer
Generated at: 2026-12-24T12:27:23Z
-->

# MessageKit acceptance checklist

Source implementation: 95/100; three partially verified tasks (060, 070, 087), two pending measurements (082, 090). Source-completed tasks 030 and 037 still need UIKit visual acceptance.

## Executed in this session

`bash Scripts/check_messagekit_core.sh` compiles the two production Foundation-only files and the harness with Swift 6 strict concurrency. The equivalent direct compile/run on hash-matched files passed on Linux Swift 6.2.1. See [implementation audit](messagekit_upgrade.md) for exact output. It is not a UIKit build.

## Remaining runtime acceptance

| ID | Required verification | Evidence |
| --- | --- | --- |
| 030 | Long English/Chinese/RTL receipt strings; Dynamic Type incl accessibility sizes; icon-only VoiceOver labels; status variants | Actual screenshots and accessibility output; source assertions exist |
| 037 | Incoming/outgoing RTL, iPad split view, rotation, supported container widths | Real bounds and screenshot matrix; source assertions exist |
| 060 | Fast scroll, keyboard show/hide, overlapping/stale history, orientation, conversation switch, receipt batch while anchored | Visible event logs and anchor identity/offset; core geometry/dwell checks pass |
| 070 | Rapid reuse; video thumbnail/download cancellation; voice switching; map cancellation; file metadata and receipt burst simultaneously | Resource transition counters and stale callback checks; simulated broker checks pass |
| 087 | Compile MessageKit and host Demo with intended Apple SDK, Swift 6 strict concurrency | Actual Xcode build diagnostics; two Foundation files typechecked |
| 082 | Baseline on pre-upgrade revision, same 100/1000/5000 fixture | Main-thread time, frame time, peak memory, layout and Cell updates, resource requests |
| 090 | Repeat 082 on current revision and compare | Comparable real device results; fix or document any regression |

Use same device, OS, app/build configuration, dataset, network/cache conditions and measurement duration. For repeatability, use the Demo stress menus (100/1000/5000), receipt batch, history prepend, and aggregate diagnostics. Capture frame/main-thread time with Instruments (Animation Hitches/Time Profiler), peak memory with Allocations or Xcode Memory report. Record a cold and warm run separately. The previous revision may lack new diagnostic counters; use Instruments or equivalent legacy instrumentation rather than comparing unlike quantities.

`resourceStarts` counts UI resource loading transitions, not underlying unique network requests. The broker counts provider starts/coalesced subscribers separately; use actual network/transfer traces for physical requests. Do not infer device frame rate or memory from the deterministic core harness.

Run PToolsMessageKitTests on an iOS simulator using the intended package/Demo test scheme. New PTChatClosureTests cases are source fixtures, not run in this session. Repeat the interactive scenarios on real hardware. Record revision, device, OS, build settings, measurement method and failures before release.
