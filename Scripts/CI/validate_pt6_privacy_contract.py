#!/usr/bin/env python3
"""Validate PT6 privacy, host-boundary and security evidence contracts.

The check is intentionally static. Apple archive review and the host's final
privacy report still require the consuming app's real target and entitlements.
"""

from __future__ import annotations

import json
import plistlib
import re
import subprocess
import sys
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]


def text(path: Path) -> str:
    return path.read_text(encoding="utf-8", errors="replace")


def manifest(path: Path) -> dict[str, set[str]]:
    payload = plistlib.loads(path.read_bytes())
    result: dict[str, set[str]] = {}
    for item in payload.get("NSPrivacyAccessedAPITypes", []):
        category = item.get("NSPrivacyAccessedAPIType")
        reasons = item.get("NSPrivacyAccessedAPITypeReasons", [])
        if isinstance(category, str):
            result[category] = set(reason for reason in reasons if isinstance(reason, str))
    return result


def swift_sources() -> list[Path]:
    return [
        path for path in (ROOT / "PooToolsSource").rglob("*.swift")
        if "/Tests/" not in path.as_posix()
    ]


def matching_paths(pattern: str, paths: list[Path]) -> list[str]:
    expression = re.compile(pattern)
    return [path.relative_to(ROOT).as_posix() for path in paths if expression.search(text(path))]


def tracked_text_files() -> list[Path]:
    result = subprocess.run(
        ["git", "-C", str(ROOT), "ls-files", "-z"],
        check=True,
        capture_output=True,
    )
    suffixes = {".swift", ".m", ".mm", ".h", ".sh", ".py", ".rb", ".md", ".json", ".yml", ".yaml", ".plist", ".xcprivacy", ".entitlements"}
    files = []
    for raw in result.stdout.split(b"\0"):
        if not raw:
            continue
        path = ROOT / raw.decode()
        if path.suffix.lower() in suffixes and path.is_file():
            files.append(path)
    return files


def secret_hits() -> list[str]:
    patterns = {
        "AWS access key": re.compile(r"AKIA[0-9A-Z]{16}"),
        "private key": re.compile(r"-----BEGIN (?:RSA|EC|OPENSSH|DSA) PRIVATE KEY-----"),
        "GitHub token": re.compile(r"\bgh[pousr]_[A-Za-z0-9]{20,}\b"),
        "Slack token": re.compile(r"\bxox[baprs]-[A-Za-z0-9-]{20,}\b"),
        "live secret": re.compile(r"\b(?:sk|rk)_live_[A-Za-z0-9]{12,}\b"),
    }
    hits = []
    for path in tracked_text_files():
        relative = path.relative_to(ROOT).as_posix()
        if relative.startswith(("report/", ".github/")):
            continue
        content = text(path)
        for label, pattern in patterns.items():
            if pattern.search(content):
                hits.append(f"{label}: {relative}")
    return hits


