#!/usr/bin/env bash

set -euo pipefail

# English: Run the deterministic contract matrix before the iOS-only type-check.
# Español: Ejecuta la matriz determinista antes de la comprobación exclusiva de iOS.
# 中文：先运行确定性契约矩阵，再执行仅限 iOS 的类型检查。
repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
python3 "$repo_root/Scripts/CI/validate_pt601_v1_layout_contract.py"
bash "$repo_root/Scripts/CI/run_ptlayout_typecheck.sh"
