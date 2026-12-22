//
//  PTChatListModel.swift
//  LiXinCEO
//
//  Created by 邓杰豪 on 2024/3/31.
//

import UIKit
#if SWIFT_PACKAGE
import ptools
#endif

public enum PTChatMessageType: Int, Hashable, Sendable {
    case Text
    case Map
    case Media
    case Voice
    case File
    case SystemMessage
    case CustomerMessage
    case Typing
}

public enum PTChatMessageStatus: Int, Hashable, Sendable {
    case Sending
    case Arrived
    case Error
}

/// The remote reader's state, independent of transport acknowledgement.
@objc public enum PTChatReadStatus: Int, Hashable, Sendable {
    case unknown = 0
    case unread = 1
    case read = 2
}

/// Immutable, transport-neutral receipt data. Times use Unix seconds.
public struct PTChatReadReceipt: Hashable, Sendable {
    public var status: PTChatReadStatus
    public var readAt: TimeInterval?
    public var version: UInt64?
    public var readCount: Int?
    public var recipientCount: Int?

    public init(status: PTChatReadStatus, readAt: TimeInterval? = nil,
                version: UInt64? = nil, readCount: Int? = nil,
                recipientCount: Int? = nil) {
        self.status = status
        self.readAt = readAt.flatMap { $0.isFinite && $0 > 0 ? $0 : nil }
        self.version = version
        self.readCount = readCount.flatMap { $0 >= 0 ? $0 : nil }
        self.recipientCount = recipientCount.flatMap { $0 >= 0 ? $0 : nil }
        if let count = self.readCount, let total = self.recipientCount, count > total {
            self.recipientCount = nil
        }
    }
}

@objc public enum PTChatDeliveryStatus: Int, Hashable, Sendable {
    case unknown, sent, delivered
}

@MainActor
// SmartCodable's requirements are nonisolated in the legacy decoder; this UI model is only decoded and consumed on MainActor.
// Los requisitos de SmartCodable no están aislados en el decodificador heredado; este modelo de UI solo se decodifica y consume en MainActor.
// SmartCodable 的协议要求在旧解码器中是非隔离的；这个 UI 模型只在 MainActor 上解码和使用。
open class PTChatListModel {
    private let storedDiffIdentifier: String
    private var resolvedDiffIdentifier: String? = nil
    private var identityObservers: [ObjectIdentifier: PTChatWeakStore] = [:]

    /// Immutable local identity independent of external message ID. Legacy diffId remains stable after resolution.
    public var localIdentity: String { storedDiffIdentifier }

    internal func observeIdentity(in store: PTChatMessageStore) {
        identityObservers = identityObservers.filter { $0.value.store != nil }
        identityObservers[ObjectIdentifier(store)] = PTChatWeakStore(store)
    }

    internal func stopObservingIdentity(in store: PTChatMessageStore) {
        identityObservers.removeValue(forKey: ObjectIdentifier(store))
    }

    private func externalIdentityChanged(from old: String) {
        let observers = identityObservers.values.compactMap(\.store)
        for observer in observers { observer.externalIDChanged(self, old: old) }
    }

    /// Value snapshot deliberately excludes the legacy Any payload.
    public var stateSnapshot: PTChatMessageStateSnapshot {
        PTChatMessageStateSnapshot(identity: diffId, localIdentity: localIdentity, messageID: msgId,
            messageType: messageType, sendStatus: messageStatus, deliveryStatus: deliveryStatus,
            receipt: readReceipt, attempt: sendAttempt, contentRevision: contentRevision,
            stateRevision: stateRevision, layoutRevision: layoutRevision, timestamp: messageTimeStamp,
            serverID: serverID, conversationID: conversationID)
    }

    public private(set) var contentRevision: UInt64 = 0
    public private(set) var stateRevision: UInt64 = 0
    public private(set) var layoutRevision: UInt64 = 0
    public private(set) var sendAttempt: UInt64 = 0
    private var suppressAutomaticAttemptIncrement = false

    private func contentChanged() {
        contentRevision &+= 1
        layoutRevision &+= 1
    }

    /// Call after mutating a reference stored inside the legacy Any payload.
    public func invalidateContent() { contentChanged() }

    public var deliveryStatus: PTChatDeliveryStatus = .unknown {
        didSet { if oldValue != deliveryStatus { stateRevision &+= 1 } }
    }

    public var readReceipt = PTChatReadReceipt(status: .unknown) {
        didSet {
            if oldValue != readReceipt {
                stateRevision &+= 1
                layoutRevision &+= 1
            }
        }
    }
    public var readStatus: PTChatReadStatus {
        get { readReceipt.status }
        set {
            guard newValue != readReceipt.status else { return }
            readReceipt = PTChatReadReceipt(status: newValue)
        }
    }

