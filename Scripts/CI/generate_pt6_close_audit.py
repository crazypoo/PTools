#!/usr/bin/env python3
"""Generate reproducible evidence for PT6-CLOSE-001..100.

The report is intentionally evidence-only. It never converts a missing build,
host checkout, or device run into a pass.
"""

from __future__ import annotations

import argparse
import datetime as dt
import json
import re
import subprocess
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
REPORT_DIR = ROOT / "report" / "pt6-close"


def run(*args: str) -> tuple[int, str, str]:
    try:
        result = subprocess.run(args, cwd=ROOT, capture_output=True, text=True)
        return result.returncode, result.stdout.strip(), result.stderr.strip()
    except OSError as error:
        return 127, "", str(error)


def text(path: Path) -> str:
    try:
        return path.read_text(encoding="utf-8")
    except (OSError, UnicodeDecodeError):
        return ""


def git_revision() -> str:
    code, output, _ = run("git", "rev-parse", "HEAD")
    return output if code == 0 and output else "working-tree"


def active_pod_declarations() -> list[str]:
    declarations: list[str] = []
    for line in text(ROOT / "Podfile").splitlines():
        if re.match(r"^\s*pod\s+['\"]PooTools/", line):
            declarations.append(line.strip())
    return declarations


def pod_lock_pootools() -> list[str]:
    return [
        line.strip()
        for line in text(ROOT / "Podfile.lock").splitlines()
        if "PooTools" in line
    ]


def package_dump() -> dict[str, object]:
    module_cache = Path("/tmp/pt6-close-module-cache")
    module_cache.mkdir(parents=True, exist_ok=True)
    code, output, error = run(
        "env",
        f"SWIFTPM_MODULECACHE_OVERRIDE={module_cache}",
        f"CLANG_MODULE_CACHE_PATH={module_cache}",
        f"SWIFT_MODULECACHE_PATH={module_cache}",
        "swift",
        "package",
        "--disable-sandbox",
        "dump-package",
    )
    if code != 0:
        return {"status": "FAILED", "error": error or output}
    try:
        value = json.loads(output)
        return {
            "status": "PASS",
            "products": [item.get("name") for item in value.get("products", []) if isinstance(item, dict)],
            "targets": [item.get("name") for item in value.get("targets", []) if isinstance(item, dict)],
            "dependencies": value.get("dependencies", []),
            "platforms": value.get("platforms", []),
        }
    except json.JSONDecodeError as error:
        return {"status": "FAILED", "error": str(error)}


def source_imports() -> dict[str, list[str]]:
    result: dict[str, list[str]] = {}
    for path in sorted((ROOT / "PooTools").glob("**/*.swift")):
        imports = sorted(set(re.findall(r"^import\s+([A-Za-z0-9_]+)", text(path), re.MULTILINE)))
        result[str(path.relative_to(ROOT))] = imports
    return result


def script_hits() -> dict[str, list[str]]:
    patterns = {
        "podspec": r"PooTools\\.podspec",
        "podfile": r"Podfile(?:\\.lock)?",
        "legacy_macro": r"POOTOOLS_COCOAPODS",
        "pod_commands": r"pod (?:install|lib lint|ipc spec|trunk)",
    }
    hits: dict[str, list[str]] = {}
    for path in sorted((ROOT / "Scripts").glob("**/*")):
        if not path.is_file() or path.suffix not in {".sh", ".py", ".rb", ".yml", ".yaml", ".json"}:
            continue
        source = text(path)
        matched = [name for name, pattern in patterns.items() if re.search(pattern, source)]
        if matched:
            hits[str(path.relative_to(ROOT))] = matched
    return hits


def deprecated_counts() -> dict[str, object]:
    path = ROOT / "Scripts" / "deprecated_6_authoritative_ledger.json"
    freeze = ROOT / "Scripts" / "deprecated_6_freeze_manifest.json"
    try:
        ledger = json.loads(text(path))
    except json.JSONDecodeError:
        ledger = {}
    try:
        freeze_manifest = json.loads(text(freeze))
    except json.JSONDecodeError:
        freeze_manifest = {}
    entries = ledger.get("entries", []) if isinstance(ledger, dict) else []
    freeze_entries = freeze_manifest.get("entries", []) if isinstance(freeze_manifest, dict) else []
    return {
        "authoritativeEntries": len(entries) if isinstance(entries, list) else 0,
        "freezeEntries": len(freeze_entries) if isinstance(freeze_entries, list) else 0,
        "ledgerClassificationCounts": ledger.get("classificationCounts", {}) if isinstance(ledger, dict) else {},
        "externalHostStatus": ledger.get("externalHostStatus") if isinstance(ledger, dict) else None,
    }


