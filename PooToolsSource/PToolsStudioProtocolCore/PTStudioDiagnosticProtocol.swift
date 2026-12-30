import Foundation

/// Shared wire types for explicitly authorized developer diagnostics.
/// Deliberately independent of UIKit, AppKit, and capture implementation.
public enum PTStudioDiagnosticDomain: String, Codable, Sendable, CaseIterable {
    case inspector, storage, defaults, database, logging, performance
}

public struct PTStudioRect: Codable, Sendable, Equatable {
    public var x: Double
    public var y: Double
    public var width: Double
    public var height: Double

    public init(x: Double, y: Double, width: Double, height: Double) {
        self.x = x; self.y = y; self.width = width; self.height = height
    }
}

/// Value-only constraint metadata shared over the Studio diagnostics wire.
/// It contains no UIKit object identity and is intentionally read-only.
public struct PTStudioConstraint: Codable, Sendable, Equatable, Hashable {
    public var identifier: String?
    public var firstItem: String
    public var secondItem: String?
    public var axis: String
    public var relation: String
    public var constant: Double
    public var multiplier: Double
    public var priority: Double
    public var isActive: Bool
    public var canEditConstant: Bool
    public var canEditPriority: Bool
    public var canEditIdentifier: Bool

    public init(identifier: String? = nil,
                firstItem: String,
                secondItem: String? = nil,
                axis: String,
                relation: String,
                constant: Double,
                multiplier: Double,
                priority: Double,
                isActive: Bool,
                canEditConstant: Bool = false,
                canEditPriority: Bool = false,
                canEditIdentifier: Bool = false) {
        self.identifier = identifier
        self.firstItem = firstItem
        self.secondItem = secondItem
        self.axis = axis
        self.relation = relation
        self.constant = constant
        self.multiplier = multiplier
        self.priority = priority
        self.isActive = isActive
        self.canEditConstant = canEditConstant
        self.canEditPriority = canEditPriority
        self.canEditIdentifier = canEditIdentifier
    }
}

public struct PTStudioDiagnosticEntry: Codable, Sendable, Equatable, Identifiable {
    public var id: String
    public var parentID: String?
    public var kind: String
    public var name: String
    public var detail: String?
    public var frame: PTStudioRect?
    public var attributes: [String: String]
    public var constraints: [PTStudioConstraint]
    public var previewBase64: String?

    private enum CodingKeys: String, CodingKey {
        case id, parentID, kind, name, detail, frame, attributes, constraints, previewBase64
    }

    public init(id: String, parentID: String? = nil, kind: String,
                name: String, detail: String? = nil, frame: PTStudioRect? = nil,
                attributes: [String: String] = [:],
                constraints: [PTStudioConstraint] = [],
                previewBase64: String? = nil) {
        self.id = id; self.parentID = parentID
        self.kind = kind; self.name = name; self.detail = detail
        self.frame = frame; self.attributes = attributes
        self.constraints = constraints
        self.previewBase64 = previewBase64
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        parentID = try container.decodeIfPresent(String.self, forKey: .parentID)
        kind = try container.decode(String.self, forKey: .kind)
        name = try container.decode(String.self, forKey: .name)
        detail = try container.decodeIfPresent(String.self, forKey: .detail)
        frame = try container.decodeIfPresent(PTStudioRect.self, forKey: .frame)
        attributes = try container.decodeIfPresent([String: String].self, forKey: .attributes) ?? [:]
        constraints = try container.decodeIfPresent([PTStudioConstraint].self, forKey: .constraints) ?? []
        previewBase64 = try container.decodeIfPresent(String.self, forKey: .previewBase64)
    }
}

/// Commands must be explicitly permitted by the connected Debug Agent.
/// The session is ephemeral, never a device identity.
public struct PTStudioDiagnosticCommand: Codable, Sendable, Equatable, Identifiable {
    public static let schemaVersion = 2
    public var schemaVersion: Int
    public var id: UUID
    public var sessionID: UUID
    /// Optional scene fence.  Older Studio clients may omit it; newer clients
    /// should echo the scene identifier returned by the snapshot reply.
    public var sceneIdentifier: String?
    public var domain: PTStudioDiagnosticDomain
    public var operation: String
    public var targetID: String?
    public var arguments: [String: String]

    public init(id: UUID = UUID(), sessionID: UUID,
                sceneIdentifier: String? = nil,
                domain: PTStudioDiagnosticDomain, operation: String,
                targetID: String? = nil, arguments: [String: String] = [:]) {
        self.schemaVersion = Self.schemaVersion
        self.id = id; self.sessionID = sessionID
        self.sceneIdentifier = sceneIdentifier
        self.domain = domain; self.operation = operation
        self.targetID = targetID; self.arguments = arguments
    }
}

public struct PTStudioDiagnosticReply: Codable, Sendable, Equatable {
    public var schemaVersion: Int
    public var id: UUID
    public var sessionID: UUID
    public var sceneIdentifier: String?
    public var success: Bool
    public var message: String?
    /// Present on tree snapshots so a later typed mutation can prove which
    /// exact hierarchy revision the Studio row was rendered from.
    public var snapshotRevision: UInt64?
    public var entries: [PTStudioDiagnosticEntry]

    public init(id: UUID, sessionID: UUID, success: Bool,
                sceneIdentifier: String? = nil,
                message: String? = nil, snapshotRevision: UInt64? = nil,
                entries: [PTStudioDiagnosticEntry] = []) {
        self.schemaVersion = PTStudioDiagnosticCommand.schemaVersion
        self.id = id; self.sessionID = sessionID
        self.sceneIdentifier = sceneIdentifier
        self.success = success; self.message = message
        self.snapshotRevision = snapshotRevision
        self.entries = entries
    }
}

public enum PTStudioDiagnosticCapability: String, Codable, Sendable {
    case unavailable, readOnly, allowedAfterConsent
}
