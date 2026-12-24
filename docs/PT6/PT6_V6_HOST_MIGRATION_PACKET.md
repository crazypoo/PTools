# 历史基线：PTools 6.0.0 V6 外部宿主迁移包

> 本包保留 6.0.0 宿主迁移证据。6.0.1 V1 只在 PTools 仓库内收口，外部宿主验证仍由 Jax
> 按 `docs/PT601/PT601_V1_TRACKING.md` 的证据分层执行。

本文件替代旧阶段的宿主迁移说明，适用于 PT6-V6-081～088。PTools 只交付 canonical
SwiftPM product、迁移映射和静态证据，不直接修改 NeonOcean_iOS、CrazyDashboard 或
YD1688 的外部 checkout。

## 共同规则

1. 在外部宿主建立隔离 RC 分支，只替换 PTools pin 和对应 product/import；其他业务依赖、
   签名、Apple 账户、服务器配置和付费能力保持不变。
2. 记录 PTools exact commit、`Package.resolved`、Xcode、iOS SDK、configuration、设备和
   数据集；不得依赖浮动 `main`。
3. PTools 6.0.0 使用 SwiftPM canonical products。不得同时编译 PTools CocoaPods 源码和
   SwiftPM products，也不得恢复 SmartCodable、KakaJSON 或旧 Network adapter。
4. 失败必须保存完整命令、日志、`.xcresult`、SHA 和责任人；`not_run` 不等于 `pass`。

## 宿主分工

| 宿主 | 建议分支 | 最小验收范围 |
| --- | --- | --- |
| NeonOcean_iOS | `pt6-rc-neonocean-ptools` | BLE、资源 OTA、页面恢复、Raspberry 联调 |
| CrazyDashboard | `pt6-rc-crazydashboard-ptools` | 车载蓝牙、重连、历史记录、Replay、后台恢复 |
| YD1688 | `pt6-rc-yd1688-ptools` | Banner、Navigation、TabBar、Search、注册、SKU、Media、IM、下单路径 |

逐项使用 `Scripts/CI/yd1688_spm_products.json` 和当前 `Data/demo-registry.yml` 确认
product/import。被 V6 退役的旧拼写、旧产品和旧模型库不应重新加入宿主。

## 迁移反馈格式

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
owner=Jax
```

迁移完成后，由 Jax 将结果与 V6 status ledger 关联；PTools 侧不自动提交、打 tag、发布、
push 或修改外部仓库。
