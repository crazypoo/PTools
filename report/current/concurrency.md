<!--
Current report metadata.
AUTO-GENERATED FILE.
Repository: crazypoo/PTools
Branch: master
Source revision: cf460c81864b6fd0a1c7bbc843239cf228518250
Source version: 6.0.0
Source inputs digest: 9408db78e72c9816c45582d4a7a4b00dba6d3917a921956d1ace149663fd5af4
Generator version: 1
Generator: Scripts/report_concurrency.rb
Generated at: 2026-12-23T14:38:37Z
-->

# PTools 当前 Swift 6 并发扫描

本报告只记录现状；系统对象兼容包装器必须继续登记在 Scripts/unchecked_sendable_allowlist.txt。

| 规则 | 数量 |
| --- | ---: |
| main_queue_async | 24 |
| nonisolated_unsafe | 1 |
| task_detached | 41 |
| unchecked_sendable | 54 |

## 约束

- 业务共享状态不得新增 @unchecked Sendable。
- 生产代码不得新增 nonisolated(unsafe)。
- Any、Progress 和 UIKit/PhotoKit 对象不得直接跨 actor 传递。
- Task.detached 只能用于明确不继承 actor 状态的纯后台工作。
