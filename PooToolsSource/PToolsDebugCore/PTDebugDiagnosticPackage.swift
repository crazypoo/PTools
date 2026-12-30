import Foundation

/// Redaction is represented by a value type rather than a caller-controlled
/// Boolean.  Diagnostic sections can only be constructed from this bounded,
/// sanitized value and the JSON representation remains a plain string for
/// compatibility with existing package readers.
public enum PTDebugDiagnosticRedactor {
    private static let patterns: [(String, String)] = [
        (#"(?im)((?:authorization|cookie|set-cookie)\s*:\s*)[^\r\n]+"#, "$1[REDACTED]"),
        (#"(?i)\bBearer\s+[^\s,;&]+"#, "Bearer [REDACTED]"),
        (#"(?i)\b((?:token|api[_-]?key|password|passwd|secret|session|email|phone|mobile)\s*[:=]\s*)[^\s,;&]+"#, "$1[REDACTED]")
    ]

    public static func redact(_ rawValue: String, maximumBytes: Int = 1_000_000) -> String {
        var value = rawValue
        for (pattern, replacement) in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern) else { continue }
            let range = NSRange(value.startIndex..<value.endIndex, in: value)
            value = regex.stringByReplacingMatches(in: value, range: range, withTemplate: replacement)
        }
        let budget = min(max(1, maximumBytes), 1_000_000)
        let data = Data(value.utf8)
        guard data.count > budget else { return value }
        return String(decoding: data.prefix(budget), as: UTF8.self)
    }
}

public struct PTDebugRedactedDiagnosticContent: Codable, Sendable, Equatable {
    public let value: String

    public init(_ rawValue: String) {
        self.value = PTDebugDiagnosticRedactor.redact(rawValue)
    }

    public var byteCount: Int { value.utf8.count }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        self.init(try container.decode(String.self))
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(value)
    }
}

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

    public init(includedSections: Set<PTDebugDiagnosticSectionKind> = [.metadata],
                maximumBytes: Int = 4_000_000) {
        var sections = includedSections
        sections.insert(.metadata)
        self.includedSections = sections
        self.maximumBytes = min(max(32_768, maximumBytes), 4_000_000)
    }

    public func includes(_ kind: PTDebugDiagnosticSectionKind) -> Bool {
        includedSections.contains(kind)
    }
}

public struct PTDebugDiagnosticSection: Codable, Sendable, Equatable {
    public let kind: PTDebugDiagnosticSectionKind
    public let redactedContent: PTDebugRedactedDiagnosticContent

    public var content: String { redactedContent.value }
    public var isRedacted: Bool { true }

    public init(kind: PTDebugDiagnosticSectionKind,
                content: PTDebugRedactedDiagnosticContent) {
        self.kind = kind
        self.redactedContent = content
    }

    public init(kind: PTDebugDiagnosticSectionKind,
                redactedContent: PTDebugRedactedDiagnosticContent) {
        self.init(kind: kind, content: redactedContent)
    }

    private enum CodingKeys: String, CodingKey {
        case kind
        case content
        case isRedacted
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.kind = try container.decode(PTDebugDiagnosticSectionKind.self, forKey: .kind)
        if try container.decodeIfPresent(Bool.self, forKey: .isRedacted) == false {
            throw DecodingError.dataCorruptedError(forKey: .isRedacted,
                                                   in: container,
                                                   debugDescription: "Diagnostic sections must be redacted")
        }
        self.redactedContent = PTDebugRedactedDiagnosticContent(
            try container.decode(String.self, forKey: .content))
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(kind, forKey: .kind)
        try container.encode(redactedContent.value, forKey: .content)
        try container.encode(true, forKey: .isRedacted)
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
    case missingMetadata
    case unredactedSection(PTDebugDiagnosticSectionKind)
    case duplicateSection(PTDebugDiagnosticSectionKind)
    case exceedsMaximumBytes
    case invalidArtifact
}

/// An immutable package issued by the typed writer.  There is intentionally no
/// public initializer: callers cannot turn arbitrary Data into an authorized
/// share artifact without passing the allowlist, metadata and size checks.
public struct PTDebugDiagnosticPackageArtifact: Sendable, Equatable {
    public let data: Data
    public let fileName: String

