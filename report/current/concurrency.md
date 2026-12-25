<!--
Current report metadata.
AUTO-GENERATED FILE.
Repository: crazypoo/PTools
Branch: master
Source revision: de8b0879687cee5db346a64d1dd734302fd3bf60
Source version: 6.0.1
Source inputs digest: 6a1b33ce0eb256c2725a34c725be56fa0c06da8419bbc7a9dd925c7095eb8ba5
Generator version: 1
Generator: Scripts/report_concurrency.rb
Generated at: 2026-12-25T07:23:43Z
-->

# PTools 当前 Swift 6 并发扫描

本报告只记录现状；系统对象兼容包装器必须继续登记在 Scripts/unchecked_sendable_allowlist.txt。

| 规则 | 数量 |
| --- | ---: |
| main_queue_async | 24 |
| task_detached | 42 |
| unchecked_sendable | 68 |

## 约束

- 业务共享状态不得新增 @unchecked Sendable。
- 生产代码不得新增 nonisolated(unsafe)。
- Any、Progress 和 UIKit/PhotoKit 对象不得直接跨 actor 传递。
- Task.detached 只能用于明确不继承 actor 状态的纯后台工作。
