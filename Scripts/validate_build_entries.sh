#!/usr/bin/env bash

set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

# Keep the manifest compiler cache and SwiftPM scratch space inside the
# checkout. This gate is also used from restricted local environments where
# the user-level SwiftPM cache is readable but not writable.
source "$repo_root/Scripts/CI/pt6_swiftpm_env.sh"

# English: Use ripgrep when available and fall back to POSIX grep on minimal runners.
# Español: Usa ripgrep cuando está disponible y recurre a grep POSIX en runners mínimos.
# 中文：优先使用 ripgrep，在精简 Runner 上回退到 POSIX grep。
if command -v rg >/dev/null 2>&1; then
  search_fixed() { rg -q --fixed-strings "$1" "$2"; }
else
  search_fixed() { grep -Fq -- "$1" "$2"; }
fi

version="$(tr -d '[:space:]' < "$repo_root/VERSION")"
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || {
  printf 'FAIL: VERSION is not semantic\n' >&2
  exit 1
}

require_pattern() {
  local file="$1"
  local pattern="$2"
  local description="$3"

  if ! search_fixed "$pattern" "$repo_root/$file"; then
    printf 'FAIL: %s (%s)\n' "$description" "$file" >&2
    exit 1
  fi

  printf 'PASS: %s\n' "$description"
}

require_pattern "Package.swift" "// swift-tools-version: 6.0" "SPM tools version is Swift 6.0"
require_pattern "Package.swift" ".iOS(.v17)" "SPM deployment target is iOS 17"
require_pattern "Package.swift" "swiftLanguageModes: [.v6]" "SPM language mode is Swift 6"
require_pattern "PooTools.podspec" "version_path = File.join(__dir__, 'VERSION')" "CocoaPods reads the single VERSION source"
require_pattern "Package.swift" "POOTOOLS_BIOID" "SPM has canonical BioID compile flag"
require_pattern "Package.swift" "POOTOOLS_BILOGYID" "SPM keeps legacy BilogyID compile alias"
require_pattern "PooTools.podspec" "POOTOOLS_ZIPARCHIVE" "CocoaPods has canonical ZipArchive compile flag"
require_pattern "PooTools.podspec" "POOTOOLS_ZIPARCHINE" "CocoaPods keeps legacy ZipArchine compile alias"

require_pattern "PooTools.podspec" "s.platform = :ios, '17.0'" "CocoaPods platform is iOS 17"
require_pattern "PooTools.podspec" "s.swift_versions = ['6.0']" "CocoaPods Swift version is 6.0"
require_pattern "PooTools.podspec" "'IPHONEOS_DEPLOYMENT_TARGET' => '17.0'" "CocoaPods target deployment target is explicit"
require_pattern "PooTools.podspec" "'SWIFT_VERSION' => '6.0'" "CocoaPods target Swift version is explicit"
require_pattern "PooTools.podspec" "s.subspec 'ImagePicker'" "CocoaPods ImagePicker subspec is declared"
require_pattern "PooTools.podspec" "subspec.dependency 'PooTools/ImagePicker'" "CocoaPods PhotoPicker reuses ImagePicker"
require_pattern "PooTools.podspec" "s.subspec 'Search'" "CocoaPods Search subspec is declared"

require_pattern "PooTools.xcodeproj/project.pbxproj" "IPHONEOS_DEPLOYMENT_TARGET = 17.0;" "Xcode deployment target is iOS 17"
require_pattern "PooTools.xcodeproj/project.pbxproj" "SWIFT_VERSION = 6.0;" "Xcode Swift version is 6.0"

