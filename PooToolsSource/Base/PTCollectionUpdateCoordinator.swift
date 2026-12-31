//
//  PTCollectionUpdateCoordinator.swift
//  PooTools
//
//  English: Serialize collection operations while building snapshots at execution time.
//  Español: Serializa las operaciones de la colección y construye los snapshots al ejecutarlas.
//  中文：串行化列表更新操作，并在真正执行时构建快照。
//

import Foundation
import UIKit

#if canImport(PToolsCore)
import PToolsCore
#endif

@MainActor
final class PTCollectionUpdateCoordinator {
    typealias Completion = @MainActor () -> Void
    typealias OperationBody = @MainActor (@escaping Completion) -> Void
    // English: Carry layout invalidation with the coalesced content batch instead of losing a caller's request.
    // Español: Conserva la invalidación del layout junto con el lote de contenido combinado.
    // 中文：将布局失效标记和合并后的内容批次一起传递，避免丢失调用方请求。
    typealias ContentBody = @MainActor (Set<Int>, Set<IndexPath>, Bool, @escaping Completion) -> Void
    // English: Stable-ID content bodies are admitted against the displayed snapshot,
    // then resolve positions only when the transaction reaches the head of the queue.
    // 中文：内容请求入队时记录稳定 ID，真正执行到队首时再解释 IndexPath。
    typealias StableContentBody = @MainActor (Set<PTSectionIdentifier>, Set<PTRowIdentifier>, Bool, @escaping Completion) -> Void
    typealias ModelMutation = @MainActor () -> Void

    private enum ContentCommandMode: Equatable {
        case positional
        case stable
    }

    private enum ContentCommand {
        case positional(ContentBody)
        case stable(StableContentBody)

        var mode: ContentCommandMode {
            switch self {
            case .positional: return .positional
            case .stable: return .stable
            }
        }
    }

    private final class PendingOperation {
        let id: UInt64
        let name: String
        let kind: PTCollectionUpdateKind
        var body: OperationBody?
        var contentCommand: ContentCommand?
        var sections: Set<Int>
        var items: Set<IndexPath>
        var sectionIDs: Set<PTSectionIdentifier>
        var rowIDs: Set<PTRowIdentifier>
        var invalidatesLayout: Bool
        var modelMutations: [ModelMutation] = []
        var completions: [Completion] = []
        var cancellationCompletions: [Completion] = []

        init(id: UInt64,
             name: String,
             kind: PTCollectionUpdateKind,
             body: OperationBody? = nil,
             contentCommand: ContentCommand? = nil,
             sections: Set<Int> = [],
             items: Set<IndexPath> = [],
             sectionIDs: Set<PTSectionIdentifier> = [],
             rowIDs: Set<PTRowIdentifier> = [],
             invalidatesLayout: Bool = false) {
            self.id = id
            self.name = name
            self.kind = kind
            self.body = body
            self.contentCommand = contentCommand
            self.sections = sections
            self.items = items
            self.sectionIDs = sectionIDs
            self.rowIDs = rowIDs
            self.invalidatesLayout = invalidatesLayout
        }
    }

    private final class CompletionGate {
        var completed = false
    }

    private var pendingOperations: [PendingOperation] = []
    private var pendingHead = 0
    private var nextOperationID: UInt64 = 0
    private var isExecuting = false
    private var isDrainingCompletions = false
    private let diagnostics: PTCollectionUpdateDiagnostics

    private(set) var activeOperationID: UInt64?
    private(set) var activeOperationKind: PTCollectionUpdateKind?

    init(diagnostics: PTCollectionUpdateDiagnostics) {
        self.diagnostics = diagnostics
    }

    var pendingOperationCount: Int {
        max(0, pendingOperations.count - pendingHead) + (isExecuting ? 1 : 0)
    }

