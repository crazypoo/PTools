#!/usr/bin/env bash

set -euo pipefail

# English: Run one diagnosable quality gate and persist a small machine-readable result.
# Español: Ejecuta una puerta de calidad diagnosticable y guarda un resultado pequeño legible por máquinas.
# 中文：执行一个可诊断的质量门禁，并保存简洁的机器可读结果。

repo_root="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$repo_root"

gate="all"
if [[ "$#" -gt 0 ]]; then
  gate="$1"
fi
report_dir="$(printenv QUALITY_REPORT_DIR || true)"
if [[ -z "$report_dir" ]]; then
  report_root="$(printenv RUNNER_TEMP || true)"
  if [[ -z "$report_root" ]]; then
    report_root="$(printenv TMPDIR || true)"
  fi
  if [[ -z "$report_root" ]]; then
    report_root="/tmp"
  fi
  report_dir="$report_root/ptools-quality-report"
fi
mkdir -p "$report_dir"
export QUALITY_REPORT_DIR="$report_dir"

append_step_summary() {
  local summary_path
  summary_path="$(printenv GITHUB_STEP_SUMMARY || true)"
  [[ -n "$summary_path" ]] || return 0
  cat "$1" >> "$summary_path"
}

write_gate_result() {
  local gate_id="$1"
  local status="$2"
  local code="$3"
  local duration="$4"
  local log_path="$5"
  local repository_version
  repository_version="$(tr -d '[:space:]' < VERSION)"
  local commit
  commit="$(git rev-parse HEAD 2>/dev/null || true)"
  ruby -rjson - "$report_dir/$gate_id.json" "$gate_id" "$status" "$code" "$duration" "$log_path" "$repository_version" "$commit" <<'RUBY'
path, gate_id, status, code, duration, log_path, repository_version, commit = ARGV
File.write(
  path,
  JSON.pretty_generate(
    "schemaVersion" => 1,
    "gate" => gate_id,
    "repositoryVersion" => repository_version,
    "commit" => commit,
    "status" => status,
    "failureCode" => (status == "pass" ? nil : code),
    "durationSeconds" => duration.to_f,
    "log" => log_path
  ) + "\n"
)
RUBY
}

run_gate() {
  local gate_id="$1"
  shift
  local log_path="$report_dir/$gate_id.log"
  local start_time end_time duration status exit_code failure_code summary_path display_code
  start_time="$(date +%s)"
  printf '[QUALITY][%s] START\n' "$gate_id"

  set +e
  "$@" >"$log_path" 2>&1
  exit_code=$?
  set -e
  cat "$log_path"

  end_time="$(date +%s)"
  duration=$((end_time - start_time))
  if command -v rg >/dev/null 2>&1; then
    failure_code="$(rg -o 'FAIL \[[A-Z0-9_]+\]' "$log_path" | head -1 | sed -E 's/.*\[([^]]+)\].*/\1/' || true)"
  else
    failure_code="$(grep -Eo 'FAIL \[[A-Z0-9_]+\]' "$log_path" | head -1 | sed -E 's/.*\[([^]]+)\].*/\1/' || true)"
  fi
  if [[ -z "$failure_code" ]] && rg -q 'BLOCKED_ENV' "$log_path" 2>/dev/null; then
    failure_code="BLOCKED_ENV"
  fi
  if [[ -z "$failure_code" ]] && rg -q 'NOT_RUN' "$log_path" 2>/dev/null; then
    failure_code="NOT_RUN"
  fi
  if [[ -z "$failure_code" ]]; then
    failure_code="$gate_id"_FAILURE
  fi
  # Keep environment limitations distinguishable from product failures.  The
  # summary treats blocked_env/not_run as non-passing states; neither is a
  # green skip.
  if [[ "$exit_code" -eq 0 ]]; then
    status="pass"
    printf '[QUALITY][%s] PASS\n' "$gate_id"
  elif rg -q 'BLOCKED_ENV' "$log_path" 2>/dev/null; then
    status="blocked_env"
    printf '[QUALITY][%s][BLOCKED_ENV] NOT RUN IN THIS ENVIRONMENT\n' "$gate_id" >&2
  elif rg -q 'NOT_RUN' "$log_path" 2>/dev/null; then
    status="not_run"
    printf '[QUALITY][%s][NOT_RUN] NOT RUN\n' "$gate_id" >&2
  else
    status="fail"
    printf '[QUALITY][%s][%s] FAIL\n' "$gate_id" "$failure_code" >&2
  fi
  write_gate_result "$gate_id" "$status" "$failure_code" "$duration" "$log_path"
  if [[ "$status" == "pass" ]]; then
    display_code="—"
  else
    display_code="$failure_code"
  fi
  summary_path="$report_dir/$gate_id.md"
  local status_label
  status_label="$(printf '%s' "$status" | tr '[:lower:]' '[:upper:]')"
  {
    printf '## Quality / %s\n\n' "$gate_id"
    printf -- '- Status: **%s**\n' "$status_label"
    printf -- '- Failure code: `%s`\n' "$display_code"
    printf -- '- Log: `%s`\n' "$log_path"
  } > "$summary_path"
  append_step_summary "$summary_path"
  return "$exit_code"
}

