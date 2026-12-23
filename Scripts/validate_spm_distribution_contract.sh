#!/usr/bin/env bash

set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$repo_root"

[[ ! -e PooTools.podspec ]] || {
  printf 'FAIL [SPM_DISTRIBUTION_PODSPEC_PRESENT] PooTools.podspec must not exist\n' >&2
  exit 1
}

python3 - <<'PY'
from pathlib import Path
import re

podfile = Path("Podfile").read_text(encoding="utf-8")
lockfile = Path("Podfile.lock").read_text(encoding="utf-8")
package = Path("Package.swift").read_text(encoding="utf-8")
source = "\n".join(path.read_text(encoding="utf-8") for path in Path("PooToolsSource").rglob("*.swift"))

if re.search(r"^\s*pod\s+['\"]PooTools(?:/|['\"])", podfile, re.MULTILINE):
    raise SystemExit("FAIL [SPM_DISTRIBUTION_PODFILE] Podfile still declares PTools")
if "PooTools" in lockfile:
    raise SystemExit("FAIL [SPM_DISTRIBUTION_LOCK] Podfile.lock still contains PTools")
if "POOTOOLS_COCOAPODS" in package or "POOTOOLS_COCOAPODS" in source:
    raise SystemExit("FAIL [SPM_DISTRIBUTION_MACRO] CocoaPods-only macro remains in active SwiftPM sources")
if "PooTools.podspec" in Path("PooTools.xcodeproj/project.pbxproj").read_text(encoding="utf-8"):
    raise SystemExit("FAIL [SPM_DISTRIBUTION_PROJECT] project still references PooTools.podspec")

print("PASS [SPM_DISTRIBUTION_CONTRACT] PTools distribution is SwiftPM-only; Demo third-party Pods remain allowed")
PY
