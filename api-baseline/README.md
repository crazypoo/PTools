# Public API Baseline

`api-baseline/` 保存发布版本的公开 Swift API 快照。5.64.4 使用从 `5.64.4` tag 导出的冻结快照，
后续版本应继续在发布前保存上一正式版本的 API 基线；缺少快照时门禁会明确打印回退，而不会伪造版本快照：

- 新增 API 必须出现在 CHANGELOG 或迁移文档中。
- 删除 API 和 breaking signature 默认让门禁失败。
- deprecated API 必须注明兼容入口、canonical 入口和 6.0 删除条件。
- 5.23.0 和 5.24.0 的 `removals_<version>.txt` 延续登记 5.22 日志兼容层已经审阅的删除项，避免旧迁移在新版本中被重复判定为未审阅。
- API 比较会忽略默认参数表达式；默认值变化不改变 Swift 方法签名，但仍必须在迁移文档中说明行为变化。
- 当前报告来自 `Scripts/report_public_api.rb`；比较由 `Scripts/compare_public_api.rb` 完成。历史 baseline 保留原始 schema 与提交追溯信息。

## 目录约定

```text
api-baseline/
├── 5.18.2/
│   └── public_api.json
├── 5.35.0/
│   └── public_api.json
├── 5.64.4/
│   └── public_api.json
├── 6.0.0/
│   ├── public_api.json
│   └── public_api.md
└── removals_<version>.txt
```

更新 API 快照时必须同时运行：

```bash
bash Scripts/validate_api_baseline.sh
```

当前快照不是 ABI 保证，也不替代 iOS Simulator、真实宿主或真机编译验证。
