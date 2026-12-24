#!/usr/bin/env python3
"""Generate the Demo Catalog registry from the live canonical module registry.

The catalog is allowed to retain coverage decisions and demo descriptors from
the previous registry, but its module IDs must always resolve to the current
SwiftPM/module-registry identity. Retired CocoaPods-only IDs are intentionally
not copied forward.
"""

from __future__ import annotations

import json
import re
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
MODULES = ROOT / "docs/_meta/modules.yml"
SOURCE = ROOT / "Data/demo-registry.yml"

# Historical IDs which cannot be mapped to a supported 6.0.0 module. Keeping
# this list explicit makes removal reviewable instead of silently accepting an
# unknown classification in the validator.
RETIRED = {
    "data-encrypt",
    "flag",
    "gcdweb-server",
    "iap",
    "mxmetric-manager-kit",
    "nfckit",
    "poo-tools-data-encrypt",
    "poo-tools-flag",
    "poo-tools-iap",
    "ptools-model-legacy-kaka-json",
    "ptools-model-legacy-smart-codable",
    "ptools-network-legacy-adapters",
    "svga",
    "security-suite",
    "tabbar",
    "zip-archive",
}


def parse_yaml_records(path: Path) -> list[dict[str, object]]:
    records: list[dict[str, object]] = []
    current: dict[str, object] | None = None
    for line in path.read_text(encoding="utf-8").splitlines():
        if line == "-":
            if current is not None:
                records.append(current)
            current = {"demos": []}
            continue
        if current is None:
            continue
        scalar = re.match(r'^  (module_id|coverage|canonical_module_id):\s*(.+)$', line)
        if scalar:
            key, raw = scalar.groups()
            current[key] = None if raw == "null" else json.loads(raw)
            continue
        demo = re.match(r'^    -\s+(.+)$', line)
        if demo:
            current.setdefault("demos", []).append(json.loads(demo.group(1)))
    if current is not None:
        records.append(current)
    return records


def module_ids() -> list[str]:
    return re.findall(r'^  id:\s*"([^"]+)"\s*$', MODULES.read_text(encoding="utf-8"), re.MULTILINE)


def module_aliases() -> dict[str, str]:
    payload = json.loads((ROOT / "Scripts/module_registry.json").read_text(encoding="utf-8"))
    aliases: dict[str, str] = {}
    for module in payload.get("modules", []):
        canonical = module.get("module_id")
        if not canonical:
            continue
        for alias in module.get("aliases", []) or []:
            aliases[str(alias)] = str(canonical)
    return aliases


def resolve(old: str, current: set[str]) -> str | None:
    explicit = {
        "bilogy-id": "poo-tools-bio-id",
        "bio-id": "poo-tools-bio-id",
        "net-work": "poo-tools-network",
        "poo-tools-net-work": "poo-tools-network",
        "notification-banner": "poo-tools-banner",
        "popover-kit": "poo-tools-popover",
        "security": "poo-tools-security",
        "data-encrypt": "poo-tools-security",
        "poo-tools-data-encrypt": "poo-tools-security",
        "face-idpermission": "ptface-idpermission",
        "meida-permission": "ptmedia-permission",
        "speech-recognizer-permission": "ptspeech-permission",
        "i-os17-tips": "poo-toolsi-os17-tips",
        "customer-number-keyboard": "poo-tools-keyboard",
        "debug-tracking-eyes": "poo-tools-debugtracking-eyes",
        "input-all": "poo-tools-input",
        "poo-tools-notification-banner": "poo-tools-banner",
        "ptools-model-combine-2": "ptools-model-combine",
        "ptools-model-uikit-2": "ptools-model-uikit",
        "httpfile-portal": "ptools-httpfile-portal",
        "httpserver": "ptools-httpserver",
        "core": "ptools-core",
        "model": "ptools-model",
        "model-core": "ptools-model-core",
        "variant-core": "ptools-variant-core",
    }
    candidates = [explicit.get(old, old)]
    candidates.extend((f"poo-tools-{old}", f"ptools-{old}", f"pt{old}"))
    if old.startswith("poo-tools-"):
        candidates.append("ptools-" + old.removeprefix("poo-tools-"))
    if old.startswith("ptools-"):
        candidates.append("poo-tools-" + old.removeprefix("ptools-"))
    for candidate in candidates:
        if candidate in current:
            return candidate
    return None


def quote(value: object) -> str:
    return "null" if value is None else json.dumps(str(value), ensure_ascii=False)


def main() -> int:
    current_ids = module_ids()
    current = set(current_ids)
    old_entries = {str(item["module_id"]): item for item in parse_yaml_records(SOURCE)}
    resolved: dict[str, dict[str, object]] = {}
    retired: list[str] = []
    for old_id, item in old_entries.items():
        new_id = resolve(old_id, current)
        if new_id is None:
            if old_id not in RETIRED:
                retired.append(old_id)
            continue
        previous = resolved.get(new_id)
        # Prefer the most informative entry when an old short ID and the
        # canonical ID both resolve to the same module. This preserves actual
        # runnable descriptors instead of letting a documentation placeholder
        # win merely because it appeared first in the historical file.
        score = (len(item.get("demos", [])), item.get("coverage") != "documentation")
        previous_score = (
            (len(previous.get("demos", [])), previous.get("coverage") != "documentation")
            if previous
            else (-1, False)
        )
        if previous is None or score > previous_score:
            resolved[new_id] = item

    if retired:
        raise SystemExit("unmapped non-retired Demo module IDs: " + ", ".join(sorted(retired)))

    lines = [
        "# English: Demo coverage source of truth generated from docs/_meta/modules.yml.",
        "# Español: Fuente de cobertura Demo generada desde docs/_meta/modules.yml.",
        "# 中文：由 docs/_meta/modules.yml 生成的 Demo 覆盖率事实源。",
        "schema_version: 1",
        "modules:",
    ]
    for module_id in current_ids:
        old = resolved.get(module_id, {})
        coverage = old.get("coverage") if old.get("coverage") in {
            "runnable", "scenario", "action", "documentation", "host_required",
            "extension_required", "physical_device_required", "entitlement_required",
            "compatibility_alias", "canonical",
        } else "documentation"
        demos = old.get("demos") if isinstance(old.get("demos"), list) else []
        canonical = old.get("canonical_module_id")
        if canonical:
            canonical = resolve(str(canonical), current)
        if coverage == "compatibility_alias" and canonical == module_id:
            coverage = "documentation"
            canonical = None
        lines.extend([
            "-",
            f"  module_id: {quote(module_id)}",
            f"  coverage: {quote(coverage)}",
            f"  canonical_module_id: {quote(canonical)}",
            "  demos:",
        ])
        lines.extend(f"    - {quote(demo)}" for demo in demos if isinstance(demo, str) and demo)
    for alias, canonical in sorted(module_aliases().items()):
        if alias in current:
            continue
        lines.extend([
            "-",
            f"  module_id: {quote(alias)}",
            "  coverage: \"compatibility_alias\"",
            f"  canonical_module_id: {quote(canonical)}",
            "  demos: []",
        ])
    SOURCE.write_text("\n".join(lines) + "\n", encoding="utf-8")
    print(f"generated={SOURCE.relative_to(ROOT)} modules={len(current_ids)} retired_removed={len(RETIRED)}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
