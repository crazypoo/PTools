import UIKit

#if canImport(UIKit)
@MainActor
internal enum PTLayoutEngine {
    struct Prepared {
        let result: PTLayoutResult
        let group: PTLayoutConstraintGroup
    }

    struct Resolved {
        let draftID: Int
        let draft: PTLayoutDraft
        let first: PTLayoutReference
        let second: PTLayoutReference?
        let secondAttribute: PTLayoutAttribute
        let native: NSLayoutConstraint
        let signature: PTLayoutSignature
    }

    private struct ActivationPlan {
        let groups: [PTLayoutConstraintGroup]
        let entries: [PTLayoutEntry]
        let owner: PTLayoutReference?
        let issue: PTLayoutIssue?
    }

    static func prepare(_ transaction: PTLayoutTransaction) -> Prepared {
        if transaction.operation != .update {
            PTLayoutProfiler.record(operation: transaction.operation,
                                    count: transaction.drafts.count)
        }
        guard !transaction.drafts.isEmpty else {
            return Prepared(result: .success(PTLayoutChanges(count: 0)),
                            group: PTLayoutConstraintGroup(constraints: []))
        }
        guard let resolved = resolve(transaction.drafts,
                                     owner: transaction.owner,
                                     fileID: transaction.fileID,
                                     line: transaction.line,
                                     groupID: transaction.groupID) else {
            let issue = PTLayoutIssue(code: .invalidConstraint,
                                      owner: transaction.owner.displayName,
                                      anchor: "transaction",
                                      fileID: transaction.fileID,
                                      line: transaction.line,
                                      reason: "布局事务校验失败；具体原因已由诊断回调记录。",
                                      suggestion: "检查约束的目标、层级和属性组合。")
            let group = PTLayoutConstraintGroup(constraints: [], issue: issue)
            return Prepared(result: .failure(issue), group: group)
        }

        // draftID is normally assigned by `enumerated()`, but keep the invariant
        // explicit before creating the lookup table so a future resolver cannot
        // silently trap or overwrite an entry.
        guard Set(resolved.map(\.draftID)).count == resolved.count else {
            let issue = PTLayoutIssue(code: .ambiguousMatch,
                                      owner: transaction.owner.displayName,
                                      anchor: "draftID",
                                      fileID: transaction.fileID,
                                      line: transaction.line,
                                      reason: "布局事务包含重复的 draft ID。",
                                      suggestion: "每个事务内的 draft ID 必须唯一。")
            PTLayoutDiagnostics.report(issue, ownerView: transaction.owner.owningView)
            return Prepared(result: .failure(issue),
                            group: PTLayoutConstraintGroup(constraints: [], issue: issue))
        }
        var resolvedByID: [Int: Resolved] = [:]
        resolvedByID.reserveCapacity(resolved.count)
        for entry in resolved {
            // The duplicate guard above is intentionally kept separate from
            // construction so a future resolver cannot silently overwrite an
            // entry when this table is changed.
            guard resolvedByID.updateValue(entry, forKey: entry.draftID) == nil else {
                let issue = PTLayoutIssue(code: .ambiguousMatch,
                                          owner: transaction.owner.displayName,
                                          anchor: "draftID",
                                          fileID: transaction.fileID,
                                          line: transaction.line,
                                          reason: "布局事务包含重复的 draft ID。",
                                          suggestion: "每个事务内的 draft ID 必须唯一。")
                PTLayoutDiagnostics.report(issue, ownerView: transaction.owner.owningView)
                return Prepared(result: .failure(issue),
                                group: PTLayoutConstraintGroup(constraints: [], issue: issue))
            }
        }
        let handles = transaction.allHandles()
        var resultHandles: [PTLayoutConstraint] = []
        var claimedDraftIDs = Set<Int>()
        for handle in handles {
            let handleResolved = handle.draftIDs.compactMap { resolvedByID[$0] }
            guard handleResolved.count == handle.draftIDs.count else {
                let issue = PTLayoutIssue(code: .invalidConstraint,
                                          owner: transaction.owner.displayName,
                                          anchor: "handle",
                                          fileID: transaction.fileID,
                                          line: transaction.line,
                                          reason: "布局句柄引用了不存在的 draft ID。",
                                          suggestion: "不要跨事务复用 PTLayoutConstraint 句柄。")
                PTLayoutDiagnostics.report(issue, ownerView: transaction.owner.owningView)
                let group = PTLayoutConstraintGroup(constraints: [], issue: issue)
                return Prepared(result: .failure(issue), group: group)
            }
            handle.attach(entries: handleResolved.map { entry(from: $0, handle: handle) })
            claimedDraftIDs.formUnion(handle.draftIDs)
            resultHandles.append(handle)
        }
        for item in resolved where !claimedDraftIDs.contains(item.draftID) {
            let handle = PTLayoutConstraint(owner: transaction.owner,
                                            draftIDs: [item.draftID],
                                            transaction: nil)
            handle.attach(entries: [entry(from: item, handle: handle)])
            resultHandles.append(handle)
        }
        let group = PTLayoutConstraintGroup(constraints: resultHandles)
        return Prepared(result: .success(PTLayoutChanges(count: resolved.count)), group: group)
    }

    static func activate(_ group: PTLayoutConstraintGroup) -> PTLayoutResult {
        activateAtomically([group])
    }

