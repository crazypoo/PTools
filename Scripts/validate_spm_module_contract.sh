#!/usr/bin/env bash

set -euo pipefail

# PT6-CLOSE: the active module contract is generated from Package.swift only.
# Historical CocoaPods parity reports remain archival evidence and are not a
# prerequisite for building or publishing the Swift package.

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$repo_root"

mode="${1:---check}"
if [[ "$mode" != "--check" && "$mode" != "--update" ]]; then
  printf 'Usage: %s [--check|--update]\n' "${BASH_SOURCE[0]}" >&2
  exit 2
fi

module_cache="${TMPDIR:-/tmp}/pt6-module-parity-cache"
mkdir -p "$module_cache"
dump_path="${TMPDIR:-/tmp}/pt6-module-parity-package.json"
SWIFTPM_MODULECACHE_OVERRIDE="$module_cache" \
CLANG_MODULE_CACHE_PATH="$module_cache" \
SWIFT_MODULECACHE_PATH="$module_cache" \
swift package --disable-sandbox dump-package > "$dump_path"

python3 - "$dump_path" "$mode" <<'PY'
import json
import sys
from pathlib import Path

package_path = Path(sys.argv[1])
mode = sys.argv[2]
package = json.loads(package_path.read_text(encoding="utf-8"))
products = {item["name"] for item in package.get("products", [])}
targets = {item["name"] for item in package.get("targets", [])}

required = {"ptools", "PooToolsNetwork", "PToolsStoreKit", "PooToolsScrollBanner"}
removed = {"PooToolsNetWork", "PooToolsIAP", "PooToolsTabbar", "PooToolsFlag", "PooToolsNotificationBanner"}
missing = sorted(required - products - targets)
present_removed = sorted(removed & (products | targets))
if missing:
    print(f"FAIL [SPM_MODULE_MISSING] {', '.join(missing)}", file=sys.stderr)
    raise SystemExit(1)
if present_removed:
    print(f"FAIL [SPM_LEGACY_MODULE_PRESENT] {', '.join(present_removed)}", file=sys.stderr)
    raise SystemExit(1)

print(f"PASS [SPM_MODULE_CONTRACT] products={len(products)} targets={len(targets)} mode={mode}")
PY
