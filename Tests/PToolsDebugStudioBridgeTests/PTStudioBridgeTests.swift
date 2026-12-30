import Foundation
import XCTest
@testable import PToolsDebugStudioBridge
import PToolsDebugInspectorCore
import PToolsStudioProtocolCore
import PooToolsDEBUG

private actor StudioRecordingTransport: PTStudioTransport {
    private var received: [PTStudioEnvelope] = []
    private var closed = false

    func send(_ events: [PTStudioEnvelope]) async throws -> PTStudioAcknowledgement {
        received.append(contentsOf: events)
        guard let last = events.last else { throw PTStudioBridgeError.transportRejected }
        return PTStudioAcknowledgement(sessionID: last.sessionID, acceptedSequence: last.sequence)
    }

    func close() { closed = true }
    func allEvents() -> [PTStudioEnvelope] { received }
    func isClosed() -> Bool { closed }
}

private actor StudioUnauthorizedTransport: PTStudioTransport {
    func send(_ events: [PTStudioEnvelope]) async throws -> PTStudioAcknowledgement {
        throw PTStudioBridgeError.serverStatus(401)
    }
    func close() {}
}

private actor StudioTLSRejectedTransport: PTStudioTransport {
    let failure: PTStudioBridgeError
    init(failure: PTStudioBridgeError) { self.failure = failure }

    func send(_ events: [PTStudioEnvelope]) async throws -> PTStudioAcknowledgement {
        throw failure
    }

    func close() {}
}

final class PTStudioBridgeTests: XCTestCase {
    func testInspectorWireMapperPreservesValueSnapshotSemantics() {
        let constraint = PTDebugInspectorConstraintSnapshot(
            identifier: "width",
            firstItem: "UILabel",
            secondItem: nil,
            axis: .horizontal,
            relation: .equal,
            constant: 120,
            multiplier: 1,
            priority: 750,
            isActive: true,
            canEditConstant: false,
            canEditPriority: false,
            canEditIdentifier: false)
        let node = PTDebugInspectorNode(
            id: "node",
            parentID: "root",
            kind: "UIView",
            name: "UILabel",
            detail: "depth 1",
            frame: .init(x: 1, y: 2, width: 3, height: 4),
            attributes: ["alpha": "1.00"],
            constraints: [constraint],
            previewBase64: "preview")

        let entry = PTDebugInspectorWireMapper.entry(from: node)
        XCTAssertEqual(entry.id, node.id)
        XCTAssertEqual(entry.parentID, node.parentID)
        XCTAssertEqual(entry.frame, .init(x: 1, y: 2, width: 3, height: 4))
        XCTAssertEqual(entry.attributes, node.attributes)
        XCTAssertEqual(entry.constraints.count, 1)
        XCTAssertEqual(entry.constraints[0].constant, 120)
        XCTAssertEqual(entry.previewBase64, "preview")
    }

    func testSensitivePreviewIsOmittedBeforeWire() {
        let entry = PTStudioDiagnosticEntry(
            id: "secure-field", kind: "UITextField", name: "UITextField",
            attributes: ["isSecureTextEntry": "true"],
            previewBase64: "sensitive-preview")
        let reply = PTStudioDiagnosticReply(id: UUID(), sessionID: UUID(), success: true,
                                            entries: [entry])

        let sanitized = PTStudioDiagnosticPrivacy.sanitize(reply)

        XCTAssertNil(sanitized.entries.first?.previewBase64)
    }

    func testDiagnosticReplyCarriesSnapshotRevisionForMutationFence() throws {
        let reply = PTStudioDiagnosticReply(id: UUID(), sessionID: UUID(), success: true,
                                            snapshotRevision: 42,
                                            entries: [PTStudioDiagnosticEntry(
                                                id: "node", kind: "UIView", name: "UIView")])

        let decoded = try JSONDecoder().decode(
            PTStudioDiagnosticReply.self,
            from: JSONEncoder().encode(reply))

        XCTAssertEqual(decoded.snapshotRevision, 42)
        XCTAssertEqual(decoded.entries.first?.id, "node")
    }

