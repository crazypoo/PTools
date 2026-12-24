# PT6 V6 privacy and security evidence

- `PTWebSecurityPolicy` 拥有 allowed origins、allowed methods、payload bytes 和 local-content policy。
- `PTWebBridge` 只消费共享 policy，并保留 generation、main-frame、payload-too-large 和 invalid-payload 失败路径。
- `Scripts/CI/validate_pt6_privacy_contract.py` 检查 umbrella/device privacy manifests、source evidence、redaction registry 和 shared web policy。
- 网络 debug 输出继续通过 `PTNetworkRedactor` 处理敏感键；真机权限、签名、Archive 和 App Store Connect 侧证据由 Jax 验证。
