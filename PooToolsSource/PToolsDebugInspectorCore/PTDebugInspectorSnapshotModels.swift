import Foundation

/// Foundation-only rectangle used by Inspector snapshots. UIKit/CoreGraphics
/// values are converted at the Runtime boundary and never cross into Core.
public struct PTDebugInspectorRect: Codable, Equatable, Sendable, Hashable {
    public let x: Double
    public let y: Double
    public let width: Double
    public let height: Double

    public init(x: Double, y: Double, width: Double, height: Double) {
        self.x = x.isFinite ? x : 0
        self.y = y.isFinite ? y : 0
        self.width = width.isFinite ? max(0, width) : 0
        self.height = height.isFinite ? max(0, height) : 0
    }

    private enum CodingKeys: String, CodingKey {
        case x, y, width, height
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            x: try container.decode(Double.self, forKey: .x),
            y: try container.decode(Double.self, forKey: .y),
            width: try container.decode(Double.self, forKey: .width),
            height: try container.decode(Double.self, forKey: .height)
        )
    }
}

/// Bounded, value-only snapshot options shared by local and Studio collectors.
public struct PTDebugInspectorSnapshotOptions: Codable, Equatable, Sendable {
    public let maxNodes: Int
    public let maxDepth: Int
    public let maxPreviewCount: Int
    public let maxPreviewBytes: Int
    public let maxPreviewPixels: Int
    public let maxConstraints: Int
    public let maxTraversalMilliseconds: Int

    public init(maxNodes: Int = 900,
                maxDepth: Int = 20,
                maxPreviewCount: Int = 1,
                maxPreviewBytes: Int = 120_000,
                maxPreviewPixels: Int = 16_777_216,
                maxConstraints: Int = 4_000,
                maxTraversalMilliseconds: Int = 50) {
        self.maxNodes = min(max(1, maxNodes), 10_000)
        self.maxDepth = min(max(1, maxDepth), 128)
        self.maxPreviewCount = min(max(0, maxPreviewCount), 4)
        self.maxPreviewBytes = min(max(0, maxPreviewBytes), 512_000)
        self.maxPreviewPixels = min(max(1, maxPreviewPixels), 16_777_216)
        self.maxConstraints = min(max(1, maxConstraints), 50_000)
        self.maxTraversalMilliseconds = min(max(1, maxTraversalMilliseconds), 2_000)
    }

    private enum CodingKeys: String, CodingKey {
        case maxNodes, maxDepth, maxPreviewCount, maxPreviewBytes, maxPreviewPixels,
             maxConstraints, maxTraversalMilliseconds
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            maxNodes: try container.decodeIfPresent(Int.self, forKey: .maxNodes) ?? 900,
            maxDepth: try container.decodeIfPresent(Int.self, forKey: .maxDepth) ?? 20,
            maxPreviewCount: try container.decodeIfPresent(Int.self, forKey: .maxPreviewCount) ?? 1,
            maxPreviewBytes: try container.decodeIfPresent(Int.self, forKey: .maxPreviewBytes) ?? 120_000,
            maxPreviewPixels: try container.decodeIfPresent(Int.self, forKey: .maxPreviewPixels) ?? 16_777_216,
            maxConstraints: try container.decodeIfPresent(Int.self, forKey: .maxConstraints) ?? 4_000,
            maxTraversalMilliseconds: try container.decodeIfPresent(Int.self, forKey: .maxTraversalMilliseconds) ?? 50
        )
    }
}

/// Atomic result returned by the asynchronous Runtime collector.  Consumers
/// must use this revision/scope pair instead of reading `snapshotRevision`
/// after an await, where a newer request may already have won.
public struct PTDebugInspectorSnapshotEnvelope: Sendable, Equatable {
    public let snapshot: PTDebugInspectorSnapshot
    public let revision: UInt64
    public let sceneIdentifier: String?

    public init(snapshot: PTDebugInspectorSnapshot, revision: UInt64,
                sceneIdentifier: String?) {
        self.snapshot = snapshot
        self.revision = revision
        self.sceneIdentifier = sceneIdentifier
    }
}

