// One explicit, scene-independent consumer of the existing PTNetworkCaptureStore.
import Foundation
#if SWIFT_PACKAGE
import PToolsDebugNetworkCore
#endif

public struct PTStudioBridgeConfiguration: Sendable {
    public var isEnabled: Bool
    public var maximumQueuedEvents: Int
    public var maximumPendingRequests: Int
    public var maximumBatchCount: Int
    public var batchInterval: Duration
    public var privacy: PTStudioPrivacyGate

    public init(isEnabled: Bool = false,
                maximumQueuedEvents: Int = 512,
                maximumPendingRequests: Int = 512,
                maximumBatchCount: Int = 24,
                batchInterval: Duration = .milliseconds(150),
                privacy: PTStudioPrivacyGate = .init()) {
        self.isEnabled = isEnabled
        self.maximumQueuedEvents = max(32, min(maximumQueuedEvents, 2048))
        self.maximumPendingRequests = max(32, min(maximumPendingRequests, 2048))
        self.maximumBatchCount = max(1, min(maximumBatchCount, 24))
        self.batchInterval = batchInterval
        self.privacy = privacy
    }


}

/// A running bridge is not necessarily connected: only an ACK proves delivery.
public enum PTStudioDeliveryState: String, Sendable, Equatable {
    case stopped, awaitingAcknowledgement, connected, retrying
}

public struct PTStudioBridgeStatus: Sendable, Equatable {
    public let isRunning: Bool
    public let queuedEvents: Int
    public let pendingRequests: Int
    public let droppedEvents: UInt64
    public let lastAcknowledgedSequence: UInt64?
    public let deliveryState: PTStudioDeliveryState
    public let consecutiveSendFailures: Int
    public let requiresResync: Bool
    /// Sanitized diagnostic; never includes tokens, bodies, or full URLs.
    public let lastSendError: String?
}

