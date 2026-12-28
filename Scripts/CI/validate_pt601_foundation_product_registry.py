#!/usr/bin/env python3
"""Keep narrow compiler-diagnostic owners registered and UIKit-safe."""

from __future__ import annotations

import re
import sys
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
PRODUCTS = {
    "PToolsAudio": "PooToolsSource/PToolsAudio/PTAudio.swift",
    "PToolsDatabase": "PooToolsSource/PToolsDatabase/PTDatabase.swift",
    "PToolsObservability": "PooToolsSource/PToolsObservability/PTObservability.swift",
    "PToolsSimulation": "PooToolsSource/PToolsSimulation/PTSimulation.swift",
    "ptools-navigation": "PooToolsSource/Base/PTNavigationBarManager.swift",
}


def main() -> int:
    failures: list[str] = []
    for owner, relative in PRODUCTS.items():
        path = ROOT / relative
        if not path.is_file():
            failures.append(f"{owner}: missing {relative}")
            continue
        source = path.read_text(encoding="utf-8")
        if "import UIKit" not in source and owner == "ptools-navigation":
            failures.append(f"{owner}: UIKit import is missing from navigation target")
        if "import UIKit" in source and owner != "ptools-navigation":
            failures.append(f"{owner}: narrow diagnostic source unexpectedly imports UIKit")
        if not re.search(r"\b(public|internal|private)\s+(actor|class|struct|enum|func|var|let)\b", source):
            failures.append(f"{owner}: no Swift declaration found")
    if failures:
        for failure in failures:
            print(f"FAIL [PT601_FOUNDATION_PRODUCTS] {failure}", file=sys.stderr)
        return 1
    print(f"PASS [PT601_FOUNDATION_PRODUCTS] products={len(PRODUCTS)} source-only registry")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
