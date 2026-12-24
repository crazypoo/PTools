# PTools 6.0 SwiftPM-only 发布与回退契约

本文件收口 PT6-CLOSE-002、PT6-CLOSE-091～100 的工程规则。PTools 6.0 主线只维护 Swift Package Manager；本仓库不再创建、发布或维护新的 CocoaPods 版本、Podspec 或维护分支。

## 版本线

| 版本线 | 允许内容 | 禁止内容 |
| --- | --- | --- |
| 5.69.x 历史快照 | 仅作为既有消费者的回滚资料和历史 provenance | 在当前主线继续发布、补发 tag、更新 Podspec 或把新 API 回流 |
| `6.0.0-dev` | SwiftPM 代码、迁移文档、consumer fixture、Demo hybrid host | 正式 tag、未授权宿主仓库修改、Apple 账户/服务端变更 |
| `6.0.0-rc.N` | 仅在代码门禁、Demo、consumer 和获批准的宿主证据完整后建立 | 把 `CODE_DONE`、静态扫描或未运行的 build 标成 RC/GA |
| `6.0.0` | 仅由 Jax 以已验证的 exact SHA 建立 | 自动创建、自动推送或覆盖历史 tag |

`VERSION` 在代码门禁、Demo 和宿主验收完成前保持当前开发基线，不把未验证的 6.0 当作正式发布。代码侧完成后才允许改成有效的 `6.0.0-dev` prerelease；正式 `6.0.0` 仍由 Jax 决定。

## CocoaPods 历史回滚

历史 CocoaPods consumer 的 `Podfile.lock`、已存在的 Git ref 和资源版本只能作为回滚资料保存。当前主线不保留可执行的 PTools Podfile/Podspec 入口，也不依赖 CocoaPods Trunk。需要回滚时，使用消费者自己保存的原始 checkout 和 lock，不能要求当前主线重新发布 5.69.x。

## SwiftPM 锁定方式

每个 RC consumer 必须记录：PTools exact commit、`Package.resolved`、Xcode/SDK、构建配置、产品/import、报告 SHA 和回滚点。Demo 可以继续使用其他第三方 Pods，但同一个 App 不能同时编译两份 PTools 源码；PTools 自身的 library、consumer fixture、CI 和发布门禁不得执行 `pod install`、`pod lint` 或解析 Podspec。

## 发布门禁

1. `report/spm/` inventory、ownership、dependency、resource 和 API report 必须来自同一 commit。
2. 所有未执行的 consumer build、Simulator XCTest、宿主回归和真机回归保持 `pending`。
3. 未批准的 API removal、产品 alias 变化、资源丢失、隐私/Debug 依赖、重复 PTools 链接或 open linker finding 阻断 RC。
4. Demo-only Pods 必须有明确 allowlist；它们不能成为 PTools library 或 release gate 的依赖。
5. GA tag 必须由 Jax 明确决定，并绑定已验证 commit；本仓库不会自动创建或推送 tag。