    // English: Drop queued work when the owning collection is released; an
    // already-running UIKit update is allowed to finish through its completion gate.
    // Español: Descarta el trabajo en cola cuando se libera la colección; una
    // actualización UIKit ya iniciada termina mediante su puerta de finalización.
    // 中文：列表释放时丢弃尚未执行的更新；已经开始的 UIKit 更新仍通过完成门正常收口。
    func cancelPending() {
        let queuedOperations = Array(pendingOperations.dropFirst(pendingHead))
        pendingOperations.removeAll()
        pendingHead = 0
        guard !queuedOperations.isEmpty else { return }

        isDrainingCompletions = true
        for operation in queuedOperations {
            diagnostics.record(operationID: operation.id,
                               operation: operation.name,
                               kind: operation.kind,
                               state: "cancel",
                               pendingCount: pendingOperationCount)
            let completions = operation.completions
            let cancellationCompletions = operation.cancellationCompletions
            operation.body = nil
            operation.contentCommand = nil
            operation.modelMutations.removeAll()
            operation.completions.removeAll()
            operation.cancellationCompletions.removeAll()
            completions.forEach { $0() }
            cancellationCompletions.forEach { $0() }
        }
        isDrainingCompletions = false
        processNextIfNeeded()
    }

    func enqueue(name: String,
                 kind: PTCollectionUpdateKind = .structure,
                 sections: [Int] = [],
                 items: [IndexPath] = [],
                 reconfiguredItems: [IndexPath] = [],
                 cancellationCompletion: Completion? = nil,
                 body: @escaping OperationBody) {
        nextOperationID &+= 1
        let operation = PendingOperation(id: nextOperationID,
                                         name: name,
                                         kind: kind,
                                         body: body,
                                         sections: Set(sections),
                                         items: Set(items))
        if let cancellationCompletion {
            operation.cancellationCompletions.append(cancellationCompletion)
        }
        pendingOperations.append(operation)
        diagnostics.record(operationID: operation.id,
                           operation: name,
                           kind: kind,
                           state: "enqueue",
                           pendingCount: pendingOperationCount,
                           sections: sections,
                           items: items,
                           reconfiguredItems: reconfiguredItems)
        processNextIfNeeded()
    }

    // English: Coalesce content refreshes before they reach Diffable, while structure remains strictly serialized.
    // Español: Agrupa los refrescos de contenido antes de llegar a Diffable y mantiene la estructura estrictamente serializada.
    // 中文：在进入 Diffable 前合并内容刷新，同时保持结构更新严格串行。
    func enqueueContent(name: String,
                        sections: [Int] = [],
                        items: [IndexPath] = [],
                        invalidateLayout: Bool = false,
                        body: @escaping ContentBody,
                        completion: Completion? = nil) {
        let sectionSet = Set(sections)
        let itemSet = Set(items)
        if let pendingIndex = lastPendingIndex,
           pendingOperations[pendingIndex].kind == .content,
           pendingOperations[pendingIndex].contentCommand?.mode == .positional {
            let operation = pendingOperations[pendingIndex]
            operation.sections.formUnion(sectionSet)
            operation.items.formUnion(itemSet)
            operation.invalidatesLayout = operation.invalidatesLayout || invalidateLayout
            // English: All content APIs share the same stable-ID batch body; keep the first body when merging.
            // Español: Todas las API de contenido comparten el mismo cuerpo por IDs; conserva el primero al combinar.
            // 中文：所有内容 API 共用稳定 ID 批处理逻辑，合并时保留第一个 body。
            if let completion { operation.completions.append(completion) }
            diagnostics.record(operationID: operation.id,
                               operation: operation.name,
                               kind: .content,
                               state: "coalesce",
                               pendingCount: pendingOperationCount,
                               sections: Array(operation.sections),
                               items: Array(operation.items))
            processNextIfNeeded()
            return
        }

        nextOperationID &+= 1
        let operation = PendingOperation(id: nextOperationID,
                                         name: name,
                                         kind: .content,
                                         contentCommand: .positional(body),
                                         sections: sectionSet,
                                         items: itemSet,
                                         invalidatesLayout: invalidateLayout)
        if let completion { operation.completions.append(completion) }
        pendingOperations.append(operation)
        diagnostics.record(operationID: operation.id,
                           operation: name,
                           kind: .content,
                           state: "enqueue",
                           pendingCount: pendingOperationCount,
                           sections: sections,
                           items: items)
        processNextIfNeeded()
    }

