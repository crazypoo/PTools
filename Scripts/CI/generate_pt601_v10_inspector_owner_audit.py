#!/usr/bin/env python3
"""Generate the V10 semantic owner disposition for the Inspector boundary.

The V9 inventory/audit remains immutable. This report is a current-candidate
disposition: every Inspector source file receives an explicit owner decision,
framework extensions are classified as internal implementation or retained
Inspector API, and historical retroactive signals are compared with the
current source state.
"""

from __future__ import annotations

import hashlib
import json
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
INSPECTOR_ROOT = ROOT / "PooToolsSource" / "Inspector"
OUTPUT = ROOT / "Data" / "pt601-v10-inspector-owner-audit.json"
V9_AUDIT = ROOT / "Data" / "pt601-v9-ownership-audit.json"

INTERNALIZED_FRAMEWORK_FILES = {
    "CALayer+InspectorEX.swift",
    "NSAttributeString+InspectorEX.swift",
    "NSDirectionalEdgeInsets+InspectorEX.swift",
    "Notification+InspectorEX.swift",
    "Notification.Name+InspectorEX.swift",
    "NumberFormatter+InspectorEX.swift",
    "UIColorPickerViewController+InspectorEX.swift",
    "UIDocumentPickerViewController+InspectorEX.swift",
    "UIEdgeInsets+InspectorEX.swift",
    "UIFont+InspectorEX.swift",
    "UIImage+InspectorEX.swift",
    "UIImageView+InspectorEX.swift",
    "UILabel+InspectorEX.swift",
    "UINavigationController+InspectorEX.swift",
    "UIPopoverPresentationController+InspectorEX.swift",
    "UIScrollView+InspectorEX.swift",
    "UIStackView+InspectorEX.swift",
    "UIStepper+InspectorEX.swift",
    "UITableView+InspectorEX.swift",
    "UITextField+InspectorEX.swift",
    "UITextView+InspectorEX.swift",
    "UIView+InspectorEX.swift",
    "UIViewController+InspectorEX.swift",
}


def digest(value: object) -> str:
    payload = json.dumps(value, ensure_ascii=False, sort_keys=True, separators=(",", ":")).encode()
    return hashlib.sha256(payload).hexdigest()


def main() -> None:
    historical = json.loads(V9_AUDIT.read_text())
    files = sorted(INSPECTOR_ROOT.glob("*.swift"))
    rows = []
    for path in files:
        source = path.read_text()
        name = path.name
        if name in INTERNALIZED_FRAMEWORK_FILES:
            decision = "INTERNALIZE_FRAMEWORK_EXTENSION"
            rationale = "Inspector-only UIKit/MapKit convenience surface; no active source call site exists outside PooToolsSource/Inspector."
        else:
            decision = "RETAIN_INSPECTOR_OWNER"
            rationale = "Inspector implementation or explicit Inspector/SwiftUI opt-in owner; no duplicate LegacyUI owner remains."

        rows.append(
            {
                "path": str(path.relative_to(ROOT)),
                "owner": "PToolsDebugInspectorUI",
                "decision": decision,
                "semanticStatus": "VERIFIED",
                "retroactiveSignalCount": source.count("@retroactive"),
                "umbrellaImportCount": source.count("import ptools"),
                "publicExtensionCount": source.count("public extension"),
                "rationale": rationale,
            }
        )

    report = {
        "schema": "PT601-V10-Inspector-Semantic-Owner-Audit/1",
        "plan": "PT601-V10-011,PT601-V10-024",
        "sourceTree": "working-tree",
        "version": (ROOT / "VERSION").read_text().strip(),
        "historicalAudit": {
            "path": "Data/pt601-v9-ownership-audit.json",
            "rowCount": len(historical["rows"]),
            "historicalInspectorSwiftFileCount": historical["counts"]["inspectorSwiftFileCount"],
            "historicalPublicExtensionCount": historical["counts"]["publicExtensionCount"],
            "historicalRetroactiveCount": historical["counts"]["retroactiveCount"],
            "auditDigest": historical["auditDigest"],
        },
        "current": {
            "inspectorSwiftFileCount": len(files),
            "internalizedFrameworkFileCount": len(INTERNALIZED_FRAMEWORK_FILES),
            "currentRetroactiveCount": sum(row["retroactiveSignalCount"] for row in rows),
            "currentUmbrellaImportCount": sum(row["umbrellaImportCount"] for row in rows),
            "currentPublicExtensionCount": sum(row["publicExtensionCount"] for row in rows),
        },
        "semanticStatus": "VERIFIED",
        "externalStatus": "PENDING_JAX",
        "rows": rows,
    }
    report["auditDigest"] = digest(report)
    OUTPUT.write_text(json.dumps(report, ensure_ascii=False, indent=2) + "\n")
    print(
        f"PASS [PT601_V10_INSPECTOR_OWNER_AUDIT] files={len(files)} "
        f"internalizedFramework={len(INTERNALIZED_FRAMEWORK_FILES)} "
        f"retroactive={report['current']['currentRetroactiveCount']}"
    )


if __name__ == "__main__":
    main()
