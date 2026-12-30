#if os(iOS) && DEBUG
import Foundation
import UIKit
import Darwin
#if SWIFT_PACKAGE
import PToolsUIFoundation
import PToolsStudioProtocolCore
import PToolsDebugInspectorCore
import PToolsDebugInspectorUI
import PToolsDebugInspectorRuntime
import PToolsDebugStorageCore
import PToolsDebugRuntime
#endif

/// Opt-in Debug-only diagnostics. This is independent of the established
/// read-only Network schema-v1 Bridge. No method evaluates arbitrary code.
@MainActor
public final class PTStudioDiagnosticAgent {
    public static let shared = PTStudioDiagnosticAgent()

    private struct Edit {
        let receipt: PTDebugInspectorMutationReceipt
    }
    private var worker: Task<Void, Never>?
    private var client: PTStudioDiagnosticHTTPSClient?
    private var activePeerID: String?
    private var activeSessionID: UUID?
    private var lifecycleGeneration: UInt64 = 0
    private let inspectorRuntime = PTDebugInspectorRuntime()
    private var highlightOwnerID = UUID()
    private var edits: [Edit] = []
    private var logs: [String] = []
    private var lastRemoteSnapshot: PTDebugInspectorSnapshot?
    private var lastRemoteSnapshotTime: TimeInterval = 0
    private var lastRemoteSnapshotIncludedPreview = false
    private var lastRemoteSnapshotRevision: UInt64 = 0
    private init() {}

    private enum RemoteCapability {
        case diagnostics
        case preview
        case highlight
        case editing
    }

    /// Enables only after the developer has opted in and paired this exact Mac.
    /// Call after onBridgeStarted and when the Debug consent switch changes.
    public func startIfAuthorized() async {
        lifecycleGeneration &+= 1
        let generation = lifecycleGeneration
        guard UserDefaults.standard.bool(forKey: "PTStudio.diagnosticsEnabled"),
              let peer = PTStudioAutoConnectionManager.shared.currentPeer,
              let credentials = PTStudioPairingKeychain.load(account: peer.id),
              let endpoint = peer.endpoint,
              let sessionID = await PTStudioBridge.shared.diagnosticSessionID() else {
            guard generation == lifecycleGeneration else { return }
            await stopResources()
            return
        }
        guard generation == lifecycleGeneration else { return }
        if activePeerID == peer.id, activeSessionID == sessionID, worker != nil { return }
        await stopResources()
        guard generation == lifecycleGeneration,
              let scene = authorizedScene() else {
            return
        }
        inspectorRuntime.start(scene: scene)
        highlightOwnerID = UUID()
        inspectorRuntime.highlightHandler = { [weak self] view in
            guard let self else { return }
            PTDebugInspectorHighlight.show(view, ownerID: self.highlightOwnerID)
        }
        do {
            let client = try PTStudioDiagnosticHTTPSClient(endpoint: endpoint, credentials: credentials)
            self.client = client
            activePeerID = peer.id
            activeSessionID = sessionID
            worker = Task { [weak self] in
                guard let self else { return }
                var failures = 0
                while !Task.isCancelled {
                    guard self.isCurrent(generation: generation, peerID: peer.id,
                                        sessionID: sessionID, client: client) else { return }
                    if UIApplication.shared.applicationState != .active {
                        do { try await Task.sleep(for: .seconds(2)) } catch { return }
                        continue
                    }
                    do {
                        let commands = try await client.poll(sessionID: sessionID)
                        guard self.isCurrent(generation: generation, peerID: peer.id,
                                            sessionID: sessionID, client: client) else { return }
                        failures = 0
                        for command in commands {
                            if Task.isCancelled { return }
                            let response = await self.execute(command, sessionID: sessionID,
                                                              generation: generation)
                            guard self.isCurrent(generation: generation, peerID: peer.id,
                                                sessionID: sessionID, client: client) else { return }
                            try await client.reply(response)
                        }
                    } catch {
                        // Bounded reconnect backoff instead of hammering a failed TLS endpoint.
                        failures = min(failures + 1, 5)
                        let backoff = Double(1 << failures)
                        do { try await Task.sleep(for: .seconds(backoff)) } catch { return }
                    }
                    // Successful long polls already wait on the server.
                    if Task.isCancelled { return }
                }
            }
        } catch {
            guard generation == lifecycleGeneration else { return }
            await stopResources()
        }
    }

