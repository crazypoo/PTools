import Foundation

/// Transport-neutral identity.  `localID` is the client-owned stable key and is
/// never replaced when a server ID becomes available.
public struct PTChatMessageIdentity: Hashable, Sendable {
    public let localID: String
    public let serverID: String?
    public let timestamp: TimeInterval
    public let conversationID: String
    public let attempt: UInt64

    public init(localID: String, serverID: String? = nil, timestamp: TimeInterval = 0,
                conversationID: String = "", attempt: UInt64 = 0) {
        self.localID = localID.trimmingCharacters(in: .whitespacesAndNewlines)
        let remote = serverID?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        self.serverID = remote.isEmpty ? nil : remote
        self.timestamp = timestamp.isFinite && timestamp > 0 ? timestamp : 0
        self.conversationID = conversationID.trimmingCharacters(in: .whitespacesAndNewlines)
        self.attempt = attempt
    }

    public var stableID: String { localID.isEmpty ? (serverID ?? "") : localID }
    public var isValid: Bool { !stableID.isEmpty }
}

public enum PTChatMessageValueSource: Int, Sendable {
    case history, live, acknowledgement, attempt
}

/// A pure value used by merge/repository code.  It deliberately contains no
/// `Any`, UIKit object, server DTO, or business-specific field.
public struct PTChatMessageValue: Hashable, Sendable {
    public let identity: PTChatMessageIdentity
    public var messageType: PTChatMessageType
    public var sendStatus: PTChatMessageStatus
    public var deliveryStatus: PTChatDeliveryStatus
    public var receipt: PTChatReadReceipt
    public var contentFingerprint: String?
    public var contentVersion: UInt64
    public var source: PTChatMessageValueSource
    public var sequence: UInt64
    public var attachment: PTChatAttachmentValue?

    public init(identity: PTChatMessageIdentity,
                messageType: PTChatMessageType = .Text,
                sendStatus: PTChatMessageStatus = .Arrived,
                deliveryStatus: PTChatDeliveryStatus = .unknown,
                receipt: PTChatReadReceipt = .init(status: .unknown),
                contentFingerprint: String? = nil,
                contentVersion: UInt64 = 0,
                source: PTChatMessageValueSource = .history,
                sequence: UInt64 = 0,
                attachment: PTChatAttachmentValue? = nil) {
        self.identity = identity
        self.messageType = messageType
        self.sendStatus = sendStatus
        self.deliveryStatus = deliveryStatus
        self.receipt = receipt
        self.contentFingerprint = contentFingerprint
        self.contentVersion = contentVersion
        self.source = source
        self.sequence = sequence
        self.attachment = attachment
    }
}

public struct PTChatAttachmentValue: Hashable, Sendable {
    public let remoteID: String?
    public let remoteURL: String?
    public let remoteFileName: String?
    public let remoteByteCount: Int64?
    public let localPath: String?

    public init(remoteID: String? = nil, remoteURL: String? = nil,
                remoteFileName: String? = nil, remoteByteCount: Int64? = nil,
                localPath: String? = nil) {
        self.remoteID = Self.clean(remoteID)
        self.remoteURL = Self.clean(remoteURL)
        self.remoteFileName = Self.clean(remoteFileName)
        self.remoteByteCount = remoteByteCount.flatMap { $0 >= 0 ? $0 : nil }
        self.localPath = Self.clean(localPath)
    }

    private static func clean(_ value: String?) -> String? {
        guard let value else { return nil }
        let result = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return result.isEmpty ? nil : result
    }

    /// Remote updates are allowed to replace remote fields, but a missing
    /// remote field never deletes a valid local file path.
    public func merging(remote: PTChatAttachmentValue) -> PTChatAttachmentValue {
        PTChatAttachmentValue(remoteID: remote.remoteID ?? remoteID,
                              remoteURL: remote.remoteURL ?? remoteURL,
                              remoteFileName: remote.remoteFileName ?? remoteFileName,
                              remoteByteCount: remote.remoteByteCount ?? remoteByteCount,
                              localPath: localPath ?? remote.localPath)
    }
}

