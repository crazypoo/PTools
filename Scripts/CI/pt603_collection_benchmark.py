#!/usr/bin/env python3
"""Generate and summarize PT603 Collection benchmark samples.

The script never fabricates timings.  It produces a deterministic scenario
matrix and only summarizes JSON samples explicitly supplied by the caller.
"""

from __future__ import annotations

import argparse
import json
import math
import statistics
from pathlib import Path
from typing import Any


SCENARIOS = (
    "snapshot-build",
    "snapshot-apply",
    "first-layout",
    "content-refresh",
    "bulk-refresh",
    "layout-switch",
    "scroll-item-snap",
    "banner-refresh",
    "skeleton-idle",
)
LAYOUTS = ("Normal", "Gird", "WaterFall", "Tag", "Horizontal", "Custom")


def scenario_matrix() -> dict[str, Any]:
    cases = []
    for row_count in (100, 1000, 10000):
        for section_count in (1, 10, 100):
            if section_count > row_count:
                continue
            for layout in LAYOUTS:
                for cache_state in ("cold", "warm"):
                    for update_mode in ("legacy", "changed-only"):
                        for scenario in SCENARIOS:
                            cases.append(
                                {
                                    "rowCount": row_count,
                                    "sectionCount": section_count,
                                    "layout": layout,
                                    "cache": cache_state,
                                    "updateMode": update_mode,
                                    "scenario": scenario,
                                    "seed": 0x6030001,
                                    "status": "NOT_RUN",
                                }
                            )
    return {
        "schemaVersion": 1,
        "version": "6.0.3",
        "fixture": "PT603CollectionPerformanceFixture",
        "cases": cases,
        "measurementRules": {
            "samples": 10,
            "coldStarts": 5,
            "statistics": ["median", "p95", "worst", "raw"],
            "timingSource": "XCTest/Instruments on the same physical device",
            "missingData": "NOT_RUN, never zero milliseconds",
        },
    }


def percentile(values: list[float], fraction: float) -> float:
    if not values:
        raise ValueError("cannot summarize an empty sample set")
    ordered = sorted(values)
    index = min(len(ordered) - 1, max(0, math.ceil(fraction * len(ordered)) - 1))
    return ordered[index]


def summarize(path: Path) -> dict[str, Any]:
    payload = json.loads(path.read_text(encoding="utf-8"))
    samples = payload.get("samples", [])
    grouped: dict[tuple[Any, ...], list[float]] = {}
    for sample in samples:
        if sample.get("status") != "PASS":
            continue
        elapsed = sample.get("elapsedNanoseconds")
        if not isinstance(elapsed, (int, float)) or elapsed < 0:
            raise ValueError("PASS samples require a non-negative elapsedNanoseconds")
        key = tuple(sample.get(name) for name in ("scenario", "rowCount", "sectionCount", "layout", "cache", "updateMode"))
        grouped.setdefault(key, []).append(float(elapsed))
    results = []
    for key, values in sorted(grouped.items(), key=lambda pair: str(pair[0])):
        results.append(
            {
                "scenario": key[0],
                "rowCount": key[1],
                "sectionCount": key[2],
                "layout": key[3],
                "cache": key[4],
                "updateMode": key[5],
                "sampleCount": len(values),
                "medianNanoseconds": statistics.median(values),
                "p95Nanoseconds": percentile(values, 0.95),
                "worstNanoseconds": max(values),
                "rawNanoseconds": values,
            }
        )
    return {"schemaVersion": 1, "source": str(path), "results": results, "notRun": len(samples) == 0}


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--write-matrix", type=Path)
    parser.add_argument("--summarize", type=Path)
    args = parser.parse_args()
    if bool(args.write_matrix) == bool(args.summarize):
        parser.error("choose exactly one of --write-matrix or --summarize")
    output = scenario_matrix() if args.write_matrix else summarize(args.summarize)
    target = args.write_matrix or args.summarize.with_name(args.summarize.stem + ".summary.json")
    target.write_text(json.dumps(output, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(target)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
