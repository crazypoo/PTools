// English: StoreKit 2 first typed facade for products, purchases, and entitlements.
// Español: Fachada tipada basada primero en StoreKit 2 para productos, compras y derechos.
// 中文：基于 StoreKit 2 的类型化商品、购买和权益门面。

import Foundation
import StoreKit

public struct PTStoreProduct: Sendable, Equatable {
    public let id: String
    public let displayName: String
    public let displayPrice: String
    public let type: String
    public init(id: String, displayName: String, displayPrice: String, type: String) {
        self.id = id; self.displayName = displayName; self.displayPrice = displayPrice; self.type = type
    }
}

public struct PTStoreEntitlement: Sendable, Equatable {
    public let productID: String
    public let transactionID: UInt64
    public let expirationDate: Date?
    public init(productID: String, transactionID: UInt64, expirationDate: Date?) {
        self.productID = productID; self.transactionID = transactionID; self.expirationDate = expirationDate
    }
}

public enum PTStorePurchaseResult: Sendable, Equatable {
    case purchased(PTStoreEntitlement)
    case pending
    case cancelled
}

public enum PTStoreVerificationResult: Sendable, Equatable {
    case verified(PTStoreTransactionSnapshot)
    case unverified(productID: String, reason: String)
}

public enum PTStoreTransactionEvent: Sendable, Equatable {
    case verified(PTStoreTransactionSnapshot)
    case unverified(productID: String, reason: String)
}

public struct PTStoreVerificationPolicy: Sendable, Equatable {
    public let finishVerifiedTransactions: Bool
    /// Monitor deliveries stay pending until the host acknowledges durable
    /// entitlement persistence unless this explicit convenience is enabled.
    public let automaticallyFinishMonitorTransactions: Bool

    public init(finishVerifiedTransactions: Bool = true,
                automaticallyFinishMonitorTransactions: Bool = false) {
        self.finishVerifiedTransactions = finishVerifiedTransactions
        self.automaticallyFinishMonitorTransactions = automaticallyFinishMonitorTransactions
    }
}

public struct PTStoreTransactionSnapshot: Sendable, Equatable {
    public let productID: String
    public let transactionID: UInt64
    public let purchaseDate: Date
    public let expirationDate: Date?
    public let revocationDate: Date?
    public let isUpgraded: Bool
    public let ownershipType: String

    public init(productID: String,
                transactionID: UInt64,
                purchaseDate: Date,
                expirationDate: Date?,
                revocationDate: Date?,
                isUpgraded: Bool,
                ownershipType: String = "unknown") {
        self.productID = productID
        self.transactionID = transactionID
        self.purchaseDate = purchaseDate
        self.expirationDate = expirationDate
        self.revocationDate = revocationDate
        self.isUpgraded = isUpgraded
        self.ownershipType = ownershipType
    }
}

public enum PTStoreSubscriptionState: Sendable, Equatable {
    case active(expirationDate: Date?)
    case inGracePeriod(expirationDate: Date?)
    case inBillingRetryPeriod
    case expired
    case revoked(Date?)
    case unavailable
}

public enum PTStoreError: Error, Sendable, Equatable {
    case productNotFound
    case unverified
    case pending
    case userCancelled
    case failed(String)
}

