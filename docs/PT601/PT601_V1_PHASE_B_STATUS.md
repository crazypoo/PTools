# PT601-V1 阶段 B 实施状态（PTLayout）

- 计划范围：PT601-V1-018～050，共 33 项
- 基线：`master` HEAD `9194bed5b854db037aab1812ce176667c1f73cc5`
- 当前版本：`6.0.0` 源码工作树，目标 `6.0.1`；本阶段不修改 `VERSION`、不提交、不打 tag
- 阶段结果：`CODE_DONE 31` / `NO_CHANGE_VERIFIED 2` / `TODO 0` / `BLOCKED 0`
- 累积代码闭环：`54/128`
- P0 剩余：`13`（ConstraintLayout P0 已完成）

## 任务矩阵

| ID | 状态 | 实施结论 |
|---|---|---|
| 018 | CODE_DONE | 新增 19 条 Layout case matrix，保留 SnapKit 对照为 Jax-owned runtime evidence。 |
| 019 | CODE_DONE | 无效、未附加、owner 释放句柄返回 `PTL010`。 |
| 020 | CODE_DONE | priority 更新保存每条原生约束的 active mask，inactive 不会被唤醒。 |
| 021 | CODE_DONE | transaction priority rebuild 先验证、按旧 active mask 替换，失败恢复旧 native。 |
| 022 | CODE_DONE | offset/inset 全量 finite 预验证，非法值不触碰 native constant。 |
| 023 | CODE_DONE | handle update/priority 同步验证 View、Guide owningView 和 common ancestor。 |
| 024 | CODE_DONE | first `UILayoutGuide` 无 owningView 明确返回 `PTL003`；独立 UIView size-only 保持合法。 |
| 025 | CODE_DONE | owner weak lifetime 与 invalidated handle 路径收口，store 查询不复用过期 identity。 |
| 026 | CODE_DONE | update/upsert 空判断改为 owner identity，不受同 owningView 的其他 guide 干扰。 |
| 027 | CODE_DONE | named group key 纳入 owner identity，host view/guide 不互相覆盖。 |
| 028 | CODE_DONE | 同 owner 重名 group 返回 `PTL012`，不再静默覆盖。 |
| 029 | CODE_DONE | group 切换先预检、停旧组、激活新组，失败恢复两组 active snapshot。 |
| 030 | CODE_DONE | batch activation 保存原生 active 状态和 autoresizing mask，失败恢复原状。 |
| 031 | CODE_DONE | remake 在触碰旧 owner 前验证 replacement；失败不移除旧约束。 |
| 032 | CODE_DONE | invalid handle activation 返回 `PTL010`，合法 empty group 仍保持 no-op。 |
| 033 | CODE_DONE | prepare 只创建未激活 native/handle，解析失败不登记 store、不修改 mask。 |
| 034 | CODE_DONE | update/updateIfExists/upsert 分离；upsert 采用全匹配或全创建，拒绝 partial。 |
| 035 | CODE_DONE | signature + identifier 使用 owner-scoped index；缺失和歧义均 typed failure。 |
| 036 | CODE_DONE | 收紧 center/leading-trailing/left-right/baseline 属性组合，并在 native 创建前拒绝非法组合。 |
| 037 | CODE_DONE | multiplier、除零、constant/CGSize/UIEdgeInsets 的最终有限性均在 resolve 阶段校验。 |
| 038 | CODE_DONE | 保留 directional/physical inset 的 signed 语义，新增有限值契约与 fixture。 |
| 039 | CODE_DONE | guide/safe-area/keyboard 的 owner/hierarchy validation 收口；浮动键盘真机待 Jax。 |
| 040 | CODE_DONE | automatic/preserve mask policy 明确，activation failure 恢复 mask。 |
| 041 | CODE_DONE | batch 检查 finite spacing、重复 View、祖先/后代混排和共同祖先，失败零安装。 |
| 042 | NO_CHANGE_VERIFIED | group alignment 未重设 CHCR，现有 fill/center/leading/trailing 语义保留；frame/ambiguous 由 Jax host 验证。 |
| 043 | NO_CHANGE_VERIFIED | PTLayout store 只管理 PTLayout entries，不触碰 SnapKit/UIKit foreign constraints；共存 fixture 已登记。 |
| 044 | CODE_DONE | animation 拒绝非 finite/负 duration，Reduce Motion 保留，失败结果传给 completion。 |
| 045 | CODE_DONE | resolve failure 不再依赖 stale lastIssue fallback；typed issue 保留 file/line/group/owner。 |
| 046 | CODE_DONE | profiler 记录正常 update；prepare 不重复计 update，installed 只统计 inactive→active。 |
| 047 | CODE_DONE | store 增加 signature index，并在 remove/invalidation 后 prune/rebuild，避免重复全量 flatMap。 |
| 048 | CODE_DONE | 新增 `Data/pt601-v1-constraint-layout-fixtures.json` 与静态 contract gate。 |
| 049 | CODE_DONE | PTLayout Lab 增加 inactive priority、orphan guide、同名 group、invalid handle、atomic rollback 入口。 |
| 050 | CODE_DONE | 新增 `docs/guides/PTLAYOUT_6_0_1_CONSTRAINT_LAYOUT_GUIDE.md`，明确 SnapKit 保留和采用门槛。 |

## 已运行证据

- `env CLANG_MODULE_CACHE_PATH=/tmp/pt601-v1-module-cache xcrun --sdk iphonesimulator swiftc -typecheck -swift-version 6 -target arm64-apple-ios17.0-simulator ...`：`PASS`，`PTLayoutCore.swift`、`PTLayoutGrouping.swift`、`PTLayoutPerformance.swift`。
- `swiftc -parse` 三个 PTLayout source：`PASS`。
- `python3 -m py_compile Scripts/CI/validate_pt601_v1_layout_contract.py`：`PASS`。
- `python3 Scripts/CI/validate_pt601_v1_layout_contract.py`：`PASS`，`fixtures=19`。
- `git diff --check`：`PASS`。
- `bash Scripts/CI/run_ptlayout_differential_tests.sh`：`PASS`；其 canonical SwiftPM wrapper 完成 dump-package 和 iOS Simulator type-check。该结果仍只代表静态/type-check gate，不代表 runtime parity。
- 直接不带 repository wrapper 的 `swift package dump-package` 受当前工作区 sandbox 权限限制；不影响 canonical wrapper 结果。

## 未执行项

Xcode Demo/consumer compile、Simulator runtime、SnapKit differential runtime、真机、Archive、unsatisfiable-constraint 日志、视觉和性能均为 `PENDING_JAX`。静态 type-check 不等同于这些验收。

