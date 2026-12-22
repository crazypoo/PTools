#!/usr/bin/env bash

# PT6-021/050/061/066: keep SwiftPM inventory and build state inside the
# checked-out repository so local and CI runs do not depend on an inaccessible
# user cache or a runner's implicit scratch directory.

set -u

PT6_REPO_ROOT="${PT6_REPO_ROOT:-$(git rev-parse --show-toplevel 2>/dev/null || pwd)}"
PT6_SWIFTPM_ROOT="${PT6_SWIFTPM_ROOT:-$PT6_REPO_ROOT/.build/pt6-swiftpm}"
PT6_SWIFTPM_CACHE="${PT6_SWIFTPM_CACHE:-$PT6_SWIFTPM_ROOT/cache}"
PT6_SWIFTPM_CONFIG="${PT6_SWIFTPM_CONFIG:-$PT6_SWIFTPM_ROOT/config}"
PT6_SWIFTPM_SECURITY="${PT6_SWIFTPM_SECURITY:-$PT6_SWIFTPM_ROOT/security}"
PT6_SWIFTPM_SCRATCH="${PT6_SWIFTPM_SCRATCH:-$PT6_SWIFTPM_ROOT/scratch}"
PT6_CLANG_MODULE_CACHE="${PT6_CLANG_MODULE_CACHE:-$PT6_SWIFTPM_ROOT/clang-module-cache}"
PT6_SWIFT_MODULE_CACHE="${PT6_SWIFT_MODULE_CACHE:-$PT6_SWIFTPM_ROOT/swift-module-cache}"

mkdir -p \
  "$PT6_SWIFTPM_CACHE" \
  "$PT6_SWIFTPM_CONFIG" \
  "$PT6_SWIFTPM_SECURITY" \
  "$PT6_SWIFTPM_SCRATCH" \
  "$PT6_CLANG_MODULE_CACHE" \
  "$PT6_SWIFT_MODULE_CACHE"

export PT6_REPO_ROOT PT6_SWIFTPM_ROOT PT6_SWIFTPM_CACHE PT6_SWIFTPM_CONFIG
export PT6_SWIFTPM_SECURITY PT6_SWIFTPM_SCRATCH
export PT6_CLANG_MODULE_CACHE PT6_SWIFT_MODULE_CACHE
export CLANG_MODULE_CACHE_PATH="$PT6_CLANG_MODULE_CACHE"
export SWIFT_MODULECACHE_PATH="$PT6_SWIFT_MODULE_CACHE"

pt6_swift_package() {
  local package_options=(
    --cache-path "$PT6_SWIFTPM_CACHE"
    --config-path "$PT6_SWIFTPM_CONFIG"
    --security-path "$PT6_SWIFTPM_SECURITY"
    --scratch-path "$PT6_SWIFTPM_SCRATCH"
  )
  if [[ "${PT6_SWIFTPM_DISABLE_SANDBOX:-1}" == "1" ]]; then
    package_options+=(--disable-sandbox)
  fi
  swift package "${package_options[@]}" "$@"
}