/// Bounded transport/display unit for a hierarchy snapshot.  UIKit collection
/// still happens on MainActor, but consumers can render or transmit one small
/// unit at a time instead of retaining a second full-tree copy.
public struct PTDebugInspectorSnapshotChunk: Codable, Equatable, Sendable {
    public let sessionID: UUID
    public let sceneIdentifier: String?
    public let revision: UInt64
    public let index: Int
    public let total: Int
    public let nodes: [PTDebugInspectorNode]
    public let wasTruncated: Bool

    public init(sessionID: UUID,
                sceneIdentifier: String?,
                revision: UInt64,
                index: Int,
                total: Int,
                nodes: [PTDebugInspectorNode],
                wasTruncated: Bool) {
        self.sessionID = sessionID
        self.sceneIdentifier = sceneIdentifier
        self.revision = revision
        self.index = max(0, index)
        self.total = max(1, total)
        self.nodes = nodes
        self.wasTruncated = wasTruncated
    }
}

/// UI-neutral property descriptors derived from a node's sanitized attributes.
/// The descriptor deliberately carries a localization key instead of a UI
/// string so UIKit and SwiftUI panels can localize independently.
public struct PTDebugInspectorPropertyDescriptor: Codable, Equatable, Sendable, Hashable, Identifiable {
    public enum ValueKind: String, Codable, Sendable, Hashable {
        case boolean
        case number
        case text
    }

    public let id: String
    public let key: String
    public let localizationKey: String
    public let value: String
    public let kind: ValueKind
    public let isEditable: Bool

    public init(key: String, value: String, kind: ValueKind, isEditable: Bool) {
        self.id = key
        self.key = key
        self.localizationKey = "inspector.property." + key
        self.value = value
        self.kind = kind
        self.isEditable = isEditable
    }
}

/// One Inspector node. The ID is session-scoped and must not be interpreted as
/// a raw object address or a durable application identity.
public struct PTDebugInspectorNode: Codable, Equatable, Sendable, Identifiable {
    public let id: String
    public let parentID: String?
    public let kind: String
    public let name: String
    public let detail: String?
    public let frame: PTDebugInspectorRect?
    public let attributes: [String: String]
    public let constraints: [PTDebugInspectorConstraintSnapshot]
    public let previewBase64: String?
    public let depth: Int

    private enum CodingKeys: String, CodingKey {
        case id, parentID, kind, name, detail, frame, attributes, constraints, previewBase64, depth
    }

    public init(id: String,
                parentID: String? = nil,
                kind: String,
                name: String,
                detail: String? = nil,
                frame: PTDebugInspectorRect? = nil,
                attributes: [String: String] = [:],
                constraints: [PTDebugInspectorConstraintSnapshot] = [],
                previewBase64: String? = nil,
                depth: Int = 0) {
        self.id = id
        self.parentID = parentID
        self.kind = kind
        self.name = name
        self.detail = detail
        self.frame = frame
        self.attributes = attributes
        self.constraints = constraints
        self.previewBase64 = previewBase64
        self.depth = max(0, depth)
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        parentID = try container.decodeIfPresent(String.self, forKey: .parentID)
        kind = try container.decode(String.self, forKey: .kind)
        name = try container.decode(String.self, forKey: .name)
        detail = try container.decodeIfPresent(String.self, forKey: .detail)
        frame = try container.decodeIfPresent(PTDebugInspectorRect.self, forKey: .frame)
        attributes = try container.decodeIfPresent([String: String].self, forKey: .attributes) ?? [:]
        constraints = try container.decodeIfPresent(
            [PTDebugInspectorConstraintSnapshot].self,
            forKey: .constraints
        ) ?? []
        previewBase64 = try container.decodeIfPresent(String.self, forKey: .previewBase64)
        depth = max(0, try container.decodeIfPresent(Int.self, forKey: .depth) ?? 0)
    }

    /// Preview bytes are intentionally excluded from identity and diff logic.
    public var identityValue: PTDebugInspectorNode {
        PTDebugInspectorNode(id: id, parentID: parentID, kind: kind, name: name,
                             detail: detail, frame: frame, attributes: attributes,
                             constraints: constraints,
                             previewBase64: nil, depth: depth)
    }

