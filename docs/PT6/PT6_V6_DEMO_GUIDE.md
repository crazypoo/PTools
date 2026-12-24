# PTools 6.0.0 Demo 使用指南

## 依赖边界

Demo 的 PTools 代码只从 SwiftPM canonical products 获取。Demo 可以保留自身需要的非 PTools
第三方 Pods，但不能同时链接 PTools 的 CocoaPods 源码和 SwiftPM products，也不能直接链接
SmartCodable、KakaJSON 或 `PToolsNetworkLegacyAdapters`。

## 当前入口

- Model：`PToolsModelCore` / `PToolsModel`，使用 `Codable`、`PTModelDecoder`、`PTModelEncoder`
  和 `PTStaticCodec`。
- Network：`PToolsNetworkModelCore` / `PToolsNetworkCore` / `PooToolsNetwork`，使用 typed
  `PTNetworkResponseDecoder.ptModel` 或 `.codable`。
- Demo model 示例：`PooTools/PTTestNewModel.swift`。
- Consumer fixture：`Tests/SPMConsumerFixtures`；Xcode host：`Tests/SPMConsumerHost`。

## Scheme 和验证责任

1. 先运行 `swift package dump-package` 或生成的 consumer inventory，确认 product 名称来自当前
   manifest。
2. 选择 `PooTools-Example` 的 Debug/Release scheme，确认 target membership、签名和第三方资源。
3. Model/Network 的 headless 静态 contract 可由仓库脚本检查；UIKit、媒体、权限、网络真实链路、
   相机、音频、BLE、Face ID、多 Scene、Archive 和真机行为由 Jax 验证。
4. 未执行的 Xcode/consumer/device 项必须保留 `NOT_RUN` 或 `PENDING_JAX`，不能改成通过。

## 建议命令

```sh
python3 Scripts/Docs/audit_docs.py --check
python3 Scripts/CI/validate_pt6_v6_contract.py
bash Scripts/CI/run_spm_onepass_audit.sh --inventory-only
python3 Scripts/CI/validate_pt6_consumer_release_contract.py
```

当前 case-only `Docs/` → `docs/` 的 Git index 收口需要在可写 checkout 中完成；本工作树的阻塞
已记录在 V6 status ledger，不由 Demo guide 冒充解决。
