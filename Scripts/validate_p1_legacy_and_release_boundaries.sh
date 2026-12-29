#!/usr/bin/env bash

set -euo pipefail

# English: Validate the P1 boundaries that are easy to regress during SwiftPM migration.
# Español: Valida los límites P1 que se pueden romper fácilmente durante la migración SwiftPM.
# 中文：验证 SwiftPM 迁移中最容易回归的 P1 边界。
repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$repo_root"

fail() {
  printf 'FAIL: %s\n' "$1" >&2
  exit 1
}

[[ -f docs/PT6/PT6_P1_DEBUG_RELEASE_POLICY.md ]] || fail "debug/release policy document is missing"
[[ -f PooToolsSource/PToolsSecurityCore/PTSecurityKeychainQuery.swift ]] || fail "shared Security query core is missing"
[[ -f PooToolsSource/PToolsNetworkCore/PTNetworkTransport.swift ]] || fail "canonical Network transport core is missing"
[[ -f PooToolsSource/NetWork/PTNetworkArchitecture.swift ]] || fail "Network presentation/transport architecture boundary is missing"

if rg -n '^import PToolsModelLegacy(SmartCodable|KakaJSON)' PooToolsSource/NetWork/PTNetworkModelBridge.swift PooToolsSource/NetWorkModelCore; then
  fail "PToolsNetworkModelCore still imports a legacy model codec"
fi

if rg -n 'name: "PToolsNetworkModelCore"[\s\S]{0,260}PToolsModelLegacy' Package.swift; then
  fail "PToolsNetworkModelCore manifest dependencies still include a legacy codec"
fi

rg -q --fixed-strings 'name: "PToolsNetworkCore"' Package.swift || fail "canonical Network transport core is not in the manifest"
rg -q --fixed-strings 'PToolsSecurityCore' Package.swift || fail "shared Security core is not in the manifest"

for pod in FLEX InAppViewDebugger LookinServer; do
  rg -q "pod '$pod', :configurations => \['Debug'\]" Podfile || fail "$pod is not Debug-only in Podfile"
done

# LocalConsole may expose optional debug actions, but the imports must remain
# guarded by canImport so a Release/SwiftPM build has no hard dependency.
python3 - <<'PY'
from pathlib import Path

modules = {"FLEX", "InAppViewDebugger", "LookinServer"}
for path in Path("PooToolsSource").rglob("*.swift"):
    guarded = set()
    for line_number, line in enumerate(path.read_text(encoding="utf-8", errors="replace").splitlines(), 1):
        stripped = line.strip()
        if stripped.startswith("#if canImport("):
            module = stripped.removeprefix("#if canImport(").split(")", 1)[0]
            guarded.add(module)
        elif stripped == "#endif":
            guarded.clear()
        elif stripped.startswith("import "):
            module = stripped.removeprefix("import ").strip()
            if module in modules and module not in guarded:
                raise SystemExit(f"unguarded {module} import at {path}:{line_number}")
PY

rg -q 'PooToolsAll.*explicit development aggregate' docs/PT6/PT6_P1_DEBUG_RELEASE_POLICY.md \
  || fail "PooToolsAll debug aggregate policy is undocumented"
rg -q --fixed-strings 'PTInstrumentRedactor' PooToolsSource/PToolsDebugRuntime/PTInstruments.swift \
  || fail "Debug instrumentation redaction boundary is missing"
rg -q --fixed-strings 'public enum PTMediaPickerOutcomeStatus' PooToolsSource/PhotoPicker/PTMediaLibListModel.swift \
  || fail "PhotoPicker typed outcome status is missing"
if ! rg -q --fixed-strings 'private func dispatchTerminalOutcome' PooToolsSource/PhotoPicker/PTMediaLibViewController.swift \
  && ! rg -q --fixed-strings 'private func emitOutcome' PooToolsSource/PhotoPicker/PTMediaLibViewController.swift; then
  fail "PhotoPicker terminal outcome gate is missing"
fi

printf 'PASS: P1 legacy, PhotoPicker, Security and Debug/Release boundaries\n'