    /// Stable, UI-neutral descriptors for a property panel. Only the two
    /// properties backed by the closed Runtime mutation enum are editable.
    public var propertyDescriptors: [PTDebugInspectorPropertyDescriptor] {
        attributes.keys.sorted().compactMap { key in
            guard let value = attributes[key] else { return nil }
            let kind: PTDebugInspectorPropertyDescriptor.ValueKind
            if value == "true" || value == "false" {
                kind = .boolean
            } else if let number = Double(value), number.isFinite {
                kind = .number
            } else {
                kind = .text
            }
            return PTDebugInspectorPropertyDescriptor(
                key: key,
                value: value,
                kind: kind,
                isEditable: key == "isHidden" || key == "alpha")
        }
    }
}

/// Pure-value constraint diagnostics. UIKit converts into this model at the
/// Runtime boundary; Core never imports UIKit or pretends to solve conflicts.
public struct PTDebugInspectorConstraintSnapshot: Codable, Equatable, Sendable, Hashable {
    public enum Axis: String, Codable, Sendable, Hashable {
        case horizontal
        case vertical
        case unknown
    }

    public enum Relation: String, Codable, Sendable, Hashable {
        case lessThanOrEqual
        case equal
        case greaterThanOrEqual
        case unknown
    }

    public let identifier: String?
    public let firstItem: String
    public let secondItem: String?
    public let axis: Axis
    public let relation: Relation
    public let constant: Double
    public let multiplier: Double
    public let priority: Double
    public let isActive: Bool
    public let canEditConstant: Bool
    public let canEditPriority: Bool
    public let canEditIdentifier: Bool

    /// UI-neutral diagnostics used by Inspector and Studio to explain why a
    /// constraint deserves attention.  This is intentionally descriptive only;
    /// it never authorizes a remote layout mutation.
    public var diagnosticTags: [String] {
        var tags: [String] = []
        if !isActive { tags.append("inactive") }
        if priority < 1 { tags.append("veryLowPriority") }
        else if priority < 750 { tags.append("lowerPriority") }
        if multiplier == 0 || !multiplier.isFinite { tags.append("invalidMultiplier") }
        if secondItem == nil && axis == .unknown { tags.append("ambiguousItem") }
        return tags
    }

    public init?(identifier: String?,
                 firstItem: String,
                 secondItem: String?,
                 axis: Axis,
                 relation: Relation,
                 constant: Double,
                 multiplier: Double,
                 priority: Double,
                 isActive: Bool,
                 canEditConstant: Bool = true,
                 canEditPriority: Bool = true,
                 canEditIdentifier: Bool = true) {
        guard
            !firstItem.isEmpty,
            constant.isFinite,
            multiplier.isFinite,
            priority.isFinite,
            (0...1_000).contains(priority)
        else {
            return nil
        }

        self.identifier = identifier?.isEmpty == true ? nil : identifier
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

    private enum CodingKeys: String, CodingKey {
        case identifier, firstItem, secondItem, axis, relation, constant, multiplier,
             priority, isActive, canEditConstant, canEditPriority, canEditIdentifier
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        guard let value = Self(
            identifier: try container.decodeIfPresent(String.self, forKey: .identifier),
            firstItem: try container.decode(String.self, forKey: .firstItem),
            secondItem: try container.decodeIfPresent(String.self, forKey: .secondItem),
            axis: try container.decode(Axis.self, forKey: .axis),
            relation: try container.decode(Relation.self, forKey: .relation),
            constant: try container.decode(Double.self, forKey: .constant),
            multiplier: try container.decode(Double.self, forKey: .multiplier),
            priority: try container.decode(Double.self, forKey: .priority),
            isActive: try container.decode(Bool.self, forKey: .isActive),
            canEditConstant: try container.decodeIfPresent(Bool.self, forKey: .canEditConstant) ?? true,
            canEditPriority: try container.decodeIfPresent(Bool.self, forKey: .canEditPriority) ?? true,
            canEditIdentifier: try container.decodeIfPresent(Bool.self, forKey: .canEditIdentifier) ?? true
        ) else {
            throw DecodingError.dataCorruptedError(
                forKey: .firstItem,
                in: container,
                debugDescription: "Invalid Inspector constraint values"
            )
        }
        self = value
    }
}

public enum PTDebugInspectorSnapshotValidationError: Error, Equatable, Sendable {
    case emptyNodeID
    case duplicateNodeID(String)
    case orphanParent(nodeID: String, parentID: String)
    case cycle(nodeID: String)
    case invalidDepth(nodeID: String)
}

public struct PTDebugInspectorSnapshot: Codable, Equatable, Sendable {
    public let sessionID: UUID
    public let sceneCount: Int
    public let nodes: [PTDebugInspectorNode]
    public let wasTruncated: Bool

