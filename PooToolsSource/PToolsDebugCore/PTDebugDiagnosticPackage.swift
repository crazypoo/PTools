import Foundation

public enum PTDebugDiagnosticSectionKind: String, Codable, Sendable, CaseIterable, Equatable {
    case metadata
    case logs
    case network
    case crashes
    case performance
    case inspector
}

public struct PTDebugDiagnosticPackageSelection: Codable, Sendable, Equatable {
    public let includedSections: Set<PTDebugDiagnosticSectionKind>
    public let maximumBytes: Int

    public init(includedSections: Set<PTDebugDiagnosticSectionKind> = Set(PTDebugDiagnosticSectionKind.allCases),
                maximumBytes: Int = 4_000_000) {
        var sections = includedSections
        sections.insert(.metadata)
        self.includedSections = sections
        self.maximumBytes = min(max(32_768, maximumBytes), 16_000_000)
    }

    public func includes(_ kind: PTDebugDiagnosticSectionKind) -> Bool {
        includedSections.contains(kind)
    }
}

public struct PTDebugDiagnosticSection: Codable, Sendable, Equatable {
    public let kind: PTDebugDiagnosticSectionKind
    public let content: String
    public let isRedacted: Bool

    public init(kind: PTDebugDiagnosticSectionKind,
                content: String,
                isRedacted: Bool) {
        self.kind = kind
        self.content = content
        self.isRedacted = isRedacted
    }
}

public struct PTDebugDiagnosticPackageDocument: Codable, Sendable, Equatable {
    public let schema: String
    public let createdAt: Date
    public let sections: [PTDebugDiagnosticSection]

    public init(createdAt: Date = Date(), sections: [PTDebugDiagnosticSection]) {
        self.schema = "PTools.DebugDiagnosticPackage/1"
        self.createdAt = createdAt
        self.sections = sections
    }
}

public enum PTDebugDiagnosticPackageError: Error, Equatable, Sendable {
    case noSelectedSections
    case unredactedSection(PTDebugDiagnosticSectionKind)
    case duplicateSection(PTDebugDiagnosticSectionKind)
    case exceedsMaximumBytes
}

/// Creates one owned, bounded diagnostic package.  The caller must provide
/// already-redacted sections; this writer refuses to become a second privacy
/// implementation and never accepts a caller-selected filesystem path.
public actor PTDebugDiagnosticPackageWriter {
    private let leaseStore: PTDebugFileLeaseStore
    private let maximumBytes: Int

    public init(rootURL: URL, maximumBytes: Int = 4_000_000) {
        self.leaseStore = PTDebugFileLeaseStore(rootURL: rootURL)
        self.maximumBytes = min(max(32_768, maximumBytes), 16_000_000)
    }

    public func write(selection: PTDebugDiagnosticPackageSelection,
                      sections: [PTDebugDiagnosticSection]) async throws -> PTDebugFileLease {
        var seen = Set<PTDebugDiagnosticSectionKind>()
        let selected = sections.filter { selection.includes($0.kind) }
        guard !selected.isEmpty else { throw PTDebugDiagnosticPackageError.noSelectedSections }
        for section in selected {
            guard section.isRedacted else {
                throw PTDebugDiagnosticPackageError.unredactedSection(section.kind)
            }
            guard seen.insert(section.kind).inserted else {
                throw PTDebugDiagnosticPackageError.duplicateSection(section.kind)
            }
        }
        let document = PTDebugDiagnosticPackageDocument(
            sections: selected.sorted { $0.kind.rawValue < $1.kind.rawValue })
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(document)
        guard data.count <= min(selection.maximumBytes, maximumBytes) else {
            throw PTDebugDiagnosticPackageError.exceedsMaximumBytes
        }
        let relativePath = "diagnostic-package-\(UUID().uuidString.lowercased()).json"
        return try await leaseStore.create(relativePath: relativePath, data: data)
    }

    public func release(_ lease: PTDebugFileLease) async throws {
        try await leaseStore.release(lease)
    }

    public func activeLeases() async -> [PTDebugFileLease] {
        await leaseStore.activeLeases()
    }
}
