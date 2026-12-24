# PT6-V5 宿主 App 迁移手册（历史）

> 本文件是历史迁移资料，当前 6.0.0 入口以 [`PT6_V6_MIGRATION_GUIDE.md`](PT6_V6_MIGRATION_GUIDE.md)、
> [`PT6_V6_MODULE_GUIDES.md`](PT6_V6_MODULE_GUIDES.md) 和 [`PT6_HOST_MIGRATION_PACKET.md`](PT6_HOST_MIGRATION_PACKET.md) 为准。

版本：`PTools 6.0.0`  
范围：YD1688、NeonOcean_iOS、CrazyDashboard 只迁移 PTools 依赖和 import；PTools 仓库不直接修改宿主仓库。

## 迁移前固定项

每个宿主建立独立迁移分支，并记录以下信息：

```text
host=<YD1688|NeonOcean_iOS|CrazyDashboard>
branch=<isolated branch>
ptools_sha=<exact PTools commit>
package_resolved_sha=<host Package.resolved commit or hash>
xcode=<Xcode version>
sdk=<iOS SDK version>
configuration=Debug|Release
device=<simulator or physical device>
```

迁移期间只替换 PTools pin。宿主自己的业务依赖、签名、Apple 能力、服务器配置、Raspberry/BLE 配置和付费能力不属于本手册的修改范围。

## 依赖规则

1. PTools 6.0.0 使用 Swift Package Manager；宿主不得同时编译一份 PTools CocoaPods 源码和一份 PTools SwiftPM product。
2. Demo 可以继续保留其他第三方 Pods，但 Alamofire、SmartCodable、SnapKit 等若已由宿主的 SwiftPM 版本提供，不能再由同一 Demo 的 Podfile.lock 引入第二份。
3. PTools 默认 Core product 为 `ptools`。按功能选择 canonical product，不要把 `PooToolsAll` 当作业务模块依赖。
4. 已退役 product/import 不得恢复：`PooToolsNetWork`、`PooTools`、`PooToolsDataEncrypt`。

## 常用旧入口到新入口

| 历史入口 | 6.0.0 入口 | 说明 |
| --- | --- | --- |
| `PooToolsNetWork` | `PooToolsNetwork` | 仅使用新大小写和新 product |
| `PooToolsDataEncrypt` | `PooToolsSecurity` | Security/CoreKeychain 由新模块提供 |
| `PooTools` 聚合入口 | `ptools` 或具体 canonical product | 新代码按功能拆分 |
| 旧 Tabbar/Flag/NotificationBanner facade | 对应 6.0.0 canonical product 或宿主自有实现 | 不重新生成退役 alias |
| 旧 CocoaPods PTools subspec | `Package.swift` 中对应 library product | 不在当前主线补 Podspec/Podfile |

## 宿主分项

### YD1688

建议分支：`pt6-rc-yd1688-ptools`。

- 使用 `Scripts/CI/yd1688_spm_products.json` 的 product、target 和 import 映射。
- 先完成 import/链接和 Demo 依赖重叠检查，再运行首页 Banner、Navigation、TabBar、Search、注册、SKU、Media、IM 回归。
- 下单、支付和真实交易不作为 PTools 静态迁移的替代证据；由宿主负责人另行验收。
- 同一设备、同一 configuration、同一数据集保存 5.69.x 与 6.0.0 的包体、启动、峰值内存和 Banner/列表滚动对比。

### NeonOcean_iOS

建议分支：`pt6-rc-neonocean-ptools`。

- 保留 iOS 17、Raspberry、BLE 服务和 neonpack/OTA 配置。
- 回归 BLE 连接/断开、配置读写、资源进入/退出、后台恢复、错误回收和树莓派联调。
- PTools consumer/import smoke 不能替代 BLE 真机和 Raspberry 联调。

### CrazyDashboard

建议分支：`pt6-rc-crazydashboard-ptools`。

- 不改变 Apple 账号、签名、App Store Connect、付费能力或服务器配置。
- 回归 BLE 连接/重连、ride history、本地 profile、Replay、断电/后台恢复和数据边界。
- 需要 XP400/XP400 Pro 实际蓝牙链路；静态 import 检查不算骑行验证。

## 失败处理与回退

失败必须保存命令、完整日志、`.xcresult`、exact SHA、设备和责任人。`not_run` 不得写成 `pass`。需要回退时使用宿主保存的 5.69.x clean checkout 和 lockfile，不要求 PTools 6.0 主线重新发布历史 CocoaPods 版本。

## PTools 侧验收

```sh
python3 Scripts/CI/validate_pt6_v5_final_gate.py
python3 Scripts/CI/validate_pt6_consumer_negative_contract.py
python3 Scripts/CI/validate_pt6_host_migration_packet.py
python3 Scripts/CI/validate_pt6_rc_readiness.py
```

这些命令只验证 PTools 侧合同。宿主构建、Archive、签名、真机和业务回归仍由 Jax/宿主负责人执行。
