#!/usr/bin/env python3

"""Validate the source-level Swift 6 concurrency contract."""

from __future__ import annotations

import argparse
import json
import pathlib
import subprocess
import sys
from datetime import datetime, timezone


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser()
    parser.add_argument("--report-dir", required=True, type=pathlib.Path)
    parser.add_argument("--source-root", required=True, type=pathlib.Path)
    parser.add_argument("--allowlist", required=True, type=pathlib.Path)
    return parser.parse_args()


def load_allowlist(path: pathlib.Path) -> set[str]:
    return {
        line.strip()
        for line in path.read_text(encoding="utf-8").splitlines()
        if line.strip() and not line.lstrip().startswith("#")
    }


def main() -> int:
    args = parse_args()
    source_files = sorted(args.source_root.rglob("*.swift"))
    allowlist = load_allowlist(args.allowlist)
    unchecked_files: set[str] = set()
    unsafe_locations: list[str] = []
    duo_locations: list[str] = []
    diagnostics: list[str] = []

    for path in source_files:
        rel = path.relative_to(args.source_root.parent).as_posix()
        lines = path.read_text(encoding="utf-8").splitlines()
        text = "\n".join(lines)
        if "@unchecked Sendable" in text:
            unchecked_files.add(rel)
            if rel not in allowlist:
                diagnostics.append(f"unchecked Sendable is not allowlisted: {rel}")
        for line_number, line in enumerate(lines, start=1):
            if "nonisolated(unsafe)" in line and not line.lstrip().startswith("//"):
                unsafe_locations.append(f"{rel}:{line_number}")
            if any(token in line for token in (
                "UIVerticalBarBehavior",
                "UIVerticalBarCompressionBehavior",
                "verticalBarCompressionBehavior",
                "preferredVerticalBarBehavior",
                "setNeedsUpdateOfVerticalBarConfiguration",
            )):
                duo_locations.append(f"{rel}:{line_number}")

    if unsafe_locations:
        diagnostics.append(
            "nonisolated(unsafe) is forbidden in production sources: "
            + ", ".join(unsafe_locations)
        )

    report_path = args.report_dir / "concurrency.json"
    if not report_path.exists():
        diagnostics.append(f"missing concurrency report: {report_path}")
    else:
        report = json.loads(report_path.read_text(encoding="utf-8"))
        if not isinstance(report.get("counts", {}), dict):
            diagnostics.append("concurrency report has no object counts")

    # Every direct use in the current source must be close to an iOS 27.1
    # availability declaration. This is a source contract, not a runtime claim.
    for path in source_files:
        rel = path.relative_to(args.source_root.parent).as_posix()
        lines = path.read_text(encoding="utf-8").splitlines()
        for index, line in enumerate(lines):
            if "UIVerticalBar" not in line and "preferredVerticalBarBehavior" not in line:
                continue
            context = "\n".join(lines[max(0, index - 8): index + 1])
            if "@available(iOS 27.1" not in context and "#available(iOS 27.1" not in context:
                diagnostics.append(
                    f"Duo API is not guarded by iOS 27.1 availability: {rel}:{index + 1}"
                )

    payload = {
        "generator": "Scripts/CI/validate_swift6_contract.py",
        "source_revision": subprocess.check_output(
            ["git", "rev-parse", "HEAD"], cwd=args.source_root.parent, text=True
        ).strip(),
        "generated_at": datetime.now(timezone.utc).isoformat(),
        "schema_version": 1,
        "source_files": len(source_files),
        "unchecked_sendable_files": sorted(unchecked_files),
        "unchecked_sendable_unallowlisted": sorted(unchecked_files - allowlist),
        "nonisolated_unsafe_locations": unsafe_locations,
        "duo_api_locations": duo_locations,
        "diagnostics": diagnostics,
    }
    args.report_dir.mkdir(parents=True, exist_ok=True)
    (args.report_dir / "swift6_contract.json").write_text(
        json.dumps(payload, ensure_ascii=False, indent=2) + "\n", encoding="utf-8"
    )

    if diagnostics:
        for diagnostic in diagnostics:
            print(f"FAIL: {diagnostic}", file=sys.stderr)
        return 1

    print(
        "PASS: Swift 6 contract "
        f"sources={len(source_files)} unchecked_files={len(unchecked_files)} "
        f"duo_api_locations={len(duo_locations)}"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