def main() -> int:
    failures: list[str] = []
    evidence: dict[str, object] = {}

    main_manifest = ROOT / "PooToolsSource/Resource/PrivacyInfo.xcprivacy"
    device_manifest = ROOT / "PooToolsSource/PToolsDevice/PrivacyInfo.xcprivacy"
    if not main_manifest.is_file():
        failures.append("missing umbrella privacy manifest")
        main_categories: dict[str, set[str]] = {}
    else:
        main_categories = manifest(main_manifest)
    if not device_manifest.is_file():
        failures.append("missing PToolsDevice privacy manifest")
        device_categories: dict[str, set[str]] = {}
    else:
        device_categories = manifest(device_manifest)

    expected_main = {
        "NSPrivacyAccessedAPICategorySystemBootTime",
        "NSPrivacyAccessedAPICategoryDiskSpace",
        "NSPrivacyAccessedAPICategoryFileTimestamp",
        "NSPrivacyAccessedAPICategoryUserDefaults",
    }
    missing_main = expected_main - set(main_categories)
    if missing_main:
        failures.append(f"umbrella manifest missing categories: {sorted(missing_main)}")
    if set(device_categories) != {"NSPrivacyAccessedAPICategoryDiskSpace"}:
        failures.append("PToolsDevice manifest must contain only DiskSpace")
    if device_categories.get("NSPrivacyAccessedAPICategoryDiskSpace") != {"85F4.1"}:
        failures.append("PToolsDevice DiskSpace reason must be exactly 85F4.1")
    disk_reasons = main_categories.get("NSPrivacyAccessedAPICategoryDiskSpace", set())
    if {"E174.1", "7D9E.1"} & disk_reasons:
        failures.append("deprecated DiskSpace reasons remain in umbrella manifest")
    if "85F4.1" not in disk_reasons:
        failures.append("umbrella DiskSpace reason 85F4.1 is missing")

    sources = swift_sources()
    source_contracts = {
        "system_boot_time": (r"systemUptime|mach_absolute_time", "NSPrivacyAccessedAPICategorySystemBootTime"),
        "disk_space": (r"volumeAvailableCapacity|systemFreeSize|systemSize|NSFileSystemFreeSize", "NSPrivacyAccessedAPICategoryDiskSpace"),
        "file_timestamp": (r"contentModificationDateKey|creationDateKey|fileModificationDate", "NSPrivacyAccessedAPICategoryFileTimestamp"),
        "user_defaults": (r"\bUserDefaults\b|NSUserDefaults", "NSPrivacyAccessedAPICategoryUserDefaults"),
    }
    for name, (pattern, category) in source_contracts.items():
        paths = matching_paths(pattern, sources)
        evidence[name] = {"category": category, "source_count": len(paths), "sources": paths[:40]}
        if not paths:
            failures.append(f"no source evidence for {name}")
        if category not in main_categories:
            failures.append(f"source evidence for {name} has no umbrella category")

    device_source_paths = matching_paths(r"volumeAvailableCapacity", [path for path in sources if "PToolsDevice" in path.parts])
    if not device_source_paths:
        failures.append("PToolsDevice has no DiskSpace source evidence")
    evidence["device_disk_space_sources"] = device_source_paths

    package = text(ROOT / "Package.swift")
    device_target = re.search(r"\.target\(\s*name:\s*\"PToolsDevice\".*?\n\s*\),", package, re.DOTALL)
    if not device_target or '.process("PrivacyInfo.xcprivacy")' not in device_target.group(0):
        failures.append("Package.swift PToolsDevice target does not process PrivacyInfo.xcprivacy")

    pbxproj = text(ROOT / "PooTools.xcodeproj/project.pbxproj")
    if "PrivacyInfo.xcprivacy in Resources" not in pbxproj:
        failures.append("Example Xcode target does not include the umbrella privacy resource")

    required_security_files = [
        "PooToolsSource/DebugNetwork/PTNetworkRedactor.swift",
        "docs/debug/DEBUG_NETWORK_PRIVACY.md",
        "PooToolsSource/PToolsWebBridge/PTWebBridge.swift",
        "PooToolsSource/PToolsWebCore/PTWebCore.swift",
        "Scripts/Privacy/validate_privacy_accessed_api.sh",
        "Scripts/Privacy/paapi.txt",
    ]
    for relative in required_security_files:
        if not (ROOT / relative).is_file():
            failures.append(f"missing security/privacy evidence file: {relative}")
    redactor = text(ROOT / "PooToolsSource/DebugNetwork/PTNetworkRedactor.swift") if (ROOT / "PooToolsSource/DebugNetwork/PTNetworkRedactor.swift").is_file() else ""
    if "PTNetworkSensitiveKeyRegistry" not in redactor or "redact" not in redactor.lower():
        failures.append("PTNetworkRedactor does not expose the expected sensitive-key redaction contract")
    bridge_path = ROOT / "PooToolsSource/PToolsWebBridge/PTWebBridge.swift"
    web_core_path = ROOT / "PooToolsSource/PToolsWebCore/PTWebCore.swift"
    bridge = text(bridge_path) if bridge_path.is_file() else ""
    web_core = text(web_core_path) if web_core_path.is_file() else ""
    # The policy owns the allow-list and byte limit; the bridge must consume the
    # policy instead of duplicating literals.  Keeping both sides in the gate
    # prevents a harmless refactor from being mistaken for a security regression.
    if "allowedOrigins" not in web_core or "maxPayloadBytes" not in web_core:
        failures.append("PTWebSecurityPolicy origin and payload contracts are missing")
    if "policy.allows(origin:" not in bridge or "payloadTooLarge" not in bridge:
        failures.append("PTWebBridge does not enforce the shared origin and payload policy")

    hits = secret_hits()
    if hits:
        failures.extend(f"possible credential in tracked source: {hit}" for hit in hits)
    evidence["secret_scan"] = {"status": "PASS" if not hits else "FAIL", "hits": hits}

    payload = {
        "phase": "E",
        "range": "PT6-141..PT6-170",
        "status": "PASS" if not failures else "FAIL",
        "main_manifest": {key: sorted(value) for key, value in main_categories.items()},
        "device_manifest": {key: sorted(value) for key, value in device_categories.items()},
        "evidence": evidence,
        "failures": failures,
    }
    if failures:
        print(json.dumps(payload, ensure_ascii=False, indent=2))
        return 1
    print("PASS: PT6 privacy, host-boundary and security contract")
    if "--json" in sys.argv:
        print(json.dumps(payload, ensure_ascii=False, indent=2))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