    // English: Validate all groups first, then install and register them as one transaction.
    // Español: Valida todos los grupos primero y después los instala y registra como una sola transacción.
    // 中文：先统一校验所有约束组，再作为一个事务安装和登记。
    static func activateAtomically(_ groups: [PTLayoutConstraintGroup],
                                   registering: Bool = true) -> PTLayoutResult {
        let plan = activationPlan(for: groups)
        if let issue = plan.issue {
            PTLayoutDiagnostics.report(issue, ownerView: plan.owner?.owningView)
            return .failure(issue)
        }
        guard !plan.entries.isEmpty else { return .success(PTLayoutChanges(count: 0)) }

        let nativeConstraints = plan.entries.map(\.native)
        let priorActiveStates = nativeConstraints.map(\.isActive)
        let priorMaskStates = maskStates(for: plan.entries)
        prepareManagedViews(plan.entries)
        NSLayoutConstraint.activate(nativeConstraints)
        guard nativeConstraints.allSatisfy(\.isActive) else {
            restore(activeStates: priorActiveStates,
                    for: nativeConstraints,
                    masks: priorMaskStates)
            let owner = plan.owner
            let issue = PTLayoutIssue(code: .invalidConstraint,
                                      owner: owner?.displayName ?? "released-object",
                                      anchor: "activate",
                                      reason: "原生约束未完整安装。",
                                      suggestion: "检查约束层级和布局所有权。")
            PTLayoutDiagnostics.report(issue, ownerView: owner?.owningView)
            return .failure(issue)
        }
        if registering {
            var registeredHandles: [(store: PTLayoutConstraintStore, handle: PTLayoutConstraint)] = []
            for group in plan.groups {
                if let groupOwner = group.constraints.first?.owner,
                   let store = PTLayoutStoreRegistry.store(for: groupOwner) {
                    let newHandles = group.constraints.filter { !store.contains($0) }
                    if let issue = store.register(group, named: nil, owner: groupOwner) {
                        // Registration is part of the same transaction as native
                        // activation. Undo every registry insertion already made;
                        // otherwise a later failed group leaves a partial store.
                        for entry in registeredHandles.reversed() {
                            entry.store.remove(entry.handle)
                        }
                        restore(activeStates: priorActiveStates,
                                for: nativeConstraints,
                                masks: priorMaskStates)
                        return .failure(issue)
                    }
                    registeredHandles.append(contentsOf: newHandles.map { (store, $0) })
                } else {
                    for entry in registeredHandles.reversed() {
                        entry.store.remove(entry.handle)
                    }
                    restore(activeStates: priorActiveStates,
                            for: nativeConstraints,
                            masks: priorMaskStates)
                    let issue = PTLayoutIssue(code: .updateNotFound,
                                              owner: plan.owner?.displayName ?? "released-object",
                                              anchor: "store",
                                              reason: "布局注册表不可用，未提交原子布局事务。",
                                              suggestion: "确认布局 owner 仍然关联有效 View。")
                    return .failure(issue)
                }
            }
        }
        PTLayoutProfiler.recordInstalled(count: nativeConstraints.enumerated().filter { index, _ in
            !priorActiveStates[index]
        }.count)
        return .success(PTLayoutChanges(count: nativeConstraints.count))
    }

    static func activate(_ handle: PTLayoutConstraint) -> PTLayoutResult {
        guard !handle.isInvalidated, !handle.entries.isEmpty else {
            let issue = PTLayoutIssue(code: .invalidHandle,
                                      owner: handle.owner?.displayName ?? "released-object",
                                      anchor: "handle",
                                      reason: "布局句柄未附加有效的原生约束，无法激活。",
                                      suggestion: "使用当前事务返回的新句柄，不要复用已失效或未提交的句柄。")
            PTLayoutDiagnostics.report(issue, ownerView: handle.owner?.owningView)
            return .failure(issue)
        }
        return activate(PTLayoutConstraintGroup(constraints: [handle]))
    }

    static func update(_ transaction: PTLayoutTransaction) -> PTLayoutResult {
        PTLayoutProfiler.record(operation: .update, count: transaction.drafts.count)
        guard !transaction.drafts.isEmpty else { return .success(PTLayoutChanges(count: 0)) }
        guard let resolved = resolve(transaction.drafts,
                                     owner: transaction.owner,
                                     fileID: transaction.fileID,
                                     line: transaction.line,
                                     groupID: transaction.groupID) else {
            return .failure(PTLayoutIssue(code: .invalidConstraint,
                                          owner: transaction.owner.displayName,
                                          anchor: "update",
                                          fileID: transaction.fileID,
                                          line: transaction.line,
                                          reason: "更新事务校验失败。",
                                          suggestion: "请使用 remakeConstraints 修复结构变化。"))
        }
        guard let store = PTLayoutStoreRegistry.store(for: transaction.owner) else {
            let issue = PTLayoutIssue(code: .updateNotFound,
                                      owner: transaction.owner.displayName,
                                      anchor: "update",
                                      fileID: transaction.fileID,
                                      line: transaction.line,
                                      reason: "没有可更新的 PTLayout 约束。",
                                      suggestion: "先调用 makeConstraints，或明确调用 upsertConstraints。")
            PTLayoutDiagnostics.report(issue, ownerView: transaction.owner.owningView)
            return .failure(issue)
        }
        if store.handles(for: transaction.owner).isEmpty {
            guard transaction.allowsImplicitMake else {
                let issue = PTLayoutIssue(code: .updateNotFound,
                                          owner: transaction.owner.displayName,
                                          anchor: "update",
                                          fileID: transaction.fileID,
                                          line: transaction.line,
                                          reason: "没有可更新的 PTLayout 约束。",
                                          suggestion: "先调用 makeConstraints，或使用 updateConstraints 的兼容首次创建语义。")
                PTLayoutDiagnostics.report(issue, ownerView: transaction.owner.owningView)
                return .failure(issue)
            }
            let prepared = prepare(transaction)
            guard prepared.result.isSuccess else { return prepared.result }
            return activate(prepared.group)
        }
        let matches = findMatches(resolved, store: store)
        if let failure = matches.failure {
            PTLayoutDiagnostics.report(failure, ownerView: transaction.owner.owningView)
            return .failure(failure)
        }
        return applyResolvedUpdates(matches.entries, resolved: resolved)
    }

