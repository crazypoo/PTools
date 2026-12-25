// English: Native, crash-safe and SnapKit-style Auto Layout primitives for PTools.
// Español: Primitivas nativas, seguras y con estilo SnapKit para Auto Layout de PTools.
// 中文：PTools 原生、防崩溃、SnapKit 风格的 Auto Layout 基础能力。

#if canImport(UIKit)
import Foundation
import UIKit

// English: UIKit layout values stay on MainActor because views and NSLayoutConstraint are not Sendable.
// Español: Los valores de layout de UIKit viven en MainActor porque las vistas y NSLayoutConstraint no son Sendable.
// 中文：UIKit 布局值全部位于 MainActor，因为 View 和 NSLayoutConstraint 不是 Sendable。
@MainActor
public enum PTLayoutRelation: String, Hashable {
    case equal
    case lessThanOrEqual
    case greaterThanOrEqual
}

@MainActor
public enum PTLayoutAttribute: String, Hashable {
    case top
    case bottom
    case leading
    case trailing
    case left
    case right
    case centerX
    case centerY
    case width
    case height
    case firstBaseline
    case lastBaseline
}

public struct PTLayoutPriority: Equatable, Sendable {
    public let rawValue: Float

    public init(_ rawValue: Float) {
        self.rawValue = rawValue
    }

    public static let required = PTLayoutPriority(1000)
    public static let high = PTLayoutPriority(750)
    public static let medium = PTLayoutPriority(749)
    public static let low = PTLayoutPriority(250)
}

// English: Stable IDs make diagnostics and update audits readable without exposing object addresses.
// Español: Los IDs estables hacen legibles los diagnósticos y las auditorías sin exponer direcciones de objetos.
// 中文：稳定 ID 让诊断和更新审计可读，同时不暴露对象地址。
public struct PTLayoutID: RawRepresentable, Hashable, Sendable {
    public let rawValue: String

    public init(_ rawValue: String) {
        self.rawValue = rawValue
    }

    public init(rawValue: String) {
        self.rawValue = rawValue
    }
}

@MainActor
public enum PTLayoutDiagnosticMode: String, Sendable {
    case strict
    case diagnostic
    case production
}

// English: Make autoresizing-mask ownership explicit for every PTLayout activation.
// Español: Hace explícita la propiedad de la máscara de autoresizing en cada activación de PTLayout.
// 中文：明确每次 PTLayout 激活时 autoresizing mask 的布局所有权。
@MainActor
public enum PTLayoutAutoresizingMaskPolicy: Sendable {
    case automaticForManagedViews
    case preserve
}

// English: Keep the default SnapKit-compatible behavior while allowing controlled mixed-layout escape hatches.
// Español: Mantiene el comportamiento compatible con SnapKit y permite excepciones controladas para layouts mixtos.
// 中文：保持兼容 SnapKit 的默认行为，同时为混合布局提供受控例外。
@MainActor
public enum PTLayoutConfiguration {
    public static var autoresizingMaskPolicy: PTLayoutAutoresizingMaskPolicy = .automaticForManagedViews
}

@MainActor
public enum PTLayoutIssueCode: String, Sendable {
    case missingSuperview = "PTL001"
    case noCommonAncestor = "PTL002"
    case orphanLayoutGuide = "PTL003"
    case signatureMismatch = "PTL004"
    case invalidConstraint = "PTL005"
    case invalidMultiplier = "PTL006"
    case hierarchyChanged = "PTL007"
    case ambiguousMatch = "PTL008"
    case updateNotFound = "PTL009"
    case invalidHandle = "PTL010"
    case invalidValue = "PTL011"
    case duplicateGroup = "PTL012"
    case partialMatch = "PTL013"
}

@MainActor
public struct PTLayoutIssue: Error, Equatable, Sendable {
    public let code: PTLayoutIssueCode
    public let owner: String
    public let anchor: String
    public let relatedTarget: String?
    public let fileID: String
    public let line: UInt
    public let function: String
    public let groupID: String?
    public let reason: String
    public let suggestion: String
    public let recovery: String
    public let sourceType: String
    public let occurrenceCount: Int

    public init(code: PTLayoutIssueCode,
                owner: String,
                anchor: String,
                relatedTarget: String? = nil,
                fileID: String = #fileID,
                line: UInt = #line,
                function: String = #function,
                groupID: String? = nil,
                reason: String,
                suggestion: String,
                recovery: String = "transaction skipped",
                sourceType: String = "PTLayout",
                occurrenceCount: Int = 1) {
        self.code = code
        self.owner = owner
        self.anchor = anchor
        self.relatedTarget = relatedTarget
        self.fileID = fileID
        self.line = line
        self.function = function
        self.groupID = groupID
        self.reason = reason
        self.suggestion = suggestion
        self.recovery = recovery
        self.sourceType = sourceType
        self.occurrenceCount = occurrenceCount
    }

    public var message: String {
        "[PTLayout][\(code.rawValue)][\(code)] \(reason) 建议：\(suggestion)"
    }
}

@MainActor
public struct PTLayoutChanges: Sendable {
    public let count: Int

    public init(count: Int) {
        self.count = count
    }
}

@MainActor
public enum PTLayoutResult {
    case success(PTLayoutChanges)
    case failure(PTLayoutIssue)

    public var isSuccess: Bool {
        if case .success = self { return true }
        return false
    }

    public var issue: PTLayoutIssue? {
        if case let .failure(issue) = self { return issue }
        return nil
    }

    public var changeCount: Int {
        if case let .success(changes) = self { return changes.count }
        return 0
    }
}

@MainActor
public enum PTLayoutDiagnostics {
    public static var mode: PTLayoutDiagnosticMode = .diagnostic
    public static var onFailure: (@MainActor (PTLayoutIssue) -> Void)?

    private static var latestIssues: [ObjectIdentifier: PTLayoutIssue] = [:]
    private static var repeatedIssues: [String: Int] = [:]
    private static var isReporting = false
    private static let maximumLatestIssues = 512
    private static let maximumRepeatedIssueKeys = 1024

