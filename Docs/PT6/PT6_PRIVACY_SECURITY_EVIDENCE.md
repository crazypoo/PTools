# PT6 隐私、宿主边界与安全证据

范围：`PT6-141～152`、`PT6-168`、`PT6-170`。本文记录 PTools 6.0 SwiftPM 主线的静态源码证据；它不替代最终宿主 App 的 Archive、Entitlements、App Store Connect 隐私报告或真机检查。

## 1. Privacy manifest ownership

| Owner | Resource | Actual APIs | Reason | Packaging |
| --- | --- | --- | --- | --- |
| PTools umbrella / Example host | `PooToolsSource/Resource/PrivacyInfo.xcprivacy` | SystemBootTime、DiskSpace、FileTimestamp、UserDefaults | 以当前源码调用和 Apple reason 语义为准；DiskSpace 使用 `85F4.1` | Example Xcode target resource；宿主 Archive 仍需合并其自己的 manifest |
| `PToolsDevice` | `PooToolsSource/PToolsDevice/PrivacyInfo.xcprivacy` | DiskSpace | `85F4.1` | SwiftPM `.process` resource；CocoaPods `PooToolsDeviceResources` resource bundle |
| `PToolsStorage` / `PToolsDebugInventoryCore` | 无 target-local manifest | UserDefaults 使用属于 umbrella 代码边界；没有独立 Required Reason API 类型 | 由 umbrella manifest 统一声明 | 不重复生成同一 category，避免合并冲突 |

当前已确认：

- DiskSpace 的源码实际读取 volume capacity / system free-size 信息，用于设备信息和诊断展示；没有把旧的 `E174.1` 或 `7D9E.1` 留在 6.0 manifest。
- FileTimestamp 对应文件创建/修改时间读取；SystemBootTime 对应 uptime 读取。
- `UserDefaults` / suite defaults 的使用已在源码扫描中登记。没有在 PTools 源码中发现 App Group、MDM managed configuration 或 `AC6B.1` 的读取；如果宿主自己启用这些能力，宿主负责补充自己的 reason 和 entitlement。
- umbrella manifest 与 `PToolsDevice` standalone manifest 不重复承担同一 target 的资源所有权。`Package.swift`、`PooTools.podspec` 和 Example Xcode project 都有明确资源入口。

## 2. Host-owned Info.plist and capabilities

`PooTools/PooTools-Info.plist` 是 Example 宿主的演示配置，不是 SwiftPM library 的隐式权限声明。相机、照片、麦克风、定位、通讯录、Face ID、语音、Tracking、Local Network、Bonjour、Background Modes 等最终是否进入产品，必须由真实 App target 根据实际功能决定。

6.0 接入规则：

1. library product 不自行修改调用方的 Info.plist、entitlement 或后台模式。
2. 宿主只为实际使用的系统能力添加 usage description；未使用的 NFC、Health、Bluetooth、Location、PhotoKit 等能力不得因为引入 PTools Core 而顺带声明。
3. `NSAllowsArbitraryLoads` 保持 `false`，已移除空的 `NSExceptionDomains` 占位块；业务域名例外必须在宿主内逐域审批并有迁移记录。
4. App Intents、Widget、BLE、BackgroundTasks 等 extension / capability 仍由对应 extension target 负责。PTools 只提供可选 product 和类型化边界，不把权限扩散到默认 `ptools`。

## 3. Debug / Web / error privacy

- `PTNetworkRedactor` 在 headers、query、JSON body、错误描述和导出文本边界统一屏蔽 authorization、cookie、API key、token、password、secret、session 等敏感键；body 使用有界 preview，不导出无限制原文。
- Debug network capture、metrics 和 inspector 不属于默认 Core product。默认不会自动创建采样 UI、网络抓包或长期日志 sink；启用诊断需要宿主显式选择 Debug product。
- `PTWebBridge` 有 allowed origins、allowed navigation schemes、payload size limit 和 lifecycle invalidation；Web 内容不得通过 PTools 默认配置获得任意 origin 或任意 scheme。
- URL、文件和网络错误只应向用户/诊断界面提供脱敏摘要、状态码、错误类型和 bounded context，不拼接完整 Cookie、Authorization、token 或可能包含 PII 的请求/响应正文。
- ZIP / 文件导入路径必须保持路径规范化、目录穿越拒绝、大小预算和安全临时目录策略；不得为方便调试放宽 ATS 或导出原始凭据。

## 4. Credential and license evidence

`Scripts/CI/validate_pt6_privacy_contract.py` 会扫描 tracked source、脚本、文档、fixture、plist 和 entitlement 文件中的 AWS key、私钥、GitHub token、Slack token 及常见 live secret 形态。示例 fixture 只能使用 dummy value，报告目录中的历史样本不作为源码凭据。

许可证事实由以下文件共同维护：

- `LICENSE`：PTools 自身许可证。
- `Docs/dependencies/THIRD_PARTY_NOTICES.md`：已使用、已移除以及历史迁移依赖的说明。
- `PooToolsAcknowledgementsCore` / `pt-acknowledgements`：构建期生成依赖清单，不在运行时联网扫描许可证。

## 5. Static gate and remaining release evidence

```sh
python3 Scripts/CI/validate_pt6_privacy_contract.py
bash Scripts/Privacy/validate_privacy_accessed_api.sh \
  --ppath PooToolsSource/Resource/PrivacyInfo.xcprivacy
```

本阶段静态 gate 预期输出 `PASS`。以下事项明确保留为发布前证据，而不是静态 gate 的假通过：

- 真实宿主 Generic Device / Archive 后的最终合并 `PrivacyInfo.xcprivacy`。
- 真实宿主的 entitlements、使用说明、扩展 target 和 App Store Connect 隐私问卷。
- Xcode 生成的 privacy report、Review Notes、真机网络/文件导入和 Debug 导出检查。

