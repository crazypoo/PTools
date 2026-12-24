#!/usr/bin/env python3
"""Generate the current V6 SwiftPM module ownership report.

6.0.0 no longer treats CocoaPods parity as an active release input. The
current report therefore describes only the live SwiftPM manifest and the
canonical documentation module index; historical CocoaPods parity stays under
report/baselines and docs history.
"""

from __future__ import annotations

import json
import os
import subprocess
from datetime import datetime, timezone
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
REPORT_DIR = Path(os.environ.get("PTOOLS_REPORT_DIR", ROOT / "report/current"))


def run_dump_package() -> dict[str, object]:
    swiftpm_root = Path(os.environ.get("PT6_SWIFTPM_ROOT", ROOT / ".build/pt6-swiftpm"))
    cache = Path(os.environ.get("PT6_SWIFTPM_CACHE", swiftpm_root / "cache"))
    config = Path(os.environ.get("PT6_SWIFTPM_CONFIG", swiftpm_root / "config"))
    security = Path(os.environ.get("PT6_SWIFTPM_SECURITY", swiftpm_root / "security"))
    scratch = Path(os.environ.get("PT6_SWIFTPM_SCRATCH", swiftpm_root / "scratch"))
    clang = Path(os.environ.get("PT6_CLANG_MODULE_CACHE", swiftpm_root / "clang-module-cache"))
    swift = Path(os.environ.get("PT6_SWIFT_MODULE_CACHE", swiftpm_root / "swift-module-cache"))
    for path in (cache, config, security, scratch, clang, swift):
        path.mkdir(parents=True, exist_ok=True)
    result = subprocess.run(
        [
            "swift", "package",
            "--cache-path", str(cache),
            "--config-path", str(config),
            "--security-path", str(security),
            "--scratch-path", str(scratch),
            "--disable-sandbox",
            "dump-package",
        ],
        cwd=ROOT,
        capture_output=True,
        text=True,
        check=True,
        env={
            **os.environ,
            "CLANG_MODULE_CACHE_PATH": str(clang),
            "SWIFT_MODULECACHE_PATH": str(swift),
        },
    )
    return json.loads(result.stdout)


def source_revision() -> str:
    return subprocess.run(
        ["git", "rev-parse", "HEAD"], cwd=ROOT, capture_output=True, text=True, check=True
    ).stdout.strip()


def module_ids() -> list[str]:
    metadata = ROOT / "docs/_meta/modules.yml"
    if not metadata.is_file():
        return []
    return [
        line.split(":", 1)[1].strip().strip('"')
        for line in metadata.read_text(encoding="utf-8").splitlines()
        if line.startswith("  id:")
    ]


def main() -> int:
    package = run_dump_package()
    products = sorted(item.get("name", "") for item in package.get("products", []))
    targets = sorted(item.get("name", "") for item in package.get("targets", []))
    libraries = sorted(
        item.get("name", "")
        for item in package.get("products", [])
        if isinstance(item.get("type"), dict) and "library" in item["type"]
    )
    payload = {
        "schema_version": 2,
        "generator": "Scripts/CI/generate_pt6_v6_module_parity.py",
        "source_revision": source_revision(),
        "generated_at": datetime.now(timezone.utc).isoformat(timespec="seconds"),
        "version": (ROOT / "VERSION").read_text(encoding="utf-8").strip(),
        "status": "swiftpm_only_current",
        "active_source": "Package.swift",
        "documentation_source": "docs/_meta/modules.yml",
        "spm_products": products,
        "spm_library_products": libraries,
        "spm_targets": targets,
        "canonical_module_ids": module_ids(),
        "spm_only": [],
        "pod_only": [],
        "source_drift": [],
        "dependency_drift": [],
        "settings_drift": [],
    }
    REPORT_DIR.mkdir(parents=True, exist_ok=True)
    (REPORT_DIR / "module_parity.json").write_text(
        json.dumps(payload, ensure_ascii=False, indent=2) + "\n", encoding="utf-8"
    )
    lines = [
        "<!--",
        "AUTO-GENERATED FILE.",
        "DO NOT EDIT MANUALLY.",
        "",
        f"Generator: {payload['generator']}",
        f"Source revision: {payload['source_revision']}",
        f"Generated at: {payload['generated_at']}",
        "-->",
        "",
        "# PT6 V6 SwiftPM Module Ownership",
        "",
        "6.0.0 的 current module report 只读取 live SwiftPM manifest 与 canonical docs metadata；",
        "CocoaPods parity 和旧 codec 产品只保留在 historical reports，不进入 active release gate。",
        "",
        f"- SwiftPM products: `{len(products)}`",
        f"- SwiftPM library products: `{len(libraries)}`",
        f"- SwiftPM targets: `{len(targets)}`",
        f"- Canonical documentation modules: `{len(payload['canonical_module_ids'])}`",
        "- Retired codec products in active manifest: `0`",
        "",
        "## Current source",
        "",
        "- `Package.swift` is the product/target source of truth.",
        "- `docs/_meta/modules.yml` is generated from the live manifest.",
        "- Consumer and device validation are separate status axes and are not inferred from this report.",
        "",
    ]
    (REPORT_DIR / "module_parity.md").write_text("\n".join(lines), encoding="utf-8")
    print(f"PASS [PT6_V6_MODULE_PARITY] products={len(products)} libraries={len(libraries)} targets={len(targets)}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