run_named_gate() {
  case "$1" in
    version)
      run_gate VERSION bash Scripts/validate_document_versions.sh
      ;;
    docs)
      run_gate DOCS bash -c 'bash Scripts/validate_docs.sh && python3 Scripts/Docs/audit_docs.py --check'
      ;;
    example)
      run_gate EXAMPLE python3 Scripts/Example/validate_demo_coverage.py --check
      ;;
    font)
      run_gate FONT bash -c 'python3 Scripts/Font/validate-font-catalog.py && bash Scripts/Font/verify-generated-fonts.sh'
      ;;
    architecture)
      run_gate ARCHITECTURE bash -c 'bash Scripts/validate_build_entries.sh && bash Scripts/validate_quality_scans.sh && git diff --check'
      ;;
    tests)
      run_gate TESTS bash -c '
        set -euo pipefail
        # host-test is Foundation-only. UIKit targets are simulator-only and
        # must never be attempted through a host swift test invocation.
        printf "host-test=Foundation-only; UIKit targets=ios-simulator-only; runtime=PENDING_JAX\\n"
        if ! command -v xcrun >/dev/null 2>&1; then
          echo "BLOCKED_ENV [QUALITY_TESTS] iOS Simulator SDK is unavailable"
          exit 2
        fi
        # English: XCTest targets are not standalone --test-product artifacts; use the supported SwiftPM test filter.
        # Español: Los targets XCTest no son productos --test-product; selecciónalos con --filter.
        # 中文：XCTest target 并非可直接 --test-product 选择的产品，使用 SwiftPM 支持的 --filter。
        foundation_test_products=(
          PToolsPlatformTests
          PToolsAdvancedTests
          PToolsModelTests
          PToolsNetworkTests
          PToolsFontTests
          PToolsDebugCoreTests
          PToolsDebugConsoleCoreTests
          PToolsDebugInventoryCoreTests
          PToolsDebugStorageCoreTests
          PToolsDebugInspectorCoreTests
          PToolsDebugNetworkCoreTests
          PToolsStudioProtocolCoreTests
        )
        for test_product in "${foundation_test_products[@]}"; do
          swift test \
            --filter "^${test_product}\." \
            --enable-xctest \
            --disable-swift-testing \
            --no-parallel
        done
        for test_target in PToolsP2Tests PToolsMediaTests PToolsNetworkRuntimeTests PToolsFontRuntimeTests PToolsDebugTests PToolsDebugStudioBridgeTests PToolsUIFoundationTests; do
          swift build \
            --triple arm64-apple-ios17.0-simulator \
            --target "$test_target"
        done
        bash Scripts/CI/test_tabbar_dynamic.sh
      '
      ;;
    concurrency)
      run_gate CONCURRENCY env PTOOLS_STRICT_CONCURRENCY=1 bash Scripts/validate_swiftpm_source_warnings.sh
      ;;
    governance)
      run_gate GOVERNANCE bash -c '
        set -euo pipefail
        bash Scripts/Governance/generate_all_current_reports.sh --check
        bash Scripts/Governance/validate_current_reports.sh
        python3 Scripts/Governance/validate_concurrency_registry.py
        python3 Scripts/Governance/validate_dependency_freeze.py
        python3 Scripts/Governance/validate_module_freeze.py
        python3 Scripts/Governance/validate_public_api_freeze.py
        python3 Scripts/Governance/validate_deprecated_d03_types_products.py
        python3 Scripts/CI/validate_pt601_v1_phase_f_contract.py
        python3 Scripts/CI/validate_pt6_v6_contract.py
        python3 Scripts/CI/validate_pt6_demo_direct_dependencies.py
        python3 Scripts/CI/generate_pt6_api_diff_evidence.py
        python3 Scripts/Governance/validate_ui_singleton_ownership.py
        python3 Scripts/Governance/validate_cache_governance.py
        python3 Scripts/Governance/validate_lifecycle_resources.py
        python3 Scripts/Governance/validate_haptic_backend.py
        bash Scripts/validate_debugnetwork.sh
        # Runtime XCTest/device execution belongs to the external validation owner for PT6-V6.
        # Keep the governance gate deterministic by checking the PTModel/Network static contract here.
        PT6_SKIP_RUNTIME_VALIDATION=1 bash Scripts/validate_ptmodel_network.sh
      '
      ;;
    pt601)
      run_gate PT601_V3 bash -c '
        set -euo pipefail
        for phase in a b c d e f; do
          python3 "Scripts/CI/validate_pt601_v2_phase_${phase}.py"
        done
        python3 Scripts/CI/validate_pt601_v3_phase_b.py
        git diff --check
      '
      ;;
    spm)
      run_gate SPM bash -c '
        set -euo pipefail
        python3 Scripts/CI/generate_pt6_close_audit.py
        bash Scripts/validate_spm_module_contract.sh --check
        bash Scripts/validate_spm_distribution_contract.sh
        python3 Scripts/CI/validate_pt601_v1_phase_f_contract.py
        python3 Scripts/CI/validate_pt6_v6_contract.py
        python3 Scripts/CI/generate_pt6_api_diff_evidence.py
        git diff --check
      '
      ;;
    xcode)
      run_gate XCODE bash -c '
        set -euo pipefail
        derived_data="$QUALITY_REPORT_DIR/DerivedData"
        for configuration in Debug Release; do
          xcodebuild \
            -workspace PooTools.xcworkspace \
            -scheme PooTools-Example \
            -configuration "$configuration" \
            -sdk iphonesimulator \
            -destination "generic/platform=iOS Simulator" \
            -derivedDataPath "$derived_data" \
            -resultBundlePath "$QUALITY_REPORT_DIR/PooTools-Example-$configuration.xcresult" \
            CODE_SIGNING_ALLOWED=NO \
            ARCHS=arm64 \
            ONLY_ACTIVE_ARCH=YES \
            COMPILER_INDEX_STORE_ENABLE=NO \
            build
        done
        bash Scripts/CI/check_p2_modern_modules.sh
      '
      ;;
    release)
      run_gate RELEASE bash Scripts/validate_release.sh --metadata-only
      ;;
    *)
      printf 'Unknown quality gate: %s\n' "$1" >&2
      return 64
      ;;
  esac
}