    public static func latest(for view: UIView) -> PTLayoutIssue? {
        latestIssues[ObjectIdentifier(view)]
    }

    public static func clear(for view: UIView) {
        latestIssues.removeValue(forKey: ObjectIdentifier(view))
    }

    internal static func report(_ issue: PTLayoutIssue, ownerView: UIView?) {
        let ownerID = ownerView.map { String(ObjectIdentifier($0).hashValue) } ?? "none"
        let key = "\(ownerID)|\(issue.code.rawValue)|\(issue.fileID)|\(issue.line)"
        let count = (repeatedIssues[key] ?? 0) + 1
        repeatedIssues[key] = count
        let updated = PTLayoutIssue(code: issue.code,
                                    owner: issue.owner,
                                    anchor: issue.anchor,
                                    relatedTarget: issue.relatedTarget,
                                    fileID: issue.fileID,
                                    line: issue.line,
                                    function: issue.function,
                                    groupID: issue.groupID,
                                    reason: issue.reason,
                                    suggestion: issue.suggestion,
                                    recovery: issue.recovery,
                                    sourceType: issue.sourceType,
                                    occurrenceCount: count)
        if let ownerView {
            if latestIssues[ObjectIdentifier(ownerView)] == nil,
               latestIssues.count >= maximumLatestIssues,
               let oldestOwner = latestIssues.keys.first {
                latestIssues.removeValue(forKey: oldestOwner)
            }
            latestIssues[ObjectIdentifier(ownerView)] = updated
        }
        if repeatedIssues.count > maximumRepeatedIssueKeys,
           let oldestKey = repeatedIssues.keys.first,
           oldestKey != key {
            repeatedIssues.removeValue(forKey: oldestKey)
        }

        guard !isReporting else { return }
        isReporting = true
        defer { isReporting = false }
        onFailure?(updated)
        // English: Keep the standalone product observable without importing the PTools umbrella.
        // Español: Mantiene observable el producto independiente sin importar el umbrella de PTools.
        // 中文：让独立产品无需导入 PTools umbrella 也能看到诊断信息。
        if mode != .production {
            Swift.print(updated.message + " [\(updated.fileID):\(updated.line)]")
        }
    }
}

@MainActor
internal final class PTLayoutReference {
    weak var view: UIView?
    weak var guide: UILayoutGuide?

    init(view: UIView) {
        self.view = view
    }

    init(guide: UILayoutGuide) {
        self.guide = guide
    }

    var object: AnyObject? {
        view ?? guide
    }

    var owningView: UIView? {
        view ?? guide?.owningView
    }

    var identity: ObjectIdentifier? {
        guard let object else { return nil }
        return ObjectIdentifier(object)
    }

    var displayName: String {
        if let view { return String(describing: type(of: view)) }
        if let guide { return String(describing: type(of: guide)) }
        return "released-object"
    }
}

@MainActor
public struct PTLayoutAnchor {
    internal let reference: PTLayoutReference
    public let attribute: PTLayoutAttribute

    internal init(reference: PTLayoutReference, attribute: PTLayoutAttribute) {
        self.reference = reference
        self.attribute = attribute
    }

}

@MainActor
public struct PTLayoutAnchorGroup {
    internal let anchors: [PTLayoutAnchor]
    internal let transaction: PTLayoutTransaction?

    internal init(_ anchors: [PTLayoutAnchor], transaction: PTLayoutTransaction? = nil) {
        self.anchors = anchors
        self.transaction = transaction
    }

    internal var first: PTLayoutAnchor? { anchors.first }

    public var top: PTLayoutAnchorGroup { appending(.top) }
    public var bottom: PTLayoutAnchorGroup { appending(.bottom) }
    public var leading: PTLayoutAnchorGroup { appending(.leading) }
    public var trailing: PTLayoutAnchorGroup { appending(.trailing) }
    public var left: PTLayoutAnchorGroup { appending(.left) }
    public var right: PTLayoutAnchorGroup { appending(.right) }
    public var centerX: PTLayoutAnchorGroup { appending(.centerX) }
    public var centerY: PTLayoutAnchorGroup { appending(.centerY) }
    public var width: PTLayoutAnchorGroup { appending(.width) }
    public var height: PTLayoutAnchorGroup { appending(.height) }
    public var firstBaseline: PTLayoutAnchorGroup { appending(.firstBaseline) }
    public var lastBaseline: PTLayoutAnchorGroup { appending(.lastBaseline) }

    private func appending(_ attribute: PTLayoutAttribute) -> PTLayoutAnchorGroup {
        guard let first else { return self }
        guard !anchors.contains(where: { $0.attribute == attribute }) else { return self }
        return PTLayoutAnchorGroup(anchors + [PTLayoutAnchor(reference: first.reference, attribute: attribute)],
                                   transaction: transaction)
    }
}

@MainActor
public extension PTLayoutAnchorGroup {
    @discardableResult
    func equalTo(_ target: PTLayoutAnchor) -> PTLayoutRelationMaker {
        relation(.equal, target: .anchor(target))
    }

    @discardableResult
    func equalTo(_ target: PTLayoutAnchorGroup) -> PTLayoutRelationMaker {
        guard anchors.first != nil, let transaction else {
            return PTLayoutRelationMaker(transaction: nil, draftIDs: [])
        }
        guard anchors.count == target.anchors.count else {
            return transaction.add(self, target: .invalid("起点和目标锚点数量不一致"), relation: .equal)
        }
        let ids = zip(anchors, target.anchors).flatMap { firstAnchor, targetAnchor in
            transaction.add(PTLayoutAnchorGroup([firstAnchor]),
                             target: .anchor(targetAnchor),
                             relation: .equal).draftIDs
        }
        return PTLayoutRelationMaker(transaction: transaction, draftIDs: ids)
    }

    @discardableResult
    func equalTo(_ target: UIView) -> PTLayoutRelationMaker {
        relation(.equal, target: .reference(PTLayoutReference(view: target)))
    }