    // English: The PTCollectionView facade uses this admission path for all
    // index-based content APIs. A structure barrier can therefore move rows
    // without changing the logical row that the request targets.
    // 中文：PTCollectionView 的 IndexPath 内容 API 统一走这里，结构 barrier
    // 发生后仍按逻辑 Row ID 刷新，不会误刷新新 occupant。
    func enqueueContentByID(name: String,
                            sectionIDs: Set<PTSectionIdentifier> = [],
                            rowIDs: Set<PTRowIdentifier> = [],
                            invalidateLayout: Bool = false,
                            modelUpdate: ModelMutation? = nil,
                            body: @escaping StableContentBody,
                            completion: Completion? = nil) {
        if let pendingIndex = lastPendingIndex,
           pendingOperations[pendingIndex].kind == .content,
           pendingOperations[pendingIndex].contentCommand?.mode == .stable {
            let operation = pendingOperations[pendingIndex]
            operation.sectionIDs.formUnion(sectionIDs)
            operation.rowIDs.formUnion(rowIDs)
            operation.invalidatesLayout = operation.invalidatesLayout || invalidateLayout
            if let modelUpdate { operation.modelMutations.append(modelUpdate) }
            if let completion { operation.completions.append(completion) }
            diagnostics.record(operationID: operation.id,
                               operation: operation.name,
                               kind: .content,
                               state: "coalesce",
                               pendingCount: pendingOperationCount)
            processNextIfNeeded()
            return
        }

        nextOperationID &+= 1
        let operation = PendingOperation(id: nextOperationID,
                                         name: name,
                                         kind: .content,
                                         contentCommand: .stable(body),
                                         sectionIDs: sectionIDs,
                                         rowIDs: rowIDs,
                                         invalidatesLayout: invalidateLayout)
        if let modelUpdate { operation.modelMutations.append(modelUpdate) }
        if let completion { operation.completions.append(completion) }
        pendingOperations.append(operation)
        diagnostics.record(operationID: operation.id,
                           operation: name,
                           kind: .content,
                           state: "enqueue",
                           pendingCount: pendingOperationCount)
        processNextIfNeeded()
    }

    private func processNextIfNeeded() {
        guard !isExecuting, !isDrainingCompletions, pendingHead < pendingOperations.count else { return }
        let operation = pendingOperations[pendingHead]
        pendingHead += 1
        compactQueueIfNeeded()
        isExecuting = true
        activeOperationID = operation.id
        activeOperationKind = operation.kind
        diagnostics.record(operationID: operation.id,
                           operation: operation.name,
                           kind: operation.kind,
                           state: "execute",
                           pendingCount: pendingOperationCount)

        let gate = CompletionGate()
        let finish: Completion = { [weak self, gate] in
            guard !gate.completed else { return }
            gate.completed = true
            guard let self else { return }
            self.isExecuting = false
            self.activeOperationID = nil
            self.activeOperationKind = nil
            self.diagnostics.record(operationID: operation.id,
                                    operation: operation.name,
                                    kind: operation.kind,
                                    state: "finish",
                                    pendingCount: self.pendingOperationCount)
            let completions = operation.completions
            operation.completions.removeAll()
            operation.cancellationCompletions.removeAll()
            operation.body = nil
            operation.contentCommand = nil
            operation.modelMutations.removeAll()
            self.isDrainingCompletions = true
            defer {
                self.isDrainingCompletions = false
                self.processNextIfNeeded()
            }
            completions.forEach { $0() }
        }
        operation.modelMutations.forEach { $0() }
        switch operation.contentCommand {
        case .stable(let body):
            body(operation.sectionIDs, operation.rowIDs, operation.invalidatesLayout, finish)
        case .positional(let body):
            body(operation.sections, operation.items, operation.invalidatesLayout, finish)
        case nil:
            operation.body?(finish)
        }
    }

    private var lastPendingIndex: Int? {
        guard pendingHead < pendingOperations.count else { return nil }
        return pendingOperations.index(before: pendingOperations.endIndex)
    }

    private func compactQueueIfNeeded() {
        guard pendingHead > 32, pendingHead * 2 >= pendingOperations.count else { return }
        pendingOperations.removeFirst(pendingHead)
        pendingHead = 0
    }
}
