#!/usr/bin/env python3
# English: Build the D01 qualified-symbol audit without deleting compatibility APIs.
# Español: Construye la auditoría D01 de símbolos cualificados sin borrar APIs compatibles.
# 中文：生成 D01 qualified symbol 审计，不删除兼容 API。

from __future__ import annotations

import hashlib
import json
import re
import subprocess
from collections import Counter
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
BASELINE = ROOT / "Scripts/deprecated_6_audit_baseline.json"
REMOVAL = ROOT / "Scripts/deprecated_6_removal_manifest.json"
FREEZE = ROOT / "Scripts/deprecated_6_freeze_manifest.json"
NAMING = ROOT / "Scripts/naming_debt_registry.json"
OUTPUT = ROOT / "Scripts/deprecated_6_authoritative_ledger.json"
REPORT = ROOT / "Docs/PT6/PT6_DEPRECATED_D01_AUDIT.md"

LEGACY_DECLARATIONS = {
    "gobal_drop": "drop",
    "gobalUrl": "globalURL",
    "socketGobalUrl": "socketGlobalURL",
    "GobalNavControl": "globalNavControl",
    "gobalWebImageLoadOption": "webImageLoadOptions",
    "heightlightColor": "highlightColor",
    "netRequsetTime": "requestTimeout",
    "downloadRequsetTime": "downloadRequestTimeout",
    "downloadEndTime": "resourceTimeout",
    "networkCacheEXPTime": "networkCacheExpiration",
    "networkDudupOption": "networkDedupOption",
    "PTCoreUserDefultsWrapper": "PTCoreUserDefaultsWrapper",
    "BilogyID": "BioID",
    "MeidaPermission": "MediaPermission",
    "ZipArchine": "ZipArchive",
    "MXMerric": "MXMetricManagerKit",
}

CLASSIFICATIONS = {"SAFE_REMOVE", "MIGRATE_FIRST", "RETAIN_REQUIRED", "ALREADY_REMOVED", "REVIEW"}
FILE_INDEX: dict[str, list[tuple[Path, str]]] | None = None


def load(path: Path) -> dict:
    return json.loads(path.read_text(encoding="utf-8"))


def git_head() -> str:
    return subprocess.run(
        ["git", "rev-parse", "HEAD"], cwd=ROOT, text=True, capture_output=True, check=False
    ).stdout.strip() or "working-tree"


def source_digest(paths: list[Path]) -> str:
    digest = hashlib.sha256()
    for path in sorted(paths):
        if not path.is_file():
            continue
        digest.update(path.relative_to(ROOT).as_posix().encode())
        digest.update(b"\0")
        digest.update(path.read_bytes())
        digest.update(b"\0")
    return digest.hexdigest()


def module_for(path: str) -> str:
    parts = Path(path).parts
    if len(parts) >= 3 and parts[0] == "PooToolsSource":
        return parts[1]
    return parts[0] if parts else "repository"


def token_for(symbol: str) -> str:
    if symbol == "@available deprecated":
        return "deprecated"
    if "." in symbol:
        return symbol.split(".")[-1]
    return symbol


def build_file_index() -> dict[str, list[tuple[Path, str]]]:
    roots = {
        "source": [ROOT / "PooToolsSource"],
        "example": [ROOT / "PooTools"],
        "tests": [ROOT / "Tests"],
        "macros_and_manifests": [ROOT / "Package.swift", ROOT / "PooTools.podspec", ROOT / "Scripts"],
        "documentation": [ROOT / "Docs", ROOT / "README.md", ROOT / "CHANGELOG.md", ROOT / "ROADMAP.md"],
    }
    index: dict[str, list[tuple[Path, str]]] = {}
    allowed_suffixes = {".swift", ".json", ".md", ".podspec", ".rb", ".py", ".yml", ".yaml", ".txt"}
    for area, area_roots in roots.items():
        files_by_path: dict[Path, str] = {}
        for area_root in area_roots:
            files = [area_root] if area_root.is_file() else sorted(area_root.rglob("*")) if area_root.exists() else []
            for candidate in files:
                relative = candidate.relative_to(ROOT).as_posix() if candidate.is_absolute() and candidate.exists() else ""
                if relative in {
                    "Scripts/deprecated_6_authoritative_ledger.json",
                    "Docs/PT6/PT6_DEPRECATED_D01_AUDIT.md",
                    "Scripts/Governance/generate_deprecated_audit.py",
                    "Scripts/Governance/validate_deprecated_audit.py",
                }:
                    continue
                if not candidate.is_file() or (candidate.suffix not in allowed_suffixes and candidate.name not in {"Package.swift", "PooTools.podspec", "README.md", "CHANGELOG.md", "ROADMAP.md"}):
                    continue
                try:
                    files_by_path[candidate] = candidate.read_text(errors="ignore")
                except OSError:
                    continue
        index[area] = list(files_by_path.items())
    return index


