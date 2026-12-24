# PTools 6.x 路线图

## 6.0.0 当前收尾

PT6-V6-001～088 的范围是 6.0.0 cleanup 和 release handoff：

- 收口原生 `Codable/PTModel` 与 typed Network API；
- 移除 SmartCodable、KakaJSON 和 Network legacy adapters；
- 重建 SwiftPM consumer、模块索引、隐私/安全和 provenance 证据；
- 将真机、签名、Archive、外部宿主和发布授权明确交给 Jax。

V6 不新增 6.1 API，也不把清理工作拆成新的公共兼容层。

## 6.0.0 之后的候选方向

这些内容只是候选主题，不代表已经承诺或进入当前 manifest：

1. 以真实宿主反馈为依据补充 PTModel/Network 的新能力，而不是恢复已退役 codec。
2. 优化 consumer build diagnostics、增量编译和 release provenance 的可读性。
3. 在有明确需求时评估 Swift 6.x、iOS 新版本和模块化边界的兼容升级。
4. 依据真实设备性能与隐私审核结果决定后续 API；没有宿主证据的主题不进入公共接口。

任何 6.1/6.2 计划必须单独建立需求、API diff、迁移策略和验证责任，不能通过修改本文件把 V6
cleanup 重新包装成新 API。
