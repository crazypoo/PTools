#!/usr/bin/env python3
# English: Validate the D04 Network, model, socket and security migration.
# Español: Valida la migración D04 de Network, modelos, sockets y seguridad.
# 中文：验证 D04 Network、Model、Socket 与 Security 迁移。

from __future__ import annotations

import re
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]


def read(path: str) -> str:
    source = ROOT / path
    return source.read_text(errors="ignore") if source.exists() else ""


def main() -> int:
    failures: list[str] = []
    base_model = read("PooToolsSource/Core/PTBaseModel.swift")
    architecture = read("PooToolsSource/NetWork/PTNetworkArchitecture.swift")
    typed_request = read("PooToolsSource/NetWork/Network+TypedRequest.swift")
    legacy_request = read("PooToolsSource/NetWork/PTNetworkLegacyAdapters.swift")
    network = read("PooToolsSource/NetWork/Network.swift")
    core_values = read("PooToolsSource/PToolsCore/PTCoreValueTypes.swift")
    network_support = read("PooToolsSource/NetWork/NetworkSupport.swift")
    uploads = read("PooToolsSource/NetWork/NetworkUploads.swift")
    socket_manager = read("PooToolsSource/SocketKit/PTSocketManager.swift")
    websocket = read("PooToolsSource/SocketKit/PTWebSocketClient.swift")
    keychain_service = read("PooToolsSource/KeyChain/PTKeychainService.swift")
    keychain_legacy = read("PooToolsSource/KeyChain/PTKeyChain.swift")
    security_core = read("PooToolsSource/PToolsSecurityCore/PTSecurityKeychainQuery.swift")
    storage = read("PooToolsSource/PToolsStorage/PTStorage.swift")
    security = read("PooToolsSource/Security/PTSecurity.swift")
    encryption = read("PooToolsSource/AESAndDES/PTDataEncryption.swift")
    package = read("Package.swift")

    if "public protocol PTCodableModelProtocol: Codable, Sendable" not in base_model:
        failures.append("PTCodableModelProtocol is missing")
    if "public protocol PTCodableModelProtocol: Codable, Sendable" not in base_model:
        failures.append("canonical Codable model protocol is missing")

    for symbol in ("PTNetworkRequest", "PTNetworkResponse", "PTNetworkExecutor"):
        if f"public struct {symbol}" not in architecture and f"public actor {symbol}" not in architecture:
            failures.append(f"canonical typed Network contract is missing: {symbol}")
    if not re.search(r"public class func requestPTModel(?:<|\()", typed_request) or not re.search(r"class public func requestCodableApi(?:<|\()", typed_request):
        failures.append("typed/async request entry points are incomplete")
    # PT6-V3 removes the dynamic request facade.  The only retained legacy
    # boundary is the explicit SmartCodable/KakaJSON decoder adapter target.
    if "PTNetworkLegacyResponseDecoder" not in legacy_request:
        failures.append("explicit Network legacy decoder boundary is missing")

    if "public struct PTProgressSnapshot" not in core_values:
        failures.append("PTProgressSnapshot is missing")
    if "let progress: PTProgressSnapshot" not in network_support or "PTProgressSnapshot(" not in uploads:
        failures.append("cross-actor upload progress is not snapshot-based")
    if "public struct PTResponseMetadata" not in core_values:
        failures.append("PTResponseMetadata is missing")
    if "public protocol PTNetworkHUDPlugin" not in architecture:
        failures.append("PTNetworkHUDPlugin is missing")
    if "hudShow(" in network or "hudHide(" in network:
        failures.append("Network transport still owns a HUD entry point")

    if "public actor PTWebSocketClient" not in websocket:
        failures.append("PTWebSocketClient actor is missing")
    if socket_manager:
        failures.append("retired PTSocketManager source remains in the 6.0 tree")

    dependency_scope = "\n".join((package, socket_manager, websocket, keychain_service, storage, security))
    if re.search(r"\bSocketRocket\b", dependency_scope, re.IGNORECASE):
        failures.append("SocketRocket remains in the active Network/Socket/Security dependency surface")

    storage_target = re.search(
        r'\.target\(\s*name: "PToolsStorage",\s*dependencies: \[(.*?)\]', package, re.S
    )
    if not storage_target or "PooToolsKeyChain" not in storage_target.group(1):
        failures.append("SwiftPM PToolsStorage target does not depend on canonical PooToolsKeyChain")
    if "import PooToolsKeyChain" not in storage:
        failures.append("SwiftPM storage boundary does not import PooToolsKeyChain")
    if "public final class PTKeychainService" not in keychain_service:
        failures.append("canonical PTKeychainService is missing")
    if "public let accessGroup: String?" not in keychain_service or "accessGroup: String? = nil" not in keychain_service:
        failures.append("PTKeychainQuery does not preserve accessGroup")
    if "makeCandidates" not in keychain_service or "Data(spec.account.utf8)" not in security_core:
        failures.append("PTKeychainService does not preserve the historical Data account lookup")
    if "PTKeychainService.shared.data(for: keychainQuery(for: key))" not in storage:
        failures.append("PTKeychainStorage does not read through PTKeychainService")
    if "PTKeychainService.shared.set(encoded, for: keychainQuery(for: key))" not in storage:
        failures.append("PTKeychainStorage does not save through PTKeychainService")
    if "public actor PTKeychainStorage" not in storage:
        failures.append("canonical PTKeychainStorage is missing")
    if re.search(r"PTKeyChain\.(saveAccountInfo|getPassword|deleteAccountInfo)", storage):
        failures.append("PToolsStorage still directly depends on legacy PTKeyChain")

    if "public enum PTSecurity" not in security:
        failures.append("canonical PTSecurity facade is missing")
    if encryption:
        failures.append("retired PTDataEncryption source remains in the 6.0 tree")
    if keychain_legacy:
        failures.append("retired PTKeyChain source remains in the 6.0 tree")
    if "PTKeyChain." in read("PooToolsSource/BioID/PTBiologyID.swift"):
        failures.append("BioID still directly depends on retired PTKeyChain")

    if failures:
        for failure in failures:
            print(f"FAIL [DEPRECATED_D04_NETWORK_SECURITY] {failure}")
        return 1

    print("PASS [DEPRECATED_D04_NETWORK_SECURITY] model=true network=true progress=true metadata=true socket=true security=true")
    print("NOTE: PT6-V3 removes dynamic request/PTDataEncryption/PTKeyChain facades; codecs remain only in the explicit legacy-adapter product")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
