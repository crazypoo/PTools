#!/usr/bin/env bash

set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$repo_root"

# Keep compiler/module caches inside the checkout. The shared user cache is not
# writable in all CI and Work Mode environments, and a failed dependency fetch
# must not make Foundation-only diagnostics non-reproducible.
source "$repo_root/Scripts/CI/pt6_swiftpm_env.sh"

report_root="${PT6_SWIFT6_REPORT_DIR:-$repo_root/report/pt6/swift6}"
build_root="${PT6_SWIFT6_BUILD_DIR:-$repo_root/.build/pt6-swift6}"
mkdir -p "$report_root" "$build_root"

run_capture() {
  local output="$1"
  shift
  set +e
  "$@" >"$output" 2>&1
  local status=$?
  set -e
  return "$status"
}

{
  printf 'PTools PT6 Swift 6 Foundation audit\n'
  printf 'generated_at_utc=%s\n' "$(date -u '+%Y-%m-%dT%H:%M:%SZ')"
  printf 'repo=%s\n' "$repo_root"
  printf 'head=%s\n' "$(git rev-parse HEAD)"
  printf '\n-- swiftc --\n'
  swiftc --version
  printf '\n-- xcodebuild --\n'
  xcodebuild -version
  printf '\n-- SDKs --\n'
  xcrun --sdk iphoneos --show-sdk-version || true
  xcrun --sdk iphonesimulator --show-sdk-version || true
} >"$report_root/toolchain.txt"

compile_module() {
  local module="$1"
  local source_dir="$2"
  local module_build_dir="$build_root/$module"
  local log="$report_root/${module}.swiftc.log"
  local -a sources=()

  while IFS= read -r file; do
    sources+=("$file")
  done < <(find "$source_dir" -type f -name '*.swift' -print | sort)

  if [[ "${#sources[@]}" -eq 0 ]]; then
    printf 'FAIL %s: no Swift sources under %s\n' "$module" "$source_dir" >&2
    return 1
  fi

  mkdir -p "$module_build_dir"
  printf '%s\n' "${sources[@]}" >"$module_build_dir/sources.txt"

  if ! run_capture "$log" swiftc \
      -swift-version 6 \
      -parse-as-library \
      -Xfrontend -strict-concurrency=complete \
      -emit-module \
      -module-name "$module" \
      "${sources[@]}" \
      -emit-module-path "$module_build_dir/$module.swiftmodule"; then
    printf 'FAIL %s: see %s\n' "$module" "$log" >&2
    return 1
  fi

  printf 'PASS %s (%d source files)\n' "$module" "${#sources[@]}"
}

modules=(
  'PToolsLogging|PooToolsSource/PToolsLogging'
  'PToolsCore|PooToolsSource/PToolsCore'
  'PToolsVariantCore|PooToolsSource/PToolsVariantCore'
  'PToolsAcknowledgementsCore|PooToolsSource/PToolsAcknowledgementsCore'
  'PToolsModelCore|PooToolsSource/PToolsModelCore'
  'PToolsDate|PooToolsSource/PToolsDate'
)

for entry in "${modules[@]}"; do
  module="${entry%%|*}"
  source_dir="${entry#*|}"
  compile_module "$module" "$source_dir"
done | tee "$report_root/foundation-summary.txt"

PTOOLS_REPORT_DIR="$report_root" ruby "$repo_root/Scripts/report_concurrency.rb"
PTOOLS_REPORT_DIR="$report_root" ruby "$repo_root/Scripts/report_sendable_exceptions.rb"

python3 "$repo_root/Scripts/CI/validate_swift6_contract.py" \
  --report-dir "$report_root" \
  --source-root "$repo_root/PooToolsSource" \
  --allowlist "$repo_root/Scripts/unchecked_sendable_allowlist.txt"

printf 'PASS: Swift 6 Foundation audit\n'
