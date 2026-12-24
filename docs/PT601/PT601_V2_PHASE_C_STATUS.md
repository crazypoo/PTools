# PT601-V2 阶段 C 实施状态（034～047）

本阶段围绕 `PToolsConstraintLayout`、TreePicker、Scene owner、display scale 和 UIKit/Foundation 边界进行第二轮收敛。V1 已经建立的 19 条 ConstraintLayout fixture 与 18 条 TreePicker fixture 作为基线继续保留，本阶段不重复声称运行时或 SnapKit 对照已通过。

## 进度

| 任务 | 状态 | 实施结果 |
|---|---|---|
| PT601-V2-034 | NO_CHANGE_VERIFIED | V1 19 条 ConstraintLayout fixture、atomic activation、typed issue、owner-scoped store 继续作为回归基线。 |
| PT601-V2-035 | NO_CHANGE_VERIFIED | `prepare`、`activationPlan`、`activateAtomically`、handle validation 和 rollback 路径已存在，未引入新的 partial commit。 |
| PT601-V2-036 | NO_CHANGE_VERIFIED | required-boundary priority change 才重建 native constraint，普通 constant/optional priority 更新保持原 identity。 |
| PT601-V2-037 | NO_CHANGE_VERIFIED | profiler 分离 operation count 与 installed count；100/1000 约束的真实 P95 仍由 Jax 测量。 |
| PT601-V2-038 | CODE_DONE | TreePicker metric sample 先放 selected row，再放 first/last；不再因排序和 `prefix` 丢掉非前 N 项的选中长名。 |
| PT601-V2-039 | CODE_DONE | full-name overflow 对 `currentResults` 每一列逐一检查，父级/中间级长名称同样显示完整名称入口。 |
| PT601-V2-040 | CODE_DONE | overflow 判断加入实际 `calculatedRowHeight`，同时受 maximum lines、vertical padding 和实际 row cap 约束。 |
| PT601-V2-041 | CODE_DONE | allocator 新增 `fitToBudget`，回收浮点误差；zero usable width 保持零列宽，不再由调用方强制膨胀。 |
| PT601-V2-042 | CODE_DONE | sample limit bounded to 64，metrics key 保留文本、字体、trait、RTL、row/column 配置，避免无限采样和 key 碰撞。 |
| PT601-V2-043 | NO_CHANGE_VERIFIED | `onFullNameRequested` 优先交给宿主，否则使用 nearest controller 的可取消 Alert；原 confirm/cancel 回调不改。 |
| PT601-V2-044 | NO_CHANGE_VERIFIED | `PTUIKitSceneResolver` 仍是 scene discovery canonical owner；已有 view/controller context 优先，active scene 只作为明确 fallback。 |
| PT601-V2-045 | CODE_DONE | 新增 `PTUIKitSceneResolver.displayScale(for:scene:)`，Alert、Signature、Inspector、Separator、ColorPicker 等按所属 View/Scene 取 scale。 |
| PT601-V2-046 | CODE_DONE | RichText render/measurement cache 使用 scene-aware display scale，既有 content-size category、locale、width 等 key 维度保留。 |
| PT601-V2-047 | NO_CHANGE_VERIFIED | `PToolsCore` 继续无 UIKit import；不拆 public extension 路径，避免把 UIKit helper 反向带入 Foundation-only product。 |

## 自动化门禁

```text
Scripts/CI/validate_pt601_v2_phase_c.py
Scripts/CI/validate_pt601_v1_layout_contract.py
Scripts/CI/validate_pt601_v1_tree_picker_contract.py
```

当前静态门禁覆盖 layout transaction/rollback/priority、TreePicker selected sampling/row cap/width budget、Scene scale owner、RichText cache key 以及 PToolsCore 无 UIKit 依赖。

## 尚待 Jax 验证

- Xcode Demo、SwiftPM products 和消费者工程完整编译；
- SnapKit 对照、ConstraintLayout 100/1000 约束运行时和 P95；
- iPad split、多 scene、外屏、RTL、Dynamic Type、Rotation；
- TreePicker 超长省/市/区路径、极小屏、4+ 列和完整名称 Alert 的真机视觉；
- Archive、签名和真机运行。