    static func upsert(_ transaction: PTLayoutTransaction) -> PTLayoutResult {
        PTLayoutProfiler.record(operation: .update, count: transaction.drafts.count)
        guard !transaction.drafts.isEmpty else { return .success(PTLayoutChanges(count: 0)) }
        guard let resolved = resolve(transaction.drafts,
                                     owner: transaction.owner,
                                     fileID: transaction.fileID,
                                     line: transaction.line,
                                     groupID: transaction.groupID) else {
            return .failure(PTLayoutIssue(code: .invalidConstraint,
                                          owner: transaction.owner.displayName,
                                          anchor: "upsert",
                                          fileID: transaction.fileID,
                                          line: transaction.line,
                                          reason: "upsert 事务校验失败。",
                                          suggestion: "检查约束的目标、层级和属性组合。"))
        }
        guard let store = PTLayoutStoreRegistry.store(for: transaction.owner) else {
            let issue = PTLayoutIssue(code: .updateNotFound,
                                      owner: transaction.owner.displayName,
                                      anchor: "upsert",
                                      fileID: transaction.fileID,
                                      line: transaction.line,
                                      reason: "没有可用的布局所有权存储。",
                                      suggestion: "确认布局对象仍然存活。")
            PTLayoutDiagnostics.report(issue, ownerView: transaction.owner.owningView)
            return .failure(issue)
        }
        let ownerHandles = store.handles(for: transaction.owner)
        guard !ownerHandles.isEmpty else {
            let prepared = prepare(transaction)
            guard prepared.result.isSuccess else { return prepared.result }
            return activate(prepared.group)
        }
        let matches = findMatches(resolved, store: store)
        if let failure = matches.failure {
            if failure.code == .updateNotFound && matches.matchedCount == 0 {
                let prepared = prepare(transaction)
                guard prepared.result.isSuccess else { return prepared.result }
                return activate(prepared.group)
            }
            let issue = matches.matchedCount > 0
                ? PTLayoutIssue(code: .partialMatch,
                                owner: failure.owner,
                                anchor: failure.anchor,
                                relatedTarget: failure.relatedTarget,
                                fileID: transaction.fileID,
                                line: transaction.line,
                                groupID: transaction.groupID,
                                reason: "upsert 事务只匹配到部分已有约束，拒绝部分更新和部分创建。",
                                suggestion: "使用完整的同一约束签名，或明确调用 remakeConstraints。")
                : failure
            PTLayoutDiagnostics.report(issue, ownerView: transaction.owner.owningView)
            return .failure(issue)
        }
        return applyResolvedUpdates(matches.entries, resolved: resolved)
    }

    static func update(_ handle: PTLayoutConstraint,
                       constants: [CGFloat]?,
                       inset: UIEdgeInsets?) -> PTLayoutResult {
        guard let issue = handleValidationIssue(handle) else {
            let values = handle.entries.enumerated().map { index, entry in
                constants?[safe: index]
                    ?? inset.map { signedInset($0, for: entry.firstAttribute) }
                    ?? entry.constant
            }
            guard values.allSatisfy(\.isFinite) else {
                let issue = PTLayoutIssue(code: .invalidValue,
                                          owner: handle.owner?.displayName ?? "released-object",
                                          anchor: "constant",
                                          reason: "offset/inset 计算结果必须是有限数值。",
                                          suggestion: "检查输入是否为 NaN、正负无穷或溢出结果。")
                PTLayoutDiagnostics.report(issue, ownerView: handle.owner?.owningView)
                return .failure(issue)
            }
            for (entry, value) in zip(handle.entries, values) {
                entry.native.constant = value
                entry.constant = value
            }
            return .success(PTLayoutChanges(count: handle.entries.count))
        }
        PTLayoutDiagnostics.report(issue, ownerView: handle.owner?.owningView)
        return .failure(issue)
    }

    static func updatePriority(_ handle: PTLayoutConstraint, priority: Float) -> PTLayoutResult {
        if let issue = handleValidationIssue(handle) {
            PTLayoutDiagnostics.report(issue, ownerView: handle.owner?.owningView)
            return .failure(issue)
        }
        guard priority.isFinite, priority >= 1, priority <= 1000 else {
            let issue = PTLayoutIssue(code: .invalidValue,
                                      owner: handle.owner?.displayName ?? "released-object",
                                      anchor: "priority",
                                      reason: "优先级必须在 1...1000 范围内。",
                                      suggestion: "使用 UILayoutPriority.required/high/low 或合法数值。")
            PTLayoutDiagnostics.report(issue, ownerView: handle.owner?.owningView)
            return .failure(issue)
        }
        guard handle.entries.contains(where: { $0.priority != priority }) else {
            return .success(PTLayoutChanges(count: handle.entries.count))
        }
        let oldNatives = handle.entries.map(\.native)
        let oldActiveStates = oldNatives.map(\.isActive)
        let replacements = handle.entries.map { makeNative(entry: $0, priority: priority) }
        NSLayoutConstraint.deactivate(oldNatives)
        NSLayoutConstraint.activate(replacements.enumerated().compactMap { index, native in
            oldActiveStates[index] ? native : nil
        })
        let activationSucceeded = replacements.enumerated().allSatisfy { index, native in
            native.isActive == oldActiveStates[index]
        }
        guard activationSucceeded else {
            NSLayoutConstraint.deactivate(replacements)
            NSLayoutConstraint.activate(oldNatives.enumerated().compactMap { index, native in
                oldActiveStates[index] ? native : nil
            })
            let issue = PTLayoutIssue(code: .invalidConstraint,
                                      owner: handle.owner?.displayName ?? "released-object",
                                      anchor: "priority",
                                      reason: "优先级替换未能保持原有激活状态。",
                                      suggestion: "保留旧约束并使用 remakeConstraints 重新构建。")
            PTLayoutDiagnostics.report(issue, ownerView: handle.owner?.owningView)
            return .failure(issue)
        }
        for (index, entry) in handle.entries.enumerated() {
            entry.native = replacements[index]
            entry.priority = priority
        }
        return .success(PTLayoutChanges(count: handle.entries.count))
    }

