# PT6-187～194 外部宿主迁移包

范围：只提供 PTools 侧可交付的迁移协议和验收清单，不从 PTools checkout 直接修改外部宿主仓库。外部宿主必须建立隔离 RC 分支后，再由 Jax 执行实际构建和真机验收。

## 共同规则

1. 外部宿主分支只替换 PTools pin；其他 Pod、业务依赖、签名、Apple 账户和付费能力保持不变。
2. 记录 PTools exact commit、`Package.resolved`、Xcode、iOS SDK、configuration、设备和数据集；不能依赖浮动 `main`。
3. CocoaPods 5.69.x 与 SwiftPM 6.0 不得同时编译两份 PTools 源码。迁移完成前，旧 Pod 仍可保留，但不能和对应 SwiftPM product 重复链接。
4. 失败必须保存命令、完整日志、`.xcresult`、SHA 和责任人；`not_run` 不是 `pass`。

## NeonOcean_iOS（PT6-187～188）

- 隔离分支建议：`pt6-rc-neonocean-ptools`。
- 只替换 PTools pin，保留现有 iOS 17、Raspberry/BLE 配置和资源 OTA 逻辑。
- 验收：BLE 连接/断开、配置读写、neonpack 资源、页面进入/退出、后台恢复和错误回收。
- 需要真机和树莓派联调；**真机待 Jax**。PTools 侧不把模拟器 import smoke 当作 BLE 验收。

## CrazyDashboard（PT6-189～190）

- 隔离分支建议：`pt6-rc-crazydashboard-ptools`。
- 只替换 PTools pin；不得修改 Apple 账号、签名、App Store Connect 能力、付费能力或服务器配置。
- 验收：BLE 连接与重连、ride history、本地 profile、Replay、断电/后台恢复以及数据保存边界。
- 需要实际车载蓝牙链路；PTools 侧只提供 consumer/import 和资源/隐私边界，不代替真机骑行验证。

## YD1688（PT6-191～194）

- 隔离分支建议：`pt6-rc-yd1688-ptools`，即 PTools-only migration branch；其他 Pods 暂保留。
- 当前 PTools 快照的映射检查为 **42 / 42**。计划早期锁文件曾记录“44 direct subspec”，这两个数字不能混写：迁移前必须对 YD1688 当前 Podfile/lockfile 做一次差异确认，补齐或正式登记那 2 条历史项后才可宣称全量迁移。
- 逐项按 `Scripts/CI/yd1688_spm_products.json` 替换 canonical product/import；不得把 `PooToolsTabbar`、`PooToolsFlag`、`PooToolsNotificationBanner`、`PooToolsVideoCache` 等 compatibility alias 当成第二份 PTools 源码，**不链双份 PTools**。
- 回归页：首页 Banner、Navigation、TabBar、Search、注册、SKU、Media、IM；下单/支付和真实交易不在本轮 smoke 内。
- 性能比较必须使用同一设备、同一 configuration、同一数据集：Release 包体、启动时间、峰值内存、Banner/列表 scroll。结果要和 5.69.x 基线并排保存。

## 交付给 PTools 的证据格式

```text
host=NeonOcean_iOS|CrazyDashboard|YD1688
branch=<isolated host branch>
ptools_sha=<exact commit>
xcode=<version>
sdk=<version>
configuration=Debug|Release
device=<simulator or physical device>
scenarios=<comma-separated scenarios>
status=pass|failed|blocked|not_run
log_path=<relative path>
xcresult_path=<relative path>
owner=<name>
```

没有这组字段的反馈只能作为口头反馈，不能改变 PTools 的 release readiness 状态。
