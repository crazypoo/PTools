#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$repo_root/Tests/FoundationOnlyPackage"

if ! command -v swift >/dev/null 2>&1; then
  echo "BLOCKED_ENV [PT601_V4-005] swift is unavailable; Foundation-only graph was not attempted" >&2
  exit 78
fi

swift test --disable-swift-testing --no-parallel
echo "PASS [PT601_V4-005] Foundation-only package graph compiled without UIKit test targets"