def build_report() -> dict[str, object]:
    package_text = text(ROOT / "Package.swift")
    project_text = text(ROOT / "PooTools.xcodeproj" / "project.pbxproj")
    workflow_hits = sorted(
        str(path.relative_to(ROOT))
        for path in (ROOT / ".github" / "workflows").glob("*")
        if path.is_file() and re.search(r"pod|PooTools\\.podspec|POOTOOLS_COCOAPODS", text(path), re.IGNORECASE)
    )
    return {
        "schemaVersion": 1,
        "generator": "Scripts/CI/generate_pt6_close_audit.py",
        "generatedAt": dt.datetime.now(dt.timezone.utc).replace(microsecond=0).isoformat(),
        "sourceRevision": git_revision(),
        "version": text(ROOT / "VERSION").strip(),
        "toolchain": {
            "xcode": run("xcodebuild", "-version")[1],
            "swift": run("swift", "--version")[1],
            "packageManifest": package_dump(),
        },
        "distribution": {
            "podspecTracked": (ROOT / "PooTools.podspec").exists(),
            "podfilePToolsDeclarations": active_pod_declarations(),
            "podLockPToolsLines": pod_lock_pootools(),
            "packageCocoaPodsMacroOccurrences": package_text.count('define("POOTOOLS_COCOAPODS")'),
            "sourceCocoaPodsMacroOccurrences": len(re.findall(r"POOTOOLS_COCOAPODS", "\n".join(text(p) for p in (ROOT / "PooToolsSource").glob("**/*.swift")))),
            "projectHasLocalPackageReference": "XCLocalSwiftPackageReference" in project_text,
            "projectHasPackageProductDependency": "XCSwiftPackageProductDependency" in project_text,
        },
        "demo": {
            "imports": source_imports(),
            "workspaceReferences": text(ROOT / "PooTools.xcworkspace" / "contents.xcworkspacedata").splitlines(),
        },
        "scripts": {"hits": script_hits(), "workflowHits": workflow_hits},
        "deprecated": deprecated_counts(),
    }


def write_report(report: dict[str, object]) -> None:
    REPORT_DIR.mkdir(parents=True, exist_ok=True)
    (REPORT_DIR / "PT6_CLOSE_AUDIT.json").write_text(
        json.dumps(report, ensure_ascii=False, indent=2, sort_keys=True) + "\n",
        encoding="utf-8",
    )
    distribution = report["distribution"]
    package = report["toolchain"]["packageManifest"]
    lines = [
        "# PT6-CLOSE audit evidence",
        "",
        f"- Source revision: `{report['sourceRevision']}`",
        f"- Generated at: `{report['generatedAt']}`",
        f"- VERSION: `{report['version']}`",
        f"- Package dump: `{package.get('status')}`",
        f"- Active PTools Podfile declarations: `{len(distribution['podfilePToolsDeclarations'])}`",
        f"- PTools entries in Podfile.lock: `{len(distribution['podLockPToolsLines'])}`",
        f"- `POOTOOLS_COCOAPODS` manifest occurrences: `{distribution['packageCocoaPodsMacroOccurrences']}`",
        f"- Local SPM reference in Demo project: `{distribution['projectHasLocalPackageReference']}`",
        f"- SPM product dependency in Demo project: `{distribution['projectHasPackageProductDependency']}`",
        "",
        "This report is generated evidence. It does not mark simulator, host, device, signing or release gates as passed.",
    ]
    (REPORT_DIR / "PT6_CLOSE_AUDIT.md").write_text("\n".join(lines) + "\n", encoding="utf-8")


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--check", action="store_true", help="fail if the generated JSON differs")
    args = parser.parse_args()
    report = build_report()
    if args.check:
        path = REPORT_DIR / "PT6_CLOSE_AUDIT.json"
        if not path.exists():
            print("BLOCKED: PT6 close audit has not been generated")
            return 2
        expected = json.loads(path.read_text(encoding="utf-8"))
        if expected != report:
            print("FAILED: PT6 close audit is stale; run without --check")
            return 1
        print("PASS: PT6 close audit is current")
        return 0
    write_report(report)
    print(f"WROTE: {REPORT_DIR / 'PT6_CLOSE_AUDIT.json'}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
