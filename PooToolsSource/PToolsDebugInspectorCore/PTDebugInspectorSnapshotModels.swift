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
}

/// Bounded, value-only snapshot options shared by local and Studio collectors.
public struct PTDebugInspectorSnapshotOptions: Codable, Equatable, Sendable {
    public let maxNodes: Int
    public let maxDepth: Int
    public let maxPreviewCount: Int
    public let maxPreviewBytes: Int

    public init(maxNodes: Int = 900,
                maxDepth: Int = 20,
                maxPreviewCount: Int = 1,
                maxPreviewBytes: Int = 120_000) {
        self.maxNodes = min(max(1, maxNodes), 10_000)
        self.maxDepth = min(max(1, maxDepth), 128)
        self.maxPreviewCount = min(max(0, maxPreviewCount), 4)
        self.maxPreviewBytes = min(max(0, maxPreviewBytes), 512_000)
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

    /// `.` is deliberately the explicit all-tree token used by the old UI.
    /// Empty queries also preserve the historical all-tree result.
    public func filtered(query: String) -> [PTDebugInspectorNode] {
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
        var parentByID = Dictionary(uniqueKeysWithValues: nodes.map { ($0.id, $0.parentID) })
        var changed = true
        while changed {
            changed = false
            for id in Array(visible) {
                if let parent = parentByID[id] ?? nil, visible.insert(parent).inserted {
                    changed = true
                }
            }
        }
        parentByID.removeAll(keepingCapacity: false)
        return nodes.filter { visible.contains($0.id) }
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
        let oldByID = Dictionary(uniqueKeysWithValues: old.nodes.map { ($0.id, $0) })
        let newByID = Dictionary(uniqueKeysWithValues: new.nodes.map { ($0.id, $0) })
        let inserted = newByID.keys.filter { oldByID[$0] == nil }
        let removed = oldByID.keys.filter { newByID[$0] == nil }
        let shared = oldByID.keys.filter { newByID[$0] != nil }
        let updated = shared.filter { oldByID[$0]?.identityValue != newByID[$0]?.identityValue }
        let moved = shared.filter { oldByID[$0]?.parentID != newByID[$0]?.parentID }
        return Self(insertedIDs: Array(inserted), removedIDs: Array(removed),
                    updatedIDs: Array(updated), movedIDs: Array(moved))
    }
}

