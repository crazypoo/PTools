#!/usr/bin/env python3
"""Static contracts for PT601-V11 Phase C consistency work."""

from __future__ import annotations

import sys
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]


def fail(message: str) -> int:
    print(f"FAIL [PT601_V11_PHASE_C] {message}", file=sys.stderr)
    return 1


def read(relative: str) -> str:
    return (ROOT / relative).read_text(encoding="utf-8")


def require(relative: str, *needles: str) -> None:
    value = read(relative)
    missing = [needle for needle in needles if needle not in value]
    if missing:
        raise ValueError(f"{relative} missing {missing!r}")


def main() -> int:
    try:
        audio = read("PooToolsSource/PToolsAudio/PTAudio.swift")
        auth_core = read("PooToolsSource/PToolsAuthCore/PTAuthCore.swift")
        auth = read("PooToolsSource/PToolsAuth/PTAuth.swift")
        database = read("PooToolsSource/PToolsDatabase/PTDatabase.swift")
        transfer = read("PooToolsSource/PToolsTransfer/PTTransfer.swift")
        transfer_core = read("PooToolsSource/PToolsTransferCore/PTTransferCore.swift")
        sync = read("PooToolsSource/PToolsSync/PTSync.swift")
        sync_core = read("PooToolsSource/PToolsSyncCore/PTSyncCore.swift")
        realtime = read("PooToolsSource/PToolsRealtime/PTRealtime.swift")
        websocket = read("PooToolsSource/SocketKit/PTWebSocketClient.swift")
        media = read("PooToolsSource/Core/PTMediaCache.swift")
        clean = read("PooToolsSource/ApplicationFunction/PCleanCache.swift")
        observability = read("PooToolsSource/PToolsObservability/PTObservability.swift")
        network = read("PooToolsSource/DebugNetwork/PTNetworkHelper.swift")
    except OSError as error:
        return fail(str(error))

    if "public final class PTAudioRecorder: NSObject" not in audio:
        return fail("PTAudioRecorder is not an NSObject delegate owner")
    if "public final class PTAudioPlayer: NSObject" not in audio:
        return fail("PTAudioPlayer is not an NSObject delegate owner")
    if "@unchecked Sendable" in audio or "@preconcurrency" in audio:
        return fail("audio contract hides delegate isolation with unchecked/preconcurrency")

    for needle in ("PTNetworkCredentialSnapshot", "func credentialSnapshot() async throws"):
        if needle not in auth_core:
            return fail(f"auth core missing {needle}")
    for needle in ("await refreshCoordinator.begin(generation: generation)",
                   "cancel(expectedGeneration: generation)",
                   "public func credentialSnapshot() async throws -> PTNetworkCredentialSnapshot",
                   "credentials.credentialSnapshot()"):
        if needle not in auth:
            return fail(f"auth generation/snapshot fence missing {needle}")

    if database.count("bufferingPolicy: .bufferingNewest(256)") < 2:
        return fail("database streams do not reserve a deliverable resync terminal")
    if database.count("resyncRequired") < 3:
        return fail("database resync terminal is not emitted on all lifecycle/gap paths")

    for value, needles in (
        (transfer_core, ("PTTransferEventStreamError", "case gap")),
        (sync_core, ("PTSyncEventStreamError", "case gap")),
        (transfer, ("eventStreamError()", "bufferingNewest(256)", "lastEventStreamError = .gap")),
        (sync, ("eventStreamError()", "bufferingNewest(256)", "lastEventStreamError = .gap")),
        (realtime, ("currentStatus", "public func status()", "emitStatus(.failed(.streamOverflow))")),
        (websocket, ("lastTerminalError", "public func terminalError()", "messageStreamOverflow")),
    ):
        if any(needle not in value for needle in needles):
            return fail(f"stream terminal contract missing one of {needles!r}")

    for needle in ("private var leases:", "deletionReservations", "fileGenerations", "reserveDeletion(of:", "guard !isLeased(url)"):
        if needle not in media:
            return fail(f"media cache lease/reservation contract missing {needle}")
    if "private let leaseStore" in media or "private var leaseStore" in media:
        return fail("PTMediaCache still performs an await-then-delete through a separate lease actor")
    for needle in ("PTMediaCache.shared.clearUnleasedEntries()", "calculateMediaCacheSize", "clearDiskCache()"):
        if needle not in clean:
            return fail(f"PCleanCache owner routing missing {needle}")
    if "contentsOfDirectory(at: cacheURL" in clean or "removeItem(at: fileURL)" in clean:
        return fail("PCleanCache still recursively deletes an unowned cache root")

    for needle in ("sinkSignature", "mutationGeneration", "sinkSetSignature", "acknowledge(recordID:"):
        if needle not in observability:
            return fail(f"observability ACK/generation contract missing {needle}")

    for needle in ("speedUpdateTaskID", "speedUpdateGeneration", "self.speedUpdateGeneration == generation"):
        if needle not in network:
            return fail(f"DebugNetwork task ownership fence missing {needle}")

    print("PASS [PT601_V11_PHASE_C] audio=NSObject auth=atomic-snapshot database=resync-terminal streams=gap-aware media=lease-reserved clean=owner-scoped observability=per-sink-ack network=task-fenced")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
