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

# PTools 当前弃用入口清单

本报告从当前源码扫描弃用属性和历史拼写；删除前必须通过 `docs/migration/MIGRATION_6.md` 的宿主回归门槛。

| 位置 | 旧入口 | 推荐入口 |
| --- | --- | --- |
| `PooToolsSource/Category/String+PTEX.swift:536` | `@available deprecated` | `兼容入口，迁移到 MIGRATION_6.md` |
| `PooToolsSource/LocalConsole/ResizeController.swift:609` | `@available deprecated` | `兼容入口，迁移到 MIGRATION_6.md` |

扫描数量：`2`。该数量用于发现漂移，不代表可以自动删除公开 API。
