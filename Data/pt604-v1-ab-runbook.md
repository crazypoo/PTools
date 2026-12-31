# PT604-V1 双版本 A/B 性能 runbook

本文件只提供可重复的执行入口，不填入任何虚构耗时、FPS、hitch、CPU、内存或 Allocations 结果。基线必须是不可变的 `6.0.3` tag，候选必须是带 `VERSION=6.0.4` 的真实 candidate commit；不能把 `WORKING_TREE` 或 `SUPPLIED_BY_GATE` 当成完整性能证据。

## 1. 生成并验证 provenance

在 candidate 已提交、且包含同一公共 fixture 后执行：

```bash
python3 Scripts/CI/pt604_v1_ab_harness.py \
  --candidate <PT604_CANDIDATE_SHA> \
  --fixture Tests/Fixtures/PT603CollectionAB/PT603CollectionABHost.swift \
  --write-manifest /tmp/pt604-v1-ab-manifest.json

python3 Scripts/CI/pt604_v1_ab_harness.py \
  --candidate <PT604_CANDIDATE_SHA> \
  --validate-manifest /tmp/pt604-v1-ab-manifest.json \
  --require-complete
```

本地源码静态准备可使用 `--working-tree`，但生成结果只能标记 `READY_STATIC`，不能用于替代真实 candidate 或实测结果。

## 2. 两个版本必须保持一致

| 维度 | 约束 |
|---|---|
| 版本 A | 不修改的 `6.0.3` tag |
| 版本 B | `6.0.4` candidate SHA/tree |
| fixture | `PT603CollectionABHost`，只用公开 API |
| host/seed | `PT603CollectionABHost` / `0x604_0001` |
| workload | `PT604-V1-AB/1` |
| 构建 | 同一 Release 配置、同一 SDK/Xcode、同一签名/优化设置 |
| 设备 | 同一台真实 iPhone、同一 iOS build、同一电量/温度条件 |
| 采样 | 5 次 cold + 10 次 warm；冷启动和热运行分开 |

必须先完成功能正确性与宿主编译，再记录性能。旧按钮与新按钮如果视觉/功能实现不同，不可硬比较；PTLayoutButton 已退役，迁移验证应比较迁移后的等价场景。

## 3. 每次运行记录

每个版本和每个场景都保存原始 artifact，并在摘要中记录：

- device model、OS build、Xcode、SDK、configuration、candidate SHA/tree、fixture SHA256；
- cold/warm 样本数、p50/p95、hitch ratio/count、CPU、peak bytes、Allocations；
- 图片/GIF decode、layout/measurement、Cell binding、动画 tick 和 cache hit/miss 的 PT604 counters；
- 原始日志/trace 的路径和 SHA256，失败、取消、缺样本也要保留，不用空值伪造 PASS。

## 4. 结果状态

没有 Jax 真实设备样本时，状态保持 `PENDING_JAX` / `NOT_RUN`。本仓库的静态 gate 只验证版本、fixture、来源和任务范围，不把静态 PASS 转化为性能 PASS；正式 Archive、真机视觉、Accessibility 和签名同样单独记录。