    private static func applyResolvedUpdates(_ updates: [PTLayoutEntry],
                                             resolved: [Resolved]) -> PTLayoutResult {
        guard updates.count == resolved.count else {
            let issue = PTLayoutIssue(code: .partialMatch,
                                      owner: updates.first?.first.displayName ?? "released-object",
                                      anchor: "update",
                                      reason: "更新匹配数量与事务数量不一致。",
                                      suggestion: "使用 remakeConstraints 重新建立完整约束集合。")
            PTLayoutDiagnostics.report(issue, ownerView: updates.first?.first.owningView)
            return .failure(issue)
        }
        let needsRebuild = updates.enumerated().contains { index, entry in
            entry.priority != resolved[index].draft.priority &&
                ((entry.priority >= UILayoutPriority.required.rawValue) !=
                    (resolved[index].draft.priority >= UILayoutPriority.required.rawValue))
        }
        if !needsRebuild {
            for (index, entry) in updates.enumerated() {
                let canonicalConstant = resolved[index].native.constant
                entry.native.constant = canonicalConstant
                if entry.priority != resolved[index].draft.priority {
                    entry.native.priority = UILayoutPriority(rawValue: resolved[index].draft.priority)
                    entry.priority = resolved[index].draft.priority
                }
                entry.constant = canonicalConstant
            }
            return .success(PTLayoutChanges(count: updates.count))
        }

        let oldNatives = updates.map(\.native)
        let oldActiveStates = oldNatives.map(\.isActive)
        let replacements = updates.enumerated().map { index, _ in
            makeNative(from: resolved[index], priority: resolved[index].draft.priority)
        }
        NSLayoutConstraint.deactivate(oldNatives)
        NSLayoutConstraint.activate(replacements.enumerated().compactMap { index, native in
            oldActiveStates[index] ? native : nil
        })
        guard replacements.enumerated().allSatisfy({ index, native in
            native.isActive == oldActiveStates[index]
        }) else {
            NSLayoutConstraint.deactivate(replacements)
            NSLayoutConstraint.activate(oldNatives.enumerated().compactMap { index, native in
                oldActiveStates[index] ? native : nil
            })
            let issue = PTLayoutIssue(code: .invalidConstraint,
                                      owner: updates.first?.first.displayName ?? "released-object",
                                      anchor: "priority",
                                      reason: "事务优先级重建失败，已恢复原有约束状态。",
                                      suggestion: "检查层级后重试，或使用 remakeConstraints。")
            PTLayoutDiagnostics.report(issue, ownerView: updates.first?.first.owningView)
            return .failure(issue)
        }
        for (index, entry) in updates.enumerated() {
            entry.native = replacements[index]
            entry.constant = resolved[index].native.constant
            entry.priority = resolved[index].draft.priority
        }
        return .success(PTLayoutChanges(count: updates.count))
    }

    private static func handleValidationIssue(_ handle: PTLayoutConstraint) -> PTLayoutIssue? {
        guard !handle.isInvalidated, !handle.entries.isEmpty,
              let owner = handle.owner, owner.object != nil else {
            return PTLayoutIssue(code: .invalidHandle,
                                 owner: handle.owner?.displayName ?? "released-object",
                                 anchor: "handle",
                                 reason: "布局句柄已经失效、未附加约束或 owner 已释放。",
                                 suggestion: "重新安装新的约束并保存新的 PTLayoutConstraint。")
        }
        guard handle.entries.allSatisfy({ hierarchyIsValid(first: $0.first, second: $0.second) }) else {
            return PTLayoutIssue(code: .hierarchyChanged,
                                 owner: owner.displayName,
                                 anchor: "handle",
                                 reason: "布局句柄关联的层级已经变化。",
                                 suggestion: "重新构建当前视图的约束。")
        }
        return nil
    }

    static func validationIssue(for groups: [PTLayoutConstraintGroup]) -> PTLayoutIssue? {
        activationPlan(for: groups).issue
    }

    static func switchGroups(new newGroup: PTLayoutConstraintGroup,
                             old oldGroup: PTLayoutConstraintGroup) -> PTLayoutResult {
        if let issue = validationIssue(for: [newGroup]) {
            PTLayoutDiagnostics.report(issue, ownerView: newGroup.constraints.first?.owner?.owningView)
            return .failure(issue)
        }
        let oldEntries = oldGroup.constraints.flatMap(\.entries)
        let newEntries = newGroup.constraints.flatMap(\.entries)
        let oldNatives = oldEntries.map(\.native)
        let oldActiveStates = oldNatives.map(\.isActive)
        let newNatives = newEntries.map(\.native)
        let newActiveStates = newNatives.map(\.isActive)
        let masks = maskStates(for: newEntries)

        // English: Deactivate the old group before activating the new one, then restore both snapshots on failure.
        // Español: Desactiva el grupo anterior antes de activar el nuevo y restaura ambos estados si falla.
        // 中文：先停用旧组再激活新组，失败时恢复两组的完整状态快照。
        NSLayoutConstraint.deactivate(oldNatives)
        let result = activateAtomically([newGroup], registering: false)
        guard result.isSuccess else {
            restore(activeStates: oldActiveStates, for: oldNatives, masks: [:])
            restore(activeStates: newActiveStates, for: newNatives, masks: masks)
            return result
        }
        return result
    }

