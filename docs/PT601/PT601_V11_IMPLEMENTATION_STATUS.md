# PT601-V11 实施状态

计划：`PT601-V11-001..060`  
版本：`6.0.1`  
候选锁定：`2ceb43f0cb8f85dc58c469daee875d96c0480d8c` / `faa374d2be4a1857515ad7ca697a45a71a3629d2`

## Phase A · 候选、历史验证与证据治理

状态：**源代码与静态治理已完成，外部构建/运行证据待 Jax 验证**。

- 001–009：源代码闭环 `9/9`；静态检查 `8 PASS + 1 BLOCKED_ENV`。
- 旧 Safety CI 不再锁定 `SWIFT_PACKAGE` 行数，改为 owner、直接 import、条件语义和非法 CocoaPods 条件检查。
- 新增 V11 ledger、动态 source-owner audit、V11 contract 和唯一当前 release gate。
- V10 ledger 与 V9 closure evidence 保留为历史输入，不被 V11 改写。
- provenance 纳入 V9/V10/V11 Data 契约、`Scripts/Example` 和 `Example`，Git candidate identity 缺失时 fail closed；生成报告目录不参与候选 digest。
- V3 dependency evidence 已按当前 214 targets manifest 复核并更新，未改变可选宿主依赖策略。

已执行：

```text
python3 Scripts/CI/validate_pt601_v2_phase_b.py                         PASS
python3 Scripts/CI/validate_pt601_v3_dependency_contract.py             PASS
python3 Scripts/CI/validate_pt601_v11_contract.py                       PASS
python3 Scripts/CI/validate_pt601_v11_source_owner_audit.py             PASS
python3 Scripts/CI/validate_pt601_v11_release_gate.py                    PASS(static) / PENDING_JAX(external)
```

## Phase E · 全局模块优化、API 清退及高频业务

状态：**源码与静态闭环已完成，独立消费者、Archive、真机和运行行为待 Jax 验证**。

- 046–054：源代码 `9/9`，静态 `9 PASS`；其中 048、049、053、054 依据当前直接引用和公共契约判定为 `NO_CHANGE_VERIFIED`，没有为了满足任务数量删除仍被使用的兼容边界。
- TabBar 动态项目改为显式构建并校验 ID→index 表，空 ID/重复 ID 继续 fail-closed，但会输出一次诊断；ConstraintLayout 和 Form 也不再依赖未说明的 `Dictionary(uniqueKeysWithValues:)`。
- Search 结果行新增可覆盖的稳定 `resultIdentifier` 与 `resultContentHash`，重复值有确定性消歧，不再把 index 当作 diff identity；已有 snapshot、task coordinator 和 pagination generation 继续拦截旧回调。
- Scene 尺寸边界保持 window/view 优先；FPS display-link 没有 owner window 时不再偷用 `UIScreen.main`，Inspector detached preview 直接拒绝生成，避免跨 Scene 的物理像素预算。
- MessageKit 已确认稳定本地/服务端 ID 合并、分页 token 去重、媒体资源 broker/lease/generation、单调 read receipt 和 observer 清理；键盘通知新增 Scene 过滤，不猜服务端 ACK 或分页协议。
- PTGrowingText 在横向尺寸和 Dynamic Type 变化后重新测量并限制有效高度；TreePicker 的 CJK 完整路径、RTL、full-name 展示路径保持不变。
- 新增 `Data/pt601-v11-phase-e-dependency-audit.json`，记录 Search、MessageKit、PhotoPicker、ScrollBanner 的 `ptools` 直接符号使用；没有编译前后的 symbol baseline 时不删除这些边，避免把“分层”变成破坏性断链。

已执行：

```text
python3 Scripts/CI/validate_pt601_v11_phase_e_contract.py              PASS
git diff --check                                                        PASS
```

未在本环境执行的部分：Xcode 全产品 Debug/Release、独立消费者、Archive、真机、MessageKit 运行和多 Scene/动态类型行为验证，均保持 `PENDING_JAX`。

