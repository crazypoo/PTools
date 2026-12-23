<!--
Current report metadata.
AUTO-GENERATED FILE.
Repository: crazypoo/PTools
Branch: master
Source revision: e5059d67b1b2ee2b646e8657d717669835aa1d77
Source version: 6.0.0
Source inputs digest: b8d5c74cc4e8b0d077bd28326818317bbbccf628092b8f797e0cbb64e5993417
Generator version: 1
Generator: Scripts/report_concurrency.rb
Generated at: 2026-12-23T09:47:11Z
-->

# PTools 当前 Swift 6 并发扫描

本报告只记录现状；系统对象兼容包装器必须继续登记在 Scripts/unchecked_sendable_allowlist.txt。

| 规则 | 数量 |
| --- | ---: |
| main_queue_async | 24 |
| task_detached | 41 |
| unchecked_sendable | 53 |

## 约束

- 业务共享状态不得新增 @unchecked Sendable。
- 生产代码不得新增 nonisolated(unsafe)。
- Any、Progress 和 UIKit/PhotoKit 对象不得直接跨 actor 传递。
- Task.detached 只能用于明确不继承 actor 状态的纯后台工作。
