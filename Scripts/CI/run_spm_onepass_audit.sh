#!/usr/bin/env bash
# English: Run the complete SwiftPM one-pass inventory, ownership, consumer, and gate preparation.
# Español: Ejecuta el inventario, la propiedad, los consumidores y la preparación de la puerta SwiftPM en una pasada.
# 中文：一键执行 SwiftPM 清单、归属、消费者和门禁准备。

set -uo pipefail
repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$repo_root"
source "$repo_root/Scripts/CI/pt6_swiftpm_env.sh"
mode="inventory-only"
configurations="Debug,Release"
product=""
changed_only=0
while [[ $# -gt 0 ]]; do
  case "$1" in
    --inventory-only) mode="inventory-only" ;;
    --build-all) mode="build-all" ;;
    --configurations) configurations="${2:-Debug,Release}"; shift ;;
    --product) product="${2:-}"; shift ;;
    --changed-only) changed_only=1 ;;
    *) echo "unknown option: $1" >&2; exit 2 ;;
  esac
  shift
done

onepass="report/spm/onepass"
mkdir -p "$onepass"
version="$(tr -d '[:space:]' < VERSION)"
source_inputs_digest="$(shasum -a 256 VERSION Package.swift Package.resolved Podfile Podfile.lock 2>/dev/null | shasum -a 256 | awk '{print $1}')"
dirty_state="$(git status --short)"
{
  echo "version=$version"
  echo "sha=$(git rev-parse HEAD 2>/dev/null || printf working-tree)"
  echo "source_inputs_digest=$source_inputs_digest"
  if [[ -n "$dirty_state" ]]; then echo "working_tree=DIRTY"; else echo "working_tree=CLEAN"; fi
  if command -v xcodebuild >/dev/null 2>&1; then
    xcodebuild -version | sed 's/^/xcode=/'
  else
    echo "xcode=unavailable"
  fi
  echo "swift=$(swift --version | head -1)"
  if command -v xcrun >/dev/null 2>&1; then
    echo "ios_simulator_sdk=$(xcrun --sdk iphonesimulator --show-sdk-version 2>/dev/null || printf unknown)"
  else
    echo "ios_simulator_sdk=unavailable"
  fi
  echo "host=$(uname -a)"
} > "$onepass/environment.txt"

set +e
manifest_tmp="$(mktemp "${TMPDIR:-/tmp}/pt6-onepass-manifest.XXXXXX")"
rm -f "$onepass/manifest.json"
pt6_swift_package dump-package > "$manifest_tmp"
manifest_rc=$?
if [[ "$manifest_rc" -eq 0 ]]; then
  mv "$manifest_tmp" "$onepass/manifest.json"
  python3 - "$onepass/manifest.json" "$onepass/manifest.provenance.json" <<'PY'
import json
import subprocess
import sys
from pathlib import Path

manifest, output = map(Path, sys.argv[1:])
sys.path.insert(0, str(Path("Scripts/CI").resolve()))
from pt601_manifest_normalizer import semantic_hash
def run(*args):
    result = subprocess.run(args, capture_output=True, text=True, check=False)
    return result.stdout.strip()
def digest():
    value = hashlib.sha256()
    for relative in ("VERSION", "Package.swift", "Package.resolved", "Podfile", "Podfile.lock"):
        value.update(relative.encode())
        value.update(b"\0")
        path = Path(relative)
        if path.is_file(): value.update(path.read_bytes())
    return value.hexdigest()
payload = {
    "schemaVersion": 1,
    "generator": "swift package dump-package",
    "sourceRevision": run("git", "rev-parse", "HEAD") or "working-tree",
    "sourceInputsDigest": digest(),
    "workingTree": "DIRTY" if run("git", "status", "--short") else "CLEAN",
    "manifestSHA256": semantic_hash(json.loads(manifest.read_text())),
    "productCount": len(json.loads(manifest.read_text()).get("products", [])),
    "targetCount": len(json.loads(manifest.read_text()).get("targets", [])),
}
output.write_text(json.dumps(payload, ensure_ascii=False, indent=2) + "\n")
PY
else
  rm -f "$manifest_tmp"
fi
pt6_swift_package describe --type json > "$onepass/package-description.json"
describe_rc=$?
python3 Scripts/CI/audit_spm_target_graph.py --strict
graph_rc=$?
python3 Scripts/CI/audit_spm_symbol_ownership.py --strict
symbol_rc=$?
python3 Scripts/CI/audit_spm_conditional_compilation.py
conditional_rc=$?
python3 Scripts/CI/audit_spm_resources.py
resources_rc=$?
python3 Scripts/CI/audit_spm_api_surface.py --strict
api_rc=$?
python3 Scripts/CI/generate_spm_consumer_fixtures.py --manifest-json "$onepass/manifest.json"
fixture_rc=$?
ruby Scripts/CI/generate_spm_consumer_host.rb
host_rc=$?
python3 Scripts/CI/generate_spm_onepass_reports.py
reports_rc=$?
set -e

build_rc=0
if [[ "$mode" == "build-all" ]]; then
  args=(--require-build --configurations "$configurations")
  [[ -n "$product" ]] && args+=(--product "$product")
  [[ "$changed_only" == 1 ]] && args+=(--changed-only)
  set +e
  bash Scripts/CI/build_spm_consumer_matrix.sh "${args[@]}"
  build_rc=$?
  set -e
fi
python3 Scripts/CI/merge_spm_diagnostics.py
merge_rc=$?

cat > "$onepass/summary.md" <<EOF
# SwiftPM one-pass audit $version

- source revision: $(git rev-parse HEAD 2>/dev/null || printf working-tree)
- source inputs digest: $source_inputs_digest
- working tree: $(if [[ -n "$dirty_state" ]]; then printf DIRTY; else printf CLEAN; fi)
- live manifest provenance: $onepass/manifest.provenance.json

- manifest: $manifest_rc
- package description: $describe_rc
- target graph: $graph_rc
- symbol ownership: $symbol_rc
- conditional compilation: $conditional_rc
- resources: $resources_rc
- API surface: $api_rc
- fixtures: $fixture_rc
- consumer host: $host_rc
- one-pass reports: $reports_rc
- consumer matrix: $build_rc
- diagnostic merge: $merge_rc

\`not_run\` is not a pass. BaboBuy/YD1688 is an external consumer and is not included in this repository.
EOF

for rc in "$manifest_rc" "$describe_rc" "$graph_rc" "$symbol_rc" "$conditional_rc" "$resources_rc" "$api_rc" "$fixture_rc" "$host_rc" "$reports_rc" "$build_rc" "$merge_rc"; do
  [[ "$rc" -ne 0 ]] && exit 1
done
exit 0
