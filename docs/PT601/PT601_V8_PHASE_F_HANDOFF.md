# PT601-V8 Phase F（054）最终交接

更新时间：2026-12-28（Asia/Shanghai）

## 交接状态

- PT601-V8-001～053：源码与静态合同已闭环。
- PT601-V8-054：交接合同已建立，状态为 `CODE_DONE`。
- 6.0.0 tag：保持 immutable。
- 6.0.1 commit、push、tag、release：不由本轮自动执行，仍由 Jax 决定。
- consumer matrix、Xcode 编译/Archive、运行时、性能、无障碍、视觉和真机：全部保持 `PENDING_JAX`。

## Jax 验证入口

1. 在当前工作树确认 exact candidate SHA；不要把旧 tag 或旧 lockfile 的结果当作 V8 证据。
2. 运行 `python3 Scripts/CI/validate_pt601_release_gate.py --report-path /tmp/pt601-v8-release-gate.json`，确认 `sourceStatic=PASS`，并保留 report 中的 candidate SHA/tree。
3. 在 Xcode 执行 Demo、consumer matrix、Archive 和真机验证，覆盖 TabBar 10 modes、rapid/cancel、RTL、长文本、Reduce Motion/Transparency、60/120Hz、memory，以及本轮 Storage/Auth/Transfer/Database/iCloud/Observability/QR/Refresh/Video/RichText/Map/Crash 负例。
4. 将外部结果按 exact candidate SHA 写入独立证据；不要直接修改本文件或 governance JSON 冒充 PASS。
5. 外部证据齐全后由 Jax 决定是否提交、push 和创建 6.0.1 tag。

## 证据边界

本文件和 Phase F validator 只证明交接物、静态 gate wiring、tag policy 与待验证清单存在；它们不替代 Xcode 编译、Archive、运行时或真机验收。
