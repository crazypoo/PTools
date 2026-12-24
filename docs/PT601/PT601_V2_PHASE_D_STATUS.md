# PT601-V2 阶段 D 实施状态（048～062）

本阶段收敛 Network、Realtime、Transfer、PTModel、Storage、Auth、Router、Permission、App Links、配置和同步边界。重点是把“可注入”落实为明确的错误语义、把退避与超时落实为有限数值、把旧回调和旧 generation 结果挡在当前状态之外。

## 进度

| 任务 | 状态 | 实施结果 |
|---|---|---|
| PT601-V2-048 | CODE_DONE | headless transport 明确接受 304；非成功状态和 transport error 统一映射为 `PTNetworkError`。 |
| PT601-V2-049 | CODE_DONE | retry policy、Retry-After、指数退避和毫秒换算均拒绝 NaN/Infinity、负值和超大值。 |
| PT601-V2-050 | NO_CHANGE_VERIFIED | 现有 `RequestDeduplicator` 保持 subscriber 独立取消、最后一个 waiter 才取消共享任务；`PTNetworkRequestLifecycle` 丢弃旧 generation。 |
| PT601-V2-051 | CODE_DONE | SSE 活跃客户端计数使用 defer 收口；已有 parser、header/body、range、multipart、idle timeout 和临时文件清理边界继续保留。 |
| PT601-V2-052 | CODE_DONE | WebBridge 增加调用方 cancellation gate；WebCore timeout 有界；WKWebView load helper 不再替换宿主的 user-content controller，也不再注入硬编码 Cookie。 |
| PT601-V2-053 | CODE_DONE | WebSocket 连接 generation、取消前安装 continuation、reconnect/heartbeat 有界；Realtime SSE event/data budget 失败关闭。 |
| PT601-V2-054 | NO_CHANGE_VERIFIED | Transfer 文件句柄关闭、重试退避、request/resource timeout 和取消路径保持有界。 |
| PT601-V2-055 | CODE_DONE | `PTJSONNumber.doubleValue` 不再把超出 Double 范围的 JSON lexeme 暴露为 Infinity；UIKit geometry/color codec 同样拒绝非有限值。 |
| PT601-V2-056 | NO_CHANGE_VERIFIED | native Codable/PTModel migration、宏入口和 Combine/Observation 均保持可选适配层；未发现 KakaJSON/SmartCodable 活跃依赖。 |
| PT601-V2-057 | CODE_DONE | storage remove key 校验补齐；migration 支持连续链、拒绝重复/倒退并捕获 schema marker 进入 undo log；SQLite actor/transaction/WAL 结构保持。 |
| PT601-V2-058 | NO_CHANGE_VERIFIED | Keychain storage、Auth actor、refresh coordinator 和 session-change invalidation 保持单一 owner。 |
| PT601-V2-059 | CODE_DONE | RouterManager 对同一 route catalog 使用 signature 去重，重复调用不会无限追加 pattern；service manager 继续 actor-owned。 |
| PT601-V2-060 | NO_CHANGE_VERIFIED | `PTPermission` 的 `inFlightStatusTask` 为实例属性，状态查询完成后清空；已有 exactly-once completion gate 保持。 |
| PT601-V2-061 | CODE_DONE | application catalog fallback 仅允许带 host 的 HTTP(S)，实际 open 前再次 fail-closed 校验；修正 app-store catalog 的 scheme-only fallback。 |
| PT601-V2-062 | CODE_DONE | remote config/sync retry 数值有界；sync cancellation 不再落盘为失败 mutation；background/observability 保持 completion/expiration 和 actor owner。 |

## 自动化门禁

```text
Scripts/CI/validate_pt601_v2_phase_d.py
Tests/PToolsNetworkTests/PTNetworkPhaseDTests.swift
```

静态门禁覆盖 typed transport status、Retry-After/指数退避、request generation、HTTP/SSE budget、WebKit cancellation、socket generation、模型有限数值、storage migration rollback、router idempotency、application fallback allowlist 以及同步取消。

## 尚待 Jax 验证

- Xcode Demo、SwiftPM products 和消费者工程完整编译；
- 真实 URLSession/Alamofire 4xx、304、超时、取消、认证刷新和重复订阅；
- WebKit 多次 reload、跨 frame/origin、宿主已有 user scripts/cookies；
- Socket 重连、SSE 超预算、Transfer 断点续传和磁盘空间异常；
- Storage/SQLite 真实迁移失败恢复、Keychain entitlement、deep-link 多 scene presentation；
- Archive、签名、真机运行、视觉和性能证据。
