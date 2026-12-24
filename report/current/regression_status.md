<!--
Current report metadata.
AUTO-GENERATED FILE.
Repository: crazypoo/PTools
Branch: master
Source revision: cf460c81864b6fd0a1c7bbc843239cf228518250
Source version: 6.0.0
Source inputs digest: 9408db78e72c9816c45582d4a7a4b00dba6d3917a921956d1ace149663fd5af4
Generator version: 1
Generator: Scripts/report_current_summaries.rb
Generated at: 2026-12-23T14:38:37Z
-->

# PTools 当前回归状态

本报告只记录当前基线和验证边界；静态通过不等于真机或真实宿主通过。

- 当前 podspec 版本：`6.0.0`
- 最新正式 Git tag：`5.67.3`
- 当前提交：`cf460c81864b6fd0a1c7bbc843239cf228518250`
- 当前状态：`static_and_build_evidence_required`

## 发布前仍需人工确认

- [ ] PooTools-Example iOS Simulator Debug / Release
- [ ] CocoaPods Core 与目标 subspec lint
- [ ] 真机多 Scene、权限、媒体和导航回归
- [ ] PTInstruments CPU、内存、FPS、hitch 和长会话基线
- [ ] 至少一个真实宿主项目完成迁移回归

证据文件应放入 `report/baselines/<version>/`，不覆盖当前报告。
