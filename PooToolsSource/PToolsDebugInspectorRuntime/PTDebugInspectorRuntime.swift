import Foundation
import UIKit
#if SWIFT_PACKAGE
import PToolsDebugInspectorCore
#endif

/// The only properties that can be changed through the Inspector runtime.
/// Keeping this list typed and closed prevents remote commands from becoming a
/// KVC or selector execution surface.
public enum PTDebugInspectorMutationProperty: String, Codable, Sendable {
    case isHidden
    case alpha
}

public enum PTDebugInspectorMutationError: String, Error, Sendable {
    case notRunning
    case sessionMismatch
    case snapshotMismatch
    case invalidNode
    case detachedView
    case unsupportedProperty
    case invalidValue
    case conflict
}

public struct PTDebugInspectorMutationReceipt: Sendable, Equatable {
    public let sessionID: UUID
    public let nodeID: String
    public let snapshotRevision: UInt64
    public let property: PTDebugInspectorMutationProperty
    public let previousValue: String
    public let appliedValue: String

    public init(sessionID: UUID, nodeID: String, snapshotRevision: UInt64,
                property: PTDebugInspectorMutationProperty,
                previousValue: String, appliedValue: String) {
        self.sessionID = sessionID
        self.nodeID = nodeID
        self.snapshotRevision = snapshotRevision
        self.property = property
        self.previousValue = previousValue
        self.appliedValue = appliedValue
    }
}

/// Owns the short-lived UIKit identity graph for one Inspector session.
/// IDs are stable only for the current session and never become persistence or
/// account identifiers. Weak entries prevent a diagnostic session from keeping
/// application views alive after a controller is dismissed.
@MainActor
public final class PTDebugInspectorNodeRegistry {
    private final class Entry {
        let id: String
        weak var view: UIView?
        var parentID: String?

        init(id: String, view: UIView, parentID: String?) {
            self.id = id
            self.view = view
            self.parentID = parentID
        }
    }

    private var entries: [String: Entry] = [:]
    private var idsByObject: [ObjectIdentifier: String] = [:]

    public init() {}

    public func register(_ view: UIView, parentID: String?) -> String {
        let objectID = ObjectIdentifier(view)
        if let existingID = idsByObject[objectID], let entry = entries[existingID], entry.view != nil {
            entry.parentID = parentID
            return existingID
        }

        let id = UUID().uuidString.lowercased()
        entries[id] = Entry(id: id, view: view, parentID: parentID)
        idsByObject[objectID] = id
        return id
    }

    public func view(for id: String) -> UIView? {
        guard let entry = entries[id], let view = entry.view else {
            remove(id: id)
            return nil
        }
        return view
    }

    public func parentID(for id: String) -> String? {
        entries[id]?.parentID
    }

    public func prune(keeping ids: Set<String>) {
        for id in entries.keys where !ids.contains(id) {
            remove(id: id)
        }
        for id in entries.keys where entries[id]?.view == nil {
            remove(id: id)
        }
    }

    public func clear() {
        entries.removeAll(keepingCapacity: true)
        idsByObject.removeAll(keepingCapacity: true)
    }

    private func remove(id: String) {
        guard let entry = entries.removeValue(forKey: id) else { return }
        if let view = entry.view, idsByObject[ObjectIdentifier(view)] == id {
            idsByObject[ObjectIdentifier(view)] = nil
        }
    }
}

/// The single UIKit collector used by both the on-device Inspector host and
/// Studio diagnostics. It uses an explicit bounded stack instead of recursive
/// `flatMap` traversal, and never retains a collected UIView after pruning.
@MainActor
public final class PTDebugInspectorViewCollector {
    private let registry: PTDebugInspectorNodeRegistry

    public init(registry: PTDebugInspectorNodeRegistry) {
        self.registry = registry
    }

