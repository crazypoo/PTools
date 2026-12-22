# PTools 6.0 发布与回退契约

本文件收口 PT6-008～020 的工程规则。它只约束实施分支，不创建 release tag，也不替代 Jax 的 GA 决定。

## 版本线

| 版本线 | 允许内容 | 禁止内容 |
| --- | --- | --- |
| 5.69.x CocoaPods | 仅 bugfix、资源/构建修复和必要安全修复 | 6.0 breaking API、SwiftPM-only 入口、未批准的产品删除 |
| `pt6-001-200-swiftpm` | 6.0 代码、SwiftPM 工具链、迁移文档和新 consumer fixture | 正式 `6.0.0` tag、宿主仓库修改、Apple 账户/服务端变更 |
| `6.0.0-rc.N` | 只在代码门禁和批准的宿主回归完成后建立 | 把 `CODE_DONE` 或未运行的 build 标成 GA |
| `6.0.0` | 仅由 Jax 以验收 commit 建立 | 自动创建、自动推送或覆盖历史 tag |

`VERSION` 继续作为单一版本来源，现阶段保持 `5.69.0`，避免在未完成 consumer/宿主验收时误发布正式 6.0.0。开发阶段由分支名、状态台账和 RC 文档表达，不改写 5.69 的兼容线。

## CocoaPods 5.69 锁定方式

```ruby
pod 'PooTools/Core',
    :git => 'https://github.com/crazypoo/PTools.git',
    :tag => '5.69.0'
```

在已锁定的 5.69 consumer 中使用：

```bash
pod install --deployment
```

如果必须回退，恢复原来的 `Podfile.lock`、PTools Git tag 和资源版本，再执行 `pod install --deployment`；不要依赖新的 CocoaPods Trunk push。当前 refs 没有 `5.69.0` tag，因此该安装示例在 tag 建立前只作为契约，不得宣称已可下载。

## SwiftPM 锁定方式

RC consumer 必须记录：PTools exact commit、`Package.resolved`、Xcode/SDK、构建配置和产品/import。正式 tag 前不让宿主依赖浮动 branch，也不让 CocoaPods 和 SwiftPM 同时编译同一份 PTools 源码。

## 发布门禁

1. `report/spm/` inventory、ownership、dependency、resource 和 API report 必须来自同一 commit。
2. 所有未执行的 consumer build、Simulator XCTest、宿主回归和真机回归保持 `pending`。
3. 未批准的 API removal、产品 alias 变化、资源丢失、隐私/Debug 依赖或 open linker finding 阻断 RC。
4. GA tag 必须由 Jax 明确决定，并绑定已验证 commit；本分支不会自动创建或推送 tag。