    private static func activationPlan(for groups: [PTLayoutConstraintGroup]) -> ActivationPlan {
        if let issue = groups.compactMap(\.issue).first {
            return ActivationPlan(groups: [], entries: [], owner: nil, issue: issue)
        }
        let activeGroups = groups.filter { !$0.constraints.isEmpty }
        guard !activeGroups.isEmpty else {
            return ActivationPlan(groups: [], entries: [], owner: nil, issue: nil)
        }
        // A group is owned by one transaction owner.  Multiple groups may be
        // activated atomically across different owners, but a single group must
        // never mix handles from different stores; otherwise rollback can leave
        // one owner registered while another owner was only partially active.
        for group in activeGroups {
            guard let groupOwner = group.constraints.first?.owner,
                  let groupOwnerID = groupOwner.identity else {
                return ActivationPlan(groups: activeGroups,
                                      entries: [],
                                      owner: nil,
                                      issue: PTLayoutIssue(code: .invalidHandle,
                                                           owner: "released-object",
                                                           anchor: "owner",
                                                           reason: "布局组缺少稳定的 owner identity。",
                                                           suggestion: "使用同一布局事务重新 prepare 约束组。"))
            }
            let hasSingleOwner = group.constraints.allSatisfy { handle in
                guard !handle.isInvalidated,
                      handle.owner?.identity == groupOwnerID else { return false }
                return handle.entries.allSatisfy { entry in
                    entry.handle.map { $0 === handle } == true && entry.first.identity == groupOwnerID
                }
            }
            guard hasSingleOwner else {
                return ActivationPlan(groups: activeGroups,
                                      entries: [],
                                      owner: groupOwner,
                                      issue: PTLayoutIssue(code: .invalidHandle,
                                                           owner: groupOwner.displayName,
                                                           anchor: "owner",
                                                           reason: "同一布局组包含跨 owner 或跨 registry 的句柄。",
                                                           suggestion: "每个 owner 独立建立约束组；跨 owner 激活请传入多个完整 group。"))
            }
        }
        let constraints = activeGroups.flatMap(\.constraints)
        guard let firstOwner = constraints.first?.owner else {
            return ActivationPlan(groups: activeGroups,
                                  entries: [],
                                  owner: nil,
                                  issue: PTLayoutIssue(code: .invalidHandle,
                                                       owner: "released-object",
                                                       anchor: "activate",
                                                       reason: "约束组没有有效 owner。",
                                                       suggestion: "重新建立当前布局约束。"))
        }
        guard constraints.allSatisfy({ !$0.isInvalidated && !$0.entries.isEmpty }) else {
            return ActivationPlan(groups: activeGroups,
                                  entries: [],
                                  owner: firstOwner,
                                  issue: PTLayoutIssue(code: .invalidHandle,
                                                       owner: firstOwner.displayName,
                                                       anchor: "activate",
                                                       reason: "约束组包含失效或未附加的布局句柄。",
                                                       suggestion: "不要激活已移除的句柄；请重新 prepare。"))
        }
        let entries = constraints.flatMap(\.entries)
        guard entries.allSatisfy({ entry in
            entry.first.object != nil && (entry.second == nil || entry.second?.object != nil) &&
                hierarchyIsValid(first: entry.first, second: entry.second)
        }) else {
            return ActivationPlan(groups: activeGroups,
                                  entries: entries,
                                  owner: firstOwner,
                                  issue: PTLayoutIssue(code: .hierarchyChanged,
                                                       owner: firstOwner.displayName,
                                                       anchor: "activate",
                                                       reason: "prepare 之后视图层级或 LayoutGuide owningView 发生变化。",
                                                       suggestion: "重新调用 ptLayout.makeConstraints 或重新 prepare。"))
        }
        return ActivationPlan(groups: activeGroups,
                              entries: entries,
                              owner: firstOwner,
                              issue: nil)
    }

    private static func maskStates(for entries: [PTLayoutEntry]) -> [ObjectIdentifier: (UIView, Bool)] {
        var result: [ObjectIdentifier: (UIView, Bool)] = [:]
        for entry in entries {
            if let view = entry.first.view {
                result[ObjectIdentifier(view)] = (view, view.translatesAutoresizingMaskIntoConstraints)
            }
        }
        return result
    }

    private static func restore(activeStates: [Bool],
                                for natives: [NSLayoutConstraint],
                                masks: [ObjectIdentifier: (UIView, Bool)]) {
        let toDeactivate = natives.enumerated().compactMap { index, native in
            !activeStates[index] && native.isActive ? native : nil
        }
        NSLayoutConstraint.deactivate(toDeactivate)
        let toActivate = natives.enumerated().compactMap { index, native in
            activeStates[index] && !native.isActive ? native : nil
        }
        NSLayoutConstraint.activate(toActivate)
        for (_, state) in masks {
            state.0.translatesAutoresizingMaskIntoConstraints = state.1
        }
    }

    static func signedInset(_ value: CGFloat, for attribute: PTLayoutAttribute) -> CGFloat {
        switch attribute {
        case .bottom, .trailing, .right: return -value
        default: return value
        }
    }

    static func signedInset(_ value: UIEdgeInsets, for attribute: PTLayoutAttribute) -> CGFloat {
        switch attribute {
        case .top: return value.top
        case .bottom: return -value.bottom
        case .leading: return value.left
        case .trailing: return -value.right
        case .left: return value.left
        case .right: return -value.right
        default: return 0
        }
    }

    static func signedDirectionalInset(_ value: NSDirectionalEdgeInsets,
                                       for attribute: PTLayoutAttribute) -> CGFloat {
        switch attribute {
        case .top: return value.top
        case .bottom: return -value.bottom
        case .leading: return value.leading
        case .trailing: return -value.trailing
        default: return 0
        }
    }

