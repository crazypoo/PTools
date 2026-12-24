<!--
Current report metadata.
AUTO-GENERATED FILE.
Repository: crazypoo/PTools
Branch: master
Source revision: 9194bed5b854db037aab1812ce176667c1f73cc5
Source version: 6.0.1
Source inputs digest: 2f67a6c8c47314660e0f589c6dc44f9efabc03879667518f53a9b8ea9378f20a
Generator version: 1
Generator: Scripts/report_current_summaries.rb
Generated at: 2026-12-24T12:27:23Z
-->

# PTools 当前弃用入口清单

本报告从当前源码扫描弃用属性和历史拼写；删除前必须通过 `docs/migration/MIGRATION_6.md` 的宿主回归门槛。

| 位置 | 旧入口 | 推荐入口 |
| --- | --- | --- |
| `PooToolsSource/Category/String+PTEX.swift:536` | `@available deprecated` | `兼容入口，迁移到 MIGRATION_6.md` |
| `PooToolsSource/LocalConsole/ResizeController.swift:609` | `@available deprecated` | `兼容入口，迁移到 MIGRATION_6.md` |

扫描数量：`2`。该数量用于发现漂移，不代表可以自动删除公开 API。