    @discardableResult
    func equalTo(_ target: UILayoutGuide) -> PTLayoutRelationMaker {
        relation(.equal, target: .reference(PTLayoutReference(guide: target)))
    }

    @discardableResult
    func equalTo(_ value: CGFloat) -> PTLayoutRelationMaker {
        relation(.equal, target: .number(value))
    }

    @discardableResult
    func equalTo(_ value: Double) -> PTLayoutRelationMaker {
        equalTo(CGFloat(value))
    }

    @discardableResult
    func equalTo(_ value: Int) -> PTLayoutRelationMaker {
        equalTo(CGFloat(value))
    }

    @discardableResult
    func equalTo(_ value: CGSize) -> PTLayoutRelationMaker {
        relation(.equal, target: .size(value))
    }

    @discardableResult
    func equalTo(_ value: UIEdgeInsets) -> PTLayoutRelationMaker {
        relation(.equal, target: .insets(value))
    }

    @discardableResult
    func lessThanOrEqualTo(_ target: PTLayoutAnchorGroup) -> PTLayoutRelationMaker {
        relationToAnchorGroup(target, relation: .lessThanOrEqual)
    }

    @discardableResult
    func lessThanOrEqualTo(_ target: PTLayoutAnchor) -> PTLayoutRelationMaker {
        relation(.lessThanOrEqual, target: .anchor(target))
    }

    @discardableResult
    func lessThanOrEqualTo(_ target: UIView) -> PTLayoutRelationMaker {
        relation(.lessThanOrEqual, target: .reference(PTLayoutReference(view: target)))
    }

    @discardableResult
    func lessThanOrEqualTo(_ target: UILayoutGuide) -> PTLayoutRelationMaker {
        relation(.lessThanOrEqual, target: .reference(PTLayoutReference(guide: target)))
    }

    @discardableResult
    func lessThanOrEqualTo(_ value: CGFloat) -> PTLayoutRelationMaker {
        relation(.lessThanOrEqual, target: .number(value))
    }

    @discardableResult
    func lessThanOrEqualTo(_ value: Double) -> PTLayoutRelationMaker {
        lessThanOrEqualTo(CGFloat(value))
    }

    @discardableResult
    func lessThanOrEqualTo(_ value: Int) -> PTLayoutRelationMaker {
        lessThanOrEqualTo(CGFloat(value))
    }

    @discardableResult
    func greaterThanOrEqualTo(_ target: PTLayoutAnchorGroup) -> PTLayoutRelationMaker {
        relationToAnchorGroup(target, relation: .greaterThanOrEqual)
    }

    @discardableResult
    func greaterThanOrEqualTo(_ target: PTLayoutAnchor) -> PTLayoutRelationMaker {
        relation(.greaterThanOrEqual, target: .anchor(target))
    }

    @discardableResult
    func greaterThanOrEqualTo(_ target: UIView) -> PTLayoutRelationMaker {
        relation(.greaterThanOrEqual, target: .reference(PTLayoutReference(view: target)))
    }

    @discardableResult
    func greaterThanOrEqualTo(_ target: UILayoutGuide) -> PTLayoutRelationMaker {
        relation(.greaterThanOrEqual, target: .reference(PTLayoutReference(guide: target)))
    }

    @discardableResult
    func greaterThanOrEqualTo(_ value: CGFloat) -> PTLayoutRelationMaker {
        relation(.greaterThanOrEqual, target: .number(value))
    }

    @discardableResult
    func greaterThanOrEqualTo(_ value: Double) -> PTLayoutRelationMaker {
        greaterThanOrEqualTo(CGFloat(value))
    }

    @discardableResult
    func greaterThanOrEqualTo(_ value: Int) -> PTLayoutRelationMaker {
        greaterThanOrEqualTo(CGFloat(value))
    }

    @discardableResult
    func equalToSuperview() -> PTLayoutRelationMaker {
        relation(.equal, target: .superview)
    }

    @discardableResult
    func lessThanOrEqualToSuperview() -> PTLayoutRelationMaker {
        relation(.lessThanOrEqual, target: .superview)
    }

    @discardableResult
    func greaterThanOrEqualToSuperview() -> PTLayoutRelationMaker {
        relation(.greaterThanOrEqual, target: .superview)
    }

    @discardableResult
    func equalToSuperviewSafeArea() -> PTLayoutRelationMaker {
        guard let first else { return relation(.equal, target: .invalid("空锚点组")) }
        guard let transaction else { return PTLayoutRelationMaker(transaction: nil, draftIDs: []) }
        let reference = first.reference
        let target = reference.view?.superview?.safeAreaLayoutGuide
            ?? reference.guide?.owningView?.safeAreaLayoutGuide
        guard let target else {
            return relation(.equal, target: .invalid("无法解析起点对应的 Safe Area"))
        }
        let targetReference = PTLayoutReference(guide: target)
        let ids = anchors.flatMap { anchor in
            transaction.add(PTLayoutAnchorGroup([anchor], transaction: transaction),
                            target: .anchor(PTLayoutAnchor(reference: targetReference,
                                                           attribute: anchor.attribute)),
                            relation: .equal).draftIDs
        }
        return PTLayoutRelationMaker(transaction: transaction, draftIDs: ids)
    }

    private func relation(_ relation: PTLayoutRelation,
                          target: PTLayoutTarget) -> PTLayoutRelationMaker {
        guard transaction != nil else { return PTLayoutRelationMaker(transaction: nil, draftIDs: []) }
        return transaction!.add(self, target: target, relation: relation)
    }

    private func relationToAnchorGroup(_ target: PTLayoutAnchorGroup,
                                      relation: PTLayoutRelation) -> PTLayoutRelationMaker {
        guard anchors.first != nil, let transaction else { return PTLayoutRelationMaker(transaction: nil, draftIDs: []) }
        guard anchors.count == target.anchors.count else {
            return transaction.add(self, target: .invalid("起点和目标锚点数量不一致"), relation: relation)
        }
        let ids = zip(anchors, target.anchors).flatMap { firstAnchor, targetAnchor in
            transaction.add(PTLayoutAnchorGroup([firstAnchor]),
                             target: .anchor(targetAnchor),
                             relation: relation).draftIDs
        }
        return PTLayoutRelationMaker(transaction: transaction, draftIDs: ids)
    }
}

