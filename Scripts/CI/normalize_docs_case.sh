#!/usr/bin/env bash
# Normalize the tracked documentation root on a case-sensitive checkout.
# This intentionally moves each tracked file through an intermediate path:
# the repository already contains a large canonical docs/ tree, so renaming the
# whole Docs/ directory would either collide or silently fail on macOS.

set -euo pipefail
repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$repo_root"

if ! git ls-files --error-unmatch 'Docs/*' >/dev/null 2>&1; then
  echo "PASS: no tracked Docs/ paths remain"
  exit 0
fi

temporary=".pt6-docs-case-$$"
if [[ -e "$temporary" ]]; then
  echo "FAIL: temporary migration path already exists: $temporary" >&2
  exit 2
fi
mkdir -p "$temporary"
index_update="git"
git_index="$(git rev-parse --git-path index)"
if [[ ! -w "$git_index" ]]; then
  index_update="filesystem"
fi
cleanup() {
  find "$temporary" -depth -type d -empty -delete 2>/dev/null || true
  rmdir "$temporary" 2>/dev/null || true
}
trap cleanup EXIT

move_file() {
  local source="$1"
  local destination="$2"
  if [[ "$index_update" == "git" ]]; then
    if git mv "$source" "$destination"; then
      return 0
    fi
    # Worktree-only environments may expose the repository files but deny
    # writes to .git/index. Keep the filesystem migration useful; the caller
    # can stage the already canonical paths later.
    index_update="filesystem"
  fi
  mv "$source" "$destination"
}

while IFS= read -r -d '' source; do
  relative="${source#Docs/}"
  case "$relative" in
    Migration/*)
      relative="migration/${relative#Migration/}"
      ;;
    Migration)
      relative="migration"
      ;;
  esac
  destination="docs/$relative"
  staged="$temporary/$relative"
  if [[ ! -e "$source" ]]; then
    if [[ -e "$destination" ]]; then
      # A previous filesystem-only invocation may have completed this entry
      # before the process was interrupted. Do not manufacture a second copy.
      continue
    fi
    echo "FAIL: source documentation file is missing: $source" >&2
    exit 4
  fi
  if [[ -e "$destination" ]]; then
    if git ls-files --error-unmatch "$destination" >/dev/null 2>&1; then
      echo "FAIL: canonical documentation destination is already tracked: $destination" >&2
      exit 3
    fi
    if cmp -s "$source" "$destination"; then
      # Some case-insensitive checkouts leave an untracked hard-link at the
      # canonical spelling. It carries no independent content and may be
      # removed before the tracked rename is staged.
      unlink "$destination"
    else
      echo "FAIL: canonical documentation destination has different content: $destination" >&2
      exit 3
    fi
  fi
  if [[ "$index_update" == "filesystem" ]]; then
    mkdir -p "$(dirname "$destination")"
    move_file "$source" "$destination"
    continue
  fi
  mkdir -p "$(dirname "$staged")"
  move_file "$source" "$staged"
done < <(git ls-files -z 'Docs/*' | while IFS= read -r -d '' path; do printf '%s\0' "$path"; done)

while IFS= read -r -d '' staged; do
  relative="${staged#${temporary}/}"
  destination="docs/$relative"
  mkdir -p "$(dirname "$destination")"
  move_file "$staged" "$destination"
done < <(find "$temporary" -type f -print0)

find Docs -depth -type d -empty -delete 2>/dev/null || true
if [[ "$index_update" == "filesystem" ]]; then
  echo "PASS: documentation files moved to canonical docs/ (filesystem only; stage the rename on a writable Git index)"
else
  echo "PASS: tracked documentation root is canonical docs/"
fi
