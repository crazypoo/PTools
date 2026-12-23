#!/usr/bin/env python3
# English: Validate the D01 authoritative deprecated/API audit and its immutable baseline.
# Español: Valida la auditoría D01 autorizada y su línea base inmutable.
# 中文：验证 D01 权威退役/API 审计及不可变基线。

from __future__ import annotations

import json
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]


def load(path: Path) -> dict:
    return json.loads(path.read_text(encoding="utf-8"))


def main() -> int:
    baseline = load(ROOT / "Scripts/deprecated_6_audit_baseline.json")
    ledger = load(ROOT / "Scripts/deprecated_6_authoritative_ledger.json")
    failures: list[str] = []
    if baseline.get("schemaVersion") != 1:
        failures.append("audit baseline schemaVersion must be 1")
    if not baseline.get("originalVersion") or not baseline.get("capturedFromCommit"):
        failures.append("audit baseline must record original version and source commit")
    if ledger.get("schemaVersion") != 1 or ledger.get("phase") != "D01":
        failures.append("authoritative ledger must be schemaVersion=1 and phase=D01")
    if ledger.get("targetVersion") != "6.0.0":
        failures.append("ledger targetVersion must be 6.0.0")
    current = ledger.get("currentCounts", {})
    for key in ("removalManifestEntries", "freezeManifestEntries", "namingDebtEntries", "compileFlagAliases", "generatedFontRecords"):
        if key not in baseline.get("counts", {}) or key not in current:
            failures.append(f"missing count: {key}")
    if current.get("removalManifestEntries") != len(load(ROOT / "Scripts/deprecated_6_removal_manifest.json").get("entries", [])):
        failures.append("removal manifest count does not match ledger")
    freeze = load(ROOT / "Scripts/deprecated_6_freeze_manifest.json")
    if current.get("freezeManifestEntries") != len(freeze.get("entries", [])):
        failures.append("freeze manifest count does not match ledger")
    if current.get("generatedFontRecords") != sum(item.get("classification") == "GENERATED_COMPATIBILITY" for item in freeze.get("entries", [])):
        failures.append("generated font record count does not match freeze manifest")

    entries = ledger.get("entries", [])
    ids = [entry.get("id") for entry in entries]
    if len(ids) != len(set(ids)):
        failures.append("authoritative ledger contains duplicate IDs")
    dedupe_keys = [entry.get("dedupeKey") for entry in entries]
    if len(dedupe_keys) != len(set(dedupe_keys)):
        failures.append("authoritative ledger contains duplicate qualified-symbol dedupe keys")
    if ledger.get("rawAuditEntryCount", len(entries)) < len(entries):
        failures.append("raw audit entry count cannot be smaller than deduplicated entry count")
    allowed = {"SAFE_REMOVE", "MIGRATE_FIRST", "RETAIN_REQUIRED", "ALREADY_REMOVED", "REVIEW"}
    for entry in entries:
        missing = {"id", "kind", "qualifiedSymbol", "path", "line", "module", "symbol", "classification", "status", "reason", "evidence"} - set(entry)
        if missing:
            failures.append(f"entry {entry.get('id')} missing {sorted(missing)}")
        if entry.get("classification") not in allowed:
            failures.append(f"entry {entry.get('id')} has invalid classification")
        if entry.get("status") != "AUDIT_READY":
            failures.append(f"entry {entry.get('id')} is not audit-ready")
        if not entry.get("reason"):
            failures.append(f"entry {entry.get('id')} has no reason")
        expected_key = f"{entry.get('qualifiedSymbol')}|{entry.get('path')}|{entry.get('line')}|{entry.get('module')}"
        if entry.get("dedupeKey") != expected_key:
            failures.append(f"entry {entry.get('id')} has an invalid qualified-symbol dedupe key")
        if not entry.get("sourceKinds") or not entry.get("originIds"):
            failures.append(f"entry {entry.get('id')} has no provenance after deduplication")
        if entry.get("evidence", {}).get("counts", {}).get("external_hosts") != 0:
            failures.append(f"entry {entry.get('id')} must keep external hosts explicitly unknown")
    if ledger.get("externalHostStatus") != "unknown_outside_checkout":
        failures.append("external host status must remain unknown_outside_checkout")

    if failures:
        for failure in failures:
            print(f"FAIL [DEPRECATED_AUDIT] {failure}")
        return 1
    print(f"PASS [DEPRECATED_AUDIT] entries={len(entries)} freeze={current['freezeManifestEntries']} generated_fonts={current['generatedFontRecords']}")
    print("NOTE: D01 is evidence-only; no API deletion is approved by this ledger")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
