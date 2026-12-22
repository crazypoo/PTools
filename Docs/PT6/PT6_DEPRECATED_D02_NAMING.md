# PT6-DEPRECATED D02 历史命名迁移

D02（PT6-DEPRECATED-011～020）完成 10 组历史拼写的 canonical 迁移准备。当前仓库内没有发现旧拼写被业务内部调用；旧入口继续作为 deprecated compatibility adapter 保留，最终删除必须在 D09 经过宿主证据和 API diff 审批。

| 旧名称 | canonical 名称 | 当前处理 |
| --- | --- | --- |
| `gobalUrl` | `globalURL` | 保留 deprecated 转发，增加 compiler rename fix-it |
| `socketGobalUrl` | `socketGlobalURL` | 保留 deprecated 转发，增加 compiler rename fix-it |
| `GobalNavControl` | `globalNavControl` | 保留 deprecated 转发，增加 compiler rename fix-it |
| `gobalWebImageLoadOption` | `webImageLoadOptions` | Base/Debug 两个入口均指向 canonical API，并增加 rename fix-it |
| `heightlightColor` | `highlightColor` | 属性保留 deprecated 转发；`PTActionSheetItem` 主 initializer 改用 `highlightColor`，旧参数提供兼容 convenience initializer |
| `netRequsetTime` | `requestTimeout` | 计算属性仅转发 canonical storage |
| `downloadRequsetTime` | `downloadRequestTimeout` | 计算属性仅转发 canonical storage |
| `downloadEndTime` | `resourceTimeout` | 计算属性仅转发 canonical storage |
| `networkCacheEXPTime` | `networkCacheExpiration` | 计算属性仅转发 canonical storage |
| `networkDudupOption` | `networkDedupOption` | 计算属性仅转发 canonical storage |

## 证据与边界

- 校验器：`Scripts/Governance/validate_deprecated_d02_naming.py`
- D01 权威台账：`Scripts/deprecated_6_authoritative_ledger.json`
- 允许的旧名称出现位置仅限 compatibility adapter；`PooTools`、`Tests` 和 `Macros` 不允许继续调用旧名称。
- 本阶段未执行 API 删除，避免在宿主工程未提供的情况下破坏外部调用者。

