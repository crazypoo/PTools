import Foundation
import UIKit
#if SWIFT_PACKAGE
import PToolsDebugInspectorCore
#endif

private func ptInspectorAlphaString(_ value: CGFloat) -> String {
    let number = Double(value)
    return number.isFinite ? String(number) : "0"
}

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
    case nothingToUndo
}

/// Hosts may opt a view into the fail-closed Inspector privacy boundary.
/// A matching view prevents preview generation for the complete inspected tree.
public protocol PTDebugInspectorSensitiveView: AnyObject {}

public struct PTDebugInspectorMutationReceipt: Sendable, Equatable {
    public let sessionID: UUID
    public let nodeID: String
    public let snapshotRevision: UInt64
    public let property: PTDebugInspectorMutationProperty
    public let previousValue: String
    public let appliedValue: String

    init(sessionID: UUID, nodeID: String, snapshotRevision: UInt64,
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
        let objectID: ObjectIdentifier
        weak var view: UIView?
        var parentID: String?

        init(id: String, view: UIView, parentID: String?) {
            self.id = id
            self.objectID = ObjectIdentifier(view)
            self.view = view
            self.parentID = parentID
        }
    }

    private var entries: [String: Entry] = [:]
    private var idsByObject: [ObjectIdentifier: String] = [:]
    private var snapshotMembership = Set<String>()

    public init() {}

