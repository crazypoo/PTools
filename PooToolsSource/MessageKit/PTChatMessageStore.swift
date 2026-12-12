import Foundation

/// A transferable state snapshot, not a transferable UIKit message or Any payload.
public struct PTChatMessageStateSnapshot: Equatable, Sendable {
    public let identity: String
    public let localIdentity: String
    public let messageID: String
    public let messageType: PTChatMessageType
    public let sendStatus: PTChatMessageStatus
    public let deliveryStatus: PTChatDeliveryStatus
    public let receipt: PTChatReadReceipt
    public let attempt: UInt64
    public let contentRevision: UInt64
    public let stateRevision: UInt64
    public let layoutRevision: UInt64
    public let timestamp: TimeInterval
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
            stable[model.diffId, default: []].append(model)
            local[model.localIdentity, default: []].append(model)
            if Self.validExternal(model.msgId) { external[model.msgId, default: []].append(model) }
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
        guard existing.allSatisfy({ $0 === model }), existing.count <= 1 else { return .ambiguous }
        if model.msgId == externalID { return .unchanged }
        model.msgId = externalID
        return .bound
    }

    var snapshots: [PTChatMessageStateSnapshot] { ordered.map(\.stateSnapshot) }
}