public actor PTStore {
    public let verificationPolicy: PTStoreVerificationPolicy

    public init(verificationPolicy: PTStoreVerificationPolicy = .init()) {
        self.verificationPolicy = verificationPolicy
    }

    public func products(for identifiers: Set<String>) async throws -> [PTStoreProduct] {
        try await Product.products(for: identifiers).map {
            PTStoreProduct(id: $0.id, displayName: $0.displayName, displayPrice: $0.displayPrice, type: String(describing: $0.type))
        }
    }

    public func purchase(productID: String) async throws -> PTStoreEntitlement {
        switch try await purchaseResult(productID: productID) {
        case .purchased(let entitlement): return entitlement
        case .pending: throw PTStoreError.pending
        case .cancelled: throw PTStoreError.userCancelled
        }
    }

    // English: Preserve pending and cancellation as typed outcomes instead of treating them as failures.
    // Español: Conserva pending y cancelación como resultados tipados en lugar de tratarlos como fallos.
    // 中文：将 pending 和取消保留为类型化结果，不再全部当作错误。
    public func purchaseResult(productID: String) async throws -> PTStorePurchaseResult {
        guard let product = try await Product.products(for: [productID]).first else { throw PTStoreError.productNotFound }
        switch try await product.purchase() {
        case .success(let verification):
            guard case .verified(let transaction) = verification else { throw PTStoreError.unverified }
            if verificationPolicy.finishVerifiedTransactions { await transaction.finish() }
            return .purchased(PTStoreEntitlement(productID: transaction.productID,
                                                  transactionID: transaction.id,
                                                  expirationDate: transaction.expirationDate))
        case .userCancelled: return .cancelled
        case .pending: return .pending
        @unknown default: throw PTStoreError.failed("Unknown StoreKit purchase result")
        }
    }

    public func currentEntitlements() async -> [PTStoreEntitlement] {
        var result: [PTStoreEntitlement] = []
        for await verification in Transaction.currentEntitlements {
            if case .verified(let transaction) = verification {
                result.append(PTStoreEntitlement(productID: transaction.productID, transactionID: transaction.id, expirationDate: transaction.expirationDate))
            }
        }
        return result
    }

    public func currentEntitlementSnapshots() async -> [PTStoreTransactionSnapshot] {
        var result: [PTStoreTransactionSnapshot] = []
        for await verification in Transaction.currentEntitlements {
            if case .verified(let transaction) = verification {
                result.append(snapshot(for: transaction))
            }
        }
        return result
    }

    public func sync() async throws {
        try await AppStore.sync()
    }

    public func latestTransaction(productID: String) async -> PTStoreTransactionSnapshot? {
        guard let verification = await Transaction.latest(for: productID),
              case .verified(let transaction) = verification else { return nil }
        return snapshot(for: transaction)
    }

    public func subscriptionState(productID: String, now: Date = .now) async -> PTStoreSubscriptionState {
        guard let transaction = await latestTransaction(productID: productID) else { return .unavailable }
        if let revocationDate = transaction.revocationDate { return .revoked(revocationDate) }
        if let expirationDate = transaction.expirationDate, expirationDate <= now { return .expired }
        return .active(expirationDate: transaction.expirationDate)
    }

    // English: Read StoreKit's subscription state so grace and billing-retry periods are not mistaken for expiry.
    // Español: Lee el estado de StoreKit para no confundir gracia o reintento de cobro con expiración.
    // 中文：读取 StoreKit 订阅状态，避免把宽限期或扣费重试误判为过期。
    public func subscriptionStatus(productID: String,
                                   now: Date = .now) async throws -> PTStoreSubscriptionState {
        guard let product = try await Product.products(for: [productID]).first,
              let subscription = product.subscription else { return .unavailable }
        let statuses = try await subscription.status
        guard !statuses.isEmpty else { return .unavailable }
        let verifiedStatuses = statuses.compactMap { status -> (Product.SubscriptionInfo.Status, Transaction)? in
            guard case .verified(let transaction) = status.transaction else { return nil }
            return (status, transaction)
        }
        guard let selected = verifiedStatuses.max(by: { lhs, rhs in
            if lhs.1.purchaseDate != rhs.1.purchaseDate {
                return lhs.1.purchaseDate < rhs.1.purchaseDate
            }
            return lhs.1.id < rhs.1.id
        }) else { throw PTStoreError.unverified }
        let status = selected.0
        let transaction = selected.1
        let expirationDate = transaction.expirationDate
        switch status.state {
        case .subscribed:
            if let expirationDate, expirationDate <= now { return .expired }
            return .active(expirationDate: expirationDate)
        case .inGracePeriod:
            return .inGracePeriod(expirationDate: expirationDate)
        case .inBillingRetryPeriod:
            return .inBillingRetryPeriod
        case .expired:
            return .expired
        case .revoked:
            return .revoked(transaction.revocationDate)
        default:
            return .unavailable
        }
    }

    private func snapshot(for transaction: Transaction) -> PTStoreTransactionSnapshot {
        PTStoreTransactionSnapshot(productID: transaction.productID,
                                   transactionID: transaction.id,
                                   purchaseDate: transaction.purchaseDate,
                                   expirationDate: transaction.expirationDate,
                                   revocationDate: transaction.revocationDate,
                                   isUpgraded: transaction.isUpgraded,
                                   ownershipType: String(describing: transaction.ownershipType))
    }
}

