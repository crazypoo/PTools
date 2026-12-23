<!--
Current report metadata.
AUTO-GENERATED FILE.
Repository: crazypoo/PTools
Branch: master
Source revision: e5059d67b1b2ee2b646e8657d717669835aa1d77
Source version: 6.0.0
Source inputs digest: b8d5c74cc4e8b0d077bd28326818317bbbccf628092b8f797e0cbb64e5993417
Generator version: 1
Generator: Scripts/report_current_summaries.rb
Generated at: 2026-12-23T09:47:11Z
-->

# PTools 当前回归状态

本报告只记录当前基线和验证边界；静态通过不等于真机或真实宿主通过。

- 当前 podspec 版本：`6.0.0`
- 最新正式 Git tag：`5.67.3`
- 当前提交：`e5059d67b1b2ee2b646e8657d717669835aa1d77`
- 当前状态：`static_and_build_evidence_required`

## 发布前仍需人工确认

- [ ] PooTools-Example iOS Simulator Debug / Release
- [ ] CocoaPods Core 与目标 subspec lint
- [ ] 真机多 Scene、权限、媒体和导航回归
- [ ] PTInstruments CPU、内存、FPS、hitch 和长会话基线
- [ ] 至少一个真实宿主项目完成迁移回归

证据文件应放入 `report/baselines/<version>/`，不覆盖当前报告。