def search_evidence(token: str, path: str) -> dict:
    global FILE_INDEX
    if FILE_INDEX is None:
        FILE_INDEX = build_file_index()
    counts: dict[str, int] = {}
    locations: dict[str, list[str]] = {}
    needle = token if token else Path(path).stem
    for area, files in FILE_INDEX.items():
        count = 0
        found: list[str] = []
        for candidate, text in files:
            if not needle or needle not in text:
                continue
            count += text.count(needle)
            if len(found) < 20:
                for line_number, line in enumerate(text.splitlines(), 1):
                    if needle in line:
                        found.append(f"{candidate.relative_to(ROOT)}:{line_number}")
                        if len(found) >= 20:
                            break
        counts[area] = count
        locations[area] = found
    counts["external_hosts"] = 0
    locations["external_hosts"] = [
        "unknown:NeonOcean_iOS is outside this checkout",
        "unknown:CrazyDashboard is outside this checkout",
        "unknown:YD1688 is outside this checkout",
    ]
    return {"counts": counts, "locations": locations}


def classification_for(kind: str, source_classification: str | None, declaration_count: int | None = None) -> tuple[str, str]:
    if kind == "generated_font":
        return "RETAIN_REQUIRED", "Generated font compatibility records require generator/asset ownership review before removal."
    if kind == "product_alias":
        return "REVIEW", "Product/import alias may be a host migration boundary; remove only after all consumer imports are migrated."
    if kind == "compile_flag_alias":
        return "MIGRATE_FIRST", "Replace canonical build conditions first, then remove the legacy spelling after all target graphs are clean."
    if kind == "public_typealias":
        return "RETAIN_REQUIRED", "A public typealias is not proven deprecated by its spelling alone; retain until qualified consumer evidence approves removal."
    if kind == "removal_manifest":
        if declaration_count == 0:
            return "ALREADY_REMOVED", "The original removal manifest has no current declaration; retain the record as historical evidence."
        return "MIGRATE_FIRST", "The removal manifest has a canonical replacement, but external consumer evidence is not available in this checkout."
    if source_classification == "GENERATED_COMPATIBILITY":
        return "RETAIN_REQUIRED", "Generated compatibility surface is owned by the font/device generator and cannot be removed by a text scan."
    if source_classification in {"ALIAS", "DEPRECATED_API"}:
        return "MIGRATE_FIRST", "The source scan found a legacy/deprecated entry; migrate internal references and obtain host evidence before deletion."
    return "REVIEW", "No deletion decision is inferred from the scan; qualified API and consumer semantics require review."


def new_entry(entry_id: str, kind: str, path: str, line: int, symbol: str, replacement: str | None, *, source_classification: str | None = None, declaration_count: int | None = None) -> dict:
    classification, reason = classification_for(kind, source_classification, declaration_count)
    evidence = search_evidence(token_for(symbol), path)
    return {
        "id": entry_id,
        "kind": kind,
        "qualifiedSymbol": f"{module_for(path)}::{symbol}",
        "dedupeKey": f"{module_for(path)}::{symbol}|{path}|{line}|{module_for(path)}",
        "path": path,
        "line": line,
        "module": module_for(path),
        "symbol": symbol,
        "canonicalReplacement": replacement,
        "classification": classification,
        "status": "AUDIT_READY",
        "reason": reason,
        "semanticRisk": ["external_host_unknown"] if evidence["counts"]["external_hosts"] == 0 else [],
        "evidence": evidence,
        "sourceClassification": source_classification,
    }


