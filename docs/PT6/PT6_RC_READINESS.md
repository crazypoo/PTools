# PT6-CLOSE-091～100 RC / GA Readiness（历史）

> 本文件是历史 RC/GA 规则与外部宿主责任记录。当前 V6 状态、阻塞和授权边界以
> [`PT6_V6_001_088_IMPLEMENTATION_STATUS.md`](PT6_V6_001_088_IMPLEMENTATION_STATUS.md)、
> [`PT6_RELEASE_FINAL_REPORT.md`](PT6_RELEASE_FINAL_REPORT.md) 和
> [`PT6_V6_RELEASE_CONTRACT.md`](PT6_V6_RELEASE_CONTRACT.md) 为准。

当前代码仍处于 PT6-CLOSE 收尾阶段。PTools 6.0 的代码侧合同、SwiftPM consumer 入口、迁移文档和回滚规则可以提前准备，但没有完整 runtime/host 证据时不能切换正式版本、创建 tag 或宣称 GA。

## Readiness checklist

| 任务 | 状态 | 证据/责任 |
| --- | --- | --- |
| PT6-186 | READY_FOR_HOST | `docs/PT6/PT6_RELEASE_POLICY.md` 记录历史 5.69.x lock 和回滚资料，不再要求当前主线发布 CocoaPods |
| PT6-187 | EXTERNAL_BLOCKED | NeonOcean_iOS 分支必须在其仓库建立；PTools 不跨仓库代建 |
| PT6-188 | PENDING_EXTERNAL_VALIDATION | BLE、配置、资源和页面生命周期由 Jax 真机/树莓派验收 |
| PT6-189 | EXTERNAL_BLOCKED | CrazyDashboard 分支必须在其仓库建立，且不得碰 Apple 账户/签名/付费能力 |
| PT6-190 | PENDING_EXTERNAL_VALIDATION | BLE、ride history、Replay、本地 profile 由 Jax 验收 |
| PT6-191 | EXTERNAL_BLOCKED | YD1688 PTools-only 分支必须在其仓库建立 |
| PT6-192 | PENDING_EXTERNAL_VALIDATION | 42 条当前映射与历史 44 条锁文件项先完成差异确认 |
| PT6-193 | PENDING_EXTERNAL_VALIDATION | YD1688 业务页面回归；不触发交易 |
| PT6-194 | PENDING_EXTERNAL_VALIDATION | 同设备/配置/数据集的 Release 性能对比 |
| PT6-195 | READY_FOR_HOST | 5.69.x 只作为历史锁定和 clean checkout 回滚资料，不依赖新的 trunk push |
| PT6-196 | READY_FOR_REVIEW | RC checklist 已有，但 external/runtime blockers 存在，不能创建正式 RC |
| PT6-197 | BLOCKED_BY_AUTHORIZATION | 需要额外发布授权；本分支不自动建立 RC tag |
| PT6-198 | PENDING_EXTERNAL_VALIDATION | 收集宿主反馈并绑定 regression、修复 commit 和再验收记录 |
| PT6-199 | BLOCKED_BY_EVIDENCE | GA checklist 只有在全量门禁、宿主和真机证据齐全后才可通过 |
| PT6-200 | BLOCKED_BY_AUTHORIZATION | **最终由 Jax 决定 6.0.0 GA tag/release** |

## 强制规则

- `CODE_DONE` 不等于 `VERIFIED`；`not_run` 不得转换成 `pass`。
- RC/GA 必须绑定 exact SHA、迁移文档、API diff、privacy/resource/archive 证据和宿主回归证据。
- 任何未批准 API removal、product alias 变化、重复 PTools 链接、资源丢失、open linker finding 或宿主回归失败都会阻断发布。
- 当前主线不创建新的 CocoaPods Podspec、Podfile entry、维护分支或静态版本；Demo 的第三方 Pods 仅限 Demo host。
- **不自动创建或推送 tag**；没有 Jax 的明确授权，不创建 `6.0.0-rc.N` 或 `6.0.0`。

## 可重复的静态检查

```sh
python3 Scripts/CI/validate_pt6_consumer_release_contract.py
python3 Scripts/CI/validate_pt6_api_diff_contract.py
python3 Scripts/CI/validate_pt6_host_migration_packet.py
python3 Scripts/CI/validate_pt6_rc_readiness.py
```

`validate_pt6_rc_readiness.py --require-ready` 会在缺少显式审批 artifact 时失败，这是有意保留的安全闸门。
