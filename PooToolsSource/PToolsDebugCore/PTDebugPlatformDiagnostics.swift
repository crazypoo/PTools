import Foundation

/// Read-only platform diagnostics value types.  UIKit controllers may render
/// these rows, but no platform service object crosses the Debug UI boundary.
public struct PTDebugPlatformDiagnosticItem: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let titleKey: String
    public let value: String

    public init(id: String, titleKey: String, value: String) {
        self.id = id
        self.titleKey = titleKey
        self.value = String(value.prefix(240))
    }
}

public struct PTDebugPlatformDiagnosticsSnapshot: Codable, Sendable, Equatable {
    public let generatedAt: Date
    public let items: [PTDebugPlatformDiagnosticItem]

    public init(generatedAt: Date = Date(), items: [PTDebugPlatformDiagnosticItem]) {
        self.generatedAt = generatedAt
        self.items = Array(items.prefix(64))
    }
}
