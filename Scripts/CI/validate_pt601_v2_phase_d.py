#!/usr/bin/env python3
"""Static gate for PT601-V2 phase D network, model, data and routing work."""

from __future__ import annotations

import json
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
FIXTURE = ROOT / "Data/pt601-v2-phase-d-fixtures.json"


def fail(message: str) -> None:
    raise SystemExit(f"FAIL [PT601_V2_PHASE_D] {message}")


def read(relative: str) -> str:
    path = ROOT / relative
    if not path.exists():
        fail(f"missing source {relative}")
    return path.read_text(encoding="utf-8")


def require(text: str, needle: str, owner: str) -> None:
    if needle not in text:
        fail(f"missing {needle!r} in {owner}")


def main() -> None:
    fixture = json.loads(FIXTURE.read_text(encoding="utf-8"))
    entries = fixture.get("fixtures", [])
    expected_ids = [f"PT601-V2-{number:03d}" for number in range(48, 63)]
    if fixture.get("schema") != "PT601-V2-Phase-D-Fixture/1" or [item.get("id") for item in entries] != expected_ids:
        fail("fixture matrix is not the ordered 048-062 range")
    if fixture.get("runtimeEvidence") != "PENDING_JAX" or fixture.get("consumerBuildEvidence") != "PENDING_JAX":
        fail("runtime and consumer build evidence must remain explicitly PENDING_JAX")

    network = read("PooToolsSource/NetWork/PTNetworkArchitecture.swift")
    transport = read("PooToolsSource/PToolsNetworkCore/PTNetworkTransport.swift")
    errors = read("PooToolsSource/NetWork/Network.swift")
    retry = read("PooToolsSource/NetWork/NetworkTypes.swift")
    dedup = retry
    for needle in ("validatedStatus(allowNotModified: true)", "PTNetworkError.typed(from: error)"):
        require(network, needle, "PTNetworkArchitecture.swift")
    require(errors, "PTNetworkRequestLifecycle", "Network.swift")
    for needle in ("maximumSupportedTimeout", "case timedOut", "validatedStatus(allowNotModified: Bool = true)"):
        require(transport, needle, "PTNetworkTransport.swift")
    require(errors, "case .httpStatus(let code, let body)", "Network.swift")
    for needle in ("maximumSupportedDelay", "milliseconds(from duration", "duration.isFinite"):
        require(retry, needle, "NetworkTypes.swift")
    for needle in ("actor RequestDeduplicator", "withTaskCancellationHandler", "releaseWaiter(key:"):
        require(dedup, needle, "NetworkTypes.swift")

    http = read("PooToolsSource/PToolsHTTPServer/PTHTTPServer.swift")
    realtime_core = read("PooToolsSource/PToolsRealtimeCore/PTRealtimeCore.swift")
    realtime = read("PooToolsSource/PToolsRealtime/PTRealtime.swift")
    for needle in ("parserLimits", "startSSEClient()", "finishSSEClient()", "withTaskCancellationHandler"):
        require(http, needle, "PTHTTPServer.swift")
    for needle in ("maximumEventBytes", "maximumDataLines", "didExceedBudget"):
        require(realtime_core, needle, "PTRealtimeCore.swift")
    require(realtime, "parser.didExceedBudget", "PTRealtime.swift")

    websocket = read("PooToolsSource/SocketKit/PTWebSocketClient.swift")
    transfer = read("PooToolsSource/PToolsTransferCore/PTTransferFileDownloadService.swift")
    for needle in ("connectionGeneration", "Task.checkCancellation()", "handle(event, generation"):
        require(websocket, needle, "PTWebSocketClient.swift")
    for needle in ("maximumSupportedDelay", "pow(2", "handle.close"):
        require(transfer, needle, "PTTransferFileDownloadService.swift")

    model = read("PooToolsSource/PToolsModelCore/PTJSONValue.swift")
    model_uikit = read("PooToolsSource/PToolsModelUIKit/PTModelUIKit.swift")
    for needle in ("value.isFinite", "return nil"):
        require(model, needle, "PTJSONValue.swift")
    require(model_uikit, "result.isFinite", "PTModelUIKit.swift")

    model_exports = read("PooToolsSource/PToolsModel/PTModelExports.swift")
    model_combine = read("PooToolsSource/PToolsModelCombine/PTModelCombine.swift")
    require(model_exports, "externalMacro(module: \"PToolsModelMacroPlugin\"", "PTModelExports.swift")
    for needle in ("#if canImport(Combine)", "#if canImport(Observation)"):
        require(model_combine, needle, "PTModelCombine.swift")
    require(read("PooToolsSource/PToolsDatabase/PTDatabase.swift"), "ROLLBACK", "PTDatabase.swift")
    storage = read("PooToolsSource/PToolsStorage/PTStorage.swift")
    for needle in ("migrationBySource", "captureOriginal(Self.schemaVersionKey)", "while let migration", "undo.snapshot()"):
        require(storage, needle, "PTStorage.swift")

    auth = read("PooToolsSource/PToolsAuth/PTAuth.swift")
    permission = read("PooToolsSource/PToolsPermissionCore/PTPermissionCore.swift")
    router = read("PooToolsSource/Router/PTRouterManager.swift")
    appz = read("PooToolsSource/PToolsAppz/PTApplicationLink.swift")
    for needle in ("PTKeychainStorage", "PTAuthRefreshCoordinator", "actor PTAuthService"):
        require(auth, needle, "PTAuth.swift")
    for needle in ("inFlightStatusTask", "requestStatusOnce", "makeCompletionOnce"):
        require(permission, needle, "PTPermissionCore.swift")
    for needle in ("registeredRouterSignature", "routerLoadStatus(true)"):
        require(router, needle, "PTRouterManager.swift")
    for needle in ('fallbackScheme == "http" || fallbackScheme == "https"', "isAllowedWebFallback"):
        require(appz, needle, "PTApplicationLink.swift")

    config = read("PooToolsSource/PToolsConfiguration/PTRemoteConfigurationProviders.swift")
    sync_core = read("PooToolsSource/PToolsSyncCore/PTSyncCore.swift")
    sync = read("PooToolsSource/PToolsSync/PTSync.swift")
    background = read("PooToolsSource/PToolsBackgroundTasks/PTBackgroundTasks.swift")
    observability = read("PooToolsSource/PToolsObservability/PTObservability.swift")
    for needle in ("maximumSupportedDelay", "serverSeconds.isFinite", "Task.sleep"):
        require(config, needle, "PTRemoteConfigurationProviders.swift")
    require(sync_core, "maximumSupportedDelay", "PTSyncCore.swift")
    for needle in ("catch is CancellationError", "retryDelay(attempt", "Task.sleep(for: .seconds(delay))"):
        require(sync, needle, "PTSync.swift")
    for needle in ("expiration", "completion", "register"):
        require(background, needle, "PTBackgroundTasks.swift")
    require(observability, "actor PTObservabilityRecorder", "PTObservability.swift")

    tests = read("Tests/PToolsNetworkTests/PTNetworkPhaseDTests.swift")
    for needle in ("testInjectedTransportUsesExplicit304PolicyAndTypedHTTPFailures", "testRetryPolicyBoundsMalformedDurationsAndLargeAttempts"):
        require(tests, needle, "PTNetworkPhaseDTests.swift")

    print(
        "PASS [PT601_V2_PHASE_D] items=15 network=typed-status-and-bounded-retry "
        "realtime=budgeted-and-generation-scoped model=finite-and-exact "
        "storage=chained-rollback router=canonical-and-allowlisted"
    )
    print("NOTE: Xcode consumer builds, Archive, device, visual and runtime evidence remain PENDING_JAX")


if __name__ == "__main__":
    main()
