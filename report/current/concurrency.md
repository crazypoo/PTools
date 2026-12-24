<!--
Current report metadata.
AUTO-GENERATED FILE.
Repository: crazypoo/PTools
Branch: master
Source revision: 402216bd4881cb54a662143977c464064c604b92
Source version: 6.0.0
Source inputs digest: 4ac39d6a48ffeeea2dcd1e0190153b4820960f6a1920488c3d0c9bd317cdeda1
Generator version: 1
Generator: Scripts/report_concurrency.rb
Generated at: 2026-12-24T08:39:02Z
-->

# PTools 当前 Swift 6 并发扫描

本报告只记录现状；系统对象兼容包装器必须继续登记在 Scripts/unchecked_sendable_allowlist.txt。

| 规则 | 数量 |
| --- | ---: |
| main_queue_async | 24 |
| task_detached | 42 |
| unchecked_sendable | 62 |

## 约束

- 业务共享状态不得新增 @unchecked Sendable。
- 生产代码不得新增 nonisolated(unsafe)。
- Any、Progress 和 UIKit/PhotoKit 对象不得直接跨 actor 传递。
- Task.detached 只能用于明确不继承 actor 状态的纯后台工作。