@MainActor
public struct PTLayoutNamespace {
    fileprivate let owner: PTLayoutReference

    fileprivate init(view: UIView) {
        owner = PTLayoutReference(view: view)
    }

    fileprivate init(guide: UILayoutGuide) {
        owner = PTLayoutReference(guide: guide)
    }

    public var top: PTLayoutAnchorGroup { group(.top) }
    public var bottom: PTLayoutAnchorGroup { group(.bottom) }
    public var leading: PTLayoutAnchorGroup { group(.leading) }
    public var trailing: PTLayoutAnchorGroup { group(.trailing) }
    public var left: PTLayoutAnchorGroup { group(.left) }
    public var right: PTLayoutAnchorGroup { group(.right) }
    public var centerX: PTLayoutAnchorGroup { group(.centerX) }
    public var centerY: PTLayoutAnchorGroup { group(.centerY) }
    public var width: PTLayoutAnchorGroup { group(.width) }
    public var height: PTLayoutAnchorGroup { group(.height) }
    public var firstBaseline: PTLayoutAnchorGroup { group(.firstBaseline) }
    public var lastBaseline: PTLayoutAnchorGroup { group(.lastBaseline) }
    public var center: PTLayoutAnchorGroup { group(.centerX, .centerY) }
    public var size: PTLayoutAnchorGroup { group(.width, .height) }
    public var edges: PTLayoutAnchorGroup { group(.top, .leading, .bottom, .trailing) }
    public var horizontalEdges: PTLayoutAnchorGroup { group(.leading, .trailing) }
    public var verticalEdges: PTLayoutAnchorGroup { group(.top, .bottom) }

    @discardableResult
    public func makeConstraints(group: String? = nil,
                                active: Bool = true,
                                file: StaticString = #fileID,
                                line: UInt = #line,
                                _ closure: @MainActor (PTLayoutMaker) -> Void) -> PTLayoutResult {
        let transaction = PTLayoutTransaction(owner: owner,
                                              operation: .make,
                                              groupID: group,
                                              fileID: String(describing: file),
                                              line: line)
        closure(PTLayoutMaker(transaction: transaction))
        let prepared = PTLayoutEngine.prepare(transaction)
        guard case .success = prepared.result else { return prepared.result }
        guard let store = PTLayoutStoreRegistry.store(for: owner) else {
            let issue = PTLayoutIssue(code: .invalidConstraint,
                                      owner: owner.displayName,
                                      anchor: "make",
                                      fileID: String(describing: file),
                                      line: line,
                                      reason: "无法建立布局所有权存储。",
                                      suggestion: "确认布局对象仍然存活。")
            PTLayoutDiagnostics.report(issue, ownerView: owner.owningView)
            return .failure(issue)
        }
        if let issue = store.duplicateGroupIssue(named: group,
                                                 owner: owner,
                                                 fileID: String(describing: file),
                                                 line: line) {
            return .failure(issue)
        }
        if active {
            let activated = PTLayoutEngine.activateAtomically([prepared.group], registering: false)
            guard activated.isSuccess else { return activated }
            if let issue = store.register(prepared.group, named: group, owner: owner) {
                prepared.group.deactivate()
                return .failure(issue)
            }
            return activated
        }
        if let issue = store.register(prepared.group, named: group, owner: owner) {
            return .failure(issue)
        }
        return .success(PTLayoutChanges(count: prepared.group.constraints.count))
    }

    @discardableResult
    public func prepareConstraints(file: StaticString = #fileID,
                                   line: UInt = #line,
                                   _ closure: @MainActor (PTLayoutMaker) -> Void) -> PTLayoutConstraintGroup {
        let transaction = PTLayoutTransaction(owner: owner,
                                              operation: .prepare,
                                              groupID: nil,
                                              fileID: String(describing: file),
                                              line: line)
        closure(PTLayoutMaker(transaction: transaction))
        let prepared = PTLayoutEngine.prepare(transaction)
        if case .success = prepared.result {
            return prepared.group
        }
        return PTLayoutConstraintGroup(constraints: [], issue: prepared.result.issue)
    }

    @discardableResult
    public func updateConstraints(file: StaticString = #fileID,
                                  line: UInt = #line,
                                  _ closure: @MainActor (PTLayoutMaker) -> Void) -> PTLayoutResult {
        performUpdate(operation: .update, allowsImplicitMake: true, file: file, line: line, closure: closure)
    }

    @discardableResult
    public func updateIfExists(file: StaticString = #fileID,
                               line: UInt = #line,
                               _ closure: @MainActor (PTLayoutMaker) -> Void) -> PTLayoutResult {
        performUpdate(operation: .update, allowsImplicitMake: false, file: file, line: line, closure: closure)
    }

    @discardableResult
    public func upsertConstraints(file: StaticString = #fileID,
                                  line: UInt = #line,
                                  _ closure: @MainActor (PTLayoutMaker) -> Void) -> PTLayoutResult {
        let transaction = PTLayoutTransaction(owner: owner,
                                              operation: .update,
                                              groupID: nil,
                                              fileID: String(describing: file),
                                              line: line,
                                              allowsImplicitMake: false)
        closure(PTLayoutMaker(transaction: transaction))
        return PTLayoutEngine.upsert(transaction)
    }

