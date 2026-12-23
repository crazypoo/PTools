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

# PTools 当前弃用入口清单

本报告从当前源码扫描弃用属性和历史拼写；删除前必须通过 `docs/migration/MIGRATION_6.md` 的宿主回归门槛。

| 位置 | 旧入口 | 推荐入口 |
| --- | --- | --- |
| `PooToolsSource/Category/String+PTEX.swift:536` | `@available deprecated` | `兼容入口，迁移到 MIGRATION_6.md` |
| `PooToolsSource/LocalConsole/ResizeController.swift:609` | `@available deprecated` | `兼容入口，迁移到 MIGRATION_6.md` |

扫描数量：`2`。该数量用于发现漂移，不代表可以自动删除公开 API。
