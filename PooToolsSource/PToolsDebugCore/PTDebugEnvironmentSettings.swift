import Foundation

/// Typed Debug-only environment values.  All values are clamped before they
/// can reach a recorder or UI, and applying a change returns a conditional
/// rollback token rather than exposing UserDefaults mutation to callers.
public struct PTDebugEnvironmentSettings: Codable, Sendable, Equatable {
    public let maximumLogBytes: Int
    public let maximumTimelineEvents: Int
    public let maximumNetworkRecords: Int
    public let enabledCapabilities: Set<PTDebugCapability>

    public init(maximumLogBytes: Int = 1_000_000,
                maximumTimelineEvents: Int = 2_048,
                maximumNetworkRecords: Int = 512,
                enabledCapabilities: Set<PTDebugCapability> = Set(PTDebugCapabilityPolicy.safeDefault.manuallyAllowed)) {
        self.maximumLogBytes = min(max(16_384, maximumLogBytes), 16_000_000)
        self.maximumTimelineEvents = min(max(64, maximumTimelineEvents), 100_000)
        self.maximumNetworkRecords = min(max(16, maximumNetworkRecords), 10_000)
        self.enabledCapabilities = enabledCapabilities
    }

    private enum CodingKeys: String, CodingKey {
        case maximumLogBytes, maximumTimelineEvents, maximumNetworkRecords, enabledCapabilities
    }

    /// Decode through the same clamps as the public initializer. Unknown
    /// capability values fail closed because Set<PTDebugCapability> decoding
    /// is strict instead of silently granting a future permission.
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(maximumLogBytes: try container.decodeIfPresent(Int.self, forKey: .maximumLogBytes) ?? 1_000_000,
                  maximumTimelineEvents: try container.decodeIfPresent(Int.self, forKey: .maximumTimelineEvents) ?? 2_048,
                  maximumNetworkRecords: try container.decodeIfPresent(Int.self, forKey: .maximumNetworkRecords) ?? 512,
                  enabledCapabilities: try container.decodeIfPresent(Set<PTDebugCapability>.self,
                                                                     forKey: .enabledCapabilities)
                  ?? Set(PTDebugCapabilityPolicy.safeDefault.manuallyAllowed))
    }
}

public struct PTDebugEnvironmentChange: Codable, Sendable, Equatable, Identifiable {
    public let id: UUID
    public let ownerID: UUID
    public let beforeRevision: UInt64
    public let afterRevision: UInt64
    public let before: PTDebugEnvironmentSettings
    public let after: PTDebugEnvironmentSettings
    public let beforePolicy: PTDebugCapabilityPolicy?
    public let afterPolicy: PTDebugCapabilityPolicy?

    public init(id: UUID = UUID(),
                ownerID: UUID = UUID(),
                beforeRevision: UInt64 = 0,
                afterRevision: UInt64 = 1,
                before: PTDebugEnvironmentSettings,
                after: PTDebugEnvironmentSettings,
                beforePolicy: PTDebugCapabilityPolicy? = nil,
                afterPolicy: PTDebugCapabilityPolicy? = nil) {
        self.id = id
        self.ownerID = ownerID
        self.beforeRevision = beforeRevision
        self.afterRevision = afterRevision
        self.before = before
        self.after = after
        self.beforePolicy = beforePolicy
        self.afterPolicy = afterPolicy
    }
}

public struct PTDebugEnvironmentSettingsStore: Sendable, Equatable {
    public private(set) var current: PTDebugEnvironmentSettings
    public private(set) var revision: UInt64 = 0
    private let ownerID: UUID
    private var changes: [PTDebugEnvironmentChange] = []

    public init(current: PTDebugEnvironmentSettings = .init(), ownerID: UUID = UUID()) {
        self.current = current
        self.ownerID = ownerID
    }

    @discardableResult
    public mutating func apply(_ settings: PTDebugEnvironmentSettings,
                               beforePolicy: PTDebugCapabilityPolicy? = nil,
                               afterPolicy: PTDebugCapabilityPolicy? = nil) -> PTDebugEnvironmentChange {
        let beforeRevision = revision
        revision &+= 1
        let change = PTDebugEnvironmentChange(ownerID: ownerID,
                                              beforeRevision: beforeRevision,
                                              afterRevision: revision,
                                              before: current,
                                              after: settings,
                                              beforePolicy: beforePolicy,
                                              afterPolicy: afterPolicy)
        current = settings
        changes.append(change)
        if changes.count > 16 {
            changes.removeFirst(changes.count - 16)
        }
        return change
    }

    /// Rollback succeeds only when the settings have not changed since the
    /// token was issued, preventing a stale UI row from undoing a newer edit.
    @discardableResult
    public mutating func rollback(_ change: PTDebugEnvironmentChange) -> Bool {
        guard change.ownerID == ownerID,
              change.afterRevision == revision,
              current == change.after,
              let index = changes.lastIndex(where: {
                  $0 == change
              }) else { return false }
        current = change.before
        revision &+= 1
        changes.remove(at: index)
        return true
    }

    /// Replaces the environment baseline after an external policy update and
    /// invalidates every rollback receipt issued for the old policy.
    public mutating func synchronize(_ settings: PTDebugEnvironmentSettings) {
        current = settings
        revision &+= 1
        changes.removeAll(keepingCapacity: true)
    }

    public var canRollback: Bool { !changes.isEmpty }
}
