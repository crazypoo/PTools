#!/usr/bin/env python3
"""Static contract for PT601-V1 robustness, Swift 6, scene and performance tasks 086-112."""

from __future__ import annotations

import json
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
RISK = ROOT / "Data/pt601-v1-risk-inventory.json"
COVERAGE = ROOT / "Data/pt601-v1-product-coverage.json"
PERFORMANCE = ROOT / "Data/pt601-v1-performance-fixtures.json"


def fail(message: str) -> None:
    raise SystemExit(f"FAIL [PT601_V1_PHASE_E] {message}")


def require(text: str, needle: str, owner: str) -> None:
    if needle not in text:
        fail(f"missing {needle!r} in {owner}")


def read(relative: str) -> str:
    return (ROOT / relative).read_text(encoding="utf-8")


def main() -> None:
    risk = json.loads(RISK.read_text(encoding="utf-8"))
    if risk.get("schema") != "PT601-V1-RiskInventory/1":
        fail("risk inventory schema mismatch")
    if risk.get("runtimeEvidence") != "PENDING_JAX":
        fail("risk runtime evidence must remain PENDING_JAX")
    if not risk.get("recordCount") or not risk.get("records"):
        fail("risk inventory is empty")

    coverage = json.loads(COVERAGE.read_text(encoding="utf-8"))
    if coverage.get("schema") != "PT601-V1-ProductCoverage/1":
        fail("product coverage schema mismatch")
    if coverage.get("libraryProductCount") != 167 or coverage.get("executableProductCount") != 3:
        fail("expected 167 library and 3 executable products")
    products = coverage.get("products")
    if not isinstance(products, list) or len(products) != 170:
        fail("product coverage must contain 170 unique products")
    names = [row.get("product") for row in products]
    if len(set(names)) != len(names) or any(row.get("status") != "STATIC_PASS" for row in products):
        fail("product coverage rows must be unique and statically classified")
    if coverage.get("runtimeEvidence") != "PENDING_JAX":
        fail("product runtime evidence must remain PENDING_JAX")

    performance = json.loads(PERFORMANCE.read_text(encoding="utf-8"))
    if performance.get("schema") != "PT601-V1-PerformanceFixture/1":
        fail("performance fixture schema mismatch")
    scenarios = performance.get("scenarios")
    if not isinstance(scenarios, list) or len(scenarios) != 6:
        fail("expected six performance scenarios")
    if any(item.get("status") != "PENDING_JAX" for item in scenarios):
        fail("performance scenarios must remain pending until device evidence exists")

    core = read("PooToolsSource/PToolsCore/PTAsyncUtilities.swift")
    generation = read("PooToolsSource/PToolsCore/PTLoadGenerationCoordinator.swift")
    performance_source = read("PooToolsSource/PToolsCore/PTPerformanceBaseline.swift")
    scene = read("PooToolsSource/PToolsUIFoundation/PTUIKitSceneResolver.swift")
    scene_facade = read("PooToolsSource/Core/PTUtils+SceneConcurrency.swift")
    operation = read("PooToolsSource/Inspector/MainThreadOperation.swift")
    banner = read("PooToolsSource/ScrollBanner/PTBannerView.swift")
    camera = read("PooToolsSource/C7Collector/C7CollectorVideo.swift")
    tests = read("Tests/PooToolsCoreTests/PTPerformanceBaselineTests.swift")

    for needle in ("public final class PTCompletionGate", "PTBoundedTaskScheduler"):
        require(core, needle, "PTAsyncUtilities.swift")
    for needle in ("public final class PTLoadGenerationCoordinator", "public func isCurrent"):
        require(generation, needle, "PTLoadGenerationCoordinator.swift")
    for needle in (
        "PTPerformanceSampleSet",
        "PTPerformanceRegressionPolicy",
        "PTPerformanceComparator",
        "rollbackRecommended",
    ):
        require(performance_source, needle, "PTPerformanceBaseline.swift")
    for needle in ("activeWindow(in scene:", "connectedWindowScenes()"):
        require(scene, needle, "PTUIKitSceneResolver.swift")
    require(scene_facade, "PTUIKitSceneResolver.activeWindow(in: scene)", "PTUtils+SceneConcurrency.swift")
    for needle in ("override var isAsynchronous", "DispatchQueue.main.sync"):
        if needle == "DispatchQueue.main.sync":
            if needle in operation:
                fail("MainThreadOperation still synchronously blocks the main queue")
        else:
            require(operation, needle, "MainThreadOperation.swift")
    require(banner, "collectionViewHost.resumeAutomaticScroll()", "PTBannerView.swift")
    require(camera, "public func stop()", "C7CollectorVideo.swift")
    for needle in (
        "testSampleSetCalculatesDeterministicMedianAndP95",
        "testComparatorReturnsPassForWithinThresholdSamples",
        "testComparatorRecommendsRollbackForP95Regression",
    ):
        require(tests, needle, "PTPerformanceBaselineTests.swift")

    print(
        "PASS [PT601_V1_PHASE_E] risk-inventory=generated products=170 "
        "scene-resolver=canonical main-sync=removed banner-anchor=stable "
        "performance-policy=deterministic runtime=PENDING_JAX"
    )


if __name__ == "__main__":
    main()
