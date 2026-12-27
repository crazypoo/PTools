#!/usr/bin/env bash
# TAB-017/018/028/036/039: execute iOS UIKit XCTest, never skip as success.
set -euo pipefail
cd "$(dirname "$0")/../.."
repo_root="$PWD"
source "$repo_root/Scripts/CI/pt6_swiftpm_env.sh"
report="${QUALITY_REPORT_DIR:-/tmp/ptools-tabbar}"
mkdir -p "$report"
report="$(cd "$report" && pwd)"
command -v xcodebuild >/dev/null || { echo "BLOCKED: Xcode required" >&2; exit 1; }
python3 Scripts/CI/validate_pt601_v7_phase_k.py
git rev-parse HEAD > "$report/tabbar-sha.txt"
xcodebuild -version > "$report/tabbar-xcode.txt"
xcodebuild -showsdks > "$report/tabbar-sdks.txt"
swift --version > "$report/tabbar-swift.txt"
cat > "$report/tabbar-evidence-state.txt" <<'EOF'
static=PASS
consumerMatrix=PENDING_JAX
archive=PENDING_JAX
runtime=PENDING_JAX
device=PENDING_DEVICE
visualComparison=PENDING_DEVICE
EOF
pt6_swift_package dump-package > "$report/tabbar-package.json"
python3 - "$report/tabbar-package.json" <<'PY'
import json, sys
p = json.load(open(sys.argv[1]))
products = {x["name"]: x for x in p["products"]}
targets = {x["name"]: x for x in p["targets"]}
assert "PooToolsTabbar" not in products
assert products["ptools"]["targets"] == ["ptools"]
assert "Base" in targets["ptools"]["sources"]
assert "PToolsUIFoundationTests" in targets
assert any(x["platformName"] == "ios" and x["version"] == "17.0" for x in p["platforms"])
print("PASS: package ownership and iOS 17 baseline")
PY
# The repository also contains an example Xcode project/workspace. Running
# xcodebuild in that directory discovers the example schemes instead of the
# Swift package's XCTest scheme. Use an isolated, exact-commit checkout.
package_root="$(mktemp -d "${TMPDIR:-/tmp}/pttools-tabbar-package.XXXXXX")"
package_worktree="$package_root/ptools"
cleanup_package() {
  cd "$repo_root"
  git worktree remove --force "$package_worktree" || true
  # The directory was created exclusively by mktemp for this run.
  rm -rf -- "$package_root"
}
trap cleanup_package EXIT
if ! git diff --quiet HEAD --; then
  echo "BLOCKED: commit tracked changes before testing the exact source revision" >&2
  exit 1