public enum PTChatIdentityConflictKind: Int, Sendable, Equatable {
    case duplicateLocalID
    case duplicateServerID
    case conversationMismatch
    case serverIDRebound
    case timestampMismatch
    case attemptMismatch
}

public struct PTChatIdentityConflict: Sendable, Equatable {
    public let kind: PTChatIdentityConflictKind
    public let count: Int

    public init(kind: PTChatIdentityConflictKind, count: Int = 1) {
        self.kind = kind
        self.count = max(1, count)
    }
}

public struct PTChatIdentityDiagnostics: Sendable, Equatable {
    public private(set) var conflicts: [PTChatIdentityConflict] = []
    public private(set) var duplicateLocalIDs = 0
    public private(set) var duplicateServerIDs = 0

    public init() {}

    public mutating func record(_ kind: PTChatIdentityConflictKind, count: Int = 1) {
        let amount = max(1, count)
        conflicts.append(PTChatIdentityConflict(kind: kind, count: amount))
        switch kind {
        case .duplicateLocalID: duplicateLocalIDs += amount
        case .duplicateServerID: duplicateServerIDs += amount
        default: break
        }
    }
}

public struct PTChatMessageMergeResult: Sendable, Equatable {
    public let messages: [PTChatMessageValue]
    public let conflicts: [PTChatIdentityConflict]
    public let ignored: Int

    public init(messages: [PTChatMessageValue], conflicts: [PTChatIdentityConflict] = [], ignored: Int = 0) {
        self.messages = messages
        self.conflicts = conflicts
        self.ignored = max(0, ignored)
    }
}

public enum PTChatMessageMergeOrder: Sendable {
    case timestampThenStableID
    case incomingThenStableID
}

/// Deterministic merge for history/live/ACK/retry values.  It is intentionally
/// independent of PTChatView so repository implementations can share it.
public enum PTChatMessageMerger {
    public static func merge(existing: [PTChatMessageValue], incoming: [PTChatMessageValue],
                             order: PTChatMessageMergeOrder = .timestampThenStableID) -> PTChatMessageMergeResult {
        var values = existing
        var conflicts: [PTChatIdentityConflict] = []
        var ignored = 0
        for candidate in incoming {
            guard candidate.identity.isValid else { ignored += 1; continue }
            if let index = matchIndex(for: candidate, in: values) {
                let current = values[index]
                guard current.identity.conversationID.isEmpty || candidate.identity.conversationID.isEmpty ||
                        current.identity.conversationID == candidate.identity.conversationID else {
                    conflicts.append(.init(kind: .conversationMismatch))
                    ignored += 1
                    continue
                }
                if let currentServer = current.identity.serverID,
                   let incomingServer = candidate.identity.serverID,
                   currentServer != incomingServer {
                    conflicts.append(.init(kind: .serverIDRebound))
                } else if current.identity.localID != candidate.identity.localID,
                          current.identity.serverID != nil,
                          current.identity.serverID == candidate.identity.serverID {
                    conflicts.append(.init(kind: .duplicateServerID))
                }
                if current.identity.timestamp > 0, candidate.identity.timestamp > 0,
                   current.identity.timestamp != candidate.identity.timestamp {
                    conflicts.append(.init(kind: .timestampMismatch))
                }
                if candidate.identity.attempt < current.identity.attempt {
                    conflicts.append(.init(kind: .attemptMismatch))
                }
                values[index] = merge(current, candidate)
            } else {
                values.append(candidate)
            }
        }
        if case .timestampThenStableID = order {
            values.sort {
                let left = $0.identity.timestamp > 0 ? $0.identity.timestamp : .greatestFiniteMagnitude
                let right = $1.identity.timestamp > 0 ? $1.identity.timestamp : .greatestFiniteMagnitude
                if left != right { return left < right }
                if $0.sequence != $1.sequence { return $0.sequence < $1.sequence }
                return $0.identity.stableID < $1.identity.stableID
            }
        } else {
            values.sort {
                if $0.sequence != $1.sequence { return $0.sequence < $1.sequence }
                return $0.identity.stableID < $1.identity.stableID
            }
        }
        return PTChatMessageMergeResult(messages: values, conflicts: conflicts, ignored: ignored)
    }

