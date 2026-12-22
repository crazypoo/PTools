#!/usr/bin/env python3
# English: Require an explicit public-API baseline and reviewed 6.0 removal manifest.
# Español: Exige una línea base explícita de API pública y un manifiesto de eliminaciones 6.0 revisado.
# 中文：要求公开 API 有明确基线，并且 6.0 删除项有审阅清单。

from __future__ import annotations

import json
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]


def load(relative_path: str) -> dict:
    path = ROOT / relative_path
    if not path.is_file():
        raise ValueError(f"missing file: {relative_path}")
    try:
        payload = json.loads(path.read_text(encoding="utf-8"))
    except json.JSONDecodeError as error:
        raise ValueError(f"invalid JSON: {relative_path}: {error}") from error
    if not isinstance(payload, dict):
        raise ValueError(f"JSON root must be an object: {relative_path}")
    return payload


def main() -> int:
    failures: list[str] = []
    try:
        freeze = load("Scripts/public_api_freeze.json")
        current = load("report/current/public_api.json")
        classification = load("Scripts/public_api_classification.json")
        deprecated = load("Scripts/deprecated_6_removal_manifest.json")
    except ValueError as error:
        print(f"FAIL: {error}")
        return 1

    baseline = freeze.get("baseline")
    if baseline != "report/current/public_api.json":
        failures.append("public API freeze must point at report/current/public_api.json")
    if not current.get("declarations"):
        failures.append("current public API report has no declarations")
    if classification.get("baseline") != baseline:
        failures.append("API classification baseline does not match the freeze")
    if classification.get("schemaVersion") != 1:
        failures.append("API classification schemaVersion must be 1")
    if deprecated.get("schemaVersion") != 1 or deprecated.get("targetVersion") != "6.0.0":
        failures.append("deprecated 6.0 manifest must target 6.0.0")

    entries = deprecated.get("entries", [])
    if not entries:
        failures.append("deprecated 6.0 manifest is empty")
    for entry in entries:
        symbol = entry.get("symbol", "<unknown>")
        for field in ("replacement", "removeIn", "migrationDoc", "consumerEvidence"):
            if not entry.get(field):
                failures.append(f"approved removal lacks {field}: {symbol}")
        if entry.get("removeIn") != "6.0.0":
            failures.append(f"removal is outside 6.0.0 gate: {symbol}")
        migration = entry.get("migrationDoc")
        if migration and not (ROOT / migration).is_file():
            failures.append(f"removal migration document is missing: {symbol} -> {migration}")

    if failures:
        for failure in failures:
            print(f"FAIL: {failure}")
        return 1
    print(f"PASS: PT6 public API diff contract (declarations={len(current.get('declarations', []))}, approved_removals={len(entries)})")
    print("NOTE: this records the approval boundary; a release comparison still requires the exact release baseline and generated diff")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
