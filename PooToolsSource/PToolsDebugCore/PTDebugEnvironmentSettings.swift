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
                enabledCapabilities: Set<PTDebugCapability> = []) {
        self.maximumLogBytes = min(max(16_384, maximumLogBytes), 16_000_000)
        self.maximumTimelineEvents = min(max(64, maximumTimelineEvents), 100_000)
        self.maximumNetworkRecords = min(max(16, maximumNetworkRecords), 10_000)
        self.enabledCapabilities = enabledCapabilities
    }
}

public struct PTDebugEnvironmentChange: Codable, Sendable, Equatable, Identifiable {
    public let id: UUID
    public let ownerID: UUID
    public let beforeRevision: UInt64
    public let afterRevision: UInt64
    public let before: PTDebugEnvironmentSettings
    public let after: PTDebugEnvironmentSettings

    public init(id: UUID = UUID(),
                ownerID: UUID = UUID(),
                beforeRevision: UInt64 = 0,
                afterRevision: UInt64 = 1,
                before: PTDebugEnvironmentSettings,
                after: PTDebugEnvironmentSettings) {
        self.id = id
        self.ownerID = ownerID
        self.beforeRevision = beforeRevision
        self.afterRevision = afterRevision
        self.before = before
        self.after = after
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
    public mutating func apply(_ settings: PTDebugEnvironmentSettings) -> PTDebugEnvironmentChange {
        let beforeRevision = revision
        revision &+= 1
        let change = PTDebugEnvironmentChange(ownerID: ownerID,
                                              beforeRevision: beforeRevision,
                                              afterRevision: revision,
                                              before: current,
                                              after: settings)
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
                  $0.id == change.id && $0.ownerID == ownerID && $0.afterRevision == revision
              }) else { return false }
        current = change.before
        revision &+= 1
        changes.remove(at: index)
        return true
    }

    public var canRollback: Bool { !changes.isEmpty }
}