require_pattern "Package.swift" ".library(name: \"PooToolsImagePicker\", targets: [\"PooToolsImagePicker\"])" "SwiftPM ImagePicker product is declared"
require_pattern "Package.swift" ".target(name: \"PooToolsImagePicker\"" "SwiftPM ImagePicker target is declared"
require_pattern "Package.swift" "\"PooToolsImagePicker\", \"PTCameraPermission\"" "SwiftPM PhotoPicker depends on ImagePicker and camera permission"
require_pattern "Package.swift" ".library(name: \"PooToolsSearch\", targets: [\"PooToolsSearch\"])" "SwiftPM Search product is declared"
require_pattern "Package.swift" ".target(name: \"PooToolsSearch\"" "SwiftPM Search target is declared"
require_pattern "Package.swift" ".library(name: \"PToolsLogging\", targets: [\"PToolsLogging\"])" "SwiftPM logging product is declared"
require_pattern "Package.swift" ".library(name: \"PToolsDevice\", targets: [\"PToolsDevice\"])" "SwiftPM device product is declared"
require_pattern "Package.swift" "name: \"PToolsLogging\"" "SwiftPM logging target is declared"
require_pattern "PooTools.podspec" "s.subspec 'Logging'" "CocoaPods logging subspec is declared"
require_pattern "Package.swift" ".library(name: \"PToolsSymbols\", targets: [\"PToolsSymbols\"])" "SwiftPM symbol product is declared"
require_pattern "Package.swift" "name: \"PToolsSymbols\"" "SwiftPM symbol target is declared"
require_pattern "PooTools.podspec" "s.subspec 'Symbols'" "CocoaPods symbol subspec is declared"
require_pattern "PooTools.podspec" "subspec.dependency 'PooTools/Symbols'" "Core reuses the symbol subspec"
require_pattern "Package.swift" ".library(name: \"PToolsConnectivity\", targets: [\"PToolsConnectivity\"])" "SwiftPM connectivity product is declared"
require_pattern "Package.swift" ".library(name: \"PToolsStorage\", targets: [\"PToolsStorage\"])" "SwiftPM storage product is declared"
require_pattern "Package.swift" ".library(name: \"PToolsRouteCore\", targets: [\"PToolsRouteCore\"])" "SwiftPM RouteCore product is declared"
require_pattern "Package.swift" ".library(name: \"PToolsDeepLink\", targets: [\"PToolsDeepLink\"])" "SwiftPM DeepLink product is declared"
require_pattern "Package.swift" ".library(name: \"PToolsNotifications\", targets: [\"PToolsNotifications\"])" "SwiftPM notifications product is declared"
require_pattern "Package.swift" ".library(name: \"PToolsBackgroundTasks\", targets: [\"PToolsBackgroundTasks\"])" "SwiftPM background tasks product is declared"
require_pattern "PooTools.podspec" "s.subspec 'Connectivity'" "CocoaPods Connectivity subspec is declared"
require_pattern "PooTools.podspec" "s.subspec 'Storage'" "CocoaPods Storage subspec is declared"
require_pattern "PooTools.podspec" "s.subspec 'RouteCore'" "CocoaPods RouteCore subspec is declared"
require_pattern "PooTools.podspec" "s.subspec 'DeepLink'" "CocoaPods DeepLink subspec is declared"
require_pattern "PooTools.podspec" "s.subspec 'Notifications'" "CocoaPods Notifications subspec is declared"
require_pattern "PooTools.podspec" "s.subspec 'BackgroundTasks'" "CocoaPods BackgroundTasks subspec is declared"

bash "$repo_root/Scripts/validate_core_source_contract.sh"
bash "$repo_root/Scripts/validate_core_boundary_5_12.sh"
bash "$repo_root/Scripts/CI/check_p1_advanced_modules.sh"
bash "$repo_root/Scripts/CI/check_p2_modern_modules.sh"
bash "$repo_root/Scripts/validate_permission_source_contract.sh"
bash "$repo_root/Scripts/validate_logging_foundation_5_20.sh"
bash "$repo_root/Scripts/CI/check_devicekit_removed.sh"
ruby "$repo_root/Scripts/CI/check_example_source_ownership.rb"
printf 'PASS: Example source ownership and module identity are valid\n'

# English: Keep this gate dependency-free; workspace resolution belongs to the Xcode build gate.
# Español: Mantén esta puerta sin dependencias; la resolución del workspace pertenece a la puerta de compilación de Xcode.
# 中文：此门禁保持无依赖；workspace 解析交给 Xcode 构建门禁验证。
printf 'PASS: Xcode project statically declares iOS 17 and Swift 6; workspace resolution belongs to the Xcode build gate\n'

pt6_swift_package dump-package >/dev/null
printf 'PASS: Package.swift manifest resolves\n'