    public init(sessionID: UUID,
                sceneCount: Int = 0,
                nodes: [PTDebugInspectorNode] = [],
                wasTruncated: Bool = false) {
        self.sessionID = sessionID
        self.sceneCount = max(0, sceneCount)
        self.nodes = nodes
        self.wasTruncated = wasTruncated
    }

    public var validationErrors: [PTDebugInspectorSnapshotValidationError] {
        var errors: [PTDebugInspectorSnapshotValidationError] = []
        var seenIDs = Set<String>()
        for node in nodes {
            guard !node.id.isEmpty else {
                errors.append(.emptyNodeID)
                continue
            }
            guard seenIDs.insert(node.id).inserted else {
                errors.append(.duplicateNodeID(node.id))
                continue
            }
            if node.depth < 0 || node.depth > 128 {
                errors.append(.invalidDepth(nodeID: node.id))
            }
        }
        let ids = Set(nodes.map(\.id))
        for node in nodes {
            if let parentID = node.parentID, !ids.contains(parentID) {
                errors.append(.orphanParent(nodeID: node.id, parentID: parentID))
            }
        }
        var parentByID: [String: String] = [:]
        for node in nodes where !node.id.isEmpty {
            if let parentID = node.parentID {
                parentByID[node.id] = parentID
            }
        }
        for node in nodes where !node.id.isEmpty {
            var path = Set<String>()
            var current: String? = node.id
            while let id = current, let parent = parentByID[id] {
                guard path.insert(id).inserted else {
                    errors.append(.cycle(nodeID: node.id))
                    break
                }
                current = parent
            }
        }
        return errors
    }

    public var isValid: Bool { validationErrors.isEmpty }

    /// Splits a validated snapshot into deterministic, bounded chunks.  The
    /// returned chunks carry the same session/revision/scope fence as the
    /// envelope, so a consumer cannot combine chunks from different sessions.
    public func chunked(maxNodesPerChunk: Int = 128,
                        revision: UInt64 = 0,
                        sceneIdentifier: String? = nil) -> [PTDebugInspectorSnapshotChunk] {
        let limit = min(max(1, maxNodesPerChunk), 2_000)
        let groups: [[PTDebugInspectorNode]]
        if nodes.isEmpty {
            groups = [[]]
        } else {
            groups = stride(from: 0, to: nodes.count, by: limit).map { start in
                Array(nodes[start..<min(nodes.count, start + limit)])
            }
        }
        return groups.enumerated().map { index, group in
            PTDebugInspectorSnapshotChunk(
                sessionID: sessionID,
                sceneIdentifier: sceneIdentifier,
                revision: revision,
                index: index,
                total: groups.count,
                nodes: group,
                wasTruncated: wasTruncated)
        }
    }