## Phase C · 认证、数据、缓存与事件一致性

状态：**源代码与静态闭环已完成，Swift 全产品编译、独立消费者、Archive、真机和运行行为待 Jax 验证**。

- 024–033：源代码 `10/10`，静态 `10 PASS`；unit/consumer/archive/device 仍按边界保持 `NOT_RUN` / `PENDING_JAX`。
- Audio Recorder/Player 改为正确的 `NSObject` delegate owner；deinit 回收 session owner，旧 AVAudio 回调继续通过实例身份判断。
- Auth session operation 在第一次 await 前发布状态，refresh cancel 绑定 generation；网络授权改用 token、session identity、epoch 的原子 credential snapshot，旧响应/401 replay 不得跨账户返回。
- Database、Transfer、Sync 的 bounded stream 在 gap 后保留可查询的具名终态；Realtime status 与 WebSocket terminal error 可独立查询，连接回调继续使用 generation fence。
- PTMediaCache 将 lease、文件 generation 和 deletion reservation 收回同一 actor，`removeValue`/`removeAll`/trim/expiry cleanup 均不删除活动租约。
- PCleanCache 不再递归删除整个 Caches 根目录，只调用各 cache owner，并按实际清理前后容量返回结果；Observability flush 固定 sink set、generation 和 per-record ACK。
- DebugNetwork 延迟刷新 task 使用 task ID + enable generation，旧 task 返回时不能清空新 task 或更新新 UI。

已执行：

```text
swiftc -frontend -parse（Phase C 变更文件）                          PASS
python3 Scripts/CI/validate_pt601_v11_phase_c_contract.py              PASS
git diff --check                                                       PASS
```

未在本环境执行的部分：Xcode 全产品 Debug/Release、独立消费者、Archive、真机和 Audio/Database/Auth/Cache/Realtime 运行验证，均保持 `PENDING_JAX`，未伪造为 PASS。

未在本环境执行的部分：Xcode 全产品 Debug/Release、独立消费者、Archive、真机和 Inspector/Audio/媒体运行验证，均保持 `PENDING_JAX` 或 `BLOCKED_ENV`，未伪造为 PASS。

## Phase D · 旧系统能力、媒体与生命周期专项

状态：**源代码与静态闭环已完成，Swift 全产品编译、独立消费者、Archive、真机和运行行为待 Jax 验证**。

- 034–045：源代码 `12/12`，静态 `12 PASS`；unit/consumer/archive/device 仍按边界保持 `NOT_RUN` / `PENDING_JAX`。
- 摄像格式选择先校验有限正数尺寸和 FPS，并用 `defer` 保证配置锁释放；`C7CollectorVideo` 移除媒体 IUO，display link 使用弱代理，AVPlayerItem output 按当前 item 配对移除。
- 通讯录显式声明头像字段并检查 `isKeyAvailable`，拒绝且系统没有 error 时返回 typed error；数据库 REAL scalar 转换拒绝非有限、越界值。
- 图像格式识别改为完整最小 magic/header，URL 同步入口只读取本地文件 64-byte prefix；Banner replay 绑定 player/item/generation，只移除自己的 layer。
- FPS、SpringMotion、WaterWave 和 Instruction display link 均使用弱代理并覆盖 close/window detach/scene disconnect/cancel 回收路径；通知权限刷新使用 generation fence，AppIntegrity 使用 epoch + conditional key removal。
- PhotoKit 视频导出改为按 UUID 管理独立 operation，旧请求不能取消或完成新请求，进度任务和临时输出按请求回收；DocumentPicker context 以 picker identity 隔离，交互 dismiss 只完成一次，文档 scope 与 PDF 临时文件均 balanced/atomic。

已执行：

```text
swiftc -frontend -parse（Phase D 变更文件）                            PASS
python3 Scripts/CI/validate_pt601_v11_phase_d_contract.py              PASS
git diff --check                                                        PASS
```

