import Foundation

/// Foundation-only ownership state for optional diagnostics. The caller (e.g.
/// MainActor DebugManager) owns synchronization and all UIKit collectors.
public struct PTDebugSessionOwnerLedger: Sendable, Equatable {
    public enum Transition: Sendable, Equatable {
        case unchanged
        case retained
        case activate
        case deactivate
    }

    private var owners: Set<String> = []

    public init() {}

    public var count: Int { owners.count }
    public var isEmpty: Bool { owners.isEmpty }
    public func contains(_ owner: String) -> Bool { owners.contains(owner) }

    /// Installs shared collectors only for the first unique nonempty owner.
    @discardableResult
    public mutating func acquire(_ owner: String) -> Transition {
        guard !owner.isEmpty, owners.insert(owner).inserted else { return .unchanged }
        return owners.count == 1 ? .activate : .retained
    }

    /// Uninstalls shared collectors only after the last owner is removed.
    @discardableResult
    public mutating func release(_ owner: String) -> Transition {
        guard !owner.isEmpty, owners.remove(owner) != nil else { return .unchanged }
        return owners.isEmpty ? .deactivate : .retained
    }

    @discardableResult
    public mutating func reset() -> Bool {
        let hadOwners = !owners.isEmpty
        owners.removeAll()
        return hadOwners
    }
}

public struct PTDebugCapabilityLeaseKey: Hashable, Sendable, Codable {
    public let owner: String
    public let sceneID: String?
    public let sessionID: UUID
    public let capability: PTDebugCapability

    public init(owner: String,
                sceneID: String? = nil,
                sessionID: UUID,
                capability: PTDebugCapability) {
        self.owner = owner
        self.sceneID = sceneID
        self.sessionID = sessionID
        self.capability = capability
    }
}

/// Capability leases are independent from the old scene-owner ledger.  This
/// lets two scenes share a process collector while their UI sessions remain
/// separately revocable.
public struct PTDebugCapabilityLeaseLedger: Sendable, Equatable {
    public enum Transition: Sendable, Equatable {
        case unchanged
        case retained
        case activate
        case deactivate
    }

    private var leases: Set<PTDebugCapabilityLeaseKey> = []

    public init() {}

    public var count: Int { leases.count }

    public var ownerCount: Int {
        Set(leases.map(\.owner)).count
    }

    public var activeCapabilities: Set<PTDebugCapability> {
        Set(leases.map(\.capability))
    }

    public func contains(_ key: PTDebugCapabilityLeaseKey) -> Bool {
        leases.contains(key)
    }

    public func hasLease(for capability: PTDebugCapability) -> Bool {
        leases.contains { $0.capability == capability }
    }

    public func keys(for owner: String) -> [PTDebugCapabilityLeaseKey] {
        leases.filter { $0.owner == owner }
    }

    @discardableResult
    public mutating func acquire(_ key: PTDebugCapabilityLeaseKey) -> Transition {
        guard !key.owner.isEmpty, leases.insert(key).inserted else { return .unchanged }
        return leases.contains(where: { $0.capability == key.capability && $0 != key }) ? .retained : .activate
    }

    @discardableResult
    public mutating func release(_ key: PTDebugCapabilityLeaseKey) -> Transition {
        guard leases.remove(key) != nil else { return .unchanged }
        return leases.contains(where: { $0.capability == key.capability }) ? .retained : .deactivate
    }

    public mutating func removeAll(for owner: String) {
        leases = leases.filter { $0.owner != owner }
    }

    public mutating func reset() {
        leases.removeAll()
    }
}