    @discardableResult
    public func remakeConstraints(group: String? = nil,
                                  file: StaticString = #fileID,
                                  line: UInt = #line,
                                  _ closure: @MainActor (PTLayoutMaker) -> Void) -> PTLayoutResult {
        let transaction = PTLayoutTransaction(owner: owner,
                                              operation: .remake,
                                              groupID: group,
                                              fileID: String(describing: file),
                                              line: line)
        closure(PTLayoutMaker(transaction: transaction))
        let prepared = PTLayoutEngine.prepare(transaction)
        guard case .success = prepared.result else { return prepared.result }
        guard let store = PTLayoutStoreRegistry.store(for: owner) else {
            return .failure(PTLayoutIssue(code: .invalidConstraint,
                                          owner: owner.displayName,
                                          anchor: "remake",
                                          fileID: String(describing: file),
                                          line: line,
                                          reason: "无法建立布局所有权存储。",
                                          suggestion: "确认布局对象仍然存活。"))
        }
        if let issue = store.duplicateGroupIssue(named: group,
                                                 owner: owner,
                                                 replacing: store.handles(for: owner),
                                                 fileID: String(describing: file),
                                                 line: line) {
            return .failure(issue)
        }
        let old = store.handles(for: owner)
        let oldConstraints = old.flatMap(\.nativeConstraints)
        let oldActiveStates = oldConstraints.map(\.isActive)
        let oldMaskStates = old.compactMap { $0.owner?.view }.reduce(into: [ObjectIdentifier: (UIView, Bool)]()) { result, view in
            result[ObjectIdentifier(view)] = (view, view.translatesAutoresizingMaskIntoConstraints)
        }
        if let validationIssue = PTLayoutEngine.validationIssue(for: [prepared.group]) {
            PTLayoutDiagnostics.report(validationIssue, ownerView: owner.owningView)
            return .failure(validationIssue)
        }
        // English: Validate the replacement before touching the current owner set.
        // Español: Valida el reemplazo antes de tocar el conjunto actual del propietario.
        // 中文：先验证替换组，再修改当前 owner 的约束集合。
        old.forEach { $0.deactivate() }
        let activated = PTLayoutEngine.activateAtomically([prepared.group], registering: false)
        guard activated.isSuccess else {
            for (constraint, wasActive) in zip(oldConstraints, oldActiveStates) where wasActive {
                constraint.isActive = true
            }
            for (_, state) in oldMaskStates { state.0.translatesAutoresizingMaskIntoConstraints = state.1 }
            return activated
        }
        if let issue = store.register(prepared.group,
                                      named: group,
                                      owner: owner,
                                      replacing: old) {
            prepared.group.deactivate()
            for (constraint, wasActive) in zip(oldConstraints, oldActiveStates) where wasActive {
                constraint.isActive = true
            }
            return .failure(issue)
        }
        old.forEach { store.remove($0) }
        return activated
    }

    public func removeConstraints() {
        guard let store = PTLayoutStoreRegistry.store(for: owner) else { return }
        store.handles(for: owner).forEach { handle in
            handle.deactivate()
            store.remove(handle)
        }
    }

    @discardableResult
    public func activate(group: String, deactivating oldGroup: String? = nil) -> PTLayoutResult {
        guard let store = PTLayoutStoreRegistry.store(for: owner),
              let newGroup = store.namedGroup(group, owner: owner) else {
            return .failure(PTLayoutIssue(code: .updateNotFound,
                                          owner: owner.displayName,
                                          anchor: group,
                                          groupID: group,
                                          reason: "找不到命名约束组。",
                                          suggestion: "先使用 makeConstraints(group:active:) 创建约束组。"))
        }
        guard let oldGroup else {
            return newGroup.activate()
        }
        if oldGroup == group {
            return .success(PTLayoutChanges(count: 0))
        }
        guard let old = store.namedGroup(oldGroup, owner: owner) else {
            let issue = PTLayoutIssue(code: .updateNotFound,
                                      owner: owner.displayName,
                                      anchor: oldGroup,
                                      groupID: oldGroup,
                                      reason: "找不到要停用的命名约束组。",
                                      suggestion: "先使用 makeConstraints(group:active:) 创建旧组，或省略 deactivating 参数。")
            PTLayoutDiagnostics.report(issue, ownerView: owner.owningView)
            return .failure(issue)
        }
        return PTLayoutEngine.switchGroups(new: newGroup, old: old)
    }

    public func inspect() -> PTLayoutInspection {
        PTLayoutStoreRegistry.store(for: owner)?.inspection(for: owner)
            ?? PTLayoutInspection(owner: owner.displayName, constraints: [])
    }

    @discardableResult
    private func performUpdate(operation: PTLayoutOperation,
                               allowsImplicitMake: Bool,
                               file: StaticString,
                               line: UInt,
                               closure: @MainActor (PTLayoutMaker) -> Void) -> PTLayoutResult {
        let transaction = PTLayoutTransaction(owner: owner,
                                              operation: operation,
                                              groupID: nil,
                                              fileID: String(describing: file),
                                              line: line,
                                              allowsImplicitMake: allowsImplicitMake)
        closure(PTLayoutMaker(transaction: transaction))
        return PTLayoutEngine.update(transaction)
    }

    private func group(_ attributes: PTLayoutAttribute...) -> PTLayoutAnchorGroup {
        PTLayoutAnchorGroup(attributes.map { PTLayoutAnchor(reference: owner, attribute: $0) })
    }
}

@MainActor
public extension UIView {
    var ptLayout: PTLayoutNamespace {
        PTLayoutNamespace(view: self)
    }
}

@MainActor
public extension UILayoutGuide {
    var ptLayout: PTLayoutNamespace {
        PTLayoutNamespace(guide: self)
    }
}

@MainActor
public final class PTLayoutMaker {
    internal let transaction: PTLayoutTransaction

    internal init(transaction: PTLayoutTransaction) {
        self.transaction = transaction
    }

    public var top: PTLayoutAnchorGroup { transaction.group(.top) }
    public var bottom: PTLayoutAnchorGroup { transaction.group(.bottom) }
    public var leading: PTLayoutAnchorGroup { transaction.group(.leading) }
    public var trailing: PTLayoutAnchorGroup { transaction.group(.trailing) }
    public var left: PTLayoutAnchorGroup { transaction.group(.left) }
    public var right: PTLayoutAnchorGroup { transaction.group(.right) }
    public var centerX: PTLayoutAnchorGroup { transaction.group(.centerX) }
    public var centerY: PTLayoutAnchorGroup { transaction.group(.centerY) }
    public var width: PTLayoutAnchorGroup { transaction.group(.width) }
    public var height: PTLayoutAnchorGroup { transaction.group(.height) }
    public var firstBaseline: PTLayoutAnchorGroup { transaction.group(.firstBaseline) }
    public var lastBaseline: PTLayoutAnchorGroup { transaction.group(.lastBaseline) }
    public var center: PTLayoutAnchorGroup { transaction.group(.centerX, .centerY) }
    public var size: PTLayoutAnchorGroup { transaction.group(.width, .height) }
    public var edges: PTLayoutAnchorGroup { transaction.group(.top, .leading, .bottom, .trailing) }
    public var horizontalEdges: PTLayoutAnchorGroup { transaction.group(.leading, .trailing) }
    public var verticalEdges: PTLayoutAnchorGroup { transaction.group(.top, .bottom) }