    public func stop() async {
        lifecycleGeneration &+= 1
        await stopResources()
    }

    private func stopResources() async {
        worker?.cancel()
        worker = nil
        let previous = client
        client = nil
        activePeerID = nil
        activeSessionID = nil
        inspectorRuntime.highlightHandler = nil
        inspectorRuntime.stop()
        PTDebugInspectorHighlight.stop(ownerID: highlightOwnerID)
        edits.removeAll()
        lastRemoteSnapshot = nil
        lastRemoteSnapshotTime = 0
        lastRemoteSnapshotIncludedPreview = false
        lastRemoteSnapshotRevision = 0
        await PTInstrumentRecorder.shared.releaseStudioSamplerIfOwned()
        await previous?.close()
    }

    private func authorizedScene() -> UIWindowScene? {
        let scenes = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .filter {
                $0.activationState == .foregroundActive ||
                $0.activationState == .foregroundInactive
            }
        // A remote session is not allowed to guess between two foreground
        // scenes. The host must first present exactly one explicit scope.
        return scenes.count == 1 ? scenes[0] : nil
    }

    private func isCurrent(generation: UInt64, peerID: String,
                           sessionID: UUID,
                           client: PTStudioDiagnosticHTTPSClient) -> Bool {
        lifecycleGeneration == generation && activePeerID == peerID &&
        activeSessionID == sessionID && self.client === client &&
        inspectorRuntime.isRunning
    }

    /// Explicit logging integration point; no intercept of NSLog or os_log.
    public func recordLog(_ message: String) {
        guard UserDefaults.standard.bool(forKey: "PTStudio.diagnosticsEnabled") else { return }
        let value = PTStudioDiagnosticPrivacy.scrub(String(message.prefix(180)))
        guard !value.isEmpty else { return }
        logs.append(value)
        if logs.count > 200 { logs.removeFirst(logs.count - 200) }
    }

