# PT601-V7 Phase E（042～049）实施状态

更新时间：2026-12-27（Asia/Shanghai）

## 结果

- 代码实施：8/8 `CODE_DONE`
- 静态检查：8 项 `STATIC_PASS`
- 真机、consumer build、Archive、运行时和视觉验证：全部 `PENDING_JAX`
- 提交、push、tag、release：未执行

## 已处理

- Collection 分页统一使用有限 quotient、clamp 和安全 modulo；零页数、非有限 offset、极小 extent、超大页码不会再直接触发浮点到 `Int` 转换或取模溢出。
- Orthogonal layout 回调改为捕获稳定 Section ID、snapshot revision 和 layout revision；滚动回调若同步 reload/reorder，会在发布 page callback 前再次校验，重复页码也会去重。
- TreePicker 在创建可见取样范围前先限制到 256 项，使用 `Set` 去重，并用长度分帧文本建立 metrics key，避免大几何和 CJK/emoji 分隔符造成性能或缓存碰撞问题。
- PageControl 增加最大渲染页数预算、有限几何检查和转换前安全页码计算，保留既有动画和无障碍更新路径。
- ConstraintLayout 在 native mutation 前拒绝单个 group 内的跨 owner/cross-registry 句柄，仍允许多个完整 owner group 原子激活；SnapKit 保持不变，TabBar 已有的 selection generation 不被替换。
- Form 以 engine revision 作为 UI validation snapshot owner；Cell renderer 增加 reuse token，旧 Cell 回调不能污染新字段，stale validation 不再显示或影响当前 UI 状态。
- SearchBar 使用共享 `PTTimeSchedulerDuration` converter，清空、程序设置文本和 IME marked text 共用 generation cancellation，旧查询不能覆盖新查询。
- CGRect 屏幕边界适配明确区分 active scene、cold-start fallback 和 ordinary rect；其余 `UIScreen.main` 使用保持现有 metadata/debug/冷启动兼容语义，布局优先使用 view/window/scene 几何。

## 实际检查

- `swiftc -frontend -parse`：E 阶段 11 个 Swift source 文件通过。
- `git diff --check`：通过。
- E 阶段 fixture 记录 042～049 共 8 个确定性负例合同；真机、consumer build、Archive、运行时和视觉证据按要求由 Jax 执行。
- `swift build --target PToolsCore`：`BLOCKED_ENV`。SwiftPM manifest 在当前沙箱无法写入 clang `ModuleCache`，不是源码诊断；未将其冒充为 package build PASS。
- `python3 Scripts/CI/validate_pt601_v7_contract.py --phase E`：本状态文件和 fixture 写入后执行。

## 外部验证边界

待 Jax 在 Xcode 中验证 Collection/Banner 无限分页与正交 Section reorder、TreePicker 长中文/RTL/Dynamic Type、PageControl 极端配置、ConstraintLayout/SnapKit 对照、Form reuse/validation、SearchBar 中文输入法，以及多窗口/Stage Manager/外接屏场景。