未在本环境执行的部分：Xcode 全产品 Debug/Release、独立消费者、Archive、真机及 PhotoKit/DocumentPicker/display-link 运行验证，均保持 `PENDING_JAX`；当前环境的 `swift build` 仍受 Xcode ModuleCache sandbox 权限阻断，未伪造为编译通过。

## Phase B · Inspector 真正解耦与本地/Studio 运行边界

状态：**源代码与静态闭环已完成，运行时和宿主验证待 Jax 验证**。

- 010–023：源代码 `14/14`，静态 `14 PASS`。
- 本地 Inspector 树改为消费 Runtime bounded snapshot 的节点成员关系；截断节点不会通过旧 UIKit 遍历重新出现。
- Runtime 增加显式 Scene scope、session/revision/membership 校验、原子 snapshot envelope、约束/队列/墙钟预算和物理像素预览预算。
- 属性编辑失败不再回绕直接写；alpha 支持 `0...1`，并保留精确值与冲突检测。
- Studio 启停加入 peer/session/generation 围栏；旧 poll、execute、reply 和 stop 不能影响新会话；多 foreground Scene 时拒绝猜测授权对象。
- `PToolsDebugRuntime` 移除直接 `ptools` 传递依赖，保留 DebugCore、Logging 和现有采样能力。

已执行：

```text
swiftc -frontend -parse（Inspector / Runtime / Studio 变更文件）         PASS
python3 Scripts/CI/validate_pt601_v11_inspector_contract.py              PASS
python3 Scripts/CI/validate_pt601_v11_release_gate.py                    PASS(static) / PENDING_JAX(external)
```

## Phase F · 回归、独立消费与发布交接

状态：**源码与静态交接已完成，独立消费者、Archive、真机和运行行为待 Jax 验证**。

- 055–060：源代码/静态 `6/6`；所有 unit、consumer、Archive、runtime、device 状态继续独立记录，没有把注册 fixture 或静态扫描伪装成构建/真机通过。
- V10 的 64 项历史任务台账保持只读承接；回归审查补齐了 Reminder 权限拒绝的终止回调、非 async LivePhoto degraded/final 的一次完成契约，以及非有限时间戳的 fail-safe 路径。
- TabBar Gallery 与 Item Insets 继续是两个独立 Demo；Gallery 的 11 个 presentation mode、可横向滚动的 segment controls、完整模式菜单以及 Water/Viscous、Reduce Motion、RTL、拖动/取消/拒绝选择路径均已纳入静态契约。ConstraintLayout 的重复 ID 原子校验和 TreePicker 有界测量保留。
- 独立消费者 fixture/host 已由当前 live `swift package dump-package` 刷新：`170` products、`167` library products；根 Podfile 没有重叠的 PTools/PooTools pod，非重叠 Demo 依赖仍保留。独立 Debug/Release 编译不在本环境伪造为通过。
- 隐私清单、PToolsDevice 资源归属、Studio redaction、Release 禁用远程 Studio/Bonjour 入口已复核；真实 Archive 内容和宿主隐私汇总仍需由 Jax 提供。
- 新增 `Data/pt601-v11-phase-f-regression-matrix.json` 和 `Scripts/CI/validate_pt601_v11_phase_f_contract.py`，并接入 V11 release gate。

已执行：

```text
python3 Scripts/CI/validate_pt6_privacy_contract.py                     PASS
python3 Scripts/CI/validate_pt601_v11_phase_f_contract.py               PASS
git diff --check                                                        PASS
python3 Scripts/CI/validate_pt601_v11_release_gate.py                    PASS(static) / PENDING_JAX(external)
```

未在本环境执行：Xcode 全产品/独立消费者 Debug、Release、Archive，YD1688 与 NeonOcean_iOS 两宿主矩阵，PhotoKit/NFC/TabBar Gallery 真机行为和 Release 运行路径；这些状态均保持 `PENDING_JAX`。没有执行 commit、push、tag 或 GitHub Actions。