    private func execute(_ command: PTStudioDiagnosticCommand,
                         sessionID: UUID,
                         generation: UInt64) async -> PTStudioDiagnosticReply {
        guard lifecycleGeneration == generation, activeSessionID == sessionID else {
            return reply(command, sessionID: sessionID, success: false, message: "Session superseded")
        }
        guard command.schemaVersion == 2, command.sessionID == sessionID,
              isAllowed(.diagnostics) else {
            return reply(command, sessionID: sessionID, success: false, message: "Not authorized")
        }
        if let requestedScene = command.sceneIdentifier,
           requestedScene != inspectorRuntime.sceneIdentifier {
            return reply(command, sessionID: sessionID, success: false,
                         message: "Scene scope mismatch")
        }
        switch (command.domain, command.operation) {
        case (.inspector, "snapshot"):
            let previewEnabled = isAllowed(.preview)
            let now = ProcessInfo.processInfo.systemUptime
            let canReuse = lastRemoteSnapshot != nil &&
                previewEnabled == lastRemoteSnapshotIncludedPreview &&
                now - lastRemoteSnapshotTime < 0.08
            let snapshot: PTDebugInspectorSnapshot?
            if canReuse {
                snapshot = lastRemoteSnapshot
            } else {
                let envelope = await inspectorRuntime.snapshotLatestEnvelope(options: .init(
                    maxNodes: 900,
                    maxDepth: 20,
                    maxPreviewCount: previewEnabled ? 1 : 0,
                    maxPreviewBytes: 120_000))
                snapshot = envelope?.snapshot
                if let envelope {
                    lastRemoteSnapshot = envelope.snapshot
                    lastRemoteSnapshotTime = now
                    lastRemoteSnapshotIncludedPreview = previewEnabled
                    lastRemoteSnapshotRevision = envelope.revision
                }
            }
            guard let snapshot else {
                return reply(command, sessionID: sessionID, success: false, message: "Snapshot superseded")
            }
            let tree = snapshot.nodes.map(wireEntry)
            let snapshotRevision = lastRemoteSnapshotRevision
            // A snapshot still traverses the current UI on MainActor, but unchanged
            // trees avoid JSON image/attribute transfer and Mac list invalidation.
            guard !previewEnabled,
                  let digest = PTDebugInspectorSnapshotSignature.fingerprint(snapshot: snapshot) else {
                return reply(command, sessionID: sessionID,
                             snapshotRevision: snapshotRevision,
                             entries: tree)
            }
            if command.arguments["knownFingerprint"] == digest {
                return reply(command, sessionID: sessionID,
                             message: "unchanged:" + digest,
                             snapshotRevision: snapshotRevision)
            }
            return reply(command, sessionID: sessionID,
                         message: "fingerprint:" + digest,
                         snapshotRevision: snapshotRevision,
                         entries: tree)
        case (.inspector, "highlight"):
            guard isAllowed(.highlight), UIApplication.shared.applicationState == .active else {
                return reply(command, sessionID: sessionID, success: false,
                             message: "Highlight not authorized")
            }
            guard let revision = requiredSnapshotRevision(from: command),
                  revision == inspectorRuntime.snapshotRevision else {
                return reply(command, sessionID: sessionID, success: false,
                             message: "Snapshot revision required or expired")
            }
            guard let view = inspectorRuntime.registry.view(for: command.targetID ?? "") else {
                return reply(command, sessionID: sessionID, success: false, message: "View expired")
            }
            guard inspectorRuntime.registry.isMemberOfLatestSnapshot(command.targetID ?? "") else {
                return reply(command, sessionID: sessionID, success: false, message: "View is outside the latest snapshot")
            }
            highlight(view)
            return reply(command, sessionID: sessionID, message: "Highlighted")
        case (.inspector, "setHidden"), (.inspector, "setAlpha"):
            guard isAllowed(.editing),
                  let targetID = command.targetID,
                  let revision = requiredSnapshotRevision(from: command),
                  let expectedValue = command.arguments["expectedValue"] else {
                return reply(command, sessionID: sessionID, success: false,
                             message: "Editing disabled or snapshot version missing")
            }
            guard let rawValue = command.arguments["value"] else {
                return reply(command, sessionID: sessionID, success: false, message: "Invalid value")
            }
            let property: PTDebugInspectorMutationProperty =
                command.operation == "setHidden" ? .isHidden : .alpha
            do {
                let receipt = try inspectorRuntime.applyMutation(
                    sessionID: sessionID, nodeID: targetID,
                    snapshotRevision: revision, property: property,
                    value: rawValue, expectedCurrentValue: expectedValue)
                edits.append(Edit(receipt: receipt))
                if edits.count > 20 { edits.removeFirst(edits.count - 20) }
                return reply(command, sessionID: sessionID, message: "Applied (Debug only)")
            } catch let error as PTDebugInspectorMutationError {
                return reply(command, sessionID: sessionID, success: false,
                             message: error.rawValue)
            } catch {
                return reply(command, sessionID: sessionID, success: false,
                             message: "Mutation rejected")
            }
        case (.inspector, "undo"):
            guard isAllowed(.editing) else {
                return reply(command, sessionID: sessionID, success: false, message: "Nothing to undo")
            }
            do {
                _ = try inspectorRuntime.undoLastMutation(
                    sessionID: sessionID, expectedNodeID: command.targetID)
                return reply(command, sessionID: sessionID, message: "Restored")
            } catch let error as PTDebugInspectorMutationError {
                return reply(command, sessionID: sessionID, success: false,
                             message: error.rawValue)
            } catch {
                return reply(command, sessionID: sessionID, success: false,
                             message: "Undo rejected")
            }
        case (.storage, "list"), (.database, "list"):
            let databasesOnly = command.domain == .database
            let records = await Task.detached(priority: .utility) {
                PTDebugFileInventory.list(databasesOnly: databasesOnly)
            }.value
            let converted = records.map {
                PTStudioDiagnosticEntry(id: $0.id, kind: $0.kind,
                    name: PTStudioDiagnosticPrivacy.scrub($0.name),
                    detail: $0.source,
                    attributes: ["bytes": String($0.byteCount),
                                 "directory": String($0.isDirectory)])
            }
            return reply(command, sessionID: sessionID, entries: converted)
        case (.defaults, "list"):
            let records = await Task.detached(priority: .utility) {
                PTDebugDefaultsInventory.list()
            }.value
            let converted = records.map {
                PTStudioDiagnosticEntry(id: "default-" + $0.key, kind: "UserDefaults",
                    name: $0.key, detail: "Value withheld by default",
                    attributes: ["type": $0.type])
            }
            return reply(command, sessionID: sessionID, entries: converted)
        case (.logging, "snapshot"):
            let data = logs.enumerated().map { idx, message in
                PTStudioDiagnosticEntry(id: "log-\(idx)", kind: "log",
                    name: "Log \(idx + 1)", detail: message)
            }
            return reply(command, sessionID: sessionID, entries: data)
        case (.performance, "snapshot"):
            return reply(command, sessionID: sessionID, entries: await performanceInventory())
        default:
            return reply(command, sessionID: sessionID, success: false, message: "Unsupported operation")
        }
    }

