#!/usr/bin/env bash
# Isolated Swift 6 CoreBluetooth module gate; no unrelated UIKit products.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/Sources/PToolsBluetooth" "$work/Tests/PToolsBluetoothTests"
cp "$root/PooToolsSource/PToolsBluetooth/PTBluetooth.swift" "$work/Sources/PToolsBluetooth/"
cp "$root/Tests/PToolsBluetoothTests/PTBluetoothRequestRegistryTests.swift" "$work/Tests/PToolsBluetoothTests/"
cat > "$work/Package.swift" <<'EOF'
// swift-tools-version: 6.0
import PackageDescription
let package = Package(name: "IsolatedPToolsBluetooth",
    platforms: [.macOS(.v13)],
    targets: [.target(name: "PToolsBluetooth"),
              .testTarget(name: "PToolsBluetoothTests", dependencies: ["PToolsBluetooth"])])
EOF
swift --version
swift test --package-path "$work"