    public static func mergeAttachment(local: PTChatAttachmentValue?, remote: PTChatAttachmentValue?) -> PTChatAttachmentValue? {
        guard let local else { return remote }
        guard let remote else { return local }
        return local.merging(remote: remote)
    }

    private static func matchIndex(for value: PTChatMessageValue, in values: [PTChatMessageValue]) -> Int? {
        if let index = values.firstIndex(where: { $0.identity.localID == value.identity.localID && !value.identity.localID.isEmpty }) {
            return index
        }
        if let serverID = value.identity.serverID {
            return values.firstIndex { $0.identity.serverID == serverID }
        }
        return nil
    }

    private static func merge(_ current: PTChatMessageValue, _ incoming: PTChatMessageValue) -> PTChatMessageValue {
        var result = current
        let remoteIdentity = PTChatMessageIdentity(localID: current.identity.localID,
                                                   serverID: current.identity.serverID ?? incoming.identity.serverID,
                                                   timestamp: current.identity.timestamp > 0 ? current.identity.timestamp : incoming.identity.timestamp,
                                                   conversationID: current.identity.conversationID.isEmpty ? incoming.identity.conversationID : current.identity.conversationID,
                                                   attempt: max(current.identity.attempt, incoming.identity.attempt))
        result = PTChatMessageValue(identity: remoteIdentity,
                                    messageType: current.messageType,
                                    sendStatus: current.sendStatus,
                                    deliveryStatus: current.deliveryStatus,
                                    receipt: current.receipt,
                                    contentFingerprint: current.contentFingerprint,
                                    contentVersion: current.contentVersion,
                                    source: current.source,
                                    sequence: min(current.sequence, incoming.sequence),
                                    attachment: mergeAttachment(local: current.attachment, remote: incoming.attachment))
        let currentAttempt = current.identity.attempt
        let incomingAttempt = incoming.identity.attempt
        let attemptCompatible = incomingAttempt >= currentAttempt ||
            (incoming.source == .acknowledgement && incomingAttempt == 0)
        if attemptCompatible {
            let statusRank: (PTChatMessageStatus) -> Int = { status in
                switch status { case .Sending: return 0; case .Error: return 1; case .Arrived: return 2 }
            }
            if incomingAttempt > currentAttempt || statusRank(incoming.sendStatus) >= statusRank(current.sendStatus) {
                result.sendStatus = incoming.sendStatus
            }
        }
        result.deliveryStatus = maxDelivery(current.deliveryStatus, incoming.deliveryStatus)
        result.receipt = mergeReceipt(current.receipt, incoming.receipt)
        if incoming.source != .acknowledgement && incoming.source != .attempt &&
            incoming.contentVersion >= current.contentVersion {
            result.messageType = incoming.messageType
            result.contentFingerprint = incoming.contentFingerprint ?? current.contentFingerprint
            result.contentVersion = incoming.contentVersion
            result.source = incoming.source
        }
        return result
    }

    private static func maxDelivery(_ a: PTChatDeliveryStatus, _ b: PTChatDeliveryStatus) -> PTChatDeliveryStatus {
        a.rawValue >= b.rawValue ? a : b
    }

    private static func mergeReceipt(_ old: PTChatReadReceipt, _ new: PTChatReadReceipt) -> PTChatReadReceipt {
        if let oldVersion = old.version, let newVersion = new.version, newVersion < oldVersion { return old }
        let status = old.status.rawValue >= new.status.rawValue ? old.status : new.status
        var result = PTChatReadReceipt(status: status,
                                       readAt: max(old.readAt ?? 0, new.readAt ?? 0),
                                       version: max(old.version ?? 0, new.version ?? 0),
                                       readCount: max(old.readCount ?? 0, new.readCount ?? 0),
                                       recipientCount: new.recipientCount ?? old.recipientCount)
        if old.readAt == nil && new.readAt == nil { result.readAt = nil }
        if old.version == nil && new.version == nil { result.version = nil }
        if old.readCount == nil && new.readCount == nil { result.readCount = nil }
        return result
    }
}

/// Opaque page token. MessageKit stores and compares it, but never parses or
/// derives server semantics from its contents.
public struct PTChatPageToken: RawRepresentable, Hashable, Sendable {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public init(_ rawValue: String) { self.init(rawValue: rawValue) }
    public var isEmpty: Bool { rawValue.isEmpty }
}

