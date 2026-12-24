#!/usr/bin/env python3
"""Static contract for PT601-V1 Network/Model/Permission/Links tasks 069-085.

This gate checks source ownership and deterministic contracts only. UIKit runtime,
consumer builds, device evidence and performance measurements remain PENDING_JAX.
"""

from __future__ import annotations

import json
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
FIXTURE = ROOT / "Data/pt601-v1-network-model-permission-links-fixtures.json"


def fail(message: str) -> None:
    raise SystemExit(f"FAIL [PT601_V1_PHASE_D] {message}")


def require(text: str, needle: str, owner: str) -> None:
    if needle not in text:
        fail(f"missing {needle!r} in {owner}")


def read(relative: str) -> str:
    return (ROOT / relative).read_text(encoding="utf-8")


def main() -> None:
    fixture = json.loads(FIXTURE.read_text(encoding="utf-8"))
    entries = fixture.get("fixtures")
    if fixture.get("schema") != "PT601-V1-NetworkModelPermissionLinksFixture/1":
        fail("fixture schema mismatch")
    for field in ("runtimeEvidence", "consumerBuildEvidence", "deviceEvidence"):
        if fixture.get(field) != "PENDING_JAX":
            fail(f"{field} must remain PENDING_JAX")
    if not isinstance(entries, list) or len(entries) != 17:
        fail(f"expected 17 fixtures, got {len(entries) if isinstance(entries, list) else 'invalid'}")
    expected_ids = [f"PT601-V1-{number:03d}" for number in range(69, 86)]
    actual_ids = [entry.get("id") for entry in entries]
    if actual_ids != expected_ids:
        fail("fixture IDs are not the ordered 069-085 range")
    for entry in entries:
        if not entry.get("kind") or not entry.get("expected"):
            fail(f"fixture {entry.get('id')} lacks kind/expected contract")

    architecture = read("PooToolsSource/NetWork/PTNetworkArchitecture.swift")
    network_types = read("PooToolsSource/NetWork/NetworkTypes.swift")
    model_bridge = read("PooToolsSource/NetWork/PTNetworkModelBridge.swift")
    permission = read("PooToolsSource/PToolsPermissionCore/PTPermissionCore.swift")
    app_links = read("PooToolsSource/PToolsAppz/PTApplicationLink.swift")
    app_catalog = read("PooToolsSource/PToolsAppz/PTApplicationCatalog+All.swift")
    transport = read("PooToolsSource/PToolsNetworkCore/PTNetworkTransport.swift")
    download = read("PooToolsSource/NetWork/Network+Download.swift")
    support = read("PooToolsSource/NetWork/NetworkSupport.swift")
    response_selection = read("PooToolsSource/NetWork/PTNetworkResponseSelection.swift")
    privacy = read("PooToolsSource/DebugStudioBridge/PTStudioPrivacyGate.swift")
    diagnostic = read("PooToolsSource/DebugStudioBridge/PTStudioDiagnosticAgent.swift")
    ledger = read("PooToolsSource/PToolsDebugCore/PTDebugSessionOwnerLedger.swift")
    tests = read("Tests/PToolsNetworkTests/PTNetworkPhaseDTests.swift")
    link_tests = read("Tests/PToolsApplicationLinksTests/PTApplicationLinksContractTests.swift")
    permission_tests = read("Tests/PToolsPermissionTests/PTPermissionQualityTests.swift")

    for needle in (
        "transport: (any PTNetworkTransport)?",
        "PTNetworkTransportRequest(",
        "validatedStatus()",
    ):
        require(architecture, needle, "PTNetworkArchitecture.swift")
    for needle in (
        "public struct PTNetworkRequestIdentity",
        "canonicalRepresentation",
        "protectedHeaders",
    ):
        require(network_types, needle, "NetworkTypes.swift")
    for needle in (
        "public enum PTNetworkJSONValueBridge",
        "decodeExact",
        "decodeCore",
        "encodeExact",
        "encodeCore",
    ):
        require(model_bridge, needle, "PTNetworkModelBridge.swift")
    for needle in (
        "public actor PTNetworkRequestLifecycle",
        "public actor PTNetworkAuthRefreshCoordinator",
        "public struct PTRetryPolicy",
    ):
        require(architecture + network_types + transport, needle, "network contracts")
    for needle in (
        "private var inFlightStatusTask",
        "private func requestStatusOnce",
    ):
        require(permission, needle, "PTPermissionCore.swift")
    for needle in (
        "public enum PTApplicationCatalogValidator",
        "invalidScheme",
        "duplicateIdentifier",
    ):
        require(app_links, needle, "PTApplicationLink.swift")
    require(app_catalog, "validationIssues", "PTApplicationCatalog+All.swift")
    require(transport, "PTNetworkRequestLifecycle", "PTNetworkTransport.swift")
    for needle in ("PTRetryPolicy", "PTNetworkAuthRefreshCoordinator"):
        require(download + support + architecture + network_types,
                needle,
                "download/cache/auth network contracts")
    for needle in (
        "PTNetworkResponseSelection.select",
        "modelPathNotFound",
    ):
        require(response_selection + model_bridge, needle, "model response path contracts")
    require(privacy, "public struct PTStudioPrivacyGate", "PTStudioPrivacyGate.swift")
    require(diagnostic, "PTStudio.diagnosticsEnabled", "PTStudioDiagnosticAgent.swift")
    require(ledger, "PTDebugSessionOwnerLedger", "PTDebugSessionOwnerLedger.swift")
    for needle in (
        "testExecutorCanUseExplicitHeadlessTransportSeam",
        "testPublicRequestIdentityIsStableAndProtectsCredentials",
        "testExactAndCoreJSONBridgesRemainExplicit",
    ):
        require(tests, needle, "PTNetworkPhaseDTests.swift")
    for needle in (
        "testBuiltInCatalogHasNoStructuralIssues",
        "testRouterKeepsNativeThenWebFallbackOrder",
    ):
        require(link_tests, needle, "PTApplicationLinksContractTests.swift")
    require(permission_tests, "testConcurrentRequestsShareOneSystemPrompt", "PTPermissionQualityTests.swift")

    print(
        "PASS [PT601_V1_PHASE_D] fixtures=17 transport-seam=explicit "
        "request-identity=stable json-boundary=explicit permission=single-flight "
        "app-links=validated diagnostics=opt-in runtime=PENDING_JAX"
    )


if __name__ == "__main__":
    main()