    public func register(_ view: UIView, parentID: String?) -> String {
        let objectID = ObjectIdentifier(view)
        if let existingID = idsByObject[objectID], let entry = entries[existingID], entry.view === view {
            // Local typed adapters register the same view without knowing the
            // collector's parent ID. Never erase a verified parent with nil.
            if let parentID { entry.parentID = parentID }
            return existingID
        }
        if let staleID = idsByObject[objectID] {
            remove(id: staleID)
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

    public func id(for view: UIView) -> String? {
        let objectID = ObjectIdentifier(view)
        guard let id = idsByObject[objectID], entries[id]?.view === view else {
            return nil
        }
        return id
    }

    public func parentID(for id: String) -> String? {
        entries[id]?.parentID
    }

    public func isMemberOfLatestSnapshot(_ id: String) -> Bool {
        snapshotMembership.contains(id)
    }

    public func replaceSnapshotMembership(_ ids: Set<String>) {
        snapshotMembership = ids
    }

    public func prune(keeping ids: Set<String>) {
        for id in Array(entries.keys) where !ids.contains(id) {
            remove(id: id)
        }
        for id in Array(entries.keys) where entries[id]?.view == nil {
            remove(id: id)
        }
    }

    public func clear() {
        entries.removeAll(keepingCapacity: true)
        idsByObject.removeAll(keepingCapacity: true)
        snapshotMembership.removeAll(keepingCapacity: true)
    }

    private func remove(id: String) {
        guard let entry = entries.removeValue(forKey: id) else { return }
        if idsByObject[entry.objectID] == id {
            idsByObject[entry.objectID] = nil
        }
    }
}

/// The single UIKit collector used by both the on-device Inspector host and
/// Studio diagnostics. It uses an explicit bounded stack instead of recursive
/// `flatMap` traversal, and never retains a collected UIView after pruning.
@MainActor
public final class PTDebugInspectorViewCollector {
    private let registry: PTDebugInspectorNodeRegistry

    /// Host-provided exclusions are evaluated on MainActor and fail closed:
    /// an incomplete privacy walk never produces a screenshot.
    public var sensitiveViewPredicate: ((UIView) -> Bool)?

    public init(registry: PTDebugInspectorNodeRegistry) {
        self.registry = registry
    }

    public func collect(sessionID: UUID,
                        options: PTDebugInspectorSnapshotOptions = .init(),
                        sceneIdentifier: String? = nil) -> PTDebugInspectorSnapshot {
        let resolved = options
        var nodes: [PTDebugInspectorNode] = []
        nodes.reserveCapacity(min(resolved.maxNodes, 900))
        var liveIDs = Set<String>()
        var visited = Set<ObjectIdentifier>()
        var truncated = false
        var sceneCount = 0
        var previewCount = 0
        var remainingConstraints = resolved.maxConstraints
        var stack: [(view: UIView, parentID: String?, depth: Int, isWindow: Bool)] = []
        let deadline = ProcessInfo.processInfo.systemUptime +
            (Double(resolved.maxTraversalMilliseconds) / 1_000)

        for scene in connectedForegroundScenes(sceneIdentifier: sceneIdentifier) {
            sceneCount += 1
            for window in scene.windows where !window.isHidden {
                guard stack.count < resolved.maxNodes else {
                    break
                }
                stack.append((window, nil, 0, true))
            }
        }

        while let item = stack.popLast() {
            guard ProcessInfo.processInfo.systemUptime <= deadline else {
                truncated = true
                break
            }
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

            let frame = item.view.window == nil
                ? item.view.bounds
                : item.view.convert(item.view.bounds, to: nil)
            guard [frame.minX, frame.minY, frame.width, frame.height]
                .allSatisfy({ $0.isFinite && abs($0) <= 100_000 }) else {
                truncated = true
                continue
            }

            // Register only after the node has passed the geometry boundary;
            // an invalid or omitted node must never remain remotely editable.
            let id = registry.register(item.view, parentID: item.parentID)
            liveIDs.insert(id)

            let preview = makePreview(for: item.view, isWindow: item.isWindow,
                                      existingCount: previewCount, options: resolved)
            if preview != nil { previewCount += 1 }
            let constraintLimit = min(80, remainingConstraints)
            let constraints = constraintSnapshots(for: item.view, limit: constraintLimit)
            if item.view.constraints.count > constraintLimit {
                truncated = true
            }
            remainingConstraints = max(0, remainingConstraints - constraints.count)
            nodes.append(PTDebugInspectorNode(
                id: id,
                parentID: item.parentID,
                kind: "UIView",
                name: String(describing: type(of: item.view)),
                detail: "depth \(item.depth) • \(item.view.subviews.count) subviews",
                frame: PTDebugInspectorRect(x: Double(frame.minX), y: Double(frame.minY),
                                            width: Double(frame.width), height: Double(frame.height)),
                attributes: attributes(for: item.view),
                constraints: constraints,
                previewBase64: preview,
                depth: item.depth))

            let nextDepth = item.depth + 1
            if nextDepth >= resolved.maxDepth, !item.view.subviews.isEmpty {
                truncated = true
            } else {
                for child in item.view.subviews.reversed() {
                    guard stack.count < resolved.maxNodes else {
                        truncated = true
                        break
                    }
                    stack.append((child, id, nextDepth, false))
                }
            }
        }

        registry.prune(keeping: liveIDs)
        return PTDebugInspectorSnapshot(sessionID: sessionID, sceneCount: sceneCount,
                                        nodes: nodes, wasTruncated: truncated)
    }

    private func connectedForegroundScenes(sceneIdentifier: String?) -> [UIWindowScene] {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .filter {
                guard sceneIdentifier == nil || $0.session.persistentIdentifier == sceneIdentifier else {
                    return false
                }
                return $0.activationState == .foregroundActive ||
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
            "alpha": ptInspectorAlphaString(view.alpha),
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

    private func constraintSnapshots(for view: UIView, limit: Int) -> [PTDebugInspectorConstraintSnapshot] {
        guard limit > 0 else { return [] }
        return view.constraints.prefix(limit).compactMap { constraint in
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
                // Constraint identifiers often contain business or test
                // data. They are intentionally omitted from the default
                // remote snapshot; editing identifiers is disabled anyway.
                identifier: nil,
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
              view.bounds.width.isFinite, view.bounds.height.isFinite else { return nil }
        let scan = containsSensitiveContent(in: view,
                                            maxNodes: options.maxNodes,
                                            maxDepth: options.maxDepth)
        guard scan.completed, !scan.isSensitive else { return nil }
        // A preview is a physical-pixel budget for the inspected window. A
        // detached view has no authoritative scene scale, so fail closed
        // instead of budgeting against UIScreen.main from another scene.
        guard let screen = view.window?.screen else { return nil }
        let rawSize = CGSize(width: min(460, view.bounds.width),
                             height: min(600, view.bounds.height))
        // A decoded RGBA image is an upper-bound budget for the renderer. The
        // JPEG byte limit is still checked after encoding, but it can no
        // longer be the first protection against an oversized allocation.
        let bytePixelBudget = max(1, options.maxPreviewBytes / 4)
        let pixelLimit = min(options.maxPreviewPixels, bytePixelBudget)
#if SWIFT_PACKAGE
        guard let renderBudget = PTDebugInspectorPixelBudget.fitting(
            width: Double(rawSize.width),
            height: Double(rawSize.height),
            scale: Double(screen.scale),
            maximumPixels: pixelLimit
        ) else { return nil }
        let displayScale = CGFloat(renderBudget.scale)
        let size = CGSize(width: renderBudget.pointWidth,
                          height: renderBudget.pointHeight)
#else
        let displayScale = max(1, screen.scale)
        let rawPixels = Double(rawSize.width) * Double(rawSize.height) *
            Double(screen.scale * screen.scale)
        let pixelScale = rawPixels > Double(pixelLimit)
            ? sqrt(Double(pixelLimit) / rawPixels)
            : 1
        let size = CGSize(width: max(1 / displayScale, rawSize.width * pixelScale),
                          height: max(1 / displayScale, rawSize.height * pixelScale))
#endif
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = displayScale
        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        let startedAt = ProcessInfo.processInfo.systemUptime
        let image = renderer.image { context in
            guard !view.drawHierarchy(in: CGRect(origin: .zero, size: size),
                                      afterScreenUpdates: false) else { return }
            view.layer.render(in: context.cgContext)
        }
        guard ProcessInfo.processInfo.systemUptime - startedAt <=
                (Double(options.maxTraversalMilliseconds) / 1_000) else { return nil }
        guard let cgImage = image.cgImage,
              cgImage.width * cgImage.height <= pixelLimit else { return nil }
        guard let data = image.jpegData(compressionQuality: 0.45),
              data.count <= options.maxPreviewBytes else { return nil }
        let encoded = data.base64EncodedString()
        guard encoded.utf8.count <= options.maxPreviewBytes else { return nil }
        return encoded
    }

    private struct SensitiveScanResult {
        let isSensitive: Bool
        let completed: Bool
    }

    private func containsSensitiveContent(in root: UIView,
                                          maxNodes: Int,
                                          maxDepth: Int) -> SensitiveScanResult {
        var stack: [(view: UIView, depth: Int)] = [(root, 0)]
        var visited = Set<ObjectIdentifier>()
        var scanned = 0
        let maxPending = max(1, min(maxNodes, 10_000))
        while let item = stack.popLast() {
            let view = item.view
            guard visited.insert(ObjectIdentifier(view)).inserted else { continue }
            scanned += 1
            guard scanned <= maxNodes else { return SensitiveScanResult(isSensitive: false, completed: false) }
            if let field = view as? UITextField, field.isSecureTextEntry {
                return SensitiveScanResult(isSensitive: true, completed: true)
            }
            if view is any PTDebugInspectorSensitiveView || sensitiveViewPredicate?(view) == true {
                return SensitiveScanResult(isSensitive: true, completed: true)
            }
            let tokens = "\(type(of: view)) \(view.accessibilityIdentifier ?? "")".lowercased()
            if tokens.contains("password") || tokens.contains("secret") ||
                tokens.contains("private") || tokens.contains("sensitive") ||
                tokens.contains("secure") {
                return SensitiveScanResult(isSensitive: true, completed: true)
            }
            if item.depth >= maxDepth, !view.subviews.isEmpty {
                return SensitiveScanResult(isSensitive: false, completed: false)
            }
            for child in view.subviews.reversed() {
                guard stack.count < maxPending else {
                    return SensitiveScanResult(isSensitive: false, completed: false)
                }
                stack.append((child, item.depth + 1))
            }
        }
        return SensitiveScanResult(isSensitive: false, completed: true)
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
    public var sensitiveViewPredicate: ((UIView) -> Bool)? {
        didSet { collector.sensitiveViewPredicate = sensitiveViewPredicate }
    }
    public private(set) var isRunning = false
    public private(set) var sessionID: UUID?
    public private(set) var sceneIdentifier: String?
    /// Increments for every collected tree. Mutations must name the revision
    /// they were based on, so a stale Studio row cannot edit a replacement view.
    public private(set) var snapshotRevision: UInt64 = 0
    /// Presentation is injected by the authorized host. Keeping this narrow
    /// MainActor closure prevents Runtime from depending on InspectorUI.
    public var highlightHandler: (@MainActor (UIView) -> Void)?
    private var snapshotTask: Task<PTDebugInspectorSnapshotEnvelope?, Never>?
    private var snapshotGeneration = 0
    private var mutationHistory: [PTDebugInspectorMutationReceipt] = []

    public init() {}

    @discardableResult
    public func start(scene: UIWindowScene? = nil) -> UUID {
        // A remote Studio session must never silently widen to every
        // foreground scene. Local callers select a scene explicitly and the
        // Studio bridge performs the same authorization before starting.
        guard let scene else {
            stop()
            return UUID()
        }
        let requestedSceneIdentifier = scene.session.persistentIdentifier
        if !isRunning || sceneIdentifier != requestedSceneIdentifier {
            if isRunning { stop() }
            isRunning = true
            sessionID = UUID()
            sceneIdentifier = requestedSceneIdentifier
            snapshotRevision = 0
            registry.clear()
            mutationHistory.removeAll(keepingCapacity: true)
            collector.sensitiveViewPredicate = sensitiveViewPredicate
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
        sceneIdentifier = nil
        snapshotRevision = 0
        registry.clear()
        mutationHistory.removeAll(keepingCapacity: true)
        highlightHandler = nil
    }

    public func highlight(_ view: UIView) {
        guard isRunning else { return }
        guard let id = registry.id(for: view), registry.isMemberOfLatestSnapshot(id) else { return }
        if let sceneIdentifier,
           view.window?.windowScene?.session.persistentIdentifier != sceneIdentifier {
            return
        }
        highlightHandler?(view)
    }

    /// Registers an already-visible local Inspector element in the same
    /// session registry used by Studio snapshots and mutations.
    @discardableResult
    public func register(_ view: UIView, parentID: String? = nil) -> String? {
        guard isRunning else { return nil }
        return registry.register(view, parentID: parentID)
    }

    /// Applies the same closed mutation contract to local Inspector controls.
    /// It only succeeds for a node already included in the latest collector
    /// snapshot; an omitted/truncated node remains non-editable remotely.
    @discardableResult
    public func applyLocalMutation(to view: UIView,
                                   property: PTDebugInspectorMutationProperty,
                                   value: String) -> Bool {
        guard isRunning, let sessionID,
              snapshotRevision > 0,
              let nodeID = registry.id(for: view),
              registry.isMemberOfLatestSnapshot(nodeID) else { return false }
        do {
            _ = try applyMutation(sessionID: sessionID,
                                  nodeID: nodeID,
                                  snapshotRevision: snapshotRevision,
                                  property: property,
                                  value: value)
            return true
        } catch {
            return false
        }
    }

    public func snapshot(options: PTDebugInspectorSnapshotOptions = .init()) -> PTDebugInspectorSnapshot {
        guard isRunning, let sessionID else {
            return PTDebugInspectorSnapshot(sessionID: sessionID ?? UUID())
        }
        snapshotRevision &+= 1
        let snapshot = collector.collect(sessionID: sessionID, options: options,
                                         sceneIdentifier: sceneIdentifier)
        registry.replaceSnapshotMembership(Set(snapshot.nodes.map(\.id)))
        return snapshot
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
            let receipt = PTDebugInspectorMutationReceipt(
                sessionID: requestedSessionID, nodeID: nodeID,
                snapshotRevision: requestedRevision, property: property,
                previousValue: currentValue, appliedValue: String(newValue))
            recordMutation(receipt)
            return receipt

        case .alpha:
            guard let newValue = Double(value), newValue.isFinite,
                  (0...1).contains(newValue) else {
                throw PTDebugInspectorMutationError.invalidValue
            }
            let currentValue = ptInspectorAlphaString(view.alpha)
            guard expectedCurrentValue == nil || expectedCurrentValue == currentValue else {
                throw PTDebugInspectorMutationError.conflict
            }
            view.alpha = CGFloat(newValue)
            let receipt = PTDebugInspectorMutationReceipt(
                sessionID: requestedSessionID, nodeID: nodeID,
                snapshotRevision: requestedRevision, property: property,
                previousValue: currentValue, appliedValue: ptInspectorAlphaString(CGFloat(newValue)))
            recordMutation(receipt)
            return receipt
        }
    }

    /// Restores the latest typed mutation owned by this Inspector session.
    /// The same session, snapshot membership and current-value fence used by a
    /// direct restore are enforced; a stale remote Undo cannot touch a new UI.
    @discardableResult
    public func undoLastMutation(sessionID requestedSessionID: UUID,
                                 expectedNodeID: String? = nil) throws -> PTDebugInspectorMutationReceipt {
        guard let receipt = mutationHistory.last,
              receipt.sessionID == requestedSessionID,
              expectedNodeID == nil || receipt.nodeID == expectedNodeID else {
            throw PTDebugInspectorMutationError.nothingToUndo
        }
        try restoreMutation(receipt, expectedCurrentValue: receipt.appliedValue)
        mutationHistory.removeLast()
        return receipt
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
            let currentValue = ptInspectorAlphaString(view.alpha)
            guard currentValue == receipt.appliedValue,
                  expectedCurrentValue == nil || expectedCurrentValue == currentValue else {
                throw PTDebugInspectorMutationError.conflict
            }
            guard let oldValue = Double(receipt.previousValue), oldValue.isFinite,
                  (0...1).contains(oldValue) else {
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
        guard registry.isMemberOfLatestSnapshot(nodeID) else {
            throw PTDebugInspectorMutationError.invalidNode
        }
        guard let view = registry.view(for: nodeID), view.window != nil,
              !(view is UIWindow) else {
            throw PTDebugInspectorMutationError.detachedView
        }
        if let sceneIdentifier,
           view.window?.windowScene?.session.persistentIdentifier != sceneIdentifier {
            throw PTDebugInspectorMutationError.detachedView
        }
        return view
    }

    private func recordMutation(_ receipt: PTDebugInspectorMutationReceipt) {
        mutationHistory.append(receipt)
        if mutationHistory.count > 32 {
            mutationHistory.removeFirst(mutationHistory.count - 32)
        }
    }

    private static func parseBool(_ value: String) -> Bool? {
        switch value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "true", "1": return true
        case "false", "0": return false
        default: return nil
        }
    }

    /// Latest-wins snapshot entry point for remote polling. The yield points
    /// allow a superseded request to cancel before it traverses a large tree;
    /// the synchronous API remains available for local Inspector consumers.
    public func snapshotLatest(options: PTDebugInspectorSnapshotOptions = .init()) async -> PTDebugInspectorSnapshot? {
        await snapshotLatestEnvelope(options: options)?.snapshot
    }

    public func snapshotLatestEnvelope(options: PTDebugInspectorSnapshotOptions = .init()) async -> PTDebugInspectorSnapshotEnvelope? {
        guard isRunning, sessionID != nil else { return nil }
        snapshotGeneration &+= 1
        let generation = snapshotGeneration
        snapshotTask?.cancel()
        let collector = self.collector
        let sessionID = self.sessionID ?? UUID()
        let sceneIdentifier = self.sceneIdentifier
        let task: Task<PTDebugInspectorSnapshotEnvelope?, Never> = Task { @MainActor [weak self] in
            guard let self else { return nil }
            await Task.yield()
            guard !Task.isCancelled else { return nil }
            let snapshot = collector.collect(sessionID: sessionID, options: options,
                                             sceneIdentifier: sceneIdentifier)
            await Task.yield()
            // Collection may have been superseded while yielding.  Do not
            // publish its revision or membership: those are the authorization
            // fence used by Studio mutations.
            guard !Task.isCancelled,
                  generation == snapshotGeneration,
                  isRunning,
                  self.sessionID == sessionID,
                  self.sceneIdentifier == sceneIdentifier else { return nil }
            snapshotRevision &+= 1
            let revision = snapshotRevision
            registry.replaceSnapshotMembership(Set(snapshot.nodes.map(\.id)))
            return PTDebugInspectorSnapshotEnvelope(snapshot: snapshot,
                                                    revision: revision,
                                                    sceneIdentifier: sceneIdentifier)
        }
        snapshotTask = task
        let result = await withTaskCancellationHandler(operation: {
            await task.value
        }, onCancel: {
            task.cancel()
        })
        guard generation == snapshotGeneration else { return nil }
        snapshotTask = nil
        return result
    }

    /// Returns a bounded sequence for UI/transport consumers that do not want
    /// to materialize a second full hierarchy representation.
    public func snapshotLatestChunks(options: PTDebugInspectorSnapshotOptions = .init(),
                                     maxNodesPerChunk: Int = 128) async
        -> [PTDebugInspectorSnapshotChunk]? {
        guard let envelope = await snapshotLatestEnvelope(options: options) else { return nil }
        return envelope.snapshot.chunked(maxNodesPerChunk: maxNodesPerChunk,
                                        revision: envelope.revision,
                                        sceneIdentifier: envelope.sceneIdentifier)
    }
}