    private static func resolve(_ drafts: [PTLayoutDraft],
                                owner: PTLayoutReference,
                                fileID: String,
                                line: UInt,
                                groupID: String?) -> [Resolved]? {
        var resolved: [Resolved] = []
        for (draftID, draft) in drafts.enumerated() {
            guard draft.first.reference.object != nil else {
                return fail(code: .hierarchyChanged,
                            draft: draft,
                            owner: owner,
                            fileID: fileID,
                            line: line,
                            groupID: groupID,
                            reason: "约束起点对象已经释放。",
                            suggestion: "不要在释放后的 View 或 LayoutGuide 上更新约束。")
            }
            guard draft.priority.isFinite, draft.priority >= 1, draft.priority <= 1000 else {
                return fail(code: .invalidConstraint,
                            draft: draft,
                            owner: owner,
                            fileID: fileID,
                            line: line,
                            groupID: groupID,
                            reason: "优先级必须在 1...1000 范围内。",
                            suggestion: "使用合法 UILayoutPriority。")
            }
            guard draft.multiplier.isFinite, draft.multiplier > 0 else {
                return fail(code: .invalidMultiplier,
                            draft: draft,
                            owner: owner,
                            fileID: fileID,
                            line: line,
                            groupID: groupID,
                            reason: "乘数必须是有限且大于零的数值。",
                            suggestion: "不要除以零，比例变化请使用 remakeConstraints。")
            }

            let target = resolveTarget(draft, owner: owner)
            guard let target else {
                return fail(code: .invalidConstraint,
                            draft: draft,
                            owner: owner,
                            fileID: fileID,
                            line: line,
                            groupID: groupID,
                            reason: "无法解析约束目标。",
                            suggestion: "检查目标 View、LayoutGuide 和属性组合。")
            }
            if target.requiresMissingSuperview {
                return fail(code: .missingSuperview,
                            draft: draft,
                            owner: owner,
                            fileID: fileID,
                            line: line,
                            groupID: groupID,
                            reason: "\(owner.displayName) 尚未加入父视图，无法解析位置约束。",
                            suggestion: "先执行 container.addSubview(view)，再调用 makeConstraints。")
            }
            if target.orphanGuide {
                return fail(code: .orphanLayoutGuide,
                            draft: draft,
                            owner: owner,
                            fileID: fileID,
                            line: line,
                            groupID: groupID,
                            reason: "LayoutGuide 没有有效的 owningView。",
                            suggestion: "把 LayoutGuide 添加到有效容器后再激活。")
            }
            guard draft.constant.isFinite, target.constant.isFinite else {
                return fail(code: .invalidValue,
                            draft: draft,
                            owner: owner,
                            fileID: fileID,
                            line: line,
                            groupID: groupID,
                            reason: "约束常量必须是有限数值。",
                            suggestion: "检查 offset、inset、尺寸和浮点计算结果。")
            }
            guard isValidAttributePair(first: draft.first.attribute,
                                       second: target.secondAttribute,
                                       hasSecond: target.reference != nil) else {
                return fail(code: .invalidConstraint,
                            draft: draft,
                            owner: owner,
                            fileID: fileID,
                            line: line,
                            groupID: groupID,
                            reason: "约束两端的 NSLayoutConstraint 属性组合不兼容。",
                            suggestion: "仅连接同轴位置、同维度尺寸或对应 baseline 属性。")
            }
            guard isValidAttributeReference(draft.first.attribute,
                                            reference: draft.first.reference),
                  target.reference.map({ isValidAttributeReference(target.secondAttribute,
                                                                    reference: $0) }) ?? true else {
                return fail(code: .invalidConstraint,
                            draft: draft,
                            owner: owner,
                            fileID: fileID,
                            line: line,
                            groupID: groupID,
                            reason: "当前对象不支持该 NSLayoutConstraint 属性。",
                            suggestion: "baseline 只能连接 UIView；LayoutGuide 请使用位置或尺寸属性。")
            }
            guard draft.multiplier == 1 || (target.reference != nil && isSize(draft.first.attribute) && isSize(target.secondAttribute)) else {
                return fail(code: .invalidMultiplier,
                            draft: draft,
                            owner: owner,
                            fileID: fileID,
                            line: line,
                            groupID: groupID,
                            reason: "只有 width/height 关系允许使用 multiplier。",
                            suggestion: "使用 width/height 比例或 aspectRatio。")
            }
            if !hierarchyIsValid(first: draft.first.reference, second: target.reference) {
                let code: PTLayoutIssueCode = draft.first.reference.guide != nil &&
                    draft.first.reference.owningView == nil
                    ? .orphanLayoutGuide
                    : .noCommonAncestor
                return fail(code: code,
                            draft: draft,
                            owner: owner,
                            fileID: fileID,
                            line: line,
                            groupID: groupID,
                            reason: code == .orphanLayoutGuide
                                ? "LayoutGuide 没有有效的 owningView。"
                                : "约束两端没有共同的 View 层级。",
                            suggestion: code == .orphanLayoutGuide
                                ? "把 LayoutGuide 添加到有效容器后再激活。"
                                : "将两个对象放入同一合法层级，或更换关联目标。")
            }
            let native = makeNative(draft: draft,
                                    first: draft.first.reference,
                                    second: target.reference,
                                    secondAttribute: target.secondAttribute,
                                    constant: target.constant)
            native.identifier = draft.identifier
            let signature = PTLayoutSignature(owner: owner.identity,
                                              first: draft.first.reference.identity,
                                              firstAttribute: draft.first.attribute,
                                              relation: draft.relation,
                                              second: target.reference?.identity,
                                              secondAttribute: target.secondAttribute,
                                              multiplier: draft.multiplier)
            resolved.append(Resolved(draftID: draftID,
                                     draft: draft,
                                     first: draft.first.reference,
                                     second: target.reference,
                                     secondAttribute: target.secondAttribute,
                                     native: native,
                                     signature: signature))
        }
        if hasDuplicateSignatures(resolved) {
            let draft = drafts[0]
            return fail(code: .ambiguousMatch,
                        draft: draft,
                        owner: owner,
                        fileID: fileID,
                        line: line,
                        groupID: groupID,
                        reason: "同一事务内出现重复约束签名。",
                        suggestion: "使用不同的约束组或明确的 identifier。")
        }
        return resolved
    }

    private struct TargetResolution {
        let reference: PTLayoutReference?
        let secondAttribute: PTLayoutAttribute
        let constant: CGFloat
        let requiresMissingSuperview: Bool
        let orphanGuide: Bool
    }

