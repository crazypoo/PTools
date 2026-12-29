# PT601-V12 本地化 Playground 与宿主验收

V12 把运行时文本迁移到 `PToolsLocalization` 的 `Localizable.xcstrings`，但真机布局和系统宿主行为仍由集成方验收。

## Playground 场景

在 Demo 或宿主应用中依次执行：

1. 通过 `PTLanguage.share.language` 切换 `en`、`es`、`zh-Hans`、`zh-Hant`、`zh-HK`。
2. 观察 TabBar 溢出菜单、Picker/TreePicker、权限页面、滤镜名称、PDF 标题、DarkMode 和 PhotoPicker 的默认文案。
3. 设置 `PTDarkModeOption.smartCellName` 或 `PTMediaLibUIConfig.share.alertTitle`，切换语言后确认显式覆盖不被重写；调用 `resetLocalizedTextOverrides()` 后恢复当前语言默认值。
4. 使用 `Data/pt601-v12-localization-fixtures.json` 中的长文本、RTL 和格式化参数场景检查布局。

## 资源边界

- `PToolsLocalization` 是运行时 `Localizable.xcstrings` 的唯一文本 owner。
- Inspector 只读取 `PToolsDebugInspectorUI` 自己的 `Inspector.xcstrings`。
- `Settings.bundle/Root.strings` 和 LaunchScreen 文案保留为系统特殊资源。
- 旧版 `Localizable.strings` 只作为 parity 基线，未满足移除条件前不删除。

## 自动检查

```sh
python3 Scripts/Localization/migrate_localizations.py --check \
  --report report/localization/pt601-v12-localization-report.json
python3 Scripts/CI/validate_pt601_v12_phase_e.py
```