    init(sessionID: UUID, sceneCount: Int, nodes: [PTDebugInspectorNode], wasTruncated: Bool,
         validating: Bool) throws {
        self.init(sessionID: sessionID, sceneCount: sceneCount, nodes: nodes, wasTruncated: wasTruncated)
        if validating, let error = validationErrors.first {
            throw error
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let sessionID = try container.decode(UUID.self, forKey: .sessionID)
        let sceneCount = try container.decodeIfPresent(Int.self, forKey: .sceneCount) ?? 0
        let nodes = try container.decodeIfPresent([PTDebugInspectorNode].self, forKey: .nodes) ?? []
        let wasTruncated = try container.decodeIfPresent(Bool.self, forKey: .wasTruncated) ?? false
        do {
            try self.init(sessionID: sessionID, sceneCount: sceneCount, nodes: nodes,
                          wasTruncated: wasTruncated, validating: true)
        } catch let error as PTDebugInspectorSnapshotValidationError {
            throw DecodingError.dataCorruptedError(
                forKey: .nodes,
                in: container,
                debugDescription: "Invalid Inspector snapshot: \(error)"
            )
        }
    }

    /// `.` is deliberately the explicit all-tree token used by the old UI.
    /// Empty queries also preserve the historical all-tree result.
    public func filtered(query: String) -> [PTDebugInspectorNode] {
        guard isValid, let parentByID = Self.uniqueNodeMap(nodes) else { return [] }
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !needle.isEmpty, needle != "." else { return nodes }
        let foldedNeedle = needle.folding(options: [.caseInsensitive, .diacriticInsensitive],
                                          locale: .current)
        let matches = Set(nodes.compactMap { node -> String? in
            let haystack = [node.name, node.kind, node.detail ?? ""]
                .joined(separator: " ")
                .folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)
            return haystack.contains(foldedNeedle) ? node.id : nil
        })
        guard !matches.isEmpty else { return [] }

        // Keep matching nodes and their ancestors so a filtered result remains
        // navigable instead of producing disconnected leaf rows.
        var visible = matches
        var changed = true
        while changed {
            changed = false
            for id in Array(visible) {
                if let parent = parentByID[id]?.parentID, visible.insert(parent).inserted {
                    changed = true
                }
            }
        }
        return nodes.filter { visible.contains($0.id) }
    }

    static func uniqueNodeMap(_ nodes: [PTDebugInspectorNode]) -> [String: PTDebugInspectorNode]? {
        var result: [String: PTDebugInspectorNode] = [:]
        for node in nodes {
            guard !node.id.isEmpty, result[node.id] == nil else { return nil }
            result[node.id] = node
        }
        return result
    }

    private enum CodingKeys: String, CodingKey {
        case sessionID, sceneCount, nodes, wasTruncated
    }
}

public struct PTDebugInspectorSnapshotDiff: Codable, Equatable, Sendable {
    public let insertedIDs: [String]
    public let removedIDs: [String]
    public let updatedIDs: [String]
    public let movedIDs: [String]

    public init(insertedIDs: [String] = [],
                removedIDs: [String] = [],
                updatedIDs: [String] = [],
                movedIDs: [String] = []) {
        self.insertedIDs = insertedIDs.sorted()
        self.removedIDs = removedIDs.sorted()
        self.updatedIDs = updatedIDs.sorted()
        self.movedIDs = movedIDs.sorted()
    }

    public static func between(_ old: PTDebugInspectorSnapshot,
                               _ new: PTDebugInspectorSnapshot) -> Self {
        guard let oldByID = PTDebugInspectorSnapshot.uniqueNodeMap(old.nodes),
              let newByID = PTDebugInspectorSnapshot.uniqueNodeMap(new.nodes) else {
            let oldIDs = Set(old.nodes.map(\.id).filter { !$0.isEmpty })
            let newIDs = Set(new.nodes.map(\.id).filter { !$0.isEmpty })
            return Self(insertedIDs: Array(newIDs.subtracting(oldIDs)),
                        removedIDs: Array(oldIDs.subtracting(newIDs)))
        }
        let inserted = newByID.keys.filter { oldByID[$0] == nil }
        let removed = oldByID.keys.filter { newByID[$0] == nil }
        let shared = oldByID.keys.filter { newByID[$0] != nil }
        let updated = shared.filter { oldByID[$0]?.identityValue != newByID[$0]?.identityValue }
        let moved = shared.filter { oldByID[$0]?.parentID != newByID[$0]?.parentID }
        return Self(insertedIDs: Array(inserted), removedIDs: Array(removed),
                    updatedIDs: Array(updated), movedIDs: Array(moved))
    }
}