    private func reply(_ command: PTStudioDiagnosticCommand, sessionID: UUID,
                       success: Bool = true, message: String? = nil,
                       snapshotRevision: UInt64? = nil,
                       entries: [PTStudioDiagnosticEntry] = []) -> PTStudioDiagnosticReply {
        PTStudioDiagnosticPrivacy.sanitize(
            PTStudioDiagnosticReply(id: command.id, sessionID: sessionID,
                                    success: success, sceneIdentifier: inspectorRuntime.sceneIdentifier, message: message,
                                    snapshotRevision: snapshotRevision,
                                    entries: Array(entries.prefix(1200))))
    }

    private func requiredSnapshotRevision(from command: PTStudioDiagnosticCommand) -> UInt64? {
        guard let raw = command.arguments["snapshotRevision"],
              let revision = UInt64(raw), revision > 0 else { return nil }
        return revision
    }

    private func isAllowed(_ capability: RemoteCapability) -> Bool {
        let defaults = UserDefaults.standard
        // The local opt-in switch is necessary but not sufficient: a command
        // is only valid while the exact paired peer and its HTTPS client are
        // still alive. This keeps a stale queued command from becoming a
        // local-only Inspector permission.
        guard defaults.bool(forKey: "PTStudio.diagnosticsEnabled"),
              activePeerID != nil,
              activeSessionID != nil,
              client != nil,
              inspectorRuntime.isRunning else { return false }
        switch capability {
        case .diagnostics:
            return true
        case .preview:
            return defaults.bool(forKey: "PTStudio.previewEnabled")
        case .highlight:
            return true
        case .editing:
            return defaults.bool(forKey: "PTStudio.editingEnabled")
        }
    }

    private func wireEntry(_ node: PTDebugInspectorNode) -> PTStudioDiagnosticEntry {
        PTDebugInspectorWireMapper.entry(from: node)
    }

    private func highlight(_ view: UIView) {
        inspectorRuntime.highlight(view)
    }

    private func performanceInventory() async -> [PTStudioDiagnosticEntry] {
        let recorder = PTInstrumentRecorder.shared
        recorder.startStudioSamplerIfNeeded()
        let latestValues = await recorder.session?.latestSamples(for: [.fps, .cpu, .memory]) ?? [:]
        func latest(_ kind: PTInstrumentKind) -> Double? {
            latestValues[kind]?.value
        }
        let process = ProcessInfo.processInfo
        let cpu = latest(.cpu)
        let fps = latest(.fps)
        let memory = latest(.memory)
        return [
            PTStudioDiagnosticEntry(id: "cpu", kind: "performance",
                name: "Process CPU", detail: cpu.map { String(format: "%.1f%%", $0) } ?? "Sampling…"),
            PTStudioDiagnosticEntry(id: "fps", kind: "performance",
                name: "Observed display FPS", detail: fps.map { String(format: "%.1f", $0) } ?? "Sampling…"),
            PTStudioDiagnosticEntry(id: "memory", kind: "performance",
                name: "Resident memory", detail: memory.map { String(format: "%.1f MB", $0) } ?? "Sampling…"),
            PTStudioDiagnosticEntry(id: "uptime", kind: "performance",
                name: "System uptime", detail: String(format: "%.1f s", process.systemUptime)),
            PTStudioDiagnosticEntry(id: "thermal", kind: "performance",
                name: "Thermal state", detail: String(describing: process.thermalState)),
            PTStudioDiagnosticEntry(id: "cores", kind: "performance",
                name: "Active processors", detail: String(process.activeProcessorCount))
        ]
    }
}
#endif
