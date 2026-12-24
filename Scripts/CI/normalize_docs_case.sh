#!/usr/bin/env bash
# Normalize the tracked documentation root on a case-sensitive checkout.
# This intentionally uses an intermediate path because macOS may treat Docs/
# and docs/ as the same directory and otherwise skip a case-only rename.

set -euo pipefail
repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$repo_root"

if ! git ls-files --error-unmatch 'Docs/*' >/dev/null 2>&1; then
  echo "PASS: no tracked Docs/ paths remain"
  exit 0
fi

temporary="${TMPDIR:-/tmp}/ptools-docs-case-$$"
if [[ -e "$temporary" ]]; then
  echo "FAIL: temporary migration path already exists: $temporary" >&2
  exit 2
fi
trap 'rm -rf "$temporary"' EXIT
git mv Docs "$temporary"
git mv "$temporary" docs
echo "PASS: tracked documentation root is canonical docs/"