    private static func resolveTarget(_ draft: PTLayoutDraft,
                                      owner: PTLayoutReference) -> TargetResolution? {
        switch draft.target {
        case .invalid:
            return nil
        case .superview:
            guard let parent = owner.view?.superview ?? owner.guide?.owningView else {
                return TargetResolution(reference: nil,
                                        secondAttribute: draft.first.attribute,
                                        constant: draft.constant,
                                        requiresMissingSuperview: true,
                                        orphanGuide: false)
            }
            return TargetResolution(reference: PTLayoutReference(view: parent),
                                    secondAttribute: draft.first.attribute,
                                    constant: draft.constant,
                                    requiresMissingSuperview: false,
                                    orphanGuide: false)
        case let .reference(reference):
            guard reference.object != nil else { return nil }
            guard reference.owningView != nil || reference.view != nil else {
                return TargetResolution(reference: nil,
                                        secondAttribute: draft.first.attribute,
                                        constant: draft.constant,
                                        requiresMissingSuperview: false,
                                        orphanGuide: true)
            }
            return TargetResolution(reference: reference,
                                    secondAttribute: draft.first.attribute,
                                    constant: draft.constant,
                                    requiresMissingSuperview: false,
                                    orphanGuide: false)
        case let .anchor(anchor):
            guard anchor.reference.object != nil else { return nil }
            if anchor.reference.guide != nil && anchor.reference.owningView == nil {
                return TargetResolution(reference: nil,
                                        secondAttribute: anchor.attribute,
                                        constant: draft.constant,
                                        requiresMissingSuperview: false,
                                        orphanGuide: true)
            }
            return TargetResolution(reference: anchor.reference,
                                    secondAttribute: anchor.attribute,
                                    constant: draft.constant,
                                    requiresMissingSuperview: false,
                                    orphanGuide: false)
        case let .number(value):
            if isSize(draft.first.attribute) {
                return TargetResolution(reference: nil,
                                        secondAttribute: draft.first.attribute,
                                        constant: value + draft.constant,
                                        requiresMissingSuperview: false,
                                        orphanGuide: false)
            }
            guard let parent = owner.view?.superview ?? owner.guide?.owningView else {
                return TargetResolution(reference: nil,
                                        secondAttribute: draft.first.attribute,
                                        constant: value + draft.constant,
                                        requiresMissingSuperview: true,
                                        orphanGuide: false)
            }
            return TargetResolution(reference: PTLayoutReference(view: parent),
                                    secondAttribute: draft.first.attribute,
                                    constant: value + draft.constant,
                                    requiresMissingSuperview: false,
                                    orphanGuide: false)
        case let .size(value):
            guard isSize(draft.first.attribute) else { return nil }
            let constant = draft.first.attribute == .width ? value.width : value.height
            return TargetResolution(reference: nil,
                                    secondAttribute: draft.first.attribute,
                                    constant: constant + draft.constant,
                                    requiresMissingSuperview: false,
                                    orphanGuide: false)
        case let .insets(value):
            guard let parent = owner.view?.superview ?? owner.guide?.owningView else {
                return TargetResolution(reference: nil,
                                        secondAttribute: draft.first.attribute,
                                        constant: signedInset(value, for: draft.first.attribute),
                                        requiresMissingSuperview: true,
                                        orphanGuide: false)
            }
            return TargetResolution(reference: PTLayoutReference(view: parent),
                                    secondAttribute: draft.first.attribute,
                                    constant: signedInset(value, for: draft.first.attribute),
                                    requiresMissingSuperview: false,
                                    orphanGuide: false)
        }
    }

    private static func makeNative(draft: PTLayoutDraft,
                                   first: PTLayoutReference,
                                   second: PTLayoutReference?,
                                   secondAttribute: PTLayoutAttribute,
                                   constant: CGFloat) -> NSLayoutConstraint {
        let native = NSLayoutConstraint(item: first.object as Any,
                                         attribute: nativeAttribute(draft.first.attribute),
                                         relatedBy: nativeRelation(draft.relation),
                                         toItem: second?.object,
                                         attribute: second.map { _ in nativeAttribute(secondAttribute) } ?? .notAnAttribute,
                                         multiplier: draft.multiplier,
                                         constant: constant)
        native.priority = UILayoutPriority(rawValue: draft.priority)
        return native
    }

    private static func makeNative(from resolved: Resolved,
                                   priority: Float,
                                   constant: CGFloat? = nil) -> NSLayoutConstraint {
        let draft = resolved.draft
        let native = NSLayoutConstraint(item: resolved.first.object as Any,
                                         attribute: nativeAttribute(draft.first.attribute),
                                         relatedBy: nativeRelation(draft.relation),
                                         toItem: resolved.second?.object,
                                         attribute: resolved.second.map { _ in nativeAttribute(resolved.secondAttribute) } ?? .notAnAttribute,
                                         multiplier: draft.multiplier,
                                         constant: constant ?? resolved.native.constant)
        native.priority = UILayoutPriority(rawValue: priority)
        native.identifier = draft.identifier
        return native
    }

    private static func makeNative(entry: PTLayoutEntry,
                                   priority: Float) -> NSLayoutConstraint {
        let native = NSLayoutConstraint(item: entry.first.object as Any,
                                         attribute: nativeAttribute(entry.firstAttribute),
                                         relatedBy: nativeRelation(entry.relation),
                                         toItem: entry.second?.object,
                                         attribute: entry.second.map { _ in nativeAttribute(entry.secondAttribute) } ?? .notAnAttribute,
                                         multiplier: entry.multiplier,
                                         constant: entry.constant)
        native.priority = UILayoutPriority(rawValue: priority)
        native.identifier = entry.identifier
        return native
    }

    private static func entry(from resolved: Resolved, handle: PTLayoutConstraint) -> PTLayoutEntry {
        let entry = PTLayoutEntry(native: resolved.native,
                                  signature: resolved.signature,
                                  first: resolved.first,
                                  second: resolved.second,
                                  firstAttribute: resolved.draft.first.attribute,
                                  secondAttribute: resolved.secondAttribute,
                                  relation: resolved.draft.relation,
                                  multiplier: resolved.draft.multiplier,
                                  constant: resolved.native.constant,
                                  priority: resolved.draft.priority,
                                  identifier: resolved.draft.identifier)
        entry.handle = handle
        return entry
    }

    private static func findMatches(_ resolved: [Resolved],
                                    store: PTLayoutConstraintStore) -> (entries: [PTLayoutEntry], failure: PTLayoutIssue?, matchedCount: Int) {
        var result: [PTLayoutEntry] = []
        for item in resolved {
            let candidates = store.matchingEntries(for: item.signature,
                                                   identifier: item.draft.identifier)
            guard candidates.count == 1, let candidate = candidates.first else {
                let code: PTLayoutIssueCode = candidates.isEmpty ? .updateNotFound : .ambiguousMatch
                let issue = PTLayoutIssue(code: code,
                                          owner: item.first.displayName,
                                          anchor: item.draft.first.attribute.rawValue,
                                          reason: candidates.isEmpty ? "没有找到相同签名和 identifier 的 PTLayout 约束。" : "找到多个相同签名和 identifier 的 PTLayout 约束。",
                                          suggestion: candidates.isEmpty ? "使用 remakeConstraints 或明确调用 upsertConstraints。" : "使用 identifier 或命名约束组消除歧义。")
                return (result, issue, result.count)
            }
            result.append(candidate)
        }
        return (result, nil, result.count)
    }

