#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT_DIR"
source Scripts/CI/pt6_swiftpm_env.sh

swift build \
  --scratch-path "$PT6_SWIFTPM_SCRATCH" \
  --disable-sandbox \
  --target PToolsSecurityTests

xcrun xctest .build/pt6-swiftpm/scratch/out/Products/Debug/PToolsSecurityTests.xctest
