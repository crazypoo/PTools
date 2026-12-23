#!/usr/bin/env bash

set -euo pipefail

# Demo-only dependency preparation. This intentionally installs the remaining
# third-party Pods needed by PooTools_Example; it never installs PTools itself.

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$repo_root"

command -v pod >/dev/null 2>&1 || {
  printf 'FAIL [DEMO_PODS_MISSING] CocoaPods is required only for the Demo host\n' >&2
  exit 1
}

RUBYOPT="${RUBYOPT:+$RUBYOPT }-rlogger" pod install --no-repo-update

python3 - <<'PY'
from pathlib import Path
import re

podfile = Path("Podfile").read_text(encoding="utf-8")
lockfile = Path("Podfile.lock").read_text(encoding="utf-8")
if re.search(r"^\s*pod\s+['\"]PooTools(?:/|['\"])", podfile, re.MULTILINE):
    raise SystemExit("FAIL [DEMO_PODS_PTOOLS_DECLARATION] Podfile declares PTools")
if "PooTools" in lockfile:
    raise SystemExit("FAIL [DEMO_PODS_PTOOLS_LOCK] Podfile.lock contains PTools")
print("PASS [DEMO_PODS_BOUNDARY] remaining Pods are third-party Demo dependencies")
PY