    @discardableResult
    public func aspectRatio(_ ratio: CGFloat,
                            priority: PTLayoutPriority = .required,
                            file: StaticString = #fileID,
                            line: UInt = #line) -> PTLayoutConstraint {
        let relation = transaction.group(.width).equalTo(transaction.group(.height))
        relation.multipliedBy(ratio).priority(priority).labeled("aspect-ratio")
        return relation.constraint
    }

    @discardableResult
    public func relativeWidth(to view: UIView,
                              ratio: CGFloat,
                              file: StaticString = #fileID,
                              line: UInt = #line) -> PTLayoutConstraint {
        let relation = width.equalTo(view.ptLayout.width)
        relation.multipliedBy(ratio)
        return relation.constraint
    }

    @discardableResult
    public func relativeHeight(to view: UIView,
                               ratio: CGFloat,
                               file: StaticString = #fileID,
                               line: UInt = #line) -> PTLayoutConstraint {
        let relation = height.equalTo(view.ptLayout.height)
        relation.multipliedBy(ratio)
        return relation.constraint
    }
}

@MainActor
public final class PTLayoutRelationMaker {
    internal let transaction: PTLayoutTransaction?
    internal let draftIDs: [Int]

    internal init(transaction: PTLayoutTransaction?, draftIDs: [Int]) {
        self.transaction = transaction
        self.draftIDs = draftIDs
    }

    @discardableResult
    public func offset(_ value: CGFloat) -> Self {
        transaction?.update(draftIDs: draftIDs) { draft in
            draft.constant = value
            draft.insetMode = false
        }
        return self
    }

    @discardableResult
    public func inset(_ value: CGFloat) -> Self {
        transaction?.update(draftIDs: draftIDs) { draft in
            draft.constant = PTLayoutEngine.signedInset(value, for: draft.first.attribute)
            draft.insetMode = true
        }
        return self
    }

    @discardableResult
    public func inset(_ value: UIEdgeInsets) -> Self {
        transaction?.update(draftIDs: draftIDs) { draft in
            draft.constant = PTLayoutEngine.signedInset(value, for: draft.first.attribute)
            draft.insetMode = true
        }
        return self
    }

    @discardableResult
    public func directionalInset(_ value: NSDirectionalEdgeInsets) -> Self {
        transaction?.update(draftIDs: draftIDs) { draft in
            draft.constant = PTLayoutEngine.signedDirectionalInset(value, for: draft.first.attribute)
            draft.insetMode = true
        }
        return self
    }

    @discardableResult
    public func multipliedBy(_ value: CGFloat) -> Self {
        transaction?.update(draftIDs: draftIDs) { $0.multiplier = value }
        return self
    }

    @discardableResult
    public func dividedBy(_ value: CGFloat) -> Self {
        transaction?.update(draftIDs: draftIDs) { $0.multiplier = value == 0 ? .nan : 1 / value }
        return self
    }

    @discardableResult
    public func priority(_ value: PTLayoutPriority) -> Self {
        transaction?.update(draftIDs: draftIDs) { $0.priority = value.rawValue }
        return self
    }

    @discardableResult
    public func priority(_ value: UILayoutPriority) -> Self {
        transaction?.update(draftIDs: draftIDs) { $0.priority = value.rawValue }
        return self
    }

    @discardableResult
    public func priority(_ value: Float) -> Self {
        transaction?.update(draftIDs: draftIDs) { $0.priority = value }
        return self
    }

    @discardableResult
    public func labeled(_ value: String) -> Self {
        transaction?.update(draftIDs: draftIDs) { $0.identifier = value }
        return self
    }

    @discardableResult
    public func labeled(_ value: PTLayoutID) -> Self {
        labeled(value.rawValue)
    }

    public var constraint: PTLayoutConstraint {
        let handle = PTLayoutConstraint(owner: transaction?.owner,
                                        draftIDs: draftIDs,
                                        transaction: transaction)
        transaction?.register(handle: handle, draftIDs: draftIDs)
        return handle
    }
}

@MainActor
public enum PTLayoutOperation {
    case make
    case update
    case remake
    case prepare
}

@MainActor
internal enum PTLayoutTarget {
    case superview
    case reference(PTLayoutReference)
    case anchor(PTLayoutAnchor)
    case number(CGFloat)
    case size(CGSize)
    case insets(UIEdgeInsets)
    case invalid(String)
}

@MainActor
internal final class PTLayoutDraft {
    let first: PTLayoutAnchor
    let target: PTLayoutTarget
    var relation: PTLayoutRelation
    var constant: CGFloat = 0
    var multiplier: CGFloat = 1
    var priority: Float = UILayoutPriority.required.rawValue
    var identifier: String?
    var insetMode = false

    init(first: PTLayoutAnchor, target: PTLayoutTarget, relation: PTLayoutRelation) {
        self.first = first
        self.target = target
        self.relation = relation
    }
}

@MainActor
internal final class PTLayoutTransaction {
    let owner: PTLayoutReference
    let operation: PTLayoutOperation
    let groupID: String?
    let fileID: String
    let line: UInt
    let allowsImplicitMake: Bool
    var drafts: [PTLayoutDraft] = []
    private var handles: [PTLayoutConstraint] = []

