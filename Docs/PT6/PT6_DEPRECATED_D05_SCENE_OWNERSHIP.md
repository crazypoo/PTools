# PT6-DEPRECATED D05 Scene、MainActor 与实例配置迁移

D05（PT6-DEPRECATED-041～050）完成全局窗口访问、主线程调度、UI 单例和可变配置的所有权收敛。新入口优先使用 `PTSceneContext`、`PTMainActorBridge`、实例配置或显式 Scene owner；5.x `shared/share` 入口保留为兼容边界，未在没有宿主/API 证据的情况下提前删除。

| 任务 | 状态 | 实施结果 |
| --- | --- | --- |
| PT6-DEPRECATED-041 | CODE_DONE | `PTSceneContext` 统一解析活动窗口与 Scene；旧 `UIApplication`/`AppWindows` 访问改为 canonical adapter，`kKEYWINDOW` 只保留无 active 调用的 Objective-C 定义。 |
| PT6-DEPRECATED-042 | CODE_DONE | `PTGCDManager` 的主线程辅助方法统一走 `PTMainActorBridge`；后台任务仍显式 detached，避免错误继承 UI actor。 |
| PT6-DEPRECATED-043 | CODE_DONE | `PTAlertManager` 提供实例化 `present/close/closeAll`，通过 Scene context provider 和 persistentIdentifier 容器隔离状态；调试视图可以注入对应 manager。 |
| PT6-DEPRECATED-044 | CODE_DONE | 启动广告和 App 默认配置都有 public instance entrypoint；App 配置的实例方法已修复为使用自身重试配置。 |
| PT6-DEPRECATED-045 | CODE_DONE | 导航管理器按 Scene 保存导航栈上下文，多个 Scene 不互相覆盖。 |
| PT6-DEPRECATED-046 | CODE_DONE | 相机采集器接受 `C7CameraConfig` 与 `PTCameraFilterConfig` 实例；滤镜页面和回看页使用会话配置，旧静态导出入口保留 shared 默认。 |
| PT6-DEPRECATED-047 | CODE_DONE | 主题 provider 可以实例化；智能换肤的系统通知/时间边界监听器明确为进程级唯一 owner；`PTThemeRegistry` 提供 Scene/value scope。 |
| PT6-DEPRECATED-048 | CODE_DONE | 取色器和标尺提供显式 `show(in:)`，窗口挂载到调用方 Scene。 |
| PT6-DEPRECATED-049 | CODE_DONE | HUD 增加 `PTHudConfig` 注入入口并传入内部加载视图；采集 HUD 不再改写全局 HUD 配置。编辑器配置保留独立实例能力。 |
| PT6-DEPRECATED-050 | CODE_DONE | 启动 profiler/visualizer 可显式创建；看板窗口绑定明确 Scene，只有冷启动默认 profiler 继续保持进程级时间线 owner。 |

## 所有权结论

- Scene-scoped：窗口解析、Alert 容器、Navigation 上下文、调试 overlay、Launch 看板。
- Instance-capable：Alert/App/LaunchAd/Camera/Filter/ImageEditor/HUD 配置与主题 provider。
- Process-scoped：`PTGCDManager` actor 状态、`PTDarkModeScheduleMonitor` 系统环境监听、默认 cold-start profiler。
- Objective-C 的 `kKEYWINDOW` 和 5.x shared 入口仍是兼容表面，不代表已获得 6.0 最终保留批准；D09 再结合宿主工程引用、API diff 和发布授权做删除决策。

## 静态契约

- 校验器：`Scripts/Governance/validate_deprecated_d05_scene_ownership.py`
- 证据台账：`Scripts/deprecated_d05_scene_ownership.json`
- 本阶段不伪造真机、多 Scene、相机、HUD、宿主工程和 Archive 验证结果；这些由 Jax 进行。
