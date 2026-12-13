#!/usr/bin/env bash

set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$repo_root"

failures=0

require_file() {
  if [[ ! -f "$1" ]]; then
    echo "FAIL: missing $1" >&2
    failures=$((failures + 1))
  else
    echo "PASS: $1"
  fi
}

for file in \
  Docs/Backflow202612/ContractManifest.md \
  Docs/Backflow202612/PublicAPIManifest.md \
  Docs/Backflow202612/CompatibilityMatrix.md \
  Docs/Backflow202612/Progress.md \
  Docs/Backflow202612/ReleaseCandidate.md \
  Docs/Backflow202612/V2_1_ContractManifest.md \
  Docs/Backflow202612/V2_1_PublicAPIManifest.md \
  Docs/Backflow202612/V2_1_Progress.md \
  Docs/Backflow202612/V2_1_ReleaseCandidate.md \
  PooToolsSource/PToolsCore/PTSessionScope.swift \
  PooToolsSource/PToolsCore/PTTimeScheduler.swift \
  PooToolsSource/PToolsCore/PTAsyncUtilities.swift \
  PooToolsSource/PToolsCore/PTSingleFlight.swift \
  PooToolsSource/PToolsCore/PTEventDeduplicator.swift \
  PooToolsSource/PToolsCore/PTMotionPolicy.swift \
  PooToolsSource/PToolsCore/PTStateRestoration.swift \
  PooToolsSource/PToolsCore/PTResourceBudget.swift \
  PooToolsSource/PToolsCore/PTBindingCoordinator.swift \
  PooToolsSource/KeyChain/PTKeychainService.swift; do
  require_file "$file"
done

if command -v rg >/dev/null 2>&1; then
  search_tool="rg"
else
  search_tool="grep"
fi

# English: New Core files must not introduce unsafe concurrency escape hatches.
# Español: Los nuevos archivos Core no deben introducir atajos de concurrencia inseguros.
# 中文：新增 Core 文件不得引入不安全的并发逃生口。
if [[ "$search_tool" == "rg" ]]; then
  if rg -n '(@unchecked[[:space:]]+Sendable|nonisolated\(unsafe\)|\bas!\b|\btry!\b)' PooToolsSource/PToolsCore; then
    echo "FAIL: unsafe Core pattern found" >&2
    failures=$((failures + 1))
  else
    echo "PASS: Core unsafe pattern gate"
  fi
else
  if grep -REn '(@unchecked[[:space:]]+Sendable|nonisolated\(unsafe\)|\bas!\b|\btry!\b)' PooToolsSource/PToolsCore; then
    echo "FAIL: unsafe Core pattern found" >&2
    failures=$((failures + 1))
  else
    echo "PASS: Core unsafe pattern gate"
  fi
fi

swift package dump-package >/dev/null
bash Scripts/validate_core_source_contract.sh
git diff --check

if [[ "${RUN_CORE_BUILD:-0}" == "1" ]]; then
  swift build --target PToolsCore
fi

if (( failures > 0 )); then
  echo "Backflow validation failed: $failures failure(s)" >&2
  exit 1
fi

echo "Backflow validation passed (documentation, source contract, manifest, and diff checks)."
