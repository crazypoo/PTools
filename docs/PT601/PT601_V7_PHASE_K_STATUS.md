# PT601-V7 Phase K（097～106）实施状态

更新时间：2026-12-27（Asia/Shanghai）

## 结果

- 代码与交接物：10/10 CODE_DONE
- 静态合同：10 项 STATIC_PASS
- 真机、consumer build、Archive、运行时、视觉、性能与无障碍：全部 PENDING_JAX
- 提交、push、tag、release：未执行

## 已处理

- Demo Catalog 新增 `ui.tabbar-presentation-gallery`，使用真实 `PTTabBarView`、真实子控制器和离线 SF Symbols，支持 11 种 presentation mode、2/3/5/6/12 项、center/overflow/rail/mini、材质、拖动物理、减弱动态效果、颜色、强度和时长控制，并显示 requested/effective/reason。
- 新增全模式选择/生命周期/固定进度/无障碍与稳定 ID XCTest 合同；没有把截图、视频或静态几何当作真机视觉通过。
- SwiftPM consumer smoke 覆盖 canonical `ptools` import、11 mode、init/apply/Codable；没有新增 SwiftPM product 或依赖边。
- 两份 TabBar 外部指南补齐 V7 mode matrix、配置优先级、fallback、标准模式迁移策略以及 Water/Viscous/InkDrop 边界。
- 新增 K 阶段 fixture、静态 validator 和动态测试脚本的证据状态；单一 release gate 继续保留 `JAX_DECIDES`、6.0.0 immutable 和外部证据 `PENDING_JAX`。
- PTTabBarView 重建项目时先清理 presentation renderer 的旧 item transform 引用，避免 flip renderer 在 item 替换后保留旧实例。

## 实际检查

- 本地 Swift parser 检查已覆盖 `PTDemoCatalog.swift`、K 阶段集成测试和 consumer smoke；不等同于 Xcode 编译。
- `python3 Scripts/CI/validate_pt601_v7_phase_k.py`：PASS。
- `python3 Scripts/CI/validate_pt601_v7_contract.py --phase all`：A～K 全部 PASS。
- `python3 Scripts/CI/validate_pt601_release_gate.py --report-path report/pt601-v7/release-gate-static.json`：`sourceStatic=PASS`，结果 `PENDING_JAX`；不是失败，表示外部证据仍由 Jax 决定。
- SwiftPM/Xcode、consumer build、Archive、runtime、性能、无障碍、视觉和真机由 Jax 执行；如果本机 manifest sandbox 继续拒绝，按 `BLOCKED_ENV` 记录。