    func testDiagnosticProtocolCarriesOptionalSceneFence() throws {
        let command = PTStudioDiagnosticCommand(
            sessionID: UUID(), sceneIdentifier: "scene-a",
            domain: .inspector, operation: "snapshot")
        let decodedCommand = try JSONDecoder().decode(
            PTStudioDiagnosticCommand.self,
            from: JSONEncoder().encode(command))
        XCTAssertEqual(decodedCommand.sceneIdentifier, "scene-a")

        let reply = PTStudioDiagnosticReply(
            id: command.id, sessionID: command.sessionID,
            sceneIdentifier: "scene-a", success: true)
        let decodedReply = try JSONDecoder().decode(
            PTStudioDiagnosticReply.self,
            from: JSONEncoder().encode(reply))
        XCTAssertEqual(decodedReply.sceneIdentifier, "scene-a")
    }

    #if os(iOS)
    @MainActor
    func testBonjourRejectsInternetAndMalformedTXTEndpoints() {
        XCTAssertTrue(PTStudioBonjourDiscovery.isLocalHost("macbook.local"))
        XCTAssertTrue(PTStudioBonjourDiscovery.isLocalHost("192.168.50.2"))
        XCTAssertTrue(PTStudioBonjourDiscovery.isLocalHost("10.0.0.5"))
        XCTAssertFalse(PTStudioBonjourDiscovery.isLocalHost("8.8.8.8"))
        XCTAssertFalse(PTStudioBonjourDiscovery.isLocalHost("example.com"))
        XCTAssertFalse(PTStudioBonjourDiscovery.isLocalHost("localhost"))
        XCTAssertFalse(PTStudioBonjourDiscovery.isLocalHost("evil.local/redirect"))
        XCTAssertFalse(PTStudioBonjourDiscovery.isLocalHost("fe80::1%en0"))

        let peer = PTStudioDiscoveredPeer(
            id: UUID().uuidString.lowercased(), name: "Developer Mac",
            tlsHost: "macbook.local", port: 9453)
        XCTAssertEqual(peer.endpoint?.absoluteString,
                       "https://macbook.local:9453/v1/events")
    }

    @MainActor
    func testNoImplicitBonjourDiscoveryBeforeOptIn() {
        let discovery = PTStudioBonjourDiscovery()
        XCTAssertTrue(discovery.peers.isEmpty)
        discovery.stop()
        XCTAssertTrue(discovery.peers.isEmpty)
    }
    #endif