def next_declaration(lines: list[str], index: int) -> tuple[str, int]:
    for offset in range(index + 1, min(index + 5, len(lines))):
        line = lines[offset].strip()
        if not line or line.startswith("//"):
            continue
        match = re.search(r"\b(?:public\s+|internal\s+|private\s+|open\s+|final\s+|static\s+|class\s+)*\b(class|struct|enum|protocol|actor|func|var|let|typealias|init|subscript)\s+([A-Za-z_][A-Za-z0-9_]*)", line)
        if match:
            return match.group(2), offset + 1
        return line[:120], offset + 1
    return "<unresolved declaration>", index + 1


def scan_availability_and_typealiases() -> list[dict]:
    entries: list[dict] = []
    seen: set[str] = set()
    for path in sorted((ROOT / "PooToolsSource").rglob("*.swift")):
        relative = path.relative_to(ROOT).as_posix()
        lines = path.read_text(errors="ignore").splitlines()
        for index, line in enumerate(lines):
            if "@available" in line and ("deprecated" in line or "renamed:" in line):
                symbol, declaration_line = next_declaration(lines, index)
                replacement_match = re.search(r"renamed:\s*\"([^\"]+)\"", line)
                replacement = replacement_match.group(1) if replacement_match else None
                entry_id = f"availability:{relative}:{index + 1}:{symbol}"
                if entry_id not in seen:
                    entries.append(new_entry(entry_id, "availability", relative, declaration_line, symbol, replacement))
                    seen.add(entry_id)
            match = re.search(r"\bpublic\s+typealias\s+([A-Za-z_][A-Za-z0-9_]*)", line)
            if match:
                symbol = match.group(1)
                replacement = LEGACY_DECLARATIONS.get(symbol)
                entry_id = f"typealias:{relative}:{index + 1}:{symbol}"
                if entry_id not in seen:
                    entries.append(new_entry(entry_id, "public_typealias", relative, index + 1, symbol, replacement))
                    seen.add(entry_id)
    return entries


def normalize_frozen_symbol(path: str, line: int, symbol: str) -> tuple[str, int]:
    if symbol != "@available deprecated":
        return symbol, line
    source = ROOT / path
    if not source.is_file():
        return symbol, line
    lines = source.read_text(errors="ignore").splitlines()
    resolved, declaration_line = next_declaration(lines, line - 1)
    return resolved, declaration_line


def scan_product_aliases() -> list[dict]:
    text = (ROOT / "Package.swift").read_text(errors="ignore")
    entries: list[dict] = []
    for match in re.finditer(r"\.library\(name:\s*\"([^\"]+)\",\s*targets:\s*\[\"([^\"]+)\"\]\)", text):
        product, target = match.groups()
        if product == target:
            continue
        line = text[:match.start()].count("\n") + 1
        entries.append(new_entry(f"product:{product}", "product_alias", "Package.swift", line, product, target))
    return entries


def scan_compile_flag_aliases(naming: dict) -> list[dict]:
    entries: list[dict] = []
    for alias in naming.get("compile_flag_aliases", []):
        legacy = alias["legacy"]
        canonical = alias["canonical"]
        locations: list[str] = []
        for path in [ROOT / "Package.swift", ROOT / "PooTools.podspec", ROOT / "Scripts"]:
            files = [path] if path.is_file() else sorted(path.rglob("*")) if path.exists() else []
            for candidate in files:
                if candidate.is_file() and candidate.suffix in {".swift", ".json", ".rb", ".py", ".podspec", ".md"}:
                    for line_number, line in enumerate(candidate.read_text(errors="ignore").splitlines(), 1):
                        if legacy in line:
                            locations.append(f"{candidate.relative_to(ROOT)}:{line_number}")
        entry = new_entry(f"compile-flag:{legacy}", "compile_flag_alias", "Scripts/naming_debt_registry.json", 1, legacy, canonical)
        entry["evidence"]["locations"]["macros_and_manifests"] = locations[:20]
        entry["evidence"]["counts"]["macros_and_manifests"] = len(locations)
        entries.append(entry)
    return entries