    init(owner: PTLayoutReference,
         operation: PTLayoutOperation,
         groupID: String?,
         fileID: String,
         line: UInt,
         allowsImplicitMake: Bool = false) {
        self.owner = owner
        self.operation = operation
        self.groupID = groupID
        self.fileID = fileID
        self.line = line
        self.allowsImplicitMake = allowsImplicitMake
    }

    func group(_ attributes: PTLayoutAttribute...) -> PTLayoutAnchorGroup {
        PTLayoutAnchorGroup(attributes.map { PTLayoutAnchor(reference: owner, attribute: $0) }, transaction: self)
    }

    func add(_ firstGroup: PTLayoutAnchorGroup,
             target: PTLayoutTarget,
             relation: PTLayoutRelation) -> PTLayoutRelationMaker {
        var ids: [Int] = []
        if case let .anchor(targetAnchor) = target, targetAnchor.attribute != firstGroup.anchors.first?.attribute,
           firstGroup.anchors.count == 1 {
            // The target anchor carries its own attribute; this is a valid explicit anchor relation.
        }
        for first in firstGroup.anchors {
            let actualTarget: PTLayoutTarget
            if case .anchor = target,
               firstGroup.anchors.count > 1 {
                actualTarget = .invalid("单个目标锚点不能映射多个起点锚点")
            } else {
                actualTarget = target
            }
            drafts.append(PTLayoutDraft(first: first, target: actualTarget, relation: relation))
            ids.append(drafts.count - 1)
        }
        return PTLayoutRelationMaker(transaction: self, draftIDs: ids)
    }

    func update(draftIDs: [Int], _ body: (PTLayoutDraft) -> Void) {
        draftIDs.forEach { index in
            guard drafts.indices.contains(index) else { return }
            body(drafts[index])
        }
    }

    func register(handle: PTLayoutConstraint, draftIDs: [Int]) {
        handles.append(handle)
        handle.attach(drafts: draftIDs.compactMap { drafts.indices.contains($0) ? drafts[$0] : nil })
    }

    func allHandles() -> [PTLayoutConstraint] {
        handles
    }
}

@MainActor
public final class PTLayoutConstraint {
    private(set) public var identifier: String?
    private(set) public var isInvalidated = false
    internal var owner: PTLayoutReference?
    internal weak var transaction: PTLayoutTransaction?
    internal var entries: [PTLayoutEntry] = []
    internal var drafts: [PTLayoutDraft] = []
    internal var draftIDs: [Int] = []

    internal init(owner: PTLayoutReference?,
                     draftIDs: [Int],
                     transaction: PTLayoutTransaction?) {
        self.owner = owner
        self.draftIDs = draftIDs
        self.transaction = transaction
    }

    public var isActive: Bool {
        !entries.isEmpty && entries.allSatisfy { $0.native.isActive }
    }

    public var nativeConstraints: [NSLayoutConstraint] {
        entries.map(\.native)
    }

    public func activate() -> PTLayoutResult {
        PTLayoutEngine.activate(self)
    }

    public func deactivate() {
        guard !entries.isEmpty else { return }
        NSLayoutConstraint.deactivate(entries.map(\.native))
    }

    @discardableResult
    public func update(offset: CGFloat) -> PTLayoutResult {
        PTLayoutEngine.update(self, constants: entries.map { _ in offset }, inset: nil)
    }

    @discardableResult
    public func update(inset: UIEdgeInsets) -> PTLayoutResult {
        PTLayoutEngine.update(self, constants: nil, inset: inset)
    }

    @discardableResult
    public func update(priority: PTLayoutPriority) -> PTLayoutResult {
        PTLayoutEngine.updatePriority(self, priority: priority.rawValue)
    }

    internal func attach(drafts: [PTLayoutDraft]) {
        self.drafts = drafts
        identifier = drafts.compactMap(\.identifier).first
    }

    internal func attach(entries: [PTLayoutEntry]) {
        self.entries = entries
        identifier = entries.compactMap(\.identifier).first ?? identifier
        transaction = nil
        drafts = []
    }

    internal func invalidate() {
        isInvalidated = true
        entries.removeAll()
        drafts.removeAll()
        transaction = nil
    }
}

@MainActor
public final class PTLayoutConstraintGroup {
    public let constraints: [PTLayoutConstraint]
    public private(set) var issue: PTLayoutIssue?

    internal init(constraints: [PTLayoutConstraint], issue: PTLayoutIssue? = nil) {
        self.constraints = constraints
        self.issue = issue
    }

    @discardableResult
    public func activate() -> PTLayoutResult {
        PTLayoutEngine.activate(self)
    }

    public func deactivate() {
        constraints.forEach { $0.deactivate() }
    }

    public var isActive: Bool {
        !constraints.isEmpty && constraints.allSatisfy(\.isActive)
    }
}

@MainActor
internal final class PTLayoutEntry {
    var native: NSLayoutConstraint
    let signature: PTLayoutSignature
    let first: PTLayoutReference
    let second: PTLayoutReference?
    let firstAttribute: PTLayoutAttribute
    let secondAttribute: PTLayoutAttribute
    let relation: PTLayoutRelation
    let multiplier: CGFloat
    var constant: CGFloat
    var priority: Float
    var identifier: String?
    weak var handle: PTLayoutConstraint?

    init(native: NSLayoutConstraint,
         signature: PTLayoutSignature,
         first: PTLayoutReference,
         second: PTLayoutReference?,
         firstAttribute: PTLayoutAttribute,
         secondAttribute: PTLayoutAttribute,
         relation: PTLayoutRelation,
         multiplier: CGFloat,
         constant: CGFloat,
         priority: Float,
         identifier: String?) {
        self.native = native
        self.signature = signature
        self.first = first
        self.second = second
        self.firstAttribute = firstAttribute
        self.secondAttribute = secondAttribute
        self.relation = relation
        self.multiplier = multiplier
        self.constant = constant
        self.priority = priority
        self.identifier = identifier
    }
}

@MainActor
internal struct PTLayoutSignature: Hashable {
    let owner: ObjectIdentifier?
    let first: ObjectIdentifier?
    let firstAttribute: PTLayoutAttribute
    let relation: PTLayoutRelation
    let second: ObjectIdentifier?
    let secondAttribute: PTLayoutAttribute
    let multiplier: CGFloat
}

