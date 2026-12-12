import Foundation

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
}