def main() -> None:
    baseline = load(BASELINE)
    removal = load(REMOVAL)
    freeze = load(FREEZE)
    naming = load(NAMING)
    entries: list[dict] = []
    represented_freeze: set[str] = set()

    for frozen in freeze.get("entries", []):
        path = frozen["path"]
        line = frozen["line"]
        raw_symbol = frozen["symbol"]
        symbol, line = normalize_frozen_symbol(path, line, raw_symbol)
        entry = new_entry(
            f"freeze:{frozen['id']}",
            "generated_font" if frozen["classification"] == "GENERATED_COMPATIBILITY" else "freeze_entry",
            path,
            line,
            symbol,
            frozen.get("replacement"),
            source_classification=frozen.get("classification"),
        )
        entry["originId"] = frozen["id"]
        entry["rawFreezeSymbol"] = raw_symbol
        entries.append(entry)
        represented_freeze.add(frozen["id"])

    entries.extend(scan_availability_and_typealiases())
    entries.extend(scan_product_aliases())
    entries.extend(scan_compile_flag_aliases(naming))

    current_ids = {entry["symbol"] for entry in entries}
    for original in removal.get("entries", []):
        symbol = original["symbol"]
        if symbol in current_ids and original.get("declarationCount", 0) > 0:
            continue
        entry = new_entry(
            f"removal:{symbol}",
            "removal_manifest",
            original.get("declarationLocations", ["historical:0"])[0].rsplit(":", 1)[0] if original.get("declarationLocations") else "Scripts/deprecated_6_removal_manifest.json",
            0,
            symbol,
            original.get("replacement"),
            declaration_count=original.get("declarationCount", 0),
        )
        entry["originId"] = symbol
        entry["originEvidence"] = original
        entries.append(entry)

    unique: dict[str, dict] = {}
    for entry in entries:
        key = entry["dedupeKey"]
        existing = unique.get(key)
        if existing is None:
            entry["sourceKinds"] = [entry["kind"]]
            entry["originIds"] = [entry.get("originId", entry["id"])]
            unique[key] = entry
            continue
        if entry["kind"] not in existing["sourceKinds"]:
            existing["sourceKinds"].append(entry["kind"])
        origin = entry.get("originId", entry["id"])
        if origin not in existing["originIds"]:
            existing["originIds"].append(origin)
        if entry.get("rawFreezeSymbol") and entry["rawFreezeSymbol"] != existing.get("rawFreezeSymbol"):
            existing.setdefault("rawFreezeSymbols", []).append(entry["rawFreezeSymbol"])
        for area, count in entry.get("evidence", {}).get("counts", {}).items():
            existing["evidence"]["counts"][area] = max(existing["evidence"]["counts"].get(area, 0), count)
        for area, locations in entry.get("evidence", {}).get("locations", {}).items():
            merged = existing["evidence"]["locations"].setdefault(area, [])
            for location in locations:
                if location not in merged and len(merged) < 20:
                    merged.append(location)
    entries = sorted(unique.values(), key=lambda item: item["id"])

    source_files = sorted((ROOT / "PooToolsSource").rglob("*.swift"))
    current_counts = {
        "removalManifestEntries": len(removal.get("entries", [])),
        "freezeManifestEntries": len(freeze.get("entries", [])),
        "namingDebtEntries": len(naming.get("entries", [])),
        "compileFlagAliases": len(naming.get("compile_flag_aliases", [])),
        "generatedFontRecords": sum(item.get("classification") == "GENERATED_COMPATIBILITY" for item in freeze.get("entries", [])),
    }
    payload = {
        "schemaVersion": 1,
        "targetVersion": "6.0.0",
        "phase": "D01",
        "baseRevision": git_head(),
        "sourceTreeDigest": source_digest(source_files + [REMOVAL, FREEZE, NAMING, ROOT / "Package.swift", ROOT / "PooTools.podspec"]),
        "baseline": baseline,
        "currentCounts": current_counts,
        "drift": {key: current_counts[key] - value for key, value in baseline["counts"].items()},
        "externalHostStatus": "unknown_outside_checkout",
        "classificationPolicy": "D01 is evidence-only; no entry is approved for deletion by this scan.",
        "rawAuditEntryCount": len(entries) + sum(max(0, len(item.get("originIds", [])) - 1) for item in unique.values()),
        "dedupeKeyPolicy": "qualifiedSymbol|path|line|module",
        "entries": entries,
    }
    OUTPUT.write_text(json.dumps(payload, ensure_ascii=False, indent=2) + "\n")

    by_kind = Counter(entry["kind"] for entry in entries)
    by_classification = Counter(entry["classification"] for entry in entries)
    lines = [
        "# PT6-DEPRECATED D01 清单重建与证据审计",
        "",
        "D01（PT6-DEPRECATED-001～010）只建立 qualified-symbol 权威台账，不执行 API 删除。外部宿主不在本 checkout 内，因此宿主引用统一记录为 unknown。",
        "",
        f"- base revision: `{payload['baseRevision']}`",
        f"- source tree digest: `{payload['sourceTreeDigest']}`",
        f"- current audit entries: `{len(entries)}`",
        f"- dedupe key: `qualifiedSymbol|path|line|module`",
        f"- current freeze records: `{current_counts['freezeManifestEntries']}`（基线 `{baseline['counts']['freezeManifestEntries']}`，漂移 `{payload['drift']['freezeManifestEntries']}`）",
        f"- generated font records: `{current_counts['generatedFontRecords']}`",
        "- external hosts: `unknown_outside_checkout`（NeonOcean_iOS / CrazyDashboard / YD1688）",
        "",
        "## 原始基线与当前扫描",
        "",
        "| 项目 | D01 前基线 | 当前源码/清单 | 漂移 |",
        "| --- | ---: | ---: | ---: |",
    ]
    for key, label in [("removalManifestEntries", "removal manifest"), ("freezeManifestEntries", "freeze manifest"), ("namingDebtEntries", "naming debt"), ("compileFlagAliases", "compile flag aliases"), ("generatedFontRecords", "generated font records")]:
        lines.append(f"| {label} | {baseline['counts'][key]} | {current_counts[key]} | {payload['drift'][key]} |")
    lines += ["", "## 分类统计", "", "| kind | count |", "| --- | ---: |"]
    lines.extend(f"| {key} | {value} |" for key, value in sorted(by_kind.items()))
    lines += ["", "| classification | count |", "| --- | ---: |"]
    lines.extend(f"| {key} | {value} |" for key, value in sorted(by_classification.items()))
    lines += [
        "",
        "## 判定规则",
        "",
        "- `ALREADY_REMOVED` 只表示当前没有找到原 manifest 的声明，不表示可以删除证据记录。",
        "- `MIGRATE_FIRST` 表示已有 canonical 方向，但必须先清理内部引用并取得宿主证据。",
        "- `RETAIN_REQUIRED` 用于生成字体和未被 deprecated 证据证明可以删除的公共 typealias。",
        "- `REVIEW` 用于 product alias 或无法由静态扫描证明语义等效的入口。",
        "- 本阶段没有 `SAFE_REMOVE` 审批；删除必须在后续 D09/D10 且有 qualified API diff 和宿主证据后进行。",
        "",
        "完整逐项台账：`Scripts/deprecated_6_authoritative_ledger.json`。",
    ]
    REPORT.write_text("\n".join(lines) + "\n", encoding="utf-8")
    print(f"PASS [DEPRECATED_AUDIT_GENERATED] entries={len(entries)} freeze={current_counts['freezeManifestEntries']} drift={payload['drift']['freezeManifestEntries']}")


if __name__ == "__main__":
    main()
