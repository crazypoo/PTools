# PTools 6.0.4 PT604-V2 handoff

## Scope

- `PT604-V2-001～030` 已完成六个阶段（A～F）的源码与静态收口。
- 当前版本来源为根目录 `VERSION`：`6.0.4`。
- 不可变 6.0.3 基线：commit `25ebb9be427adf60d0a67eb6cb4f5cfdb831e4c6`，tree `824c3d2a0d3eceac61083cb409bb056900657ba7`。
- 6.0.4 V1 candidate anchor：commit `4adf1d1a9139f3544aaba659f79a71f03d8dd696`，tree `65011acba938d0c88b780a59bce1724e62cd31fc`。

## Completed closure

- A：版本感知 scope、历史证据隔离、工作流路由、SPM/API ownership 和 A/B manifest。
- B：按钮/加载协调器、图片状态、Fusion Cell、RichText 缓存与附件生命周期。
- C：图片零尺寸终态、in-flight lease、解码预算、GIF manager 和高频图片消费者。
- D：PhotoKit quarantine、Collection legacy pagination/geometry、Form mutation/refresh receipt。
- E：Overlay 同 Scene、TabBar/Banner 签名与动画一致性、per-instance render receipt owner。
- F：行为合同、Demo/消费者矩阵、String Catalog/可访问性/隐私合同、PTWeb SwiftPM 依赖闭环和本次交接记录。

## Local checks

本次静态交接使用以下检查，结果应以当前工作树重新执行的输出为准：

- `python3 Tests/CI/test_validate_pt604_v2_release_gate.py`
- `python3 Tests/CI/test_pt604_v2_behavior_contract.py`
- `python3 Tests/CI/test_pt604_v2_localization_privacy_contract.py`
- `python3 Scripts/CI/validate_pt604_v2_release_gate.py --working-tree --phase F`
- 相关 Swift 文件 `swiftc -frontend -parse` 语法检查
- 相关变更 `git diff --check`

## External validation boundary

- Xcode consumer build、宿主运行时、真机、视觉/Accessibility、本地化视觉、性能/Instruments、Archive/signing 尚未由本地静态脚本替代，统一保持 `PENDING_JAX`。
- 正式 candidate 必须绑定实际候选 commit/tree，并通过外部验证；working-tree gate 只用于开发反馈。
- 本次没有创建正式 `6.0.4` tag，也没有推送远端。是否打 tag 由 Jax 完成外部验收后决定。
