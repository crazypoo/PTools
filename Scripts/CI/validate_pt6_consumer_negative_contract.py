#!/usr/bin/env python3
"""Validate retired SwiftPM consumer spellings without compiling them."""

from __future__ import annotations

import json
import re
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
CONTRACT = ROOT / "Tests/SPMConsumerFixtures/NegativeContracts.json"


def main() -> int:
    failures: list[str] = []
    contract = json.loads(CONTRACT.read_text(encoding="utf-8"))
    if contract.get("normalBuild") is not False:
        failures.append("negative consumer contracts must be excluded from the normal build")

    package = (ROOT / "Package.swift").read_text(encoding="utf-8")
    for product in contract.get("retiredProducts", []):
        if re.search(rf'\.library\(name:\s*"{re.escape(product)}"', package):
            failures.append(f"retired product remains in Package.swift: {product}")

    index = json.loads(
        (ROOT / "Tests/SPMConsumerFixtures/Generated/ProductIndex.json").read_text(encoding="utf-8")
    )
    names = {item.get("product") for item in index}
    for product in contract.get("retiredProducts", []):
        if product in names:
            failures.append(f"retired product remains in generated ProductIndex: {product}")

    generated = ROOT / "Tests/SPMConsumerFixtures/Generated"
    generated_names = {path.name for path in generated.iterdir() if path.is_dir()}
    schemes = ROOT / "Tests/SPMConsumerHost/SPMConsumerHost.xcodeproj/xcshareddata/xcschemes"
    scheme_names = {path.name.removesuffix(".xcscheme") for path in schemes.iterdir() if path.is_file()}
    for product in contract.get("retiredProducts", []):
        if product in generated_names:
            failures.append(f"retired generated fixture directory remains: {product}")
        if f"SPMConsumer_{product}" in scheme_names:
            failures.append(f"retired consumer scheme remains: {product}")

    for relative in ["Package.swift", "PooTools.xcodeproj/project.pbxproj"]:
        path = ROOT / relative
        text = path.read_text(encoding="utf-8", errors="replace")
        if "PooToolsNetWork" in text:
            failures.append(f"retired Network spelling remains in normal project metadata: {relative}")

    canonical = contract.get("canonicalProducts", {})
    if canonical.get("network") not in names:
        failures.append("canonical PooToolsNetwork is missing from ProductIndex")
    network_fixture = generated / "PooToolsNetwork" / "ImportSmoke.swift"
    if not network_fixture.is_file() or "import PooToolsNetwork" not in network_fixture.read_text(encoding="utf-8"):
        failures.append("canonical PooToolsNetwork import fixture is missing")

    if failures:
        for failure in failures:
            print(f"FAIL: {failure}")
        return 1
    print("PASS: PT6 retired consumer negative contracts and canonical Network product")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
