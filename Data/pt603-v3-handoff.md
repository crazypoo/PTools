# PT603-V3-001～013 交接记录

## 静态交付状态

PT603-V3-001～013 的源码、事务边界、布局/缓存边界、PhotoKit lease、Smart Prefetch/refresh token、A/B fixture、manifest 和统一 release gate 已完成静态收口。

当前交接状态：

- 版本：`6.0.3` candidate
- 不可变对照：`6.0.2` / `fd851d48b5be252cc1c2a5b67bf33c4ac257a1d6`
- A/B fixture：`Tests/Fixtures/PT603CollectionAB/PT603CollectionABHost.swift`
- 统一门禁：`Scripts/CI/validate_pt603_v3_release_gate.py`
- A/B harness：`Scripts/CI/pt603_v3_ab_harness.py`
- 外部状态：`PENDING_JAX`
- 正式 tag：不自动创建，由 Jax 在外部验收后决定

## Jax 执行真实 A/B

必须在同一台设备、同一 OS build、同一 Xcode/SDK、同一 Release host 中分别运行 `6.0.2` baseline 与 `6.0.3` candidate。fixture 只使用 `PTCollectionView` 公共 API，不依赖 Demo 私有计数器或业务 Cell。

生成绑定到真实候选 SHA 的 manifest：

```sh
python3 Scripts/CI/pt603_v3_ab_harness.py \
  --candidate <candidate-sha> \
  --fixture Tests/Fixtures/PT603CollectionAB/PT603CollectionABHost.swift \
  --write-manifest Data/pt603-v3-ab-manifest.json
```

真实宿主/XCTest/Instruments 采样必须填写 manifest 约定的全部字段。不能填写 0 作为缺失值，不能把脚本生成值当作耗时、hitch、CPU 或内存证据，也不能混用不同 candidate、设备、OS build、Xcode 或 SDK。

完成采样后，用原始 JSON 验证：

```sh
python3 Scripts/CI/pt603_v3_ab_harness.py \
  --manifest Data/pt603-v3-ab-manifest.json \
  --validate-samples <raw-samples.json> \
  --require-complete
```

最后以同一个 candidate SHA 运行完整源码门禁：

```sh
python3 Scripts/CI/validate_pt603_v3_release_gate.py \
  --candidate <candidate-sha> \
  --require-complete \
  --portable-source
```

## 外部验收范围

- SwiftPM/Xcode consumer 与宿主 Release 编译
- 10K Normal 首屏冷启动/热样本
- 公共单行更新路径
- Item Snap 拖动与减速
- 真机视觉、Memory/CPU、hitch、Instruments 与 Archive
- 确认不存在签名、资源复制和运行时回归后，再由 Jax 决定 `6.0.3` tag

静态 gate 通过不等于上述外部证据通过；未采集的项目继续保持 `PENDING_JAX`。