    public func collect(sessionID: UUID,
                        options: PTDebugInspectorSnapshotOptions = .init()) -> PTDebugInspectorSnapshot {
        let resolved = options
        var nodes: [PTDebugInspectorNode] = []
        nodes.reserveCapacity(min(resolved.maxNodes, 900))
        var liveIDs = Set<String>()
        var visited = Set<ObjectIdentifier>()
        var truncated = false
        var sceneCount = 0
        var previewCount = 0
        var stack: [(view: UIView, parentID: String?, depth: Int, isWindow: Bool)] = []

        for scene in connectedForegroundScenes() {
            sceneCount += 1
            for window in scene.windows where !window.isHidden {
                stack.append((window, nil, 0, true))
            }
        }

        while let item = stack.popLast() {
            guard nodes.count < resolved.maxNodes else {
                truncated = true
                break
            }
            guard item.depth < resolved.maxDepth else {
                truncated = true
                continue
            }
            let objectID = ObjectIdentifier(item.view)
            guard visited.insert(objectID).inserted else { continue }

            let id = registry.register(item.view, parentID: item.parentID)
            liveIDs.insert(id)
            let frame = item.view.window == nil
                ? item.view.bounds
                : item.view.convert(item.view.bounds, to: nil)
            guard [frame.minX, frame.minY, frame.width, frame.height]
                .allSatisfy({ $0.isFinite && abs($0) <= 100_000 }) else {
                truncated = true
                continue
            }

            let preview = makePreview(for: item.view, isWindow: item.isWindow,
                                      existingCount: previewCount, options: resolved)
            if preview != nil { previewCount += 1 }
            nodes.append(PTDebugInspectorNode(
                id: id,
                parentID: item.parentID,
                kind: "UIView",
                name: String(describing: type(of: item.view)),
                detail: "depth \(item.depth) • \(item.view.subviews.count) subviews",
                frame: PTDebugInspectorRect(x: Double(frame.minX), y: Double(frame.minY),
                                            width: Double(frame.width), height: Double(frame.height)),
                attributes: attributes(for: item.view),
                constraints: constraintSnapshots(for: item.view),
                previewBase64: preview,
                depth: item.depth))

            let nextDepth = item.depth + 1
            if nextDepth >= resolved.maxDepth, !item.view.subviews.isEmpty {
                truncated = true
            } else {
                for child in item.view.subviews.reversed() {
                    stack.append((child, id, nextDepth, false))
                }
            }
        }

        registry.prune(keeping: liveIDs)
        return PTDebugInspectorSnapshot(sessionID: sessionID, sceneCount: sceneCount,
                                        nodes: nodes, wasTruncated: truncated)
    }

    private func connectedForegroundScenes() -> [UIWindowScene] {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .filter {
                $0.activationState == .foregroundActive ||
                $0.activationState == .foregroundInactive
            }
            .sorted { lhs, rhs in
                lhs.session.persistentIdentifier < rhs.session.persistentIdentifier
            }
    }

    private func attributes(for view: UIView) -> [String: String] {
        let activeCount = view.constraints.reduce(into: 0) { count, constraint in
            if constraint.isActive { count += 1 }
        }
        return [
            "isHidden": String(view.isHidden),
            "alpha": String(format: "%.2f", Double(view.alpha)),
            "subviewCount": String(view.subviews.count),
            "clipsToBounds": String(view.clipsToBounds),
            "translatesAutoresizingMaskIntoConstraints":
                String(view.translatesAutoresizingMaskIntoConstraints),
            "ownActiveConstraints": String(activeCount),
            "ownTotalConstraints": String(view.constraints.count),
            "isSecureTextEntry": String((view as? UITextField)?.isSecureTextEntry == true),
            "userInterfaceStyle": String(view.traitCollection.userInterfaceStyle.rawValue),
            "accessibilityContrast": String(view.traitCollection.accessibilityContrast.rawValue),
            "layoutDirection": String(view.effectiveUserInterfaceLayoutDirection.rawValue),
            "dynamicTypeSize": view.traitCollection.preferredContentSizeCategory.rawValue,
            "isAccessibilityElement": String(view.isAccessibilityElement),
            "accessibilityTraits": String(view.accessibilityTraits.rawValue)
        ]
    }

    private func constraintSnapshots(for view: UIView) -> [PTDebugInspectorConstraintSnapshot] {
        view.constraints.prefix(80).compactMap { constraint in
            let itemName: (AnyObject?) -> String? = { item in
                guard let item else { return nil }
                return String(describing: type(of: item))
            }
            let axis: PTDebugInspectorConstraintSnapshot.Axis = switch constraint.firstAttribute {
            case .left, .leftMargin, .right, .rightMargin, .leading, .leadingMargin,
                 .trailing, .trailingMargin, .centerX, .centerXWithinMargins, .width:
                .horizontal
            case .top, .topMargin, .bottom, .bottomMargin, .centerY, .centerYWithinMargins,
                 .lastBaseline, .firstBaseline, .height:
                .vertical
            case .notAnAttribute:
                .unknown
            @unknown default:
                .unknown
            }
            let relation: PTDebugInspectorConstraintSnapshot.Relation = switch constraint.relation {
            case .lessThanOrEqual: .lessThanOrEqual
            case .equal: .equal
            case .greaterThanOrEqual: .greaterThanOrEqual
            @unknown default: .unknown
            }
            return PTDebugInspectorConstraintSnapshot(
                identifier: constraint.identifier,
                firstItem: itemName(constraint.firstItem) ?? "Unknown",
                secondItem: itemName(constraint.secondItem),
                axis: axis,
                relation: relation,
                constant: Double(constraint.constant),
                multiplier: Double(constraint.multiplier),
                priority: Double(constraint.priority.rawValue),
                isActive: constraint.isActive,
                canEditConstant: false,
                canEditPriority: false,
                canEditIdentifier: false
            )
        }
    }

