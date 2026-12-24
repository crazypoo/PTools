# PTools 6.0.0 V6 真机与宿主交接清单

本清单是 PT6-V6-081～088 的人工验证边界。PTools 侧已完成代码、文档、SwiftPM
manifest、consumer fixture 和静态 contract 收口；以下项目必须由 Jax 在可用的 Xcode、
签名环境、真机及外部宿主 checkout 中执行。未执行项目保持 `PENDING_JAX`，不能改写为
`PASS`。

## PTools Demo / Xcode

- [ ] 使用 exact PTools commit；记录 Xcode、Swift、iOS SDK、configuration 和设备型号。
- [ ] Debug build：`PooTools-Example` target membership、资源、第三方 Debug-only 工具和
  `PooToolsAll` 入口正常。
- [ ] Release build：确认未链接 Debug-only framework，Archive、签名和导出配置正常。
- [ ] 生成并保存 `.xcresult`、完整 build log、`Package.resolved` 和 `git rev-parse HEAD`。
- [ ] 运行 `Tests/SPMConsumerHost` 中生成的 consumer schemes；至少覆盖
  `PooToolsModel`、`PooToolsNetwork`、权限、媒体和 UI 代表性 products。

## 设备行为

- [ ] Model：Codable/PTModel encode/decode、错误回收、未知字段和空值边界。
- [ ] Network：typed response decode、取消、重试、错误映射和后台恢复。
- [ ] UIKit：Navigation、TabBar、Collection/List、Popover、Banner 和多 Scene。
- [ ] 系统权限：相机、相册、麦克风、定位、通知、Face ID、联系人、日历、提醒事项、
  健康、运动、Siri、蓝牙和 NFC（按宿主实际使用范围验证）。
- [ ] 媒体：相机、录音、视频、PhotoPicker、预览、后台/前台切换和内存回收。
- [ ] Release smoke：冷启动、核心页面、网络异常、低内存和横竖屏/小屏设备。

## 外部宿主

- [ ] NeonOcean_iOS：BLE、资源 OTA、页面恢复和 Raspberry 联调。
- [ ] CrazyDashboard：车载蓝牙连接/重连、历史记录、Replay、后台恢复和数据保存。
- [ ] YD1688：Banner、Navigation、TabBar、Search、注册、SKU、Media、IM、下单路径和
  业务网络错误回收；真实支付仍按宿主自己的验收流程执行。

## 证据格式

```text
host=PToolsDemo|NeonOcean_iOS|CrazyDashboard|YD1688
ptools_sha=<exact commit>
xcode=<version>
swift=<version>
sdk=<version>
configuration=Debug|Release
device=<simulator or physical device>
scenarios=<comma-separated scenarios>
status=pass|failed|blocked|not_run
log_path=<relative path>
xcresult_path=<relative path>
owner=Jax
```

验证完成后，将证据路径和状态回填 `Data/pt6-v6-status.json` 或交付给 PTools 维护者；
本文件不授予自动 commit、tag、push、发布或修改外部宿主的权限。