@MainActor
public struct PTLayoutInspection {
    public let owner: String
    public let constraints: [PTLayoutInspectionConstraint]

    public init(owner: String, constraints: [PTLayoutInspectionConstraint]) {
        self.owner = owner
        self.constraints = constraints
    }

    public func dumpConstraints() -> [[String: String]] {
        constraints.map { constraint in
            [
                "identifier": constraint.identifier ?? "",
                "firstAttribute": constraint.firstAttribute.rawValue,
                "secondAttribute": constraint.secondAttribute.rawValue,
                "relation": constraint.relation.rawValue,
                "constant": String(describing: constraint.constant),
                "priority": String(constraint.priority),
                "active": String(constraint.isActive)
            ]
        }
    }
}

@MainActor
public struct PTLayoutInspectionConstraint {
    public let identifier: String?
    public let firstAttribute: PTLayoutAttribute
    public let secondAttribute: PTLayoutAttribute
    public let relation: PTLayoutRelation
    public let constant: CGFloat
    public let priority: Float
    public let isActive: Bool
}

@MainActor
internal final class PTLayoutConstraintStore {
    private struct GroupKey: Hashable {
        let owner: ObjectIdentifier?
        let name: String
    }

    weak var view: UIView?
    private var handles: [PTLayoutConstraint] = []
    private var groups: [GroupKey: PTLayoutConstraintGroup] = [:]
    private var entriesBySignature: [PTLayoutSignature: [PTLayoutEntry]] = [:]

    init(view: UIView) {
        self.view = view
    }

    func register(_ group: PTLayoutConstraintGroup,
                  named name: String?,
                  owner: PTLayoutReference,
                  replacing: [PTLayoutConstraint] = []) -> PTLayoutIssue? {
        if let issue = duplicateGroupIssue(named: name,
                                           owner: owner,
                                           replacing: replacing) {
            return issue
        }
        for handle in group.constraints where !handles.contains(where: { $0 === handle }) {
            handles.append(handle)
        }
        if let name { groups[GroupKey(owner: owner.identity, name: name)] = group }
        prune()
        rebuildIndex()
        return nil
    }

    func remove(_ handle: PTLayoutConstraint) {
        handles.removeAll { $0 === handle || $0.isInvalidated }
        groups = groups.filter { !$0.value.constraints.contains(where: { $0 === handle }) }
        handle.invalidate()
        prune()
        rebuildIndex()
    }

    func handles(for owner: PTLayoutReference) -> [PTLayoutConstraint] {
        handles.filter { $0.owner?.identity == owner.identity && !$0.isInvalidated }
    }

    func contains(_ handle: PTLayoutConstraint) -> Bool {
        handles.contains { $0 === handle && !$0.isInvalidated }
    }

    func allHandles() -> [PTLayoutConstraint] {
        prune()
        return handles
    }

    func namedGroup(_ name: String, owner: PTLayoutReference) -> PTLayoutConstraintGroup? {
        prune()
        return groups[GroupKey(owner: owner.identity, name: name)]
    }

    func matchingEntries(for signature: PTLayoutSignature,
                         identifier: String?) -> [PTLayoutEntry] {
        prune()
        return (entriesBySignature[signature] ?? []).filter {
            $0.identifier == identifier && ($0.handle?.isInvalidated == false)
        }
    }

    func duplicateGroupIssue(named name: String?,
                             owner: PTLayoutReference,
                             replacing: [PTLayoutConstraint] = [],
                             fileID: String = #fileID,
                             line: UInt = #line) -> PTLayoutIssue? {
        guard let name,
              let existing = namedGroup(name, owner: owner) else { return nil }
        let canReplace = !replacing.isEmpty && existing.constraints.allSatisfy { old in
            replacing.contains { $0 === old }
        }
        guard !canReplace else { return nil }
        let issue = PTLayoutIssue(code: .duplicateGroup,
                                  owner: owner.displayName,
                                  anchor: name,
                                  fileID: fileID,
                                  line: line,
                                  groupID: name,
                                  reason: "同一布局 owner 已存在同名约束组，拒绝静默覆盖。",
                                  suggestion: "使用不同 group 名，或使用 remakeConstraints 明确替换当前 owner 的约束组。")
        PTLayoutDiagnostics.report(issue, ownerView: owner.owningView)
        return issue
    }

    func inspection(for owner: PTLayoutReference) -> PTLayoutInspection {
        let constraints = handles(for: owner).flatMap { handle in
            handle.entries.map {
                PTLayoutInspectionConstraint(identifier: $0.identifier,
                                             firstAttribute: $0.firstAttribute,
                                             secondAttribute: $0.secondAttribute,
                                             relation: $0.relation,
                                             constant: $0.constant,
                                             priority: $0.priority,
                                             isActive: $0.native.isActive)
            }
        }
        return PTLayoutInspection(owner: owner.displayName, constraints: constraints)
    }

    private func prune() {
        handles = handles.filter { !$0.isInvalidated }
        groups = groups.filter { _, group in
            group.constraints.contains { handle in handles.contains { $0 === handle } }
        }
    }

    private func rebuildIndex() {
        entriesBySignature.removeAll(keepingCapacity: true)
        for handle in handles where !handle.isInvalidated {
            for entry in handle.entries {
                entriesBySignature[entry.signature, default: []].append(entry)
            }
        }
    }
}

@MainActor
internal enum PTLayoutStoreRegistry {
    private static let registry = NSMapTable<UIView, PTLayoutConstraintStore>(keyOptions: .weakMemory,
                                                                                valueOptions: .strongMemory)

    static func store(for reference: PTLayoutReference) -> PTLayoutConstraintStore? {
        guard let view = reference.view ?? reference.guide?.owningView else { return nil }
        if let existing = registry.object(forKey: view) { return existing }
        let created = PTLayoutConstraintStore(view: view)
        registry.setObject(created, forKey: view)
        return created
    }
}


#endif
