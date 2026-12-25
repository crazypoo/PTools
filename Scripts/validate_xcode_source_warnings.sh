#!/usr/bin/env bash

# Compatibility entry point. Strict source diagnostics are now evaluated from
# the SwiftPM consumer graph; the legacy Pods/PooTools target is not a release
# build owner anymore.
set -euo pipefail
repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
exec bash "$repo_root/Scripts/validate_swiftpm_source_warnings.sh" "$@"
