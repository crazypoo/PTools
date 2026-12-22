#!/usr/bin/env bash
# English: Enforce the Xcode and iOS Simulator SDK contract used by PT6 consumer jobs.
# Español: Exige el contrato de Xcode y SDK de iOS Simulator usado por los jobs consumer de PT6.
# 中文：强制 PT6 consumer job 使用约定的 Xcode 与 iOS Simulator SDK。

set -euo pipefail

expected_xcode="${PT6_EXPECTED_XCODE_VERSION:-}"
expected_sdk="${PT6_EXPECTED_IOS_SIMULATOR_SDK:-}"

[[ -n "$expected_xcode" ]] || { echo "FAIL: PT6_EXPECTED_XCODE_VERSION is not set" >&2; exit 1; }
[[ -n "$expected_sdk" ]] || { echo "FAIL: PT6_EXPECTED_IOS_SIMULATOR_SDK is not set" >&2; exit 1; }
[[ -n "${DEVELOPER_DIR:-}" ]] || { echo "FAIL: DEVELOPER_DIR is not set" >&2; exit 1; }

actual_xcode="$(xcodebuild -version | head -n 1)"
actual_sdk="$(xcrun --sdk iphonesimulator --show-sdk-version)"

if [[ "$actual_xcode" != "$expected_xcode" ]]; then
  echo "FAIL: Xcode mismatch; expected=$expected_xcode actual=$actual_xcode" >&2
  exit 1
fi
if [[ "$actual_sdk" != "$expected_sdk" ]]; then
  echo "FAIL: iOS Simulator SDK mismatch; expected=$expected_sdk actual=$actual_sdk" >&2
  exit 1
fi

echo "PASS: Xcode=$actual_xcode iOSSimulatorSDK=$actual_sdk DEVELOPER_DIR=$DEVELOPER_DIR"