fi
git worktree add --detach "$package_worktree" "$(git rev-parse HEAD)"
cd "$package_worktree"
# Only move root-level project/workspace entries in this disposable checkout.
# Package manifests, resources and test targets remain unchanged.
for entry in ./*.xcodeproj ./*.xcworkspace; do
  [[ -e "$entry" ]] || continue
  mv "$entry" "$package_root/"
done
xcodebuild -list -json > "$report/tabbar-schemes.json"
cat "$report/tabbar-schemes.json"
xcrun simctl list devices available -j > "$report/tabbar-simulators.json"
scheme="${PTTABBAR_TEST_SCHEME:-}"
if [[ -z "$scheme" ]]; then
  scheme="$(python3 - "$report/tabbar-schemes.json" "$report/tabbar-package.json" <<'PY'
import json, sys
p = json.load(open(sys.argv[1]))
manifest = json.load(open(sys.argv[2]))
schemes = sorted({s for v in p.values() if isinstance(v, dict) for s in v.get("schemes", [])})
package = manifest["name"].casefold()
priorities = [package + "-package", "pootools-package", package, "ptoolsuifoundationtests"]
for candidate in priorities:
    match = next((s for s in schemes if s.casefold() == candidate), None)
    if match:
        print(match)
        break
else:
    sys.exit("BLOCKED: no package test scheme; discovered: " + repr(schemes))
PY
)"
fi
udid="${PTTABBAR_SIMULATOR_UDID:-}"
if [[ -z "$udid" ]]; then
  udid="$(python3 - "$report/tabbar-simulators.json" "${PTTABBAR_SIMULATOR_FAMILY:-iPhone}" <<'PY'
import json, sys
data = json.load(open(sys.argv[1]))["devices"]
family = sys.argv[2]
if family not in ("iPhone", "iPad"):
    sys.exit("BLOCKED: unknown simulator family: " + family)
devices = [(r, d) for r, ds in data.items() if ".iOS-" in r
           for d in ds if d.get("isAvailable") and d.get("name", "").startswith(family)]
if not devices:
    sys.exit("BLOCKED: no available " + family + " simulator")
def key(item):
    r, d = item
    return (d.get("state") == "Booted", tuple(map(int, r.split(".iOS-")[-1].split("-"))), d["name"])
print(max(devices, key=key)[1]["udid"])
PY
)"
fi
printf 'scheme=%s\nsimulator=%s\nfamily=%s\n' "$scheme" "$udid" "${PTTABBAR_SIMULATOR_FAMILY:-iPhone}" > "$report/tabbar-destination.txt"
bundle="$report/TabBar-$(date +%Y%m%d-%H%M%S)-$$.xcresult"
printf 'Using package test scheme %s on %s\n' "$scheme" "$udid"
xcodebuild -scheme "$scheme" -destination "platform=iOS Simulator,id=$udid" \
  -configuration Debug -parallel-testing-enabled NO \
  -only-testing:PToolsUIFoundationTests/PTTabBarAndGradientTests \
  -only-testing:PToolsUIFoundationTests/PTAdaptiveBarLayoutTests \
  -only-testing:PToolsUIFoundationTests/PTTabBarSelectionIntegrationTests \
  -only-testing:PToolsUIFoundationTests/PTTabBarOverflowProjectionTests \
  -only-testing:PToolsUIFoundationTests/PTTabBarDynamicVisualTests \
  -only-testing:PToolsUIFoundationTests/PTTabBarDynamicLifecycleTests \
  -only-testing:PToolsUIFoundationTests/PTTabBarPublicCompatibilityTests \
  -only-testing:PToolsUIFoundationTests/PTTabBarG4StressTests \
  -only-testing:PToolsUIFoundationTests/PTTabBarV7PresentationTests \
  -only-testing:PToolsUIFoundationTests/PTTabBarV7IntegrationTests \
  -resultBundlePath "$bundle" test 2>&1 | tee "$report/tabbar-xcodebuild.log"
printf '%s\n' "$bundle" > "$report/tabbar-result-bundle.txt"
xcrun xcresulttool get test-results summary --path "$bundle" > "$report/tabbar-test-summary.json"
xcrun xcresulttool get test-results tests --path "$bundle" > "$report/tabbar-test-cases.json"
python3 - "$report/tabbar-test-summary.json" "$report/tabbar-test-cases.json" <<'PY'
import json, sys
p = json.load(open(sys.argv[1]))
assert p.get("totalTestCount", 0) > 0, "BLOCKED: no XCTest cases executed"
assert p.get("failedTests", 0) == 0, "FAIL: XCTest failures"
assert p.get("skippedTests", 0) == 0, "BLOCKED: skipped XCTest cases"
tree = json.load(open(sys.argv[2]))
expected = {
    "PTTabBarAndGradientTests", "PTAdaptiveBarLayoutTests",
    "PTTabBarSelectionIntegrationTests", "PTTabBarOverflowProjectionTests",
    "PTTabBarDynamicVisualTests", "PTTabBarDynamicLifecycleTests",
    "PTTabBarPublicCompatibilityTests", "PTTabBarG4StressTests",
}
found = set()
def walk(node):
    if isinstance(node, dict):
        if node.get("nodeType") == "Test Suite":
            name = node.get("name", "")
            if name in expected and node.get("children"):
                found.add(name)
        for value in node.values():
            walk(value)
    elif isinstance(node, list):
        for value in node:
            walk(value)
walk(tree)
assert expected <= found, "BLOCKED: missing XCTest suites: " + repr(sorted(expected - found))
print("PASS: all eight requested suites appear in xcresult")
PY