public actor PTTransactionMonitor {
    private let verificationPolicy: PTStoreVerificationPolicy
    private var task: Task<Void, Never>?
    private var entitlementSubscribers: [UUID: AsyncStream<PTStoreEntitlement>.Continuation] = [:]
    private var eventSubscribers: [UUID: AsyncStream<PTStoreTransactionEvent>.Continuation] = [:]
    private var seenTransactionKeys: Set<String> = []
    private var pendingTransactions: [UInt64: Transaction] = [:]
    private var listenerGeneration: UInt64 = 0

    public init(verificationPolicy: PTStoreVerificationPolicy = .init()) {
        self.verificationPolicy = verificationPolicy
    }

    public func start() -> AsyncStream<PTStoreEntitlement> {
        let subscriberID = UUID()
        let stream = AsyncStream<PTStoreEntitlement>(bufferingPolicy: .bufferingNewest(128)) { continuation in
            self.entitlementSubscribers[subscriberID] = continuation
            continuation.onTermination = { [weak self] _ in
                Task { await self?.removeEntitlementSubscriber(subscriberID) }
            }
        }
        startTaskIfNeeded()
        return stream
    }

    public func startEvents() -> AsyncStream<PTStoreTransactionEvent> {
        let subscriberID = UUID()
        let stream = AsyncStream<PTStoreTransactionEvent>(bufferingPolicy: .bufferingNewest(128)) { continuation in
            self.eventSubscribers[subscriberID] = continuation
            continuation.onTermination = { [weak self] _ in
                Task { await self?.removeEventSubscriber(subscriberID) }
            }
        }
        startTaskIfNeeded()
        return stream
    }

    public func stop() {
        listenerGeneration &+= 1
        task?.cancel()
        task = nil
        entitlementSubscribers.values.forEach { $0.finish() }
        entitlementSubscribers.removeAll(keepingCapacity: false)
        eventSubscribers.values.forEach { $0.finish() }
        eventSubscribers.removeAll(keepingCapacity: false)
    }

    private func startTaskIfNeeded() {
        guard task == nil else { return }
        listenerGeneration &+= 1
        let generation = listenerGeneration
        task = Task { [weak self] in
            for await verification in Transaction.updates {
                guard !Task.isCancelled,
                      let self,
                      await self.isCurrentListener(generation) else { return }
                await self.handle(verification, generation: generation)
            }
            await self?.finishListener(generation)
        }
    }

    private func handle(_ verification: VerificationResult<Transaction>,
                        generation: UInt64) async {
        guard generation == listenerGeneration else { return }
        switch verification {
        case .verified(let transaction):
            let snapshot = snapshot(for: transaction)
            let key = transactionKey(for: snapshot)
            guard seenTransactionKeys.insert(key).inserted else { return }
            pendingTransactions[transaction.id] = transaction
            yield(.verified(snapshot))
            yieldEntitlement(PTStoreEntitlement(productID: transaction.productID,
                                                 transactionID: transaction.id,
                                                 expirationDate: transaction.expirationDate))
            if verificationPolicy.automaticallyFinishMonitorTransactions {
                await acknowledge(transactionID: transaction.id)
            }
        case .unverified(let transaction, let error):
            yield(.unverified(productID: transaction.productID,
                              reason: String(describing: error)))
        @unknown default:
            break
        }
    }

    /// Call only after the host has durably persisted the entitlement.
    public func acknowledge(transactionID: UInt64) async {
        guard let transaction = pendingTransactions.removeValue(forKey: transactionID) else { return }
        await transaction.finish()
    }

    private func yield(_ event: PTStoreTransactionEvent) {
        eventSubscribers.values.forEach { _ = $0.yield(event) }
    }

    private func yieldEntitlement(_ entitlement: PTStoreEntitlement) {
        entitlementSubscribers.values.forEach { _ = $0.yield(entitlement) }
    }

    private func isCurrentListener(_ generation: UInt64) -> Bool {
        generation == listenerGeneration
    }

    private func finishListener(_ generation: UInt64) {
        guard generation == listenerGeneration else { return }
        task = nil
    }

    private func removeEntitlementSubscriber(_ id: UUID) {
        entitlementSubscribers.removeValue(forKey: id)
        stopIfUnobserved()
    }

    private func removeEventSubscriber(_ id: UUID) {
        eventSubscribers.removeValue(forKey: id)
        stopIfUnobserved()
    }

    private func stopIfUnobserved() {
        guard entitlementSubscribers.isEmpty, eventSubscribers.isEmpty else { return }
        listenerGeneration &+= 1
        task?.cancel()
        task = nil
    }

    private func snapshot(for transaction: Transaction) -> PTStoreTransactionSnapshot {
        PTStoreTransactionSnapshot(productID: transaction.productID,
                                   transactionID: transaction.id,
                                   purchaseDate: transaction.purchaseDate,
                                   expirationDate: transaction.expirationDate,
                                   revocationDate: transaction.revocationDate,
                                   isUpgraded: transaction.isUpgraded,
                                   ownershipType: String(describing: transaction.ownershipType))
    }

    private func transactionKey(for snapshot: PTStoreTransactionSnapshot) -> String {
        func dateKey(_ date: Date?) -> String {
            guard let date else { return "nil" }
            return String(date.timeIntervalSinceReferenceDate.bitPattern)
        }
        return "\(snapshot.transactionID)|\(dateKey(snapshot.expirationDate))|\(dateKey(snapshot.revocationDate))|\(snapshot.isUpgraded)|\(snapshot.ownershipType)"
    }
}
