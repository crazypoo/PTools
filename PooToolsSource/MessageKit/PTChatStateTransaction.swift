import Foundation

public enum PTChatMessageWindowPolicy: Sendable, Equatable {
    case unbounded
    case keepLast(Int)
    case keepAroundVisible(maximum: Int)

    public var maximum: Int? {
        switch self {
        case .unbounded: return nil
        case .keepLast(let value), .keepAroundVisible(let value): return max(0, value)
        }
    }
}

public struct PTChatMessageAnchor: Sendable, Equatable {
    public let stableID: String
    public let offset: Double
    public init(stableID: String, offset: Double = 0) {
        self.stableID = stableID
        self.offset = offset.isFinite ? offset : 0
    }
}

public struct PTChatMessageWindowPlan: Sendable, Equatable {
    public let retained: [PTChatMessageValue]
    public let dropped: [PTChatMessageValue]
    public let anchor: PTChatMessageAnchor?

    public init(retained: [PTChatMessageValue], dropped: [PTChatMessageValue], anchor: PTChatMessageAnchor?) {
        self.retained = retained
        self.dropped = dropped
        self.anchor = anchor
    }
}

/// Windowing is opt-in and returns a host-readable plan. MessageKit never
/// silently trims its existing `chatDataArr`.
public enum PTChatMessageWindowPlanner {
    public static func plan(messages: [PTChatMessageValue], policy: PTChatMessageWindowPolicy,
                            visibleIDs: Set<String> = [], pendingIDs: Set<String> = [],
                            anchor: PTChatMessageAnchor? = nil) -> PTChatMessageWindowPlan {
        guard let maximum = policy.maximum, maximum < messages.count else {
            return PTChatMessageWindowPlan(retained: messages, dropped: [], anchor: anchor)
        }
        var required = Set(visibleIDs).union(pendingIDs)
        if let anchor { required.insert(anchor.stableID) }
        var retained = messages.filter { required.contains($0.identity.stableID) }
        if retained.count < maximum {
            for message in messages.reversed() where !retained.contains(message) {
                retained.insert(message, at: 0)
                if retained.count == maximum { break }
            }
        }
        // Required rows are never dropped, so a caller may receive more than
        // the requested nominal window when visible/pending rows exceed it.
        let retainedIDs = Set(retained.map { $0.identity.stableID })
        let dropped = messages.filter { !retainedIDs.contains($0.identity.stableID) }
        return PTChatMessageWindowPlan(retained: retained, dropped: dropped, anchor: anchor)
    }
}

public struct PTChatReconnectEvent: Sendable, Equatable {
    public let identity: PTChatMessageIdentity
    public let source: PTChatMessageValueSource
    public let terminal: Bool
    public init(identity: PTChatMessageIdentity, source: PTChatMessageValueSource, terminal: Bool = false) {
        self.identity = identity
        self.source = source
        self.terminal = terminal
    }
}

public struct PTChatReconnectAdmission: Sendable, Equatable {
    public let accepted: [PTChatReconnectEvent]
    public let requestCatchUp: Bool
    public let ignored: Int
    public init(accepted: [PTChatReconnectEvent], requestCatchUp: Bool, ignored: Int) {
        self.accepted = accepted
        self.requestCatchUp = requestCatchUp
        self.ignored = ignored
    }
}

/// Admission only coordinates local pending/terminal state. The host still
/// owns the socket protocol and backoff policy.
public enum PTChatReconnectAdmissionPolicy {
    public static func admit(existing: [PTChatMessageValue], events: [PTChatReconnectEvent],
                             catchUpAvailable: Bool) -> PTChatReconnectAdmission {
        let pending = Set(existing.filter { $0.sendStatus == .Sending }.map { $0.identity.stableID })
        let terminal = Set(existing.filter { $0.sendStatus != .Sending }.map { $0.identity.stableID })
        var seen = Set<String>()
        var accepted: [PTChatReconnectEvent] = []
        var ignored = 0
        for event in events {
            let id = event.identity.stableID
            guard !id.isEmpty, seen.insert(id).inserted else { ignored += 1; continue }
            if terminal.contains(id) && event.source == .live { ignored += 1; continue }
            if pending.contains(id) && event.terminal && event.source == .history {
                accepted.append(event)
            } else if !event.terminal || event.source != .history || !pending.contains(id) {
                accepted.append(event)
            } else { ignored += 1 }
        }
        return PTChatReconnectAdmission(accepted: accepted,
                                        requestCatchUp: catchUpAvailable && events.isEmpty,
                                        ignored: ignored)
    }
}

public enum PTChatStateChange: Sendable {
    case receipt(PTChatReadReceipt, authoritative: Bool = false)
    case send(PTChatMessageStatus, attempt: UInt64)
    case delivery(PTChatDeliveryStatus, authoritative: Bool = false)
}

public struct PTChatStateMutation: Sendable {
    public let identity: String
    public let change: PTChatStateChange
    public init(identity: String, change: PTChatStateChange) {
        self.identity = identity
        self.change = change
    }
}

public enum PTChatMutationOutcome: Int, Sendable {
    case changed, unchanged, missing, ambiguous, ineligible, staleScope
}

public struct PTChatStateTransactionResult: Sendable {
    public let outcomes: [PTChatMutationOutcome]
    public let changedIdentities: Set<String>
    public let layoutChanged: Bool
}

public enum PTChatDiagnosticEvent: Sendable {
    case identityConflict
    case receiptBatch(changed: Int, missing: Int, ambiguous: Int, ignored: Int)
    case stateTransaction(changed: Int, ignored: Int)
    case layoutInvalidated
    case sendTimeout(count: Int)
    case listSubmission(rows: Int)
    case resourceState(PTChatResourceState)
    case identityMappingConflict
    case paginationTokenConflict
}

/// Aggregate counters contain no message content, account IDs, URLs or tokens.
public struct PTChatDiagnosticsSnapshot: Sendable {
    public internal(set) var receiptBatches = 0
    public internal(set) var stateTransactions = 0
    public internal(set) var receiptOnlyCellUpdates = 0
    public internal(set) var layoutInvalidations = 0
    public internal(set) var listSubmissions = 0
    public internal(set) var messageBindings = 0
    public internal(set) var duplicateIdentities = 0
    public internal(set) var resourceStarts = 0
    public internal(set) var resourceReady = 0
    public internal(set) var resourceFailures = 0
    public internal(set) var resourceCancellations = 0
    public internal(set) var identityConflicts = 0
    public internal(set) var paginationTokenConflicts = 0
}