public struct PTChatPageRequest: Sendable, Equatable {
    public let conversationID: String
    public let pageToken: PTChatPageToken?
    public let limit: Int?

    public init(conversationID: String, pageToken: PTChatPageToken? = nil, limit: Int? = nil) {
        self.conversationID = conversationID
        self.pageToken = pageToken
        self.limit = limit.flatMap { $0 > 0 ? $0 : nil }
    }
}

public struct PTChatMessagePage: Sendable, Equatable {
    public let requestToken: PTChatPageToken?
    public let messages: [PTChatMessageValue]
    public let nextToken: PTChatPageToken?
    public let hasMore: Bool

    public init(requestToken: PTChatPageToken? = nil, messages: [PTChatMessageValue],
                nextToken: PTChatPageToken? = nil, hasMore: Bool) {
        self.requestToken = requestToken
        self.messages = messages
        self.nextToken = nextToken
        self.hasMore = hasMore
    }
}

public enum PTChatMessagePersistenceError: Error, Sendable, Equatable {
    case invalidPageToken
    case duplicatePageToken
    case transactionConflict
    case cancelled
    case unavailable
}

public enum PTChatMessageTransactionOperation: Sendable, Equatable {
    case upsert(PTChatMessageValue)
    case remove(localID: String)
}

public struct PTChatMessageTransaction: Sendable, Equatable {
    public let operations: [PTChatMessageTransactionOperation]
    public init(operations: [PTChatMessageTransactionOperation]) { self.operations = operations }
}

public struct PTChatMessageTransactionResult: Sendable, Equatable {
    public let changed: Int
    public let messages: [PTChatMessageValue]
    public init(changed: Int, messages: [PTChatMessageValue]) {
        self.changed = changed
        self.messages = messages
    }
}

/// Host-owned persistence boundary. Implementations decide how a token is
/// encoded and how errors map to their transport/database. MessageKit only
/// requires atomic transaction completion and cancellation propagation.
public protocol PTChatMessagePersistence: Sendable {
    func fetchPage(_ request: PTChatPageRequest) async throws -> PTChatMessagePage
    func perform(_ transaction: PTChatMessageTransaction) async throws -> PTChatMessageTransactionResult
}

/// Deterministic repository fake for XCTest and integration adapters.
public actor PTInMemoryChatMessagePersistence: PTChatMessagePersistence {
    private var messages: [PTChatMessageValue]
    private var tokenOffsets: [PTChatPageToken: Int] = [:]
    private var tokenSequence = 0

    public init(messages: [PTChatMessageValue] = []) {
        self.messages = PTChatMessageMerger.merge(existing: [], incoming: messages).messages
    }

    public func fetchPage(_ request: PTChatPageRequest) async throws -> PTChatMessagePage {
        guard !Task.isCancelled else { throw PTChatMessagePersistenceError.cancelled }
        let start: Int
        if let token = request.pageToken {
            guard let offset = tokenOffsets[token] else { throw PTChatMessagePersistenceError.invalidPageToken }
            start = offset
        } else { start = 0 }
        guard start <= messages.count else { throw PTChatMessagePersistenceError.invalidPageToken }
        let pageSize = request.limit ?? max(1, messages.count - start)
        let end = min(messages.count, start + pageSize)
        let page = Array(messages[start..<end])
        let hasMore = end < messages.count
        let next: PTChatPageToken?
        if hasMore {
            tokenSequence += 1
            let token = PTChatPageToken("memory-page-\(tokenSequence)")
            tokenOffsets[token] = end
            next = token
        } else { next = nil }
        return PTChatMessagePage(requestToken: request.pageToken, messages: page,
                                 nextToken: next, hasMore: hasMore)
    }

    public func perform(_ transaction: PTChatMessageTransaction) async throws -> PTChatMessageTransactionResult {
        guard !Task.isCancelled else { throw PTChatMessagePersistenceError.cancelled }
        let before = messages
        var next = messages
        for operation in transaction.operations {
            guard !Task.isCancelled else { throw PTChatMessagePersistenceError.cancelled }
            switch operation {
            case .upsert(let value):
                next = PTChatMessageMerger.merge(existing: next, incoming: [value]).messages
            case .remove(let localID):
                next.removeAll { $0.identity.localID == localID }
            }
        }
        messages = next
        return PTChatMessageTransactionResult(changed: before == next ? 0 : 1, messages: next)
    }

    public func snapshot() -> [PTChatMessageValue] { messages }
}