write_summary() {
  ruby -rjson - "$report_dir" "$repo_root/VERSION" <<'RUBY'
require "fileutils"

# English: Summarize independent jobs without re-running their checks.
# Español: Resume trabajos independientes sin repetir sus comprobaciones.
# 中文：汇总独立任务结果，不重复执行检查。

report_dir, version_path = ARGV
  required = %w[VERSION DOCS EXAMPLE FONT ARCHITECTURE TESTS CONCURRENCY GOVERNANCE PT601_V3 SPM XCODE RELEASE]
results = Dir.glob(File.join(report_dir, "**", "*.json")).map do |path|
  next if File.basename(path) == "quality-report.json"
  JSON.parse(File.read(path))
rescue JSON::ParserError
  nil
end.compact
by_gate = results.to_h { |result| [result.fetch("gate"), result] }
rows = required.map do |gate|
  result = by_gate[gate]
  [gate, result ? result.fetch("status") : "not_run", result && result["failureCode"]]
end
overall = rows.all? { |(_, status, _)| status == "pass" }
version = File.read(version_path).strip

json = {
  "schemaVersion" => 1,
  "repositoryVersion" => version,
  "gates" => rows.to_h { |gate, status, code| [gate.downcase, { "status" => status, "failureCode" => code }] },
  "finalStatus" => (overall ? "pass" : "fail")
}
File.write(File.join(report_dir, "quality-report.json"), JSON.pretty_generate(json) + "\n")

markdown = [
  "## PTools Quality Summary",
  "",
  "- Version: #{version}",
  "- Final Quality: **#{overall ? "PASS" : "FAIL"}**",
  "",
  "| Gate | Status | Failure code |",
  "| --- | --- | --- |",
  *rows.map { |gate, status, code| "| #{gate} | #{status.upcase} | #{code || "—"} |" },
  ""
]
File.write(File.join(report_dir, "quality-report.md"), markdown.join("\n"))
exit(overall ? 0 : 1)
RUBY
}

case "$gate" in
  all)
    export QUALITY_REPORT_DIR="$report_dir"
    overall_status=0
    for gate_name in version docs example font architecture tests concurrency governance pt601 spm xcode release; do
      if ! "$0" "$gate_name"; then
        overall_status=1
      fi
    done
    if ! "$0" summary; then
      overall_status=1
    fi
    exit "$overall_status"
    ;;
  summary)
    if write_summary; then
      cat "$report_dir/quality-report.md"
      append_step_summary "$report_dir/quality-report.md"
      exit 0
    else
      cat "$report_dir/quality-report.md" >&2
      append_step_summary "$report_dir/quality-report.md"
      exit 1
    fi
    ;;
  version|docs|example|font|architecture|tests|concurrency|governance|pt601|spm|xcode|release)
    run_named_gate "$gate"
    ;;
  *)
    printf 'Usage: Scripts/CI/quality_gate.sh [version|docs|example|font|architecture|tests|concurrency|governance|pt601|spm|xcode|release|all|summary]\n' >&2
    exit 64
    ;;
esac
