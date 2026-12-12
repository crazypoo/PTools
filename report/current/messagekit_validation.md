# MessageKit remaining acceptance checklist

Use the same iOS version, device, build configuration and data set for old and new builds. Keep verification results separate from source implementation.

| ID | Required validation | Evidence |
| --- | --- | --- |
| 030 | Large accessibility text sizes; long English/Chinese/RTL strings; icon-only status with VoiceOver label; pending, failed, delivered and read snapshots | Screenshot matrix and VoiceOver output |
| 037 | Incoming/outgoing layout, RTL, iPad split view, orientation and supported foldable/container widths; inspect overflow and reuse | Screenshots and reproduction notes |
| 060 | Fast scrolling, keyboard show/hide, history prepend, rotation, conversation switch and receipt batch while anchored | Anchor message identity and visible event records |
| 070 | Rapid cell reuse; video cover generation; voice switch; map cancellation; file size lookup and receipt burst in parallel | Cancellation/request counters, stale callback checks |
| 082 | Baseline on prior revision using same 100/1000/5000 datasets | Main-thread time, frame time, memory peak, layout and cell reconfiguration counts |
| 087 | Compile MessageKit and host Demo with intended Apple SDK and strict concurrency; inspect actor-isolation diagnostics | Build log and any fixes |
| 090 | Repeat 082 on upgraded revision and compare; fix regressions or record blockers | Comparable measurements, not estimated FPS |

Run existing PToolsMessageKitTests through the Xcode package test scheme on an iOS simulator where available. Exercise Demo legacy and modern modes and custom cells, then repeat the resource and scroll scenarios on real hardware. Record commit SHA, device, OS, build configuration and measurement method. This checklist is not evidence that these tests passed.