    private func makePreview(for view: UIView,
                             isWindow: Bool,
                             existingCount: Int,
                             options: PTDebugInspectorSnapshotOptions) -> String? {
        guard isWindow, existingCount < options.maxPreviewCount,
              options.maxPreviewBytes > 0,
              view.bounds.width > 0, view.bounds.height > 0,
              !containsSensitiveContent(in: view) else { return nil }
        let size = CGSize(width: min(460, view.bounds.width),
                          height: min(600, view.bounds.height))
        let renderer = UIGraphicsImageRenderer(size: size)
        let image = renderer.image { context in
            guard !view.drawHierarchy(in: CGRect(origin: .zero, size: size),
                                      afterScreenUpdates: false) else { return }
            view.layer.render(in: context.cgContext)
        }
        guard let data = image.jpegData(compressionQuality: 0.45),
              data.count <= options.maxPreviewBytes else { return nil }
        let encoded = data.base64EncodedString()
        guard encoded.utf8.count <= options.maxPreviewBytes else { return nil }
        return encoded
    }

    private func containsSensitiveContent(in root: UIView) -> Bool {
        var stack = [root]
        var visited = Set<ObjectIdentifier>()
        while let view = stack.popLast() {
            guard visited.insert(ObjectIdentifier(view)).inserted else { continue }
            if let field = view as? UITextField, field.isSecureTextEntry { return true }
            stack.append(contentsOf: view.subviews)
        }
        return false
    }
}

/// Session owner for UIKit Inspector runtime work. It does not create a
/// window, install a swizzle, or retain application controllers.
@MainActor
public final class PTDebugInspectorRuntime {
    public static let shared = PTDebugInspectorRuntime()

    public let registry = PTDebugInspectorNodeRegistry()
    public lazy var collector: PTDebugInspectorViewCollector = {
        PTDebugInspectorViewCollector(registry: registry)
    }()
    public private(set) var isRunning = false
    public private(set) var sessionID: UUID?
    /// Increments for every collected tree. Mutations must name the revision
    /// they were based on, so a stale Studio row cannot edit a replacement view.
    public private(set) var snapshotRevision: UInt64 = 0
    /// Presentation is injected by the authorized host. Keeping this narrow
    /// MainActor closure prevents Runtime from depending on InspectorUI.
    public var highlightHandler: (@MainActor (UIView) -> Void)?
    private var snapshotTask: Task<PTDebugInspectorSnapshot?, Never>?
    private var snapshotGeneration = 0

    public init() {}

    @discardableResult
    public func start() -> UUID {
        if !isRunning {
            isRunning = true
            sessionID = UUID()
            snapshotRevision = 0
            registry.clear()
        }
        return sessionID ?? UUID()
    }

    public func stop() {
        guard isRunning || sessionID != nil else { return }
        snapshotTask?.cancel()
        snapshotTask = nil
        snapshotGeneration &+= 1
        isRunning = false
        sessionID = nil
        snapshotRevision = 0
        registry.clear()
        highlightHandler = nil
    }

    public func highlight(_ view: UIView) {
        guard isRunning else { return }
        highlightHandler?(view)
    }

    public func snapshot(options: PTDebugInspectorSnapshotOptions = .init()) -> PTDebugInspectorSnapshot {
        guard isRunning, let sessionID else {
            return PTDebugInspectorSnapshot(sessionID: sessionID ?? UUID())
        }
        snapshotRevision &+= 1
        return collector.collect(sessionID: sessionID, options: options)
    }

