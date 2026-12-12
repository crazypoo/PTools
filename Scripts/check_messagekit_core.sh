#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
swiftc -swift-version 6 -strict-concurrency=complete \
  PooToolsSource/MessageKit/PTChatResourceBroker.swift \
  PooToolsSource/MessageKit/PTChatVisibilityTracker.swift \
  Scripts/MessageKitCoreChecks.swift -o "$tmp/messagekit-core-checks"
"$tmp/messagekit-core-checks"
