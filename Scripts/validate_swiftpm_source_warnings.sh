#!/usr/bin/env bash

# English: Strict Swift diagnostics through the SwiftPM consumer graph.
# Español: Diagnósticos Swift estrictos a través del grafo de consumidores SwiftPM.
# 中文：通过 SwiftPM consumer graph 执行严格 Swift 诊断，不再依赖旧 Pods/PooTools target。

set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$repo_root"
source "$repo_root/Scripts/CI/pt6_swiftpm_env.sh"

evidence_dir="${PTOOLS_SWIFTPM_WARNING_EVIDENCE_DIR:-$repo_root/report/spm/onepass/strict-concurrency}"
mkdir -p "$evidence_dir"
setup_log="$evidence_dir/swiftpm-setup.log"
matrix_log="$evidence_dir/consumer-matrix.log"
marker="$(mktemp "${TMPDIR:-/tmp}/ptools-swiftpm-warning-marker.XXXXXX")"
trap 'rm -f "$marker"' EXIT

if ! pt6_swift_package dump-package >"$setup_log" 2>&1; then
    printf 'BLOCKED [SPM_SETUP] SwiftPM manifest/product graph could not be resolved.\n' >&2
    sed -n '1,120p' "$setup_log" >&2
    exit 2
fi

if ! python3 Scripts/CI/audit_spm_target_graph.py --strict >>"$setup_log" 2>&1; then
    printf 'BLOCKED [SPM_SETUP] SwiftPM target graph audit failed before compilation.\n' >&2
    sed -n '1,160p' "$setup_log" >&2
    exit 2
fi

set +e
PTOOLS_STRICT_CONCURRENCY=1 bash Scripts/CI/build_spm_consumer_matrix.sh \
    --require-build \
    --configurations Debug,Release >"$matrix_log" 2>&1
matrix_exit=$?
set -e

diagnostic_files=("$matrix_log")
while IFS= read -r path; do diagnostic_files+=("$path"); done < <(
    find "$repo_root/report/spm/onepass/consumer" -type f -name '*.log' -newer "$marker" -print 2>/dev/null | sort
)

source_diagnostics="$(rg -n --no-heading 'PooToolsSource/[^:]+:[0-9]+:[0-9]+: (fatal )?(error|warning):' "${diagnostic_files[@]}" 2>/dev/null || true)"
if [[ -n "$source_diagnostics" ]]; then
    printf '%s\n' "$source_diagnostics" >&2
    printf 'FAIL [SPM_SOURCE_DIAGNOSTIC] SwiftPM consumer compilation emitted PooToolsSource diagnostics.\n' >&2
    exit 1
fi

if [[ "$matrix_exit" -ne 0 ]]; then
    setup_blockers='unable to resolve module dependency|could not resolve package|package resolution failed|repository is locked|xcode-select|developer directory|no simulator runtime|sandbox|permission denied|failed to clone|unable to access'
    if rg -qi "$setup_blockers" "${diagnostic_files[@]}" 2>/dev/null; then
        printf 'BLOCKED [SPM_SETUP] SwiftPM consumer build did not reach a clean compile. See %s and %s.\n' "$setup_log" "$matrix_log" >&2
        exit 2
    fi
    printf 'FAIL [SPM_COMPILE] SwiftPM consumer build failed without a classified setup blocker. See %s.\n' "$matrix_log" >&2
    exit 1
fi

printf 'PASS [SPM_STRICT_CONCURRENCY] SwiftPM consumer Debug/Release matrix completed without PooToolsSource diagnostics.\n'
printf 'INFO: setup=%s matrix=%s\n' "$setup_log" "$matrix_log"