    /// Applies one closed, value-validated mutation to a currently registered
    /// view. This is shared by local and Studio-facing mutation owners and is
    /// deliberately not expressed through KVC, selectors or reflection.
    @discardableResult
    public func applyMutation(sessionID requestedSessionID: UUID,
                              nodeID: String,
                              snapshotRevision requestedRevision: UInt64,
                              property: PTDebugInspectorMutationProperty,
                              value: String,
                              expectedCurrentValue: String? = nil)
        throws -> PTDebugInspectorMutationReceipt {
        let view = try resolveMutationTarget(sessionID: requestedSessionID,
                                             nodeID: nodeID,
                                             snapshotRevision: requestedRevision)
        switch property {
        case .isHidden:
            guard let newValue = Self.parseBool(value) else {
                throw PTDebugInspectorMutationError.invalidValue
            }
            let currentValue = String(view.isHidden)
            guard expectedCurrentValue == nil || expectedCurrentValue == currentValue else {
                throw PTDebugInspectorMutationError.conflict
            }
            view.isHidden = newValue
            return PTDebugInspectorMutationReceipt(
                sessionID: requestedSessionID, nodeID: nodeID,
                snapshotRevision: requestedRevision, property: property,
                previousValue: currentValue, appliedValue: String(newValue))

        case .alpha:
            guard let newValue = Double(value), newValue.isFinite,
                  (0.1...1).contains(newValue) else {
                throw PTDebugInspectorMutationError.invalidValue
            }
            let currentValue = Self.formatAlpha(view.alpha)
            guard expectedCurrentValue == nil || expectedCurrentValue == currentValue else {
                throw PTDebugInspectorMutationError.conflict
            }
            view.alpha = CGFloat(newValue)
            return PTDebugInspectorMutationReceipt(
                sessionID: requestedSessionID, nodeID: nodeID,
                snapshotRevision: requestedRevision, property: property,
                previousValue: currentValue, appliedValue: Self.formatAlpha(CGFloat(newValue)))
        }
    }

    /// Restores a previous value only if the target is still the same session,
    /// revision and current value that the transaction produced.
    public func restoreMutation(_ receipt: PTDebugInspectorMutationReceipt,
                                expectedCurrentValue: String? = nil) throws {
        let view = try resolveMutationTarget(sessionID: receipt.sessionID,
                                             nodeID: receipt.nodeID,
                                             snapshotRevision: receipt.snapshotRevision)
        switch receipt.property {
        case .isHidden:
            let currentValue = String(view.isHidden)
            guard currentValue == receipt.appliedValue,
                  expectedCurrentValue == nil || expectedCurrentValue == currentValue else {
                throw PTDebugInspectorMutationError.conflict
            }
            guard let oldValue = Self.parseBool(receipt.previousValue) else {
                throw PTDebugInspectorMutationError.invalidValue
            }
            view.isHidden = oldValue

        case .alpha:
            let currentValue = Self.formatAlpha(view.alpha)
            guard currentValue == receipt.appliedValue,
                  expectedCurrentValue == nil || expectedCurrentValue == currentValue else {
                throw PTDebugInspectorMutationError.conflict
            }
            guard let oldValue = Double(receipt.previousValue), oldValue.isFinite,
                  (0.1...1).contains(oldValue) else {
                throw PTDebugInspectorMutationError.invalidValue
            }
            view.alpha = CGFloat(oldValue)
        }
    }

    private func resolveMutationTarget(sessionID requestedSessionID: UUID,
                                       nodeID: String,
                                       snapshotRevision requestedRevision: UInt64) throws -> UIView {
        guard isRunning else { throw PTDebugInspectorMutationError.notRunning }
        guard self.sessionID == requestedSessionID else {
            throw PTDebugInspectorMutationError.sessionMismatch
        }
        guard snapshotRevision == requestedRevision else {
            throw PTDebugInspectorMutationError.snapshotMismatch
        }
        guard let view = registry.view(for: nodeID), view.window != nil,
              !(view is UIWindow) else {
            throw PTDebugInspectorMutationError.detachedView
        }
        return view
    }

    private static func parseBool(_ value: String) -> Bool? {
        switch value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "true", "1": return true
        case "false", "0": return false
        default: return nil
        }
    }

    private static func formatAlpha(_ value: CGFloat) -> String {
        String(format: "%.2f", Double(value))
    }

    /// Latest-wins snapshot entry point for remote polling. The yield points
    /// allow a superseded request to cancel before it traverses a large tree;
    /// the synchronous API remains available for local Inspector consumers.
    public func snapshotLatest(options: PTDebugInspectorSnapshotOptions = .init()) async -> PTDebugInspectorSnapshot? {
        guard isRunning, sessionID != nil else { return nil }
        snapshotGeneration &+= 1
        let generation = snapshotGeneration
        snapshotTask?.cancel()
        let collector = self.collector
        let sessionID = self.sessionID ?? UUID()
        let task: Task<PTDebugInspectorSnapshot?, Never> = Task { @MainActor in
            await Task.yield()
            guard !Task.isCancelled else { return nil }
            snapshotRevision &+= 1
            let snapshot = collector.collect(sessionID: sessionID, options: options)
            await Task.yield()
            guard !Task.isCancelled else { return nil }
            return snapshot
        }
        snapshotTask = task
        let result = await task.value
        guard generation == snapshotGeneration else { return nil }
        snapshotTask = nil
        return result
    }
}
