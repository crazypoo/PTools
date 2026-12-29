# PTools 本地化架构（PT601-V12）

## 资源 owner

| 资源 | 唯一 owner | 说明 |
| --- | --- | --- |
| 运行时用户可见文本 | `PToolsLocalization` | Foundation-only SwiftPM target，拥有 `Localizable.xcstrings` |
| UIKit 语言切换与视图监听 | `ptools/Language` | 只负责 UI 生命周期、通知和兼容入口 |
| Inspector 字体元数据 | `PToolsFontCatalogCore` | Foundation-only catalog |
| Inspector 字体 runtime | `PToolsInspectorFontRuntime` | UIKit 字体发现适配器，不复制字体目录 |
| 图片、图标、字体、Settings | 原有资源 owner | 不随文本 catalog 迁移 |
| LaunchScreen 文案 | Demo/系统启动屏幕资源 | 系统特殊资源，不混入运行时文本 catalog |

## 当前五语言矩阵

`Localizable.xcstrings` 的当前基线为 `en`、`es`、`zh-Hans`、`zh-Hant`、`zh-HK`。`PTDefaultLanguage` 继续为 `zh-Hans`。`PTLocale` 保留历史枚举值以维持 API 兼容，但不能把没有资源的枚举值宣称为已翻译语言。

## 查找边界

- `String.localized()` 使用 PTools 的文本 bundle。
- `localized(..., bundle:)` 仍允许宿主明确传入自己的 bundle/table。
- `Bundle.main` 不作为 Inspector 或 PTools 核心文本的隐式 fallback。
- 语言切换先提交 revision，再发布 `LanguageDidChangedKey`；UI 监听者自行刷新动态文本。

## 兼容与删除策略

旧版 `Localizable.strings` 在 parity 完成前保留为只读基线，但不再由 SwiftPM 文本 owner 打包。`LaunchScreen.strings` 与 `Settings.bundle/Root.strings` 属于系统特殊资源，除非系统支持并验证过，否则不迁移。