public struct PTChatCustomMessageTypeID: RawRepresentable, Hashable, Sendable, ExpressibleByStringLiteral {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public init(stringLiteral value: String) { self.rawValue = value }
}

public struct PTChatCustomMessageContext: Hashable, Sendable {
    public let stableID: String
    public let scopeID: UUID
    public let bindingGeneration: UInt64
    public let typeID: PTChatCustomMessageTypeID

    public init(stableID: String, scopeID: UUID, bindingGeneration: UInt64,
                typeID: PTChatCustomMessageTypeID) {
        self.stableID = stableID
        self.scopeID = scopeID
        self.bindingGeneration = bindingGeneration
        self.typeID = typeID
    }
}

public enum PTChatCustomMessageRegistrationResult: Int, Sendable, Equatable {
    case registered, unchanged, conflict, invalid
}

@MainActor
public final class PTChatCustomMessageRegistry {
    public struct Registration: Sendable, Equatable {
        public let typeID: PTChatCustomMessageTypeID
        public let cellIdentifier: String
        public init(typeID: PTChatCustomMessageTypeID, cellIdentifier: String) {
            self.typeID = typeID
            self.cellIdentifier = cellIdentifier
        }
    }

    private var registrations: [PTChatCustomMessageTypeID: Registration] = [:]

    public init() {}

    @discardableResult
    public func register(typeID: PTChatCustomMessageTypeID, cellIdentifier: String) -> PTChatCustomMessageRegistrationResult {
        let cell = cellIdentifier.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !typeID.rawValue.isEmpty, !cell.isEmpty else { return .invalid }
        if let old = registrations[typeID] {
            return old.cellIdentifier == cell ? .unchanged : .conflict
        }
        registrations[typeID] = Registration(typeID: typeID, cellIdentifier: cell)
        return .registered
    }

    @discardableResult
    public func register(typeID: String, cellIdentifier: String) -> PTChatCustomMessageRegistrationResult {
        register(typeID: PTChatCustomMessageTypeID(rawValue: typeID), cellIdentifier: cellIdentifier)
    }

    public func registration(for typeID: PTChatCustomMessageTypeID) -> Registration? {
        registrations[typeID]
    }

    public func registration(for typeID: String) -> Registration? {
        registration(for: PTChatCustomMessageTypeID(rawValue: typeID))
    }

    public func removeAll() { registrations.removeAll() }
}

/// A transferable state snapshot, not a transferable UIKit message or Any payload.
public struct PTChatMessageStateSnapshot: Equatable, Sendable {
    public let identity: String
    public let localIdentity: String
    public let messageID: String
    public let serverID: String?
    public let conversationID: String
    public let messageType: PTChatMessageType
    public let sendStatus: PTChatMessageStatus
    public let deliveryStatus: PTChatDeliveryStatus
    public let receipt: PTChatReadReceipt
    public let attempt: UInt64
    public let contentRevision: UInt64
    public let stateRevision: UInt64
    public let layoutRevision: UInt64
    public let timestamp: TimeInterval

    public init(identity: String, localIdentity: String, messageID: String,
                messageType: PTChatMessageType, sendStatus: PTChatMessageStatus,
                deliveryStatus: PTChatDeliveryStatus, receipt: PTChatReadReceipt,
                attempt: UInt64, contentRevision: UInt64, stateRevision: UInt64,
                layoutRevision: UInt64, timestamp: TimeInterval,
                serverID: String? = nil, conversationID: String = "") {
        self.identity = identity
        self.localIdentity = localIdentity
        self.messageID = messageID
        self.serverID = serverID
        self.conversationID = conversationID
        self.messageType = messageType
        self.sendStatus = sendStatus
        self.deliveryStatus = deliveryStatus
        self.receipt = receipt
        self.attempt = attempt
        self.contentRevision = contentRevision
        self.stateRevision = stateRevision
        self.layoutRevision = layoutRevision
        self.timestamp = timestamp
    }
}

