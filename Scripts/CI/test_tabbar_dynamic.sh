#!/usr/bin/env bash
# TAB-017/018/028/036/039: execute iOS UIKit XCTest, never skip as success.
set -euo pipefail
cd "$(dirname "$0")/../.."
report="${QUALITY_REPORT_DIR:-/tmp/ptools-tabbar}"
mkdir -p "$report"
report="$(cd "$report" && pwd)"
command -v xcodebuild >/dev/null || { echo "BLOCKED: Xcode required" >&2; exit 1; }
git rev-parse HEAD > "$report/tabbar-sha.txt"
xcodebuild -version > "$report/tabbar-xcode.txt"
xcodebuild -showsdks > "$report/tabbar-sdks.txt"
swift --version > "$report/tabbar-swift.txt"
swift package dump-package > "$report/tabbar-package.json"
python3 - "$report/tabbar-package.json" <<'PY'
import json, sys
p = json.load(open(sys.argv[1]))
products = {x["name"]: x for x in p["products"]}
targets = {x["name"]: x for x in p["targets"]}
assert products["PooToolsTabbar"]["targets"] == ["ptools"]
assert "Base" in targets["ptools"]["sources"]
assert "PToolsUIFoundationTests" in targets
assert any(x["platformName"] == "ios" and x["version"] == "17.0" for x in p["platforms"])
print("PASS: package ownership and iOS 17 baseline")
PY
xcodebuild -list -json > "$report/tabbar-schemes.json"
xcrun simctl list devices available -j > "$report/tabbar-simulators.json"
scheme="${PTTABBAR_TEST_SCHEME:-}"
if [[ -z "$scheme" ]]; then
  scheme="$(python3 - "$report/tabbar-schemes.json" <<'PY'
import json, sys
p = json.load(open(sys.argv[1]))
schemes = sorted({s for v in p.values() if isinstance(v, dict) for s in v.get("schemes", [])})
for name in schemes:
    if name.lower() in ("ptools-package", "pootools-package"):
        print(name)
        break
else:
    if "ptools" in schemes:
        print("ptools")
    else:
        sys.exit("BLOCKED: set PTTABBAR_TEST_SCHEME to the discovered package test scheme")
PY
)"
fi
udid="${PTTABBAR_SIMULATOR_UDID:-}"
if [[ -z "$udid" ]]; then
  udid="$(python3 - "$report/tabbar-simulators.json" <<'PY'
import json, sys
data = json.load(open(sys.argv[1]))["devices"]
devices = [(r, d) for r, ds in data.items() if ".iOS-" in r
           for d in ds if d.get("isAvailable") and d.get("name", "").startswith("iPhone")]
if not devices:
    sys.exit("BLOCKED: no available iPhone simulator")
def key(item):
    r, d = item
    return (d.get("state") == "Booted", tuple(map(int, r.split(".iOS-")[-1].split("-"))), d["name"])
print(max(devices, key=key)[1]["udid"])
PY
)"
fi
printf 'scheme=%s\nsimulator=%s\n' "$scheme" "$udid" > "$report/tabbar-destination.txt"
bundle="$report/TabBar-$(date +%Y%m%d-%H%M%S)-$$.xcresult"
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
  -resultBundlePath "$bundle" test 2>&1 | tee "$report/tabbar-xcodebuild.log"
printf '%s\n' "$bundle" > "$report/tabbar-result-bundle.txt"
xcrun xcresulttool get test-results summary --path "$bundle" > "$report/tabbar-test-summary.json"
python3 - "$report/tabbar-test-summary.json" <<'PY'
import json, sys
p = json.load(open(sys.argv[1]))
assert p.get("totalTestCount", 0) > 0, "BLOCKED: no XCTest cases executed"
assert p.get("failedTests", 0) == 0, "FAIL: XCTest failures"
assert p.get("skippedTests", 0) == 0, "BLOCKED: skipped XCTest cases"
PY