    /// Default merging never regresses a read receipt. Authoritative correction is explicit.
    @discardableResult
    public func applyReadReceipt(_ incoming: PTChatReadReceipt,
                                 authoritative: Bool = false) -> Bool {
        let previous = readReceipt
        if let old = previous.version, let new = incoming.version, new < old { return false }
        if !authoritative && incoming.status.rawValue < previous.status.rawValue { return false }
        var merged = PTChatReadReceipt(status: incoming.status, readAt: incoming.readAt,
                                       version: incoming.version, readCount: incoming.readCount,
                                       recipientCount: incoming.recipientCount)
        if !authoritative && previous.status == incoming.status {
            merged.readAt = previous.readAt ?? incoming.readAt
            if let a = previous.readCount, let b = incoming.readCount { merged.readCount = max(a, b) }
            else { merged.readCount = previous.readCount ?? incoming.readCount }
            merged.recipientCount = incoming.recipientCount ?? previous.recipientCount
        }
        merged.version = incoming.version ?? previous.version
        if let count = merged.readCount, let total = merged.recipientCount, count > total {
            merged.recipientCount = nil
        }
        guard previous != merged else { return false }
        readReceipt = merged
        return true
    }

    @discardableResult
    public func applyStateChange(_ change: PTChatStateChange) -> Bool {
        switch change {
        case .receipt(let receipt, let authoritative):
            return supportsReadReceipt && applyReadReceipt(receipt, authoritative: authoritative)
        case .send(let status, let attempt):
            // Transport state is independent from read-receipt presentation. System and
            // typing rows do not render receipts, but a transport adapter may still use
            // this transaction path to finish an in-flight send attempt.
            return applySendStatus(status, attempt: attempt)
        case .delivery(let status, let authoritative):
            // Delivery acknowledgements are also transport state. Keep the receipt
            // capability gate limited to the `.receipt` mutation above.
            guard status != deliveryStatus,
                  authoritative || status.rawValue >= deliveryStatus.rawValue else { return false }
            deliveryStatus = status
            return true
        }
    }

    public func isOutgoing(ownerId: String) -> Bool {
        creatorId == ownerId
    }

    public var supportsReadReceipt: Bool {
        messageType != .SystemMessage && messageType != .Typing
    }

    ///消息时间戳
    public var messageTimeStamp:TimeInterval = 0 { didSet { if oldValue != messageTimeStamp { contentChanged() } } }
    /// Conversation scope is intentionally independent from the legacy message ID.
    public var conversationID: String = "" { didSet { if oldValue != conversationID { contentChanged() } } }
    ///消息ID
    public var msgId:String = "" { didSet { if oldValue != msgId { contentChanged(); externalIdentityChanged(from: oldValue) } } }
    /// Explicit server-ID spelling for value/repository adapters. `msgId` remains the compatibility storage.
    public var serverID: String {
        get { msgId }
        set { msgId = newValue }
    }
    /// The client-owned stable identity and current attempt are value-only aliases.
    public var localID: String { localIdentity }
    public var attempt: UInt64 { sendAttempt }
    public var messageType:PTChatMessageType = .Text { didSet { if oldValue != messageType { contentChanged() } } }
    ///创建者ID
    public var creatorId:String = "" { didSet { if oldValue != creatorId { contentChanged() } } }
    ///内容
    public var msgContent:Any? { didSet { contentChanged() } }
    ///消息人头像
    public var senderCover:String = "" { didSet { if oldValue != senderCover { contentChanged() } } }
    ///消息状态
    public var messageStatus:PTChatMessageStatus = .Arrived {
        didSet {
            if oldValue != messageStatus {
                if messageStatus == .Sending && !suppressAutomaticAttemptIncrement { sendAttempt &+= 1 }
                stateRevision &+= 1
                layoutRevision &+= 1
            }
        }
    }

    @discardableResult
    public func beginSendAttempt(at timestamp: TimeInterval = Date().timeIntervalSince1970) -> UInt64 {
        if messageStatus == .Sending { sendAttempt &+= 1; stateRevision &+= 1 }
        else { messageStatus = .Sending }
        messageTimeStamp = timestamp.isFinite && timestamp > 0 ? timestamp : Date().timeIntervalSince1970
        return sendAttempt
    }

    /// Late ACKs may recover a timed-out attempt, but stale attempts cannot overwrite a retry.
    @discardableResult
    public func applySendStatus(_ status: PTChatMessageStatus, attempt: UInt64) -> Bool {
        guard attempt == sendAttempt, status != messageStatus, status != .Sending,
              messageStatus != .Arrived else { return false }
        messageStatus = status
        return true
    }

