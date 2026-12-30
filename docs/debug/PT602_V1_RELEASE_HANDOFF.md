# PTools 6.0.2 Debug 专项 handoff

本 handoff 对应 `PT602-V1-001～100`。6.0.2 的范围锁定在 Debug 产品，不包含业务模块、TabBar、Media、Auth、Database、YD1688 或 NeonOcean。

## 代码闭环

- A（001～020）：安全默认、能力租约、生命周期与 hook 事务。
- B（021～046）：Console、Network、Crash、Storage 与分享边界。
- C（047～064）：性能采样、Instruments、Leak 与 Launch profiler。
- D（065～086）：Inspector、Studio、定位、取色器、标尺、触摸、眼动和 Loaded Libraries。
- E（087～100）：Dashboard、统一时间线、诊断包、类型化环境设置、PlatformDiagnostics、SPM/API 与发布守护。

## 静态门禁

```text
PASS [PT602_V1_PHASE_A] tasks=20/20 scope=pass contracts=pass parser=pass
PASS [PT602_V1_PHASE_B] tasks=26/26 scope=pass contracts=pass parser=pass phaseA=pass
PASS [PT602_V1_PHASE_C] tasks=18/18 scope=pass contracts=pass parser=pass phaseB=pass
PASS [PT602_V1_PHASE_D] tasks=22/22 scope=pass contracts=pass parser=pass phaseC=pass
PASS [PT602_V1_PHASE_E] tasks=14/14 scope=pass contracts=pass parser=pass phaseD=pass
```

阶段门禁只证明源码范围、契约、JSON ledger、Swift parser 和静态 fixture；没有把宿主工程或真机结果伪装成通过。

## Jax 验收项

- XCTest 与独立 SwiftPM consumer。
- Xcode Simulator/Debug、Release、Archive 和宿主工程编译。
- Inspector/Studio 多 Scene、后台切换、配对撤销、ACK/resync、定位、眼动、取色器和标尺运行时行为。
- 真机、视觉、性能对照和 Instruments 证据。
- 验收完成后由 Jax 决定是否创建 `6.0.2` tag；本 handoff 不自动创建 tag、push 或发布。
