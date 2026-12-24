#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT_DIR"
source Scripts/CI/pt6_swiftpm_env.sh

SDK_PATH="$(xcrun --sdk iphonesimulator --show-sdk-path)"
TRIPLE="arm64-apple-ios17.0-simulator"

targets=(
  PToolsNetworkModelCore
  PooToolsNetwork
  PooToolsSecurity
  PooToolsKeyChain
  PooToolsPhotoPicker
  PToolsSecurityTests
  PToolsNetworkTests
  PToolsNetworkRuntimeTests
  PToolsPhotoPickerTests
)

for target in "${targets[@]}"; do
  echo "[PT6-P1][ios-target] $target"
  swift build \
    --scratch-path "$PT6_SWIFTPM_SCRATCH" \
    --disable-sandbox \
    --sdk "$SDK_PATH" \
    --triple "$TRIPLE" \
    --target "$target"
done