    /// Applies a transport-provided attempt without generating a second local
    /// attempt when the remote status is `.Sending`. Older attempts are
    /// ignored, while a newer attempt is allowed to recover the model.
    @discardableResult
    public func applyRemoteSendStatus(_ status: PTChatMessageStatus,
                                      attempt: UInt64,
                                      timestamp: TimeInterval? = nil) -> Bool {
        guard attempt >= sendAttempt else { return false }
        let oldAttempt = sendAttempt
        var changed = false
        if attempt > sendAttempt {
            sendAttempt = attempt
            stateRevision &+= 1
            changed = true
        }
        if attempt > oldAttempt,
           let timestamp,
           timestamp.isFinite,
           timestamp > 0,
           messageTimeStamp != timestamp {
            messageTimeStamp = timestamp
            changed = true
        }
        if status == .Sending {
            guard messageStatus != .Sending else { return changed }
            suppressAutomaticAttemptIncrement = true
            messageStatus = .Sending
            suppressAutomaticAttemptIncrement = false
            return true
        }
        return applySendStatus(status, attempt: attempt) || changed
    }
    ///发送者名字
    public var senderName:String = "" { didSet { if oldValue != senderName { contentChanged() } } }
    ///是否属于我
    public var belongToMe: Bool {
        return creatorId == PTChatConfig.share.imOwnerId
    }

    //MARK: 这个是需要自定义cell时用
    ///自定义CELL的ID
    public var customerCellId:String = "" { didSet { if oldValue != customerCellId { contentChanged() } } }
    ///是否已讀
    public var isRead:Bool {
        get { readStatus == .read }
        set { readStatus = newValue ? .read : .unread }
    }
    ///额外扩展字段
    public var msgExten:Any? { didSet { contentChanged() } }
    /// Optional typed registration key. Empty keeps the legacy `customerCellId` path.
    public var customMessageType: String? {
        didSet { if oldValue != customMessageType { contentChanged() } }
    }
    /// Remote attachment metadata and local file ownership are kept in separate fields.
    public var attachmentValue: PTChatAttachmentValue? {
        didSet { if oldValue != attachmentValue { contentChanged() } }
    }
    
    public init() {
        storedDiffIdentifier = UUID().uuidString
    }

    public init(diffIdentifier: String) {
        storedDiffIdentifier = diffIdentifier.isEmpty ? UUID().uuidString : diffIdentifier
        resolvedDiffIdentifier = storedDiffIdentifier
    }

    // English: Adapt a transport-neutral value snapshot at the UIKit boundary without exposing the persistence model to cells.
    // Español: Adapta un snapshot de valor independiente del transporte en el límite UIKit sin exponer el modelo de persistencia a las celdas.
    // 中文：在 UIKit 边界将与传输无关的值快照转换为列表模型，不让 Cell 直接依赖持久化模型。
    public convenience init(value: PTChatMessageValue) {
        self.init(diffIdentifier: value.identity.stableID)
        msgId = value.identity.serverID ?? ""
        conversationID = value.identity.conversationID
        messageTimeStamp = value.identity.timestamp
        messageType = value.messageType
        suppressAutomaticAttemptIncrement = true
        messageStatus = value.sendStatus
        suppressAutomaticAttemptIncrement = false
        sendAttempt = value.identity.attempt
        deliveryStatus = value.deliveryStatus
        readReceipt = value.receipt
        msgContent = value.contentFingerprint
        attachmentValue = value.attachment
    }

    public func valueSnapshot(source: PTChatMessageValueSource = .live,
                              sequence: UInt64 = 0) -> PTChatMessageValue {
        let fingerprint: String?
        if let text = msgContent as? String { fingerprint = text }
        else if let url = msgContent as? URL { fingerprint = url.absoluteString }
        else { fingerprint = nil }
        return PTChatMessageValue(
            identity: PTChatMessageIdentity(localID: localID, serverID: serverID,
                                             timestamp: messageTimeStamp,
                                             conversationID: conversationID, attempt: attempt),
            messageType: messageType, sendStatus: messageStatus,
            deliveryStatus: deliveryStatus, receipt: readReceipt,
            contentFingerprint: fingerprint, contentVersion: contentRevision,
            source: source, sequence: sequence, attachment: attachmentValue)
    }
}

extension PTChatListModel: @MainActor PTDiffableModel {
    public var diffId: String {
        if let resolvedDiffIdentifier {
            return resolvedDiffIdentifier
        }
        let identifier = msgId.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedIdentifier = identifier.isEmpty ? storedDiffIdentifier : identifier
        resolvedDiffIdentifier = resolvedIdentifier
        return resolvedIdentifier
    }

    public var diffHash: Int {
        var hasher = Hasher()
        hasher.combine(ObjectIdentifier(self))
        hasher.combine(contentRevision)
        hasher.combine(stateRevision)
        hasher.combine(layoutRevision)
        hasher.combine(msgId)
        hasher.combine(messageStatus.rawValue)
        hasher.combine(readStatus.rawValue)
        return hasher.finalize()
    }
}