    func testPrivacyGateRedactsSecretsAndNeverSendsBodyFileURLs() throws {
        let gate = PTStudioPrivacyGate(maximumPreviewBytes: 4096)
        let body = Data(#"{"password":"raw-secret","nested":{"token":"raw-secret"},"safe":true}"#.utf8)
        let request = PTNetworkRequestSnapshot(
            url: URL(string: "https://bob:password@example.org/private/123?token=raw-secret&unknown=raw-secret#raw-secret")!,
            method: "POST",
            headers: ["Authorization": "Bearer raw-secret", "Content-Type": "application/json"],
            body: .complete(data: body, totalBytes: Int64(body.count)))
        let response = PTNetworkCaptureResponseSnapshot(
            statusCode: 201,
            headers: ["Set-Cookie": "raw-secret"],
            mimeType: "text/plain",
            body: .file(url: URL(fileURLWithPath: "/private/credentials/raw-secret"),
                        preview: Data("raw-secret".utf8), totalBytes: 100))
        let record = PTNetworkCaptureRecord(request: request, response: response,
                                            timing: PTNetworkTiming(startedAt: .now),
                                            source: .urlProtocol)
        let snapshot = gate.map(record)
        let wire = String(data: try JSONEncoder().encode(snapshot), encoding: .utf8)!
        XCTAssertFalse(wire.contains("raw-secret"))
        XCTAssertFalse(wire.contains("/private/credentials"))
        XCTAssertFalse(wire.contains("/private/123"))
        XCTAssertFalse(wire.contains("bob:password"))
        XCTAssertEqual(snapshot.requestBody.preview?.contains("[REDACTED]"), true)
        XCTAssertNil(snapshot.responseBody?.preview)
        XCTAssertEqual(snapshot.status, 201)
    }

    func testNonJSONAndTruncatedJSONAreFailClosed() {
        let gate = PTStudioPrivacyGate(maximumPreviewBytes: 32)
        let plain = gate.safeBody(.complete(data: Data("bearer-secret".utf8), totalBytes: 13),
                                  mimeType: "text/plain")
        XCTAssertNil(plain.preview)
        let partial = gate.safeBody(.truncated(preview: Data(#"{"token":"secret""#.utf8),
                                              capturedBytes: 17, totalBytes: 100),
                                    mimeType: "application/json")
        XCTAssertNil(partial.preview)
        XCTAssertTrue(partial.truncated)
    }

    func testWireVersionAndCapabilitiesAreExplicit() throws {
        let record = PTStudioEnvelope(sessionID: UUID(), deviceID: UUID(), requestID: nil,
                                      sequence: 1, monotonicTime: 12, source: "ptoolsDebugNetwork",
                                      kind: .capabilities,
                                      payload: PTStudioPayload(capabilities: .current))
        let decoded = try JSONDecoder().decode(PTStudioEnvelope.self, from: JSONEncoder().encode(record))
        XCTAssertEqual(decoded, record)
        XCTAssertEqual(decoded.schemaVersion, 1)
        XCTAssertEqual(decoded.payload.capabilities?.observeWebSocketMessages, .notSupported)
        XCTAssertEqual(decoded.payload.capabilities?.supportsBackgroundSession, .notSupported)
    }

    func testPairedTransportRequiresHTTPSAndValidPin() throws {
        XCTAssertThrowsError(try PTStudioPairingCredentials(bearerToken: "weak", leafCertificateSHA256: Data()))
        let credentials = try PTStudioPairingCredentials(bearerToken: String(repeating: "t", count: 32),
                                                         leafCertificateSHA256: Data(repeating: 1, count: 32))
        XCTAssertThrowsError(try PTStudioHTTPSPushTransport(endpoint: URL(string: "http://localhost:9999/ingest")!,
                                                              credentials: credentials))
    }

    func testMacPairingHexFingerprintAndSchemaV1Batch() throws {
        let hex = String(repeating: "aB", count: 32)
        let token = String(repeating: "x", count: 32)
        let credentials = try PTStudioPairingCredentials(
            bearerToken: token, leafCertificateSHA256Hex: hex
        )
        XCTAssertEqual(credentials.leafCertificateSHA256, Data(repeating: 0xAB, count: 32))
        XCTAssertThrowsError(try PTStudioPairingCredentials(
            bearerToken: token, leafCertificateSHA256Hex: "not-hex"
        ))
        let sessionID = UUID()
        let event = PTStudioEnvelope(
            sessionID: sessionID, deviceID: UUID(), requestID: UUID(),
            sequence: 1, monotonicTime: 12,
            source: "urlProtocol", kind: .recordFinalize
        )
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let payload = try encoder.encode(PTStudioBatch(events: [event]))
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: payload) as? [String: Any])
        XCTAssertEqual(json["schemaVersion"] as? Int, 1)
        let events = try XCTUnwrap(json["events"] as? [[String: Any]])
        XCTAssertEqual(events.first?["kind"] as? String, "recordFinalize")
        XCTAssertEqual(events.first?["sessionID"] as? String, sessionID.uuidString)
        XCTAssertNotNil(events.first?["wallTime"] as? String)
    }