public actor PTStudioBridge {
    public static let shared = PTStudioBridge()
    private let store: PTNetworkCaptureStore
    private var transport: (any PTStudioTransport)?
    private var streamTask: Task<Void, Never>?
    private var flushTask: Task<Void, Never>?
    private var heartbeatTask: Task<Void, Never>?
    private var config = PTStudioBridgeConfiguration()
    private var sessionID = UUID()
    private var deviceID = UUID() // Ephemeral; never IDFV, IDFA, serial number or hardware identity.
    private var transportIdentity: UUID?
    private var nextSequence: UInt64 = 0
    private var lastAck: UInt64?
    private var droppedEvents: UInt64 = 0
    private var isSending = false
    private var retryExponent = 0
    private var consecutiveSendFailures = 0
    private var lastSendError: String?
    private var generation: UInt64 = 0
    private var resyncRequired = false
    private var queue: [PTStudioEnvelope] = []
    private var pending: [UUID: PTStudioMessageKind] = [:]
    private var pendingOrder: [UUID] = []
    private var flushToken: UUID?
    private var activeBatchToken: UUID?

    public init(store: PTNetworkCaptureStore = .shared) {
        self.store = store
    }

    /// Same ephemeral session used by the authenticated Network Bridge ACKs.
    /// Not a device identifier and never persisted.
    public func diagnosticSessionID() -> UUID? {
        transport == nil ? nil : sessionID
    }

    public func status() -> PTStudioBridgeStatus {
        let state: PTStudioDeliveryState
        if transport == nil {
            state = .stopped
        } else if consecutiveSendFailures > 0 {
            state = .retrying
        } else {
            state = lastAck == nil ? .awaitingAcknowledgement : .connected
        }
        return PTStudioBridgeStatus(isRunning: transport != nil,
                                    queuedEvents: queue.count, pendingRequests: pending.count,
                                    droppedEvents: droppedEvents, lastAcknowledgedSequence: lastAck,
                                    deliveryState: state,
                                    consecutiveSendFailures: consecutiveSendFailures,
                                    requiresResync: resyncRequired, lastSendError: lastSendError)
    }

    /// Call only after a user explicitly switches on diagnostics in a Debug build.
    /// This never turns on capture, alters URLSession or installs a URLProtocol.
    public func start(using transport: any PTStudioTransport,
                      configuration: PTStudioBridgeConfiguration) async throws {
        #if !DEBUG
        throw PTStudioBridgeError.disabledInRelease
        #else
        guard configuration.isEnabled else { throw PTStudioBridgeError.disabledInRelease }
        guard self.transport == nil else { throw PTStudioBridgeError.alreadyRunning }
        generation &+= 1
        let startGeneration = generation
        let startTransportIdentity = UUID()
        self.config = configuration
        self.transport = transport
        self.transportIdentity = startTransportIdentity
        sessionID = UUID()
        deviceID = UUID()
        nextSequence = 0
        lastAck = nil
        droppedEvents = 0
        retryExponent = 0
        consecutiveSendFailures = 0
        lastSendError = nil
        resyncRequired = false
        queue.removeAll()
        pending.removeAll()
        pendingOrder.removeAll()

        // Register before the initial snapshot; any overlap is coalesced by requestID.
        let changes = await store.changes(bufferingNewest: configuration.maximumPendingRequests * 2)
        guard isCurrent(generation: startGeneration, transportID: startTransportIdentity) else { return }
        enqueue(kind: .hello, payload: .init(message: "ptools-debug-studio/1"))
        enqueue(kind: .capabilities, payload: .init(capabilities: .current))
        for record in await store.records() {
            guard isCurrent(generation: startGeneration, transportID: startTransportIdentity) else { return }
            mark(record.id, kind: record.phase == .finalized ? .recordFinalize : .recordUpsert)
        }
        streamTask = Task { [weak self, startGeneration, startTransportIdentity] in
            for await change in changes {
                if Task.isCancelled { break }
                await self?.consume(change,
                                    generation: startGeneration,
                                    transportID: startTransportIdentity)
            }
        }
        heartbeatTask = Task { [weak self, startGeneration, startTransportIdentity] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(30))
                if Task.isCancelled { break }
                await self?.heartbeat(generation: startGeneration,
                                      transportID: startTransportIdentity)
            }
        }
        scheduleFlush(after: .zero,
                      generation: startGeneration,
                      transportID: startTransportIdentity)
        #endif
    }

    public func stop() async {
        generation &+= 1
        let previous = transport
        transport = nil
        transportIdentity = nil
        streamTask?.cancel()
        streamTask = nil
        flushTask?.cancel()
        flushTask = nil
        heartbeatTask?.cancel()
        heartbeatTask = nil
        queue.removeAll()
        pending.removeAll()
        pendingOrder.removeAll()
        isSending = false
        flushToken = nil
        activeBatchToken = nil
        retryExponent = 0
        consecutiveSendFailures = 0
        lastSendError = nil
        resyncRequired = false
        await previous?.close()
    }

    private func isCurrent(generation expectedGeneration: UInt64,
                           transportID expectedTransportID: UUID) -> Bool {
        expectedGeneration == generation
            && transport != nil
            && transportIdentity == expectedTransportID
    }

    private func heartbeat(generation expectedGeneration: UInt64,
                           transportID expectedTransportID: UUID) {
        guard isCurrent(generation: expectedGeneration, transportID: expectedTransportID) else { return }
        enqueue(kind: .heartbeat)
        scheduleFlush(after: .zero,
                      generation: expectedGeneration,
                      transportID: expectedTransportID)
    }

    private func consume(_ change: PTNetworkCaptureChange,
                         generation expectedGeneration: UInt64,
                         transportID expectedTransportID: UUID) async {
        guard isCurrent(generation: expectedGeneration, transportID: expectedTransportID) else { return }
        switch change {
        case .inserted(let id), .updated(let id):
            if let record = await store.record(id: id) {
                guard isCurrent(generation: expectedGeneration, transportID: expectedTransportID) else { return }
                mark(id, kind: record.phase == .finalized ? .recordFinalize : .recordUpsert)
            }
        case .removed(let id):
            await materializePending(generation: expectedGeneration,
                                     transportID: expectedTransportID)
            guard isCurrent(generation: expectedGeneration, transportID: expectedTransportID) else { return }
            enqueue(kind: .recordDelete, requestID: id)
        case .reset:
            requestResync(clearPending: true)
        case .resyncRequired:
            requestResync(clearPending: true)
        }
        scheduleFlush(after: config.batchInterval,
                      generation: expectedGeneration,
                      transportID: expectedTransportID)
    }

    private func mark(_ id: UUID, kind: PTStudioMessageKind) {
        guard transport != nil else { return }
        if let prior = pending[id] {
            // A finalize must not be replaced by an older upsert notification.
            if prior == .recordFinalize { return }
            pending[id] = kind
        } else {
            if pendingOrder.count >= config.maximumPendingRequests {
                let evicted = pendingOrder.removeFirst()
                pending.removeValue(forKey: evicted)
                droppedEvents &+= 1
                resyncRequired = true
            }
            pending[id] = kind
            pendingOrder.append(id)
        }
    }

    private func materializePending(generation expectedGeneration: UInt64,
                                    transportID expectedTransportID: UUID,
                                    batchToken: UUID? = nil) async {
        guard isCurrent(generation: expectedGeneration, transportID: expectedTransportID),
              batchToken == nil || activeBatchToken == batchToken else { return }
        let ids = pendingOrder
        pendingOrder.removeAll(keepingCapacity: true)
        for id in ids {
            guard isCurrent(generation: expectedGeneration, transportID: expectedTransportID),
                  batchToken == nil || activeBatchToken == batchToken else { return }
            guard let kind = pending.removeValue(forKey: id) else { continue }
            guard let record = await store.record(id: id) else {
                droppedEvents &+= 1
                continue
            }
            guard isCurrent(generation: expectedGeneration, transportID: expectedTransportID),
                  batchToken == nil || activeBatchToken == batchToken else { return }
            // The final privacy gate runs before enqueue, encoding, logs, or transmission.
            let snapshot = config.privacy.map(record)
            enqueue(kind: kind, requestID: id, source: record.source.rawValue,
                    payload: PTStudioPayload(record: snapshot))
        }
    }

    private func enqueue(kind: PTStudioMessageKind, requestID: UUID? = nil,
                         source: String = "ptoolsDebugNetwork",
                         payload: PTStudioPayload = .init()) {
        nextSequence &+= 1
        queue.append(PTStudioEnvelope(sessionID: sessionID, deviceID: deviceID,
                                      requestID: requestID, sequence: nextSequence,
                                      monotonicTime: ProcessInfo.processInfo.systemUptime,
                                      source: source, kind: kind, payload: payload))
        if queue.count > config.maximumQueuedEvents {
            // Gaps are observable through session sequence numbers and status.droppedEvents.
            let removed = queue.count - config.maximumQueuedEvents
            queue.removeFirst(removed)
            droppedEvents &+= UInt64(removed)
            resyncRequired = true
        }
    }

    private func scheduleFlush(after delay: Duration,
                               generation expectedGeneration: UInt64,
                               transportID expectedTransportID: UUID) {
        guard isCurrent(generation: expectedGeneration, transportID: expectedTransportID),
              flushTask == nil else { return }
        let token = UUID()
        flushToken = token
        flushTask = Task { [weak self, token, expectedGeneration, expectedTransportID] in
            try? await Task.sleep(for: delay)
            if Task.isCancelled { return }
            await self?.flush(generation: expectedGeneration,
                              transportID: expectedTransportID,
                              token: token)
        }
    }

    private func flush(generation expectedGeneration: UInt64,
                       transportID expectedTransportID: UUID,
                       token: UUID) async {
        guard flushToken == token else { return }
        flushTask = nil
        flushToken = nil
        guard isCurrent(generation: expectedGeneration, transportID: expectedTransportID), !isSending else { return }
        let sendingGeneration = generation
        let batchToken = UUID()
        activeBatchToken = batchToken
        prepareResyncIfNeeded()
        isSending = true
        if !resyncRequired {
            // Claim the unique send slot before awaiting the store. A change
            // notification may arrive while records are materialized, but it
            // cannot start a second send or invalidate this batch owner.
            await materializePending(generation: expectedGeneration,
                                     transportID: expectedTransportID,
                                     batchToken: batchToken)
        }
        guard isCurrent(generation: sendingGeneration, transportID: expectedTransportID),
              activeBatchToken == batchToken,
              let transport,
              !queue.isEmpty else {
            if isCurrent(generation: sendingGeneration, transportID: expectedTransportID),
               activeBatchToken == batchToken {
                activeBatchToken = nil
                isSending = false
            }
            return
        }
        let batch = Array(queue.prefix(config.maximumBatchCount))
        do {
            let acknowledgement = try await transport.send(batch)
            guard acknowledgement.schemaVersion == PTStudioEnvelope.currentSchemaVersion,
                  acknowledgement.sessionID == sessionID,
                  acknowledgement.acceptedSequence == batch[batch.count - 1].sequence,
                  acknowledgement.acceptedSequence >= batch[0].sequence,
                  lastAck == nil || acknowledgement.acceptedSequence > lastAck! else {
                throw PTStudioBridgeError.invalidAcknowledgement
            }
            // A stopped or restarted bridge must never mutate the new session.
            guard isCurrent(generation: sendingGeneration, transportID: expectedTransportID),
                  activeBatchToken == batchToken else { return }
            // While the actor was awaiting the network, reset could have intervened.
            if self.transport != nil,
               Array(queue.prefix(batch.count)).map(\.eventID) == batch.map(\.eventID) {
                queue.removeFirst(batch.count)
                lastAck = acknowledgement.acceptedSequence
            }
            let sentReset = batch.contains { $0.kind == .sessionReset }
            if sentReset {
                resyncRequired = false
                let records = await store.records()
                guard isCurrent(generation: sendingGeneration, transportID: expectedTransportID),
                      activeBatchToken == batchToken else { return }
                for record in records {
                    mark(record.id, kind: record.phase == .finalized ? .recordFinalize : .recordUpsert)
                }
            }
            retryExponent = 0
            consecutiveSendFailures = 0
            lastSendError = nil
            activeBatchToken = nil
            isSending = false
            if !queue.isEmpty || !pending.isEmpty {
                scheduleFlush(after: .zero,
                              generation: sendingGeneration,
                              transportID: expectedTransportID)
            }
        } catch {
            guard isCurrent(generation: sendingGeneration, transportID: expectedTransportID),
                  activeBatchToken == batchToken else { return }
            activeBatchToken = nil
            isSending = false
            guard self.transport != nil else { return }
            requestResync(clearPending: false)
            retryExponent = min(retryExponent + 1, 5)
            consecutiveSendFailures = min(consecutiveSendFailures + 1, Int.max - 1)
            lastSendError = Self.safeDiagnostic(for: error)
            // Retain the same eventIDs and sequences across retries for deduplication.
            scheduleFlush(after: .seconds(1 << retryExponent),
                          generation: sendingGeneration,
                          transportID: expectedTransportID)
        }
    }

    private func requestResync(clearPending: Bool) {
        let abandoned = queue.count + (clearPending ? pending.count : 0)
        droppedEvents &+= UInt64(abandoned)
        queue.removeAll(keepingCapacity: true)
        if clearPending {
            pending.removeAll(keepingCapacity: true)
            pendingOrder.removeAll(keepingCapacity: true)
        }
        resyncRequired = true
        enqueueSessionReset()
    }

    private func prepareResyncIfNeeded() {
        guard resyncRequired,
              !queue.contains(where: { $0.kind == .sessionReset }) else { return }
        requestResync(clearPending: false)
    }

    private func enqueueSessionReset() {
        nextSequence &+= 1
        queue.append(PTStudioEnvelope(
            sessionID: sessionID,
            deviceID: deviceID,
            requestID: nil,
            sequence: nextSequence,
            monotonicTime: ProcessInfo.processInfo.systemUptime,
            source: "ptoolsDebugNetwork",
            kind: .sessionReset,
            payload: PTStudioPayload(message: "authoritative snapshot required",
                                     droppedEvents: droppedEvents)))
        if queue.count > config.maximumQueuedEvents {
            queue.removeFirst(queue.count - config.maximumQueuedEvents)
        }
    }
    private static func safeDiagnostic(for error: Error) -> String {
        if let failure = error as? PTStudioBridgeError {
            switch failure {
            case .serverStatus(401): return "HTTP 401: pairing token rejected. Confirm or re-pair in Studio."
            case .serverStatus(400): return "HTTP 400: collector rejected the event schema."
            case .serverStatus(let status): return "Collector returned HTTP \(status)."
            case .tlsUntrustedCertificate: return "TLS certificate is not trusted. Install and fully trust the Studio Development CA on this iPhone."
            case .tlsPinMismatch: return "TLS leaf fingerprint mismatch. Compare Studio's current fingerprint and approve pairing again."
            case .invalidAcknowledgement: return "Collector ACK was invalid; requesting a bounded resync."
            case .transportRejected: return "Collector rejected the request."
            default: return "Bridge setup failed."
            }
        }
        let nsError = error as NSError
        if nsError.domain == NSURLErrorDomain {
            switch nsError.code {
            case -1202, -1200: return "TLS trust failed. Trust the Studio Development CA and confirm the leaf pin."
            case -1003: return "Mac hostname could not be resolved; check Bonjour and Wi-Fi."
            case -1004: return "Mac TLS port unavailable; check Bridge listener and firewall."
            case -1001: return "Mac Bridge timed out."
            case -1009: return "iPhone network is unavailable."
            case -999: return "Bridge request was cancelled. Check app foreground refresh, network changes, or a manually stopped session."
            default: return "Network error \(nsError.code) during secure Studio transport."
            }
        }
        return "Secure Studio transport error (\(nsError.domain), code \(nsError.code))."
    }

}