@objc public enum PTChatIdentityBindingResult: Int {
    case bound, unchanged, missing, ambiguous, invalid
}

@MainActor
internal final class PTChatWeakStore {
    weak var store: PTChatMessageStore?
    init(_ store: PTChatMessageStore) { self.store = store }
}

/// Per-view index. Legacy direct array mutations rebuild membership; external ID edits update just the affected bucket.
@MainActor
internal final class PTChatMessageStore {
    private var stable: [String: [PTChatListModel]] = [:]
    private var external: [String: [PTChatListModel]] = [:]
    private var members: [ObjectIdentifier: PTChatListModel] = [:]
    private var local: [String: [PTChatListModel]] = [:]
    private var occurrences: [ObjectIdentifier: Int] = [:]
    private(set) var ordered: [PTChatListModel] = []
    private(set) var identityDiagnostics = PTChatIdentityDiagnostics()

    static func validExternal(_ value: String) -> Bool {
        !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    func replace(_ models: [PTChatListModel]) {
        for model in members.values { model.stopObservingIdentity(in: self) }
        ordered = models
        stable.removeAll(keepingCapacity: true)
        external.removeAll(keepingCapacity: true)
        local.removeAll(keepingCapacity: true)
        members.removeAll(keepingCapacity: true)
        occurrences.removeAll(keepingCapacity: true)
        for model in models {
            let key = ObjectIdentifier(model)
            occurrences[key, default: 0] += 1
            if !model.localIdentity.isEmpty, !local[model.localIdentity, default: []].isEmpty {
                identityDiagnostics.record(.duplicateLocalID)
            }
            stable[model.diffId, default: []].append(model)
            local[model.localIdentity, default: []].append(model)
            if Self.validExternal(model.msgId) {
                if !external[model.msgId, default: []].isEmpty { identityDiagnostics.record(.duplicateServerID) }
                external[model.msgId, default: []].append(model)
            }
            if members.updateValue(model, forKey: key) == nil { model.observeIdentity(in: self) }
        }
    }

    func externalIDChanged(_ model: PTChatListModel, old: String) {
        guard let count = occurrences[ObjectIdentifier(model)] else { return }
        if Self.validExternal(old) {
            external[old]?.removeAll { $0 === model }
            if external[old]?.isEmpty == true { external.removeValue(forKey: old) }
        }
        if Self.validExternal(model.msgId) {
            external[model.msgId, default: []].append(contentsOf: Array(repeating: model, count: count))
        }
    }

    func stableMatches(_ identity: String) -> [PTChatListModel] { stable[identity] ?? [] }
    func externalMatches(_ id: String) -> [PTChatListModel] { external[id] ?? [] }
    func localMatches(_ identity: String) -> [PTChatListModel] { local[identity] ?? [] }

    func uniqueStable(_ identity: String) -> PTChatListModel? {
        guard let bucket = stable[identity], bucket.count == 1 else { return nil }
        return bucket.first
    }

    func uniqueExternal(_ id: String) -> PTChatListModel? {
        guard let bucket = external[id], bucket.count == 1,
              let model = bucket.first, uniqueStable(model.diffId) === model else { return nil }
        return model
    }

    func bind(identity: String, externalID: String) -> PTChatIdentityBindingResult {
        guard Self.validExternal(externalID) else { return .invalid }
        let matches = stableMatches(identity)
        guard !matches.isEmpty else { return .missing }
        guard matches.count == 1, let model = matches.first else { return .ambiguous }
        let existing = externalMatches(externalID)
        guard existing.allSatisfy({ $0 === model }), existing.count <= 1 else {
            identityDiagnostics.record(.duplicateServerID)
            return .ambiguous
        }
        if model.msgId == externalID { return .unchanged }
        if Self.validExternal(model.msgId), model.msgId != externalID {
            identityDiagnostics.record(.serverIDRebound)
        }
        model.msgId = externalID
        return .bound
    }

    var snapshots: [PTChatMessageStateSnapshot] { ordered.map(\.stateSnapshot) }
}