    private static func hasDuplicateSignatures(_ resolved: [Resolved]) -> Bool {
        struct Key: Hashable {
            let signature: PTLayoutSignature
            let identifier: String?
        }
        var seen = Set<Key>()
        for item in resolved where !seen.insert(Key(signature: item.signature,
                                                    identifier: item.draft.identifier)).inserted { return true }
        return false
    }

    private static func isValidAttributePair(first: PTLayoutAttribute,
                                             second: PTLayoutAttribute,
                                             hasSecond: Bool) -> Bool {
        guard hasSecond else { return isSize(first) }
        if isSize(first) || isSize(second) {
            return isSize(first) && isSize(second)
        }
        if isBaseline(first) || isBaseline(second) {
            return isBaseline(first) && isBaseline(second)
        }
        if first == .centerX || second == .centerX {
            return first == .centerX && second == .centerX
        }
        if first == .centerY || second == .centerY {
            return first == .centerY && second == .centerY
        }
        if isLeadingTrailing(first) || isLeadingTrailing(second) {
            return isLeadingTrailing(first) && isLeadingTrailing(second)
        }
        if isLeftRight(first) || isLeftRight(second) {
            return isLeftRight(first) && isLeftRight(second)
        }
        return isVerticalEdge(first) && isVerticalEdge(second)
    }

    private static func isHorizontal(_ attribute: PTLayoutAttribute) -> Bool {
        switch attribute {
        case .leading, .trailing, .left, .right, .centerX: return true
        default: return false
        }
    }

    private static func isVertical(_ attribute: PTLayoutAttribute) -> Bool {
        switch attribute {
        case .top, .bottom, .centerY: return true
        default: return false
        }
    }

    private static func isLeadingTrailing(_ attribute: PTLayoutAttribute) -> Bool {
        attribute == .leading || attribute == .trailing
    }

    private static func isLeftRight(_ attribute: PTLayoutAttribute) -> Bool {
        attribute == .left || attribute == .right
    }

    private static func isVerticalEdge(_ attribute: PTLayoutAttribute) -> Bool {
        attribute == .top || attribute == .bottom
    }

    private static func isBaseline(_ attribute: PTLayoutAttribute) -> Bool {
        attribute == .firstBaseline || attribute == .lastBaseline
    }

    private static func isValidAttributeReference(_ attribute: PTLayoutAttribute,
                                                   reference: PTLayoutReference) -> Bool {
        guard isBaseline(attribute) else { return true }
        return reference.view != nil
    }

    private static func prepareManagedViews(_ entries: [PTLayoutEntry]) {
        guard PTLayoutConfiguration.autoresizingMaskPolicy == .automaticForManagedViews else { return }
        var seen = Set<ObjectIdentifier>()
        for entry in entries {
            guard let view = entry.first.view,
                  seen.insert(ObjectIdentifier(view)).inserted else { continue }
            view.translatesAutoresizingMaskIntoConstraints = false
        }
    }

    private static func fail(code: PTLayoutIssueCode,
                             draft: PTLayoutDraft,
                             owner: PTLayoutReference,
                             fileID: String,
                             line: UInt,
                             groupID: String?,
                             reason: String,
                             suggestion: String) -> [Resolved]? {
        let issue = PTLayoutIssue(code: code,
                                  owner: owner.displayName,
                                  anchor: draft.first.attribute.rawValue,
                                  relatedTarget: targetName(draft.target),
                                  fileID: fileID,
                                  line: line,
                                  groupID: groupID,
                                  reason: reason,
                                  suggestion: suggestion)
        PTLayoutDiagnostics.report(issue, ownerView: owner.owningView)
        return nil
    }

    private static func targetName(_ target: PTLayoutTarget) -> String? {
        switch target {
        case .superview: return "superview"
        case let .reference(reference): return reference.displayName
        case let .anchor(anchor): return anchor.reference.displayName + "." + anchor.attribute.rawValue
        case .number: return "constant"
        case .size: return "size"
        case .insets: return "insets"
        case let .invalid(reason): return reason
        }
    }

    private static func isSize(_ attribute: PTLayoutAttribute) -> Bool {
        attribute == .width || attribute == .height
    }

    private static func nativeAttribute(_ attribute: PTLayoutAttribute) -> NSLayoutConstraint.Attribute {
        switch attribute {
        case .top: return .top
        case .bottom: return .bottom
        case .leading: return .leading
        case .trailing: return .trailing
        case .left: return .left
        case .right: return .right
        case .centerX: return .centerX
        case .centerY: return .centerY
        case .width: return .width
        case .height: return .height
        case .firstBaseline: return .firstBaseline
        case .lastBaseline: return .lastBaseline
        }
    }

    private static func nativeRelation(_ relation: PTLayoutRelation) -> NSLayoutConstraint.Relation {
        switch relation {
        case .equal: return .equal
        case .lessThanOrEqual: return .lessThanOrEqual
        case .greaterThanOrEqual: return .greaterThanOrEqual
        }
    }

    private static func commonAncestor(_ lhs: UIView, _ rhs: UIView) -> UIView? {
        var ancestors = Set<ObjectIdentifier>()
        var current: UIView? = lhs
        while let view = current {
            ancestors.insert(ObjectIdentifier(view))
            current = view.superview
        }
        current = rhs
        while let view = current {
            if ancestors.contains(ObjectIdentifier(view)) { return view }
            current = view.superview
        }
        return nil
    }

    private static func hierarchyIsValid(first: PTLayoutReference,
                                         second: PTLayoutReference?) -> Bool {
        guard first.object != nil else { return false }
        guard let second else { return true }
        guard second.object != nil,
              let firstView = first.owningView,
              let secondView = second.owningView else { return false }
        return commonAncestor(firstView, secondView) != nil
    }
}

@MainActor
private extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}
#endif