    fileprivate init(data: Data, fileName: String) {
        self.data = data
        self.fileName = fileName
    }
}

/// Creates one owned, bounded diagnostic package.  The caller must provide
/// already-redacted sections; this writer refuses to become a second privacy
/// implementation and never accepts a caller-selected filesystem path.
public actor PTDebugDiagnosticPackageWriter {
    public static let defaultMaximumBytes = 4_000_000

    private let leaseStore: PTDebugFileLeaseStore
    private let maximumBytes: Int

    public init(rootURL: URL? = nil, maximumBytes: Int = 4_000_000) {
        let resolvedRoot = rootURL ?? Self.defaultRootURL()
        self.leaseStore = PTDebugFileLeaseStore(rootURL: resolvedRoot)
        self.maximumBytes = min(max(32_768, maximumBytes), Self.defaultMaximumBytes)
    }

    /// Builds the exact immutable bytes shown by the Dashboard preview and
    /// later persisted/shared. No second free-form serialization path exists.
    public func makeArtifact(selection: PTDebugDiagnosticPackageSelection,
                             sections: [PTDebugDiagnosticSection],
                             fileName: String = "DebugDiagnostic.json") throws -> PTDebugDiagnosticPackageArtifact {
        let data = try encode(selection: selection, sections: sections)
        return PTDebugDiagnosticPackageArtifact(data: data,
                                                fileName: Self.sanitizeFileName(fileName))
    }

    public func write(selection: PTDebugDiagnosticPackageSelection,
                      sections: [PTDebugDiagnosticSection]) async throws -> PTDebugFileLease {
        let artifact = try makeArtifact(selection: selection,
                                        sections: sections,
                                        fileName: "diagnostic-package-\(UUID().uuidString.lowercased()).json")
        return try await write(artifact)
    }

    public func write(_ artifact: PTDebugDiagnosticPackageArtifact) async throws -> PTDebugFileLease {
        try validate(artifact)
        return try await leaseStore.create(relativePath: "\(UUID().uuidString.lowercased())-\(artifact.fileName)",
                                           data: artifact.data)
    }

    public func artifact(from lease: PTDebugFileLease,
                         fileName: String = "DebugDiagnostic.json") async throws -> PTDebugDiagnosticPackageArtifact {
        let data = try await leaseStore.read(lease)
        let artifact = PTDebugDiagnosticPackageArtifact(data: data,
                                                        fileName: Self.sanitizeFileName(fileName))
        try validate(artifact)
        return artifact
    }

    private func encode(selection: PTDebugDiagnosticPackageSelection,
                        sections: [PTDebugDiagnosticSection]) throws -> Data {
        var seen = Set<PTDebugDiagnosticSectionKind>()
        let selected = sections.filter { selection.includes($0.kind) }
        guard !selected.isEmpty else { throw PTDebugDiagnosticPackageError.noSelectedSections }
        guard selected.filter({ $0.kind == .metadata }).count == 1 else {
            throw PTDebugDiagnosticPackageError.missingMetadata
        }
        for section in selected {
            guard section.isRedacted else {
                throw PTDebugDiagnosticPackageError.unredactedSection(section.kind)
            }
            guard seen.insert(section.kind).inserted else {
                throw PTDebugDiagnosticPackageError.duplicateSection(section.kind)
            }
        }
        let budget = min(selection.maximumBytes, maximumBytes)
        var estimatedBytes = 256
        for section in selected {
            let (next, overflow) = estimatedBytes.addingReportingOverflow(
                section.kind.rawValue.utf8.count + section.redactedContent.byteCount + 256)
            guard !overflow else { throw PTDebugDiagnosticPackageError.exceedsMaximumBytes }
            estimatedBytes = next
        }
        // Reject an oversized package before JSONEncoder allocates its output.
        guard estimatedBytes <= budget else {
            throw PTDebugDiagnosticPackageError.exceedsMaximumBytes
        }
        let document = PTDebugDiagnosticPackageDocument(
            sections: selected.sorted { $0.kind.rawValue < $1.kind.rawValue })
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(document)
        guard data.count <= budget else {
            throw PTDebugDiagnosticPackageError.exceedsMaximumBytes
        }
        return data
    }

    private func validate(_ artifact: PTDebugDiagnosticPackageArtifact) throws {
        guard !artifact.data.isEmpty,
              artifact.data.count <= maximumBytes,
              !artifact.fileName.isEmpty else {
            throw PTDebugDiagnosticPackageError.invalidArtifact
        }
        do {
            let document = try JSONDecoder().decode(PTDebugDiagnosticPackageDocument.self, from: artifact.data)
            guard document.schema == "PTools.DebugDiagnosticPackage/1",
                  document.sections.filter({ $0.kind == .metadata }).count == 1 else {
                throw PTDebugDiagnosticPackageError.invalidArtifact
            }
        } catch let error as PTDebugDiagnosticPackageError {
            throw error
        } catch {
            throw PTDebugDiagnosticPackageError.invalidArtifact
        }
    }

    private static func sanitizeFileName(_ fileName: String) -> String {
        let candidate = fileName.isEmpty ? "DebugDiagnostic.json" : fileName
        return candidate
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "..", with: "_")
    }

    public func release(_ lease: PTDebugFileLease) async throws {
        try await leaseStore.release(lease)
    }

    public func read(_ lease: PTDebugFileLease) async throws -> Data {
        try await leaseStore.read(lease)
    }

    public func activeLeases() async -> [PTDebugFileLease] {
        await leaseStore.activeLeases()
    }

    private static func defaultRootURL() -> URL {
        let caches = (try? FileManager.default.url(for: .cachesDirectory,
                                                    in: .userDomainMask,
                                                    appropriateFor: nil,
                                                    create: true))
            ?? URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
        return caches.appendingPathComponent("PTools/DebugDiagnosticPackages", isDirectory: true)
    }
}
