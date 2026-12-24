# PT6-V5 Jax 真机与宿主验证包

版本：`PTools 6.0.0`  
说明：本清单只提供验证范围和证据格式。Codex 不代替 Jax 执行真机、Archive、签名、BLE、相机、Face ID、音频或宿主业务验证。

## 每次验证先记录

```text
host=<PTools Demo|YD1688|NeonOcean_iOS|CrazyDashboard>
branch=<branch>
ptools_sha=<exact SHA>
xcode=<version>
sdk=<version>
configuration=Debug|Release
device=<model and OS>
dataset=<fixture or account>
status=pass|failed|blocked|not_run
log_path=<path>
xcresult_path=<path>
owner=Jax
```

## 编译、链接和发布包

- [ ] Clean SwiftPM dependency resolution succeeds.
- [ ] Demo Debug build succeeds with the intended products only.
- [ ] Demo Release build succeeds with no Debug UI、抓包、LookinServer 或 mock product in the app/archive.
- [ ] Consumer import smoke and negative retired-product fixtures match the same PTools SHA.
- [ ] Archive、签名、嵌入 framework/resource、PrivacyInfo 和最终包体检查完成。
- [ ] 确认没有同时链接 PTools Pod 与 PTools SwiftPM。

对应计划：`PT6-V5-010/013/014/116/128/133/134/135/136/137/138/139/144`。

## UI、场景和高频交互

- [ ] TabBar 普通、water、Viscous、拖动吸附、选中遮罩和小屏压缩。
- [ ] 首页 Banner 拖动、刷新、切回首页、自动轮播和位置保持。
- [ ] 多 Scene、旋转、外接显示、背景/前台、键盘和 safe-area。
- [ ] Dynamic Type、VoiceOver、RTL、Reduce Motion、Reduce Transparency 和高对比度。
- [ ] Search debounce、取消、分页、历史持久化开关和敏感输入不落盘。
- [ ] MessageKit 发送、已读/回执、分页、附件取消、音频/文件资源回收。

对应计划：`PT6-V5-078～104、117/118/120/121/127/129/131/132`。

## 相片、相机、QR、媒体和音频

- [ ] PhotoPicker 授权/limited/iCloud/空选择/取消/重复完成。
- [ ] C7 相机前后摄、闪光灯、缩放、旋转、打断、runtime error 和恢复。
- [ ] QR 识别 ROI、旋转、重复结果、相册识别和离开页面后的晚到回调。
- [ ] 图片编辑 undo/redo、Live Photo、GIF/SVG 大图限制、视频导出取消/音画/方向。
- [ ] PDF 生成、分享取消、临时文件清理和大页面边界。
- [ ] 麦克风、录音/播放、蓝牙音频路由、电话打断、OSS speech 权限和取消。

对应计划：`PT6-V5-066～077、113、115`。

## 权限、系统服务、网络与硬件

- [ ] Keychain 普通/设备独占/同步冲突/biometryCurrentSet/取消/重新注册。
- [ ] 相机、相册、麦克风、通知、Speech、Location、Bluetooth、NFC、Contacts、Calendar 的授权/拒绝/设置页回流。
- [ ] BLE 扫描、连接、断开、重连、读写、notify、超时、后台恢复和旧回调隔离。
- [ ] Location reverse-geocode、Map route/snapshot、无效坐标和外部地图交接。
- [ ] WebBridge 超时、重入、页面退出、外部 URL 和晚到 JavaScript 回调。
- [ ] HTTP/文件门户仅 loopback 默认；LAN token、上传、路径穿越、SSE 取消和错误状态。

对应计划：`PT6-V5-017～032、050～065、105～115`。

## 宿主专项

### YD1688

- [ ] PTools-only SwiftPM 迁移和旧 product/import negative contract。
- [ ] 首页 Banner、TabBar、Navigation、Search、注册、SKU、Media、IM。
- [ ] 同设备/配置/数据集的 5.69.x 与 6.0.0 Release 性能对比。

### NeonOcean_iOS

- [ ] iPhone ↔ Raspberry BLE 连接/断开、配置读写、资源 OTA、后台恢复和错误回收。

### CrazyDashboard

- [ ] XP400/XP400 Pro BLE 连接/重连、ride history、profile、Replay、断电/后台恢复和数据保存。

## 结果回填规则

每个场景都要保存 `status`、日志、`.xcresult`（如适用）、设备、exact SHA 和 owner。失败保留 `failed`，环境问题保留 `blocked`，没有执行保留 `not_run`。只有 Jax 明确签字后，`PENDING_JAX` 才能在外部验收记录中变为 `PASS`；本仓库 ledger 不由自动脚本代替签字。
