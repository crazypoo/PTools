#!/usr/bin/env bash
# English: Enforce the Xcode and iOS Simulator SDK contract used by PT6 consumer jobs.
# Español: Exige el contrato de Xcode y SDK de iOS Simulator usado por los jobs consumer de PT6.
# 中文：强制 PT6 consumer job 使用约定的 Xcode 与 iOS Simulator SDK。

set -euo pipefail

expected_xcode="${PT6_EXPECTED_XCODE_VERSION:-}"
expected_sdk="${PT6_EXPECTED_IOS_SIMULATOR_SDK:-}"

[[ -n "$expected_xcode" ]] || { echo "FAIL: PT6_EXPECTED_XCODE_VERSION is not set" >&2; exit 1; }
[[ -n "$expected_sdk" ]] || { echo "FAIL: PT6_EXPECTED_IOS_SIMULATOR_SDK is not set" >&2; exit 1; }

candidate_dirs=()
if [[ -n "${DEVELOPER_DIR:-}" ]]; then
  candidate_dirs+=("$DEVELOPER_DIR")
fi
if [[ -n "${PT6_XCODE_CANDIDATES:-}" ]]; then
  IFS=':' read -r -a configured_candidates <<< "$PT6_XCODE_CANDIDATES"
  candidate_dirs+=("${configured_candidates[@]}")
else
  while IFS= read -r candidate; do
    [[ -n "$candidate" ]] && candidate_dirs+=("$candidate")
  done < <(find /Applications -maxdepth 4 -type d -path '*/Contents/Developer' -print 2>/dev/null | sort -r)
fi

selected_dir=""
actual_xcode=""
for candidate in "${candidate_dirs[@]-}"; do
  [[ -d "$candidate" ]] || continue
  probe="$(DEVELOPER_DIR="$candidate" xcodebuild -version 2>/dev/null | head -n 1 || true)"
  if [[ "$probe" == "$expected_xcode" ]]; then
    selected_dir="$candidate"
    actual_xcode="$probe"
    break
  fi
done

if [[ -z "$selected_dir" ]]; then
  echo "BLOCKED_ENV: no installed Xcode matches expected=$expected_xcode; candidates=${candidate_dirs[*]:-none}" >&2
  exit 78
fi

export DEVELOPER_DIR="$selected_dir"
if [[ -n "${GITHUB_ENV:-}" ]]; then
  printf 'DEVELOPER_DIR=%s\n' "$selected_dir" >> "$GITHUB_ENV"
fi
actual_sdk="$(xcrun --sdk iphonesimulator --show-sdk-version 2>/dev/null || true)"

if [[ "$actual_xcode" != "$expected_xcode" ]]; then
  echo "BLOCKED_ENV: Xcode mismatch; expected=$expected_xcode actual=$actual_xcode" >&2
  exit 1
fi
if [[ "$actual_sdk" != "$expected_sdk" ]]; then
  echo "BLOCKED_ENV: iOS Simulator SDK mismatch; expected=$expected_sdk actual=$actual_sdk" >&2
  exit 1
fi

echo "PASS: Xcode=$actual_xcode iOSSimulatorSDK=$actual_sdk DEVELOPER_DIR=$DEVELOPER_DIR"
