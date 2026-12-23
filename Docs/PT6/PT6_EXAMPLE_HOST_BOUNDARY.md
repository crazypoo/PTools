# PTools Example / Host Boundary

范围：`PT6-160～169`。`PooTools-Example` 是可运行展厅和回归入口，不是所有宿主 capability 的默认模板；library product 与 Example / 业务 App 的责任必须分开。

## Example ownership

| Area | Canonical source | Boundary |
| --- | --- | --- |
| Navigation / Scene / TabBar | `PooTools/SceneDelegate.swift`, `PooTools/PTTestTabbarViewController.swift` | Example 创建自己的 scene、navigation 和 tabbar；library 不接管宿主 window |
| Catalog / routes | `PooTools/PTDemoCatalog.swift`, `Data/demo-registry.yml` | 用稳定 `PTDemoID` 和 module id；兼容标题不能承担身份 |
| Coverage | `Scripts/Example/validate_demo_coverage.py`, `report/example/DEMO_COVERAGE.*` | coverage 结果来自 registry；physical device / extension / entitlement 场景不能冒充 runnable |
| Detail pages | `PooTools/PTFuncDetailViewController.swift` | 通过 descriptor/factory 加载 Demo；不复制模块内部实现 |
| Local fake data | Example network / storage / MessageKit demos | 默认使用本地可重复 fixture；不内置真实账号、token、业务域名或远程数据依赖 |

当前提交的 Demo coverage report 没有 `failures` 或 `missing` 项。`runnable`、`documentation`、`physical_device_required`、`extension_required` 和 `entitlement_required` 的分类只描述入口性质，不表示本阶段已经运行设备验证。

## Required host configuration

- PhotoPicker / Camera / Microphone / Contacts / Location / Face ID / Speech / Tracking / Bluetooth 等 usage description 由宿主 target 添加；Demo 不能成为 library 的隐式权限来源。
- Widget、App Intents、BLE、BackgroundTasks、StoreKit、HealthKit、NFC 和 Local Network 由对应 App/extension 的 capability、entitlement、Info.plist 和签名共同决定。
- Metal shader、asset catalog、privacy manifest、localized strings 和 bundle resource 必须通过实际 product/target 资源规则打包；不能只因 Example 工程包含资源就假设业务宿主自动包含。
- 需要物理设备的 Demo 在 `Data/demo-registry.yml` 标记 `physical_device_required`；需要 extension 或 entitlement 的 Demo 不应在普通 App target 中强行运行。
- `Network`、`Storage`、`MessageKit` Demo 的默认数据必须是 deterministic local fake data；真实 YD1688/BaboBuy 业务路径属于外部 host validation，不计入 PTools library 的 consumer build 证据。

## Demo smoke checklist

```sh
python3 Scripts/Example/validate_demo_coverage.py --check
python3 Scripts/CI/validate_pt6_documentation_gate.py
```

最终仍需由宿主执行：Scene/TabBar/Banner、PhotoPicker/权限、网络/存储/MessageKit、extension、Metal、资源和 localization 的实际 Xcode Debug/Release 运行检查。

