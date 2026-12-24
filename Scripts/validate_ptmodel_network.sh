#!/usr/bin/env bash
set -euo pipefail

# English: Validate the retained PTModel and typed Network usability contract on the 6.0.0 line.
# Español: Valida el contrato de usabilidad PTModel y Network tipado en la línea 6.0.0.
# 中文：校验 6.0.0 线路保留的 PTModel 与类型化 Network 可用性契约。

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$repo_root"

fail() {
  printf 'FAIL [PTMODEL_NETWORK_560] %s\n' "$1" >&2
  exit 1
}

require_text() {
  local pattern="$1"
  local file="$2"
  grep -Fq -- "$pattern" "$file" || fail "$file is missing: $pattern"
}

[[ "$(tr -d '[:space:]' < VERSION)" == "6.0.0" ]] || fail "VERSION must be 6.0.0"
require_text "modelPath: PTJSONPath = .root" PooToolsSource/NetWork/Network+TypedRequest.swift
require_text "at path: PTJSONPath = .root" PooToolsSource/NetWork/PTNetworkModelBridge.swift
require_text "modelPathNotFound" PooToolsSource/NetWork/PTNetworkModelBridge.swift
require_text "modelPathTypeMismatch" PooToolsSource/NetWork/PTNetworkModelBridge.swift
require_text "modelPath: \"$.data\"" docs/model/PTMODEL_NETWORK_QUICKSTART_5_60.md
require_text "network.ptmodel-lab" PooTools/PTDemoCatalog.swift
require_text "network.ptmodel-lab" PooTools/PTDemoSelectionCoordinator.swift
require_text "network.ptmodel-lab" Data/demo-registry.yml
[[ -f Tests/PToolsModelTests/PTModelNestedModelTests.swift ]] || fail "nested model regression file is missing"
[[ -f Tests/PToolsNetworkTests/PTNetworkModelPathTests.swift ]] || fail "network path regression file is missing"
[[ -f docs/model/PTMODEL_NETWORK_QUICKSTART_5_60.md ]] || fail "quick start is missing"
[[ -f docs/model/PTMODEL_NETWORK_NESTED_JSON_5_60.md ]] || fail "nested JSON guide is missing"

if [[ "${PT6_SKIP_RUNTIME_VALIDATION:-0}" == "1" ]]; then
  printf 'PASS [PTMODEL_NETWORK_560] static contract only; runtime XCTest remains an external validation gate\n'
  exit 0
fi

# English: Execute the Foundation-compatible regression products so this gate cannot pass on file presence alone.
# Español: Ejecuta los productos de regresión compatibles con Foundation para que esta puerta no pase solo por la presencia de archivos.
# 中文：实际执行兼容 Foundation 的回归测试产品，避免该门禁只检查文件是否存在。
source Scripts/CI/pt6_swiftpm_env.sh
foundation_test_products=(PToolsModelTests PToolsNetworkTests PToolsFontTests)
swiftpm_test_options=(
  --cache-path "$PT6_SWIFTPM_CACHE"
  --config-path "$PT6_SWIFTPM_CONFIG"
  --security-path "$PT6_SWIFTPM_SECURITY"
  --scratch-path "$PT6_SWIFTPM_SCRATCH"
  --disable-sandbox
)
for test_product in "${foundation_test_products[@]}"; do
  swift test \
    "${swiftpm_test_options[@]}" \
    --filter "^${test_product}\." \
    --enable-xctest \
    --disable-swift-testing \
    --no-parallel
done

printf 'PASS [PTMODEL_NETWORK_560] explicit modelPath, nested-model tests, deterministic demo, docs, XCTest\n'