    func testChangeStreamUpsertFinalizeACKAndOptOut() async throws {
        #if DEBUG
        let store = PTNetworkCaptureStore(maxRecords: 10)
        let bridge = PTStudioBridge(store: store)
        let transport = StudioRecordingTransport()
        let initialStatus = await bridge.status()
        XCTAssertFalse(initialStatus.isRunning)
        XCTAssertEqual(initialStatus.deliveryState, .stopped)
        try await bridge.start(using: transport,
                               configuration: .init(isEnabled: true, batchInterval: .milliseconds(10)))
        // The initial zero-delay flush may already have ACKed by this point.
        let startingStatus = await bridge.status()
        XCTAssertTrue(startingStatus.isRunning)
        XCTAssertTrue([PTStudioDeliveryState.awaitingAcknowledgement, .connected]
            .contains(startingStatus.deliveryState))
        let record = PTNetworkCaptureRecord(
            request: PTNetworkRequestSnapshot(url: URL(string: "https://example.org/users?id=3")!),
            timing: PTNetworkTiming(startedAt: .now), source: .urlProtocol)
        _ = await store.insert(record)
        let didFinalize = await store.finalize(id: record.id, response: nil,
                                               timing: PTNetworkTiming(startedAt: record.timing.startedAt, endedAt: .now),
                                               metrics: nil, error: nil, completion: .completed)
        XCTAssertTrue(didFinalize)
        try await Task.sleep(for: .milliseconds(300))
        let events = await transport.allEvents()
        XCTAssertTrue(events.contains { $0.kind == .hello })
        XCTAssertTrue(events.contains { $0.kind == .capabilities })
        XCTAssertEqual(events.filter { $0.kind == .recordFinalize && $0.requestID == record.id }.count, 1)
        let postSendStatus = await bridge.status()
        XCTAssertEqual(postSendStatus.queuedEvents, 0)
        XCTAssertEqual(postSendStatus.deliveryState, .connected)
        XCTAssertEqual(postSendStatus.consecutiveSendFailures, 0)
        await bridge.stop()
        let closed = await transport.isClosed()
        XCTAssertTrue(closed)
        let stoppedStatus = await bridge.status()
        XCTAssertFalse(stoppedStatus.isRunning)
        XCTAssertEqual(stoppedStatus.deliveryState, .stopped)
        #else
        let bridge = PTStudioBridge(store: PTNetworkCaptureStore())
        do {
            try await bridge.start(using: StudioRecordingTransport(), configuration: .init(isEnabled: true))
            XCTFail("Release must not enable Studio capture")
        } catch PTStudioBridgeError.disabledInRelease {}
        #endif
    }

    func testUnauthorizedPairingIsNotReportedAsConnected() async throws {
        #if DEBUG
        let bridge = PTStudioBridge(store: PTNetworkCaptureStore())
        try await bridge.start(using: StudioUnauthorizedTransport(),
                               configuration: PTStudioBridgeConfiguration(isEnabled: true))
        try await Task.sleep(for: .milliseconds(200))
        let status = await bridge.status()
        XCTAssertEqual(status.deliveryState, .retrying)
        XCTAssertNil(status.lastAcknowledgedSequence)
        XCTAssertGreaterThan(status.consecutiveSendFailures, 0)
        XCTAssertTrue(status.lastSendError?.contains("HTTP 401") == true)
        XCTAssertFalse(status.lastSendError?.contains("Bearer") == true)
        await bridge.stop()
        let stopped = await bridge.status()
        XCTAssertEqual(stopped.deliveryState, .stopped)
        XCTAssertNil(stopped.lastSendError)
        #endif
    }

    func testTLSChallengeFailuresAreNotReportedAsNetworkCancelled() async throws {
        #if DEBUG
        for (failure, expected) in [
            (PTStudioBridgeError.tlsUntrustedCertificate, "Development CA"),
            (PTStudioBridgeError.tlsPinMismatch, "fingerprint mismatch")
        ] {
            let bridge = PTStudioBridge(store: PTNetworkCaptureStore())
            try await bridge.start(
                using: StudioTLSRejectedTransport(failure: failure),
                configuration: PTStudioBridgeConfiguration(isEnabled: true))
            try await Task.sleep(for: .milliseconds(200))
            let status = await bridge.status()
            XCTAssertEqual(status.deliveryState, .retrying)
            XCTAssertNil(status.lastAcknowledgedSequence)
            XCTAssertTrue(status.lastSendError?.contains(expected) == true)
            XCTAssertFalse(status.lastSendError?.contains("-999") == true)
            await bridge.stop()
        }
        #endif
    }

    func testStopLeavesNoPersistentObserver() async throws {
        #if DEBUG
        let store = PTNetworkCaptureStore()
        let bridge = PTStudioBridge(store: store)
        try await bridge.start(using: StudioRecordingTransport(),
                               configuration: .init(isEnabled: true))
        await bridge.stop()
        try await Task.sleep(for: .milliseconds(100))
        let subscriberCount = await store.activeChangeSubscriberCount()
        XCTAssertEqual(subscriberCount, 0)
        #endif
    }
}
