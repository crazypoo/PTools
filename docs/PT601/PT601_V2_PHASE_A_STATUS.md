# PT601-V2 阶段 A 状态｜P0 安全、崩溃与数据正确性

- 计划范围：`PT601-V2-001～016`
- 代码基线：`6.0.1 V1`，当前分支 `master`
- 实施边界：已完成源码与合成 fixture；真机、消费者工程全量编译、Archive、视觉和性能结果由 Jax 后续验证。
- 机器 gate：`Scripts/CI/validate_pt601_v2_phase_a.py`
- 合成 fixture：`Data/pt601-v2-phase-a-fixtures.json`

| 任务 | 状态 | 代码闭环 | 证据 |
|---|---|---|---|
| PT601-V2-001 | CODE_DONE | FilePortal 列表改用 DOM/textContent，加入 CSP 与 no-store | `PTHTTPFilePortal.swift` |
| PT601-V2-002 | CODE_DONE | query token 只有与配置 session 一致才写受限 cookie | `bootstrapCookieToken` + token policy |
| PT601-V2-003 | CODE_DONE | query 仅 index 路由，clean URL、no-store、referrer 防泄漏 | `indexResponse` / `authorized` |
| PT601-V2-004 | CODE_DONE | 保留并覆盖 root、symlink、normalized path、atomic upload 边界 | `safeURL` / `commitUpload` |
| PT601-V2-005 | CODE_DONE | protected headers 在 controls 合并后再次剔除 | `PTRequestIdentityPolicy.headerIdentity` |
| PT601-V2-006 | CODE_DONE | length-prefix + digest + redacted display，RequestKey 改用单向摘要 | `PTNetworkRequestIdentity` |
| PT601-V2-007 | CODE_DONE | TreePicker 改为有限 typed Hashable key | `PTTreePickerMetricsKey` |
| PT601-V2-008 | CODE_DONE | 以 context 实际宽高/stride 取 RGBA，并处理 premultiply、scale、orientation | `UIImage+PTEX.swift` |
| PT601-V2-009 | CODE_DONE | 随机与 repetitions 对负数、反序和边界 fail-closed | `Int+PTEX.swift` |
| PT601-V2-010 | CODE_DONE | 时间字符串统一进位，非有限/超界浮点安全转换 | `Float+PTEX.swift` |
| PT601-V2-011 | CODE_DONE | 长截图修正最后页索引、像素预算、上下文结束与 offset 恢复 | `UIScrollView+PTEX.swift` |
| PT601-V2-012 | CODE_DONE | SpeedPanel 配置校验、layer 单次安装、label 重用 | `PTSpeedPanel.swift` |
| PT601-V2-013 | CODE_DONE | 单一 60Hz Timer owner，离窗失效，移除 200Hz 重复排程 | `PTSpeedPanel.swift` |
| PT601-V2-014 | CODE_DONE | WaterWave 每次重新创建 display link，离窗显式失效，避免重复 layer | `PTWaterWaveView.swift` |
| PT601-V2-015 | CODE_DONE | CGSize 使用 NSValue allowlist secure archive/decode | `CGSize+PTEX.swift` |
| PT601-V2-016 | CODE_DONE | 16 项合成 fixture 与 fail-closed 静态 gate 已建立 | fixture + phase-A gate |

阶段 A 代码进度：`16/16 CODE_DONE`。

已执行：`git diff --check`、iPhone Simulator SDK parser check、阶段 A 静态 gate。

待 Jax：真机行为、旋转/动态类型/动画观感、真实消费者工程编译、Archive 和性能基线。
