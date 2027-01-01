// English: Embeddable Form UIView owns collection rendering, focus, validation presentation and events.
// Español: UIView de formulario insertable, independiente del controlador de pantalla.
// 中文：可嵌入任意 UIViewController 的表单视图，与页面容器解耦。
#if canImport(UIKit)
import UIKit
import SnapKit
#if SWIFT_PACKAGE
import ptools
import PToolsCore
import PToolsTheme
import PToolsAccessibility
#endif

@MainActor
public final class PTFormView: UIView {
    private struct FocusIntent {
        let fieldID: PTFormFieldID
        let wasEditing: Bool
        let hadMarkedText: Bool
        let editSessionToken: UUID
        let fieldIncarnation: UInt64
    }

    /// A UI receipt is admitted by a cell binding once, then remains owned by
    /// the field incarnation/actor lease rather than by that particular cell
    /// instance.  Loading reconfiguration and ordinary scrolling are therefore
    /// allowed to replace the cell without cancelling a valid operation.
    private struct MutationOwner {
        let receipt: UUID
        let fieldID: PTFormFieldID
        var fieldIncarnation: UInt64?
        var leaseID: UUID?
        var isAdmitted = false
    }

    private struct DeferredCompositionRefresh {
        let refreshTicket: UInt64
        let fieldID: PTFormFieldID
        let fieldIncarnation: UInt64
        let editSessionToken: UUID
        let bindingToken: UUID
    }

    private struct PendingFocus {
        let requestID: UUID
        let fieldID: PTFormFieldID
        let fieldIncarnation: UInt64
        let indexPath: IndexPath
        let expectedBindingToken: UUID?
        let expectedEditSessionToken: UUID?
        let originFieldID: PTFormFieldID?
    }

    public let form: PTFormEngine
    public let listView: PTCollectionView
    public let rendererRegistry: PTFormFieldRendererRegistry
    public let sectionRendererRegistry: PTFormSectionRendererRegistry
    public let formTheme: PTFormThemeAdapter
    public let configuration: PTFormConfiguration
    public var onEvent: (@MainActor @Sendable (PTFormEvent) -> Void)?
    public var showsValidationSummary = false
    /// Approve or reject editable field changes, e.g. biometric authentication before a toggle commits.
    public var onValueChangeRequest: (@MainActor (PTFormFieldID, PTFormValue) async throws -> PTFormValue)?
    /// Optional async business action. The action row stays busy until this completes.
    public var onActionRequest: (@MainActor (PTFormActionID) async throws -> Void)?

    private let keyboardCoordinator = PTFormKeyboardCoordinator()
    private let collectionAdapter: PTFormCollectionAdapter
    private var cachedFields: [PTFormFieldID: PTFormField] = [:]
    // The latest build is used only while configuring cell accessory state.
    // Focus resolution itself is always gated by the applied snapshot below.
    private var latestLocations: [PTFormFieldLocation] = []
    private var appliedLocations: [PTFormFieldLocation] = []
    private var appliedFieldIncarnations: [PTFormFieldID: UInt64] = [:]
    private var validationIssues: [PTFormFieldID: String] = [:]
    private var announcedIssueIDs: Set<PTFormFieldID> = []
    private var refreshTask: Task<Void, Never>?
    private var refreshTicket: UInt64 = 0
    private var pendingFieldIDs: Set<PTFormFieldID> = []
    private var actionReceipts: [PTFormFieldID: UUID] = [:]
    private var actionOwnersByReceipt: [UUID: MutationOwner] = [:]
    private var fieldMutationTasks: [PTFormFieldID: Task<Void, Never>] = [:]
    private var fieldMutationReceipts: [PTFormFieldID: UUID] = [:]
    private var fieldMutationOwnersByReceipt: [UUID: MutationOwner] = [:]
    private var renderedFieldIncarnations: [PTFormFieldID: UInt64] = [:]
    private var renderedFieldBindings: [PTFormFieldID: UUID] = [:]
    private var dismissedEditSessions = Set<UUID>()
    private var dismissedEditSessionOrder: [UUID] = []
    private let maximumDismissedEditSessions = 64
    private var expectedEditSessionTokens: [PTFormFieldID: UUID] = [:]
    private var deferredCompositionRefreshTask: Task<Void, Never>?
    private var deferredCompositionRefreshTaskToken: UUID?
    private var deferredCompositionRefreshPending = false
    private var deferredCompositionRefresh: DeferredCompositionRefresh?
    private var focusRequestID = UUID()
    private var pendingFocus: PendingFocus?
    private var submitReceipt: UUID?
    // The UI renders one immutable form snapshot at a time.  Validation issues
    // from a different engine revision are kept out of that snapshot even if a
    // previous async validation finishes after a field mutation.
    private var validationPresentationRevision: UInt64?
    private var renderedSnapshotRevision: UInt64 = 0
    private var renderedValidationIssues: [PTFormFieldID: String] = [:]

    public init(form: PTFormEngine,
                configuration: PTFormConfiguration = .grouped,
                rendererRegistry: PTFormFieldRendererRegistry = .init(),
                sectionRendererRegistry: PTFormSectionRendererRegistry = .init(),
                themeAdapter: PTFormThemeAdapter? = nil) {
        self.form = form
        self.configuration = configuration
        self.rendererRegistry = rendererRegistry
        self.sectionRendererRegistry = sectionRendererRegistry
        self.formTheme = themeAdapter ?? rendererRegistry.themeAdapter
        self.listView = PTCollectionView(viewConfig: PTCollectionViewConfig())
        self.collectionAdapter = PTFormCollectionAdapter()
        self.rendererRegistry.themeAdapter = self.formTheme
        super.init(frame: .zero)
        configureView()
    }

    public required init?(coder: NSCoder) {
        form = PTFormEngine(fields: [])
        configuration = .grouped
        rendererRegistry = PTFormFieldRendererRegistry()
        sectionRendererRegistry = PTFormSectionRendererRegistry()
        formTheme = rendererRegistry.themeAdapter
        listView = PTCollectionView(viewConfig: PTCollectionViewConfig())
        collectionAdapter = PTFormCollectionAdapter()
        super.init(coder: coder)
        configureView()
    }

    deinit {
        refreshTask?.cancel()
        deferredCompositionRefreshTask?.cancel()
        fieldMutationTasks.values.forEach { $0.cancel() }
    }

    private func configureView() {
        registerForTraitChanges([UITraitUserInterfaceStyle.self, UITraitAccessibilityContrast.self]) { [weak self] (_: PTFormView, _: UITraitCollection) in
            guard let self else { return }
            self.rendererRegistry.themeAdapter = self.formTheme
            self.refreshTask?.cancel()
            self.refreshTask = Task { @MainActor [weak self] in
                await self?.refresh()
            }
        }
        addSubview(listView)
        listView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }
        switch configuration.safeAreaPolicy {
        case .automatic:
            listView.contentCollectionView.contentInsetAdjustmentBehavior = .automatic
        case .respectContentInsets, .ignore:
            listView.contentCollectionView.contentInsetAdjustmentBehavior = .never
        }
        listView.viewConfig.sectionEdges = NSDirectionalEdgeInsets(top: configuration.contentInsets.top,
                                                                     leading: configuration.contentInsets.leading,
                                                                     bottom: configuration.contentInsets.bottom,
                                                                     trailing: configuration.contentInsets.trailing)
        listView.registerClassCells(classs: [PTFormFieldCell.reuseID: PTFormFieldCell.self])
        listView.registerSupplementaryView(classs: [PTFormDefaultSectionHeader.reuseID: PTFormDefaultSectionHeader.self],
                                            kind: UICollectionView.elementKindSectionHeader)
        listView.registerSupplementaryView(classs: [PTFormDefaultSectionFooter.reuseID: PTFormDefaultSectionFooter.self],
                                            kind: UICollectionView.elementKindSectionFooter)

        listView.headerInCollection = { [weak self] kind, collectionView, section, indexPath in
            guard let self,
                  let box = section.headerDataModel as? PTFormSupplementaryBox else { return nil }
            let context = PTFormSectionRenderContext(sectionID: box.sectionID,
                                                     theme: self.formTheme,
                                                     environment: self.formEnvironment())
            return self.sectionRendererRegistry.dequeueView(content: box.content,
                                                             context: context,
                                                             kind: kind,
                                                             collectionView: collectionView,
                                                             indexPath: indexPath)
        }
        listView.footerInCollection = { [weak self] kind, collectionView, section, indexPath in
            guard let self,
                  let box = section.footerDataModel as? PTFormSupplementaryBox else { return nil }
            let context = PTFormSectionRenderContext(sectionID: box.sectionID,
                                                     theme: self.formTheme,
                                                     environment: self.formEnvironment())
            return self.sectionRendererRegistry.dequeueView(content: box.content,
                                                             context: context,
                                                             kind: kind,
                                                             collectionView: collectionView,
                                                             indexPath: indexPath)
        }
        listView.cellInCollection = { [weak self] collectionView, section, indexPath in
            guard let self,
                  let row = section.rows?[safe: indexPath.item],
                  let box = row.dataModel as? PTFormFieldBox,
                  let cell = collectionView.dequeueReusableCell(withReuseIdentifier: PTFormFieldCell.reuseID,
                                                                 for: indexPath) as? PTFormFieldCell else { return nil }
            let field = self.renderField(box.field)
            let fieldIncarnation = box.fieldIncarnation
            cell.configure(field: field,
                           sectionID: section.identifier,
                           renderer: self.rendererRegistry.renderer(for: field.rendererIdentifier,
                                                                     kind: field.kind),
                           issue: self.renderedValidationIssues[box.field.id],
                           themeAdapter: self.formTheme,
                           environment: self.formEnvironment(),
                           keyboardCoordinator: self.keyboardCoordinator,
                           hasPrevious: self.renderFocusableLocation(for: field.id, step: -1) != nil,
                           hasNext: self.renderFocusableLocation(for: field.id, step: 1) != nil,
                           fieldIncarnation: fieldIncarnation,
                           editSessionToken: self.expectedEditSessionTokens[field.id],
                           onChange: { [weak self] value, bindingToken in
                self?.setValue(value,
                               for: box.field.id,
                               fieldIncarnation: fieldIncarnation,
                               bindingToken: bindingToken)
           },
                           onEditingStateChanged: { [weak self] fieldID, isEditing, token, fieldIncarnation, bindingToken in
                self?.handleEditingStateChange(fieldID: fieldID,
                                               isEditing: isEditing,
                                               token: token,
                                               fieldIncarnation: fieldIncarnation,
                                               bindingToken: bindingToken)
           },
                           onCompositionStateChanged: { [weak self] fieldID, fieldIncarnation, token, bindingToken, hasMarkedText in
                self?.handleCompositionStateChange(fieldID: fieldID,
                                                   fieldIncarnation: fieldIncarnation,
                                                   token: token,
                                                   bindingToken: bindingToken,
                                                   hasMarkedText: hasMarkedText)
           },
                           onPrevious: { [weak self] in self?.focusPrevious(after: field.id) },
                           onNext: { [weak self] in self?.focusNext(after: field.id) },
                           onDone: { [weak self] in self?.dismissUserEditing() })
            self.renderedFieldBindings[box.field.id] = cell.renderBindingToken
            return cell
        }
        listView.collectionDidSelect = { [weak self] _, section, indexPath in
            guard let box = section.rows?[safe: indexPath.item]?.dataModel as? PTFormFieldBox else { return }
            self?.dispatchAction(for: box.field, fieldIncarnation: box.fieldIncarnation)
        }
        refreshTask = Task { @MainActor [weak self] in
            await self?.refresh()
        }
    }

    public func refresh() async {
        // A focus receipt is tied to the currently applied snapshot. A new
        // build supersedes it; otherwise a delayed cell lookup could focus a
        // location from the previous presentation after the model changes.
        if pendingFocus != nil {
            focusRequestID = UUID()
            pendingFocus = nil
        }
        refreshTicket &+= 1
        let ticket = refreshTicket
        let focusIntent = currentFocusIntent()
        if focusIntent?.hadMarkedText == true {
            markDeferredCompositionRefresh(ticket: ticket, focusIntent: focusIntent)
            deferRefreshUntilCompositionEnds()
            return
        }
        let snapshot = await form.makeSnapshot()
        guard ticket == refreshTicket,
              !Task.isCancelled else { return }
        if currentFocusIntent()?.hadMarkedText == true {
            markDeferredCompositionRefresh(ticket: ticket,
                                           focusIntent: currentFocusIntent())
            deferRefreshUntilCompositionEnds()
            return
        }
        let snapshotIssues = validationPresentationRevision == snapshot.revision
            ? validationIssues
            : [:]
        renderedSnapshotRevision = snapshot.revision
        renderedValidationIssues = snapshotIssues
        renderedFieldIncarnations = snapshot.fieldIncarnations
        latestLocations = collectionAdapter.locations(for: snapshot)
        // PTFormEngine rejects duplicate field IDs before publishing a
        // snapshot. Keep the view boundary fail-closed if a custom engine ever
        // violates that contract: first field wins deterministically.
        cachedFields = snapshot.fields.reduce(into: [PTFormFieldID: PTFormField]()) { result, field in
            if result[field.id] == nil {
                result[field.id] = field
            }
        }
        expectedEditSessionTokens = expectedEditSessionTokens.filter { id, _ in
            cachedFields[id] != nil && renderedFieldIncarnations[id] != nil
        }
        renderedFieldBindings = renderedFieldBindings.filter { id, _ in
            cachedFields[id] != nil && renderedFieldIncarnations[id] != nil
        }
        // A host may mutate the actor directly instead of going through this
        // view. Retire action receipts for fields that disappeared or stopped
        // being actions before the snapshot becomes visible.
        for id in Array(actionReceipts.keys) {
            guard let field = cachedFields[id],
                  field.actionID != nil,
                  let snapshotIncarnation = snapshot.fieldIncarnations[id],
                  let receipt = actionReceipts[id],
                  let owner = actionOwnersByReceipt[receipt],
                  owner.fieldIncarnation == nil || owner.fieldIncarnation == snapshotIncarnation else {
                invalidateAction(for: id)
                continue
            }
        }
        for id in Array(fieldMutationReceipts.keys) {
            guard let receipt = fieldMutationReceipts[id],
                  let owner = fieldMutationOwnersByReceipt[receipt],
                  let snapshotIncarnation = snapshot.fieldIncarnations[id],
                  owner.fieldIncarnation == nil || owner.fieldIncarnation == snapshotIncarnation else {
                let staleReceipt = fieldMutationReceipts[id]
                fieldMutationTasks[id]?.cancel()
                fieldMutationReceipts[id] = nil
                if let staleReceipt {
                    fieldMutationOwnersByReceipt.removeValue(forKey: staleReceipt)
                }
                pendingFieldIDs.remove(id)
                continue
            }
        }
        if let focusIntent,
           focusIntent.fieldIncarnation == snapshot.fieldIncarnations[focusIntent.fieldID] {
            expectedEditSessionTokens[focusIntent.fieldID] = focusIntent.editSessionToken
        }
        let sections = collectionAdapter.makeSections(from: snapshot,
                                                       configuration: configuration,
                                                       themeAdapter: formTheme,
                                                       validationIssues: snapshotIssues)
        let snapshotLocations = collectionAdapter.locations(for: snapshot)
        let snapshotFieldIncarnations = snapshot.fieldIncarnations
        // Diffable may still be holding the old cell immediately after this
        // call. Restore focus only from the latest apply completion and only
        // when the same field still represents the user's editing intent.
        listView.showCollectionDetail(collectionData: sections,
                                      animated: false,
                                      finishTask: { [weak self, focusIntent, ticket] _ in
            guard let self,
                  ticket == self.refreshTicket else { return }
            self.appliedLocations = snapshotLocations
            self.appliedFieldIncarnations = snapshotFieldIncarnations
            // A deferred refresh is consumed only from the current
            // presentation completion. A cancelled/superseded build above
            // leaves the pending owner untouched for the next refresh.
            let deferredTicket = self.deferredCompositionRefresh?.refreshTicket ?? ticket
            if self.deferredCompositionRefreshPending, deferredTicket <= ticket {
                self.deferredCompositionRefreshPending = false
                self.deferredCompositionRefresh = nil
                self.deferredCompositionRefreshTask?.cancel()
                self.deferredCompositionRefreshTask = nil
                self.deferredCompositionRefreshTaskToken = nil
            }
            guard let focusIntent,
                  focusIntent.wasEditing,
                  self.shouldRestoreFocus(focusIntent) else { return }
            self.restoreFocusIfNeeded(for: focusIntent)
        })
    }

    private func invalidateAction(for id: PTFormFieldID, receipt: UUID? = nil) {
        guard let current = actionReceipts[id], receipt == nil || current == receipt else { return }
        actionReceipts[id] = nil
        actionOwnersByReceipt.removeValue(forKey: current)
        pendingFieldIDs.remove(id)
    }

    private func isCurrentActionOwner(for id: PTFormFieldID,
                                      receipt: UUID,
                                      leaseID: UUID? = nil) -> Bool {
        guard actionReceipts[id] == receipt,
              let owner = actionOwnersByReceipt[receipt],
              owner.fieldID == id else { return false }
        return leaseID == nil || owner.leaseID == leaseID
    }

    @discardableResult
    private func admitActionLease(_ lease: PTFormMutationLease,
                                  for id: PTFormFieldID,
                                  receipt: UUID) -> Bool {
        guard isCurrentActionOwner(for: id, receipt: receipt),
              var owner = actionOwnersByReceipt[receipt],
              owner.fieldIncarnation == nil || owner.fieldIncarnation == lease.fieldIncarnation else {
            return false
        }
        owner.fieldIncarnation = lease.fieldIncarnation
        owner.leaseID = lease.id
        owner.isAdmitted = true
        actionOwnersByReceipt[receipt] = owner
        return true
    }

    @discardableResult
    private func setActionIncarnation(_ fieldIncarnation: UInt64,
                                      for id: PTFormFieldID,
                                      receipt: UUID) -> Bool {
        guard isCurrentActionOwner(for: id, receipt: receipt),
              var owner = actionOwnersByReceipt[receipt],
              owner.fieldIncarnation == nil || owner.fieldIncarnation == fieldIncarnation else {
            return false
        }
        owner.fieldIncarnation = fieldIncarnation
        actionOwnersByReceipt[receipt] = owner
        return true
    }

    private func dispatchAction(for field: PTFormField,
                                fieldIncarnation: UInt64? = nil) {
        guard field.isEnabled, !field.isReadOnly, !field.isLoading,
              !pendingFieldIDs.contains(field.id), let actionID = field.actionID else { return }
        guard let operation = onActionRequest else {
            onEvent?(.action(actionID))
            return
        }
        // Reserve synchronously so two taps cannot queue overlapping async operations.
        let receipt = UUID()
        actionReceipts[field.id] = receipt
        actionOwnersByReceipt[receipt] = MutationOwner(receipt: receipt,
                                                       fieldID: field.id,
                                                       fieldIncarnation: fieldIncarnation ?? renderedFieldIncarnations[field.id])
        pendingFieldIDs.insert(field.id)
        onEvent?(.action(actionID))
        Task { @MainActor [weak self] in
            do {
                try await self?.executeAction(for: field.id,
                                              receipt: receipt,
                                              actionID: actionID,
                                              fieldIncarnation: fieldIncarnation) {
                    try await operation(actionID)
                }
            } catch {
                // executeAction emits feedback only while this receipt is
                // still current. An invalidated/reused row stays silent.
            }
        }
    }

    /// Execute an async row action without changing the field value or dirty state.
    public func performAction(for id: PTFormFieldID,
                              operation: @escaping @MainActor () async throws -> Void) async throws {
        guard !pendingFieldIDs.contains(id) else { return }
        let receipt = UUID()
        actionReceipts[id] = receipt
        actionOwnersByReceipt[receipt] = MutationOwner(receipt: receipt,
                                                       fieldID: id,
                                                       fieldIncarnation: nil)
        pendingFieldIDs.insert(id)
        guard let descriptor = await form.actionDescriptor(for: id,
                                                           requiresVisibleField: true),
              actionReceipts[id] == receipt else {
            invalidateAction(for: id, receipt: receipt)
            throw PTFormError.mutationInvalidated
        }
        guard setActionIncarnation(descriptor.fieldIncarnation, for: id, receipt: receipt) else {
            invalidateAction(for: id, receipt: receipt)
            throw PTFormError.mutationInvalidated
        }
        try await executeAction(for: id,
                                receipt: receipt,
                                actionID: descriptor.actionID,
                                fieldIncarnation: descriptor.fieldIncarnation,
                                operation: operation)
    }

    private func executeAction(for id: PTFormFieldID,
                               receipt: UUID,
                               actionID: PTFormActionID,
                               fieldIncarnation: UInt64?,
                               operation: @escaping @MainActor () async throws -> Void) async throws {
        guard isCurrentActionOwner(for: id, receipt: receipt) else {
            throw PTFormError.mutationInvalidated
        }
        var lease: PTFormMutationLease?
        let cleanup: @MainActor () async -> Bool = { [weak self] in
            guard let self else { return false }
            if let lease {
                try? await self.form.setFieldLoading(false, for: id, using: lease)
                await self.form.releaseFieldMutation(lease)
            }
            guard self.isCurrentActionOwner(for: id, receipt: receipt) else { return false }
            self.invalidateAction(for: id, receipt: receipt)
            return true
        }
        do {
            lease = try await form.beginActionMutation(for: id,
                                                       actionID: actionID,
                                                       fieldIncarnation: fieldIncarnation,
                                                       requiresVisibleField: true)
            guard let lease,
                  admitActionLease(lease, for: id, receipt: receipt),
                  !Task.isCancelled,
                  isCurrentActionOwner(for: id, receipt: receipt, leaseID: lease.id) else {
                if await cleanup() { await refresh() }
                throw PTFormError.mutationInvalidated
            }
            try await form.setFieldLoading(true, for: id, using: lease)
            await refresh()
            guard isCurrentActionOwner(for: id, receipt: receipt, leaseID: lease.id),
                  !Task.isCancelled,
                  await form.isCurrentActionMutation(lease) else {
                if await cleanup() { await refresh() }
                throw PTFormError.mutationInvalidated
            }
            try await operation()
            guard isCurrentActionOwner(for: id, receipt: receipt, leaseID: lease.id),
                  !Task.isCancelled,
                  await form.isCurrentActionMutation(lease) else {
                if await cleanup() { await refresh() }
                throw PTFormError.cancelled
            }
            if await cleanup() { await refresh() }
        } catch {
            let wasCurrent = isCurrentActionOwner(for: id, receipt: receipt)
            if await cleanup() { await refresh() }
            if wasCurrent, !isMutationInvalidated(error), !isCancellation(error) {
                PTFeedbackCenter.shared.emit(.error)
            }
            throw error
        }
    }

    /// Host changes can be batched through the engine and rendered as one snapshot.
    public func performUpdates(_ mutations: [PTFormMutation]) async throws {
        let invalidations = try await form.performUpdates(mutations)
        for invalidation in invalidations {
            invalidateMutationOwner(invalidation)
        }
        await refresh()
    }

    private func invalidateMutationOwner(_ invalidation: PTFormMutationInvalidation) {
        if let receipt = actionReceipts[invalidation.fieldID],
           let owner = actionOwnersByReceipt[receipt],
           owner.fieldIncarnation == invalidation.fieldIncarnation,
           owner.leaseID == invalidation.leaseID {
            invalidateAction(for: invalidation.fieldID, receipt: receipt)
        }
        if let receipt = fieldMutationReceipts[invalidation.fieldID],
           let owner = fieldMutationOwnersByReceipt[receipt],
           owner.fieldIncarnation == invalidation.fieldIncarnation,
           owner.leaseID == invalidation.leaseID {
            fieldMutationTasks[invalidation.fieldID]?.cancel()
            fieldMutationReceipts[invalidation.fieldID] = nil
            fieldMutationOwnersByReceipt.removeValue(forKey: receipt)
            pendingFieldIDs.remove(invalidation.fieldID)
        }
    }

    private func isCurrentFieldMutationOwner(for id: PTFormFieldID,
                                             receipt: UUID,
                                             leaseID: UUID? = nil) -> Bool {
        guard fieldMutationReceipts[id] == receipt,
              let owner = fieldMutationOwnersByReceipt[receipt],
              owner.fieldID == id else { return false }
        return leaseID == nil || owner.leaseID == leaseID
    }

    @discardableResult
    private func admitFieldMutationLease(_ lease: PTFormMutationLease,
                                         for id: PTFormFieldID,
                                         receipt: UUID) -> Bool {
        guard isCurrentFieldMutationOwner(for: id, receipt: receipt),
              var owner = fieldMutationOwnersByReceipt[receipt],
              owner.fieldIncarnation == nil || owner.fieldIncarnation == lease.fieldIncarnation else {
            return false
        }
        owner.fieldIncarnation = lease.fieldIncarnation
        owner.leaseID = lease.id
        owner.isAdmitted = true
        fieldMutationOwnersByReceipt[receipt] = owner
        return true
    }

    private func setValue(_ value: PTFormValue,
                          for id: PTFormFieldID,
                          fieldIncarnation: UInt64?,
                          bindingToken: UUID) {
        guard isCurrentRenderedBinding(for: id,
                                       fieldIncarnation: fieldIncarnation,
                                       bindingToken: bindingToken) else { return }
        if let field = cachedFields[id], field.actionID != nil {
            dispatchAction(for: field)
            return
        }
        let needsApproval = onValueChangeRequest != nil
        if pendingFieldIDs.contains(id), fieldMutationReceipts[id] == nil {
            // An action row owns this field's busy state. Do not let an input
            // callback race that action, but allow a newer approved value to
            // replace an older approved value request for the same field.
            return
        }
        fieldMutationTasks[id]?.cancel()
        if let previousReceipt = fieldMutationReceipts[id] {
            fieldMutationOwnersByReceipt.removeValue(forKey: previousReceipt)
        }
        let receipt = UUID()
        fieldMutationReceipts[id] = receipt
        fieldMutationOwnersByReceipt[receipt] = MutationOwner(receipt: receipt,
                                                              fieldID: id,
                                                              fieldIncarnation: fieldIncarnation)
        if needsApproval { pendingFieldIDs.insert(id) }

        let task = Task { @MainActor [weak self] in
            guard let self else { return }
            var lease: PTFormMutationLease?
            let isCurrentAdmission = { @MainActor [weak self] in
                guard let self else { return false }
                return !Task.isCancelled
                    && self.isCurrentFieldMutationOwner(for: id, receipt: receipt)
                    && self.isCurrentRenderedBinding(for: id,
                                                     fieldIncarnation: fieldIncarnation,
                                                     bindingToken: bindingToken)
            }
            let isCurrentOperation = { @MainActor [weak self] in
                guard let self else { return false }
                return !Task.isCancelled
                    && self.isCurrentFieldMutationOwner(for: id,
                                                        receipt: receipt,
                                                        leaseID: lease?.id)
            }
            let cleanup: @MainActor () async -> Bool = { [weak self] in
                guard let self else { return false }
                if let lease {
                    if needsApproval {
                        try? await self.form.setFieldLoading(false, for: id, using: lease)
                    }
                    await self.form.releaseFieldMutation(lease)
                }
                // The allocated lease may still be absent from the UI owner
                // when admission loses its cell binding. The receipt itself
                // is the ownership gate for cleanup; a newer receipt must
                // never be touched after the actor await above.
                guard self.isCurrentFieldMutationOwner(for: id, receipt: receipt) else { return false }
                self.fieldMutationReceipts[id] = nil
                self.fieldMutationOwnersByReceipt.removeValue(forKey: receipt)
                self.fieldMutationTasks[id] = nil
                if needsApproval { self.pendingFieldIDs.remove(id) }
                return true
            }
            let cleanupAndRefresh: @MainActor () async -> Void = { [weak self] in
                guard let self else { return }
                if await cleanup() { await self.refresh() }
            }
            do {
                let allocatedLease = try await form.beginFieldMutation(for: id,
                                                                        expectedFieldIncarnation: fieldIncarnation,
                                                                        requiresVisibleField: true)
                guard isCurrentAdmission(),
                      admitFieldMutationLease(allocatedLease, for: id, receipt: receipt) else {
                    lease = allocatedLease
                    await cleanupAndRefresh()
                    return
                }
                lease = allocatedLease
                guard isCurrentOperation(),
                      await form.isCurrentFieldMutation(allocatedLease,
                                                        allowsCommittedPhase: false) else {
                    await cleanupAndRefresh()
                    return
                }
                if needsApproval {
                    try await form.setFieldLoading(true, for: id, using: allocatedLease)
                    await refresh()
                    guard isCurrentOperation(),
                          await form.isCurrentFieldMutation(allocatedLease,
                                                            allowsCommittedPhase: false) else {
                        await cleanupAndRefresh()
                        return
                    }
                }
                guard isCurrentOperation(),
                      await form.isCurrentFieldMutation(allocatedLease,
                                                        allowsCommittedPhase: false) else {
                    await cleanupAndRefresh()
                    return
                }
                let committed = try await onValueChangeRequest?(id, value) ?? value
                guard isCurrentOperation(),
                      await form.isCurrentFieldMutation(allocatedLease,
                                                        allowsCommittedPhase: false) else {
                    await cleanupAndRefresh()
                    return
                }
                try await form.setValue(committed, for: id, using: allocatedLease)
                guard isCurrentOperation(),
                      await form.isCurrentFieldMutation(allocatedLease) else {
                    await cleanupAndRefresh()
                    return
                }
                validationIssues[id] = nil
                validationPresentationRevision = nil
                onEvent?(.valueChanged(id, committed))
                if configuration.validationPolicy.trigger == .onChange {
                    let validationStartRevision = await form.revision
                    let result = await form.validateField(id)
                    let validationRevision = await form.revision
                    guard isCurrentOperation(),
                          await form.isCurrentFieldMutation(allocatedLease) else {
                        await cleanupAndRefresh()
                        return
                    }
                    if result.isStale || validationStartRevision != validationRevision {
                        validationIssues[id] = nil
                        validationPresentationRevision = nil
                    } else {
                        applyValidation(result, for: id, revision: validationRevision)
                        onEvent?(.validationChanged(id))
                    }
                } else {
                    validationIssues[id] = nil
                }
            } catch {
                // Never commit a rejected switch value; a refresh restores the displayed value.
                if isCurrentOperation(), !isMutationInvalidated(error) {
                    PTFeedbackCenter.shared.emit(.error)
                }
            }
            await cleanupAndRefresh()
        }
        fieldMutationTasks[id] = task
    }

    public func validate() async -> PTFormValidationResult {
        let validationStartRevision = await form.revision
        let result = await form.validateAll()
        let validationRevision = await form.revision
        guard !result.isStale,
              validationStartRevision == validationRevision else {
            validationIssues.removeAll(keepingCapacity: true)
            validationPresentationRevision = nil
            await refresh()
            return .invalidated
        }
        validationPresentationRevision = validationRevision
        validationIssues = Dictionary(result.issues.map { ($0.fieldID, $0.message) }, uniquingKeysWith: { _, last in last })
        if let issue = result.issues.first {
            PTFormAccessibilityAdapter.announceValidationFailure(issue)
            PTFeedbackCenter.shared.emit(.validationFailure)
            if configuration.validationPolicy.focusesFirstInvalidField {
                focusField(issue.fieldID)
            }
        }
        if let issue = result.issues.first {
            onEvent?(.validationChanged(issue.fieldID))
        }
        await refresh()
        return result
    }

    public func submit(_ operation: @escaping @Sendable ([PTFormFieldID: PTFormValue]) async throws -> Void) async throws {
        guard submitReceipt == nil else { throw PTFormError.submissionInProgress }
        let receipt = UUID()
        submitReceipt = receipt
        defer {
            if submitReceipt == receipt { submitReceipt = nil }
        }
        do {
            try await form.submit(operation)
            guard submitReceipt == receipt, !Task.isCancelled else { throw PTFormError.cancelled }
            PTFeedbackCenter.shared.emit(.success)
            onEvent?(.submissionChanged(.succeeded))
        } catch {
            guard submitReceipt == receipt else { throw PTFormError.cancelled }
            if case let PTFormError.invalid(result) = error {
                let revision = await form.revision
                validationPresentationRevision = revision
                validationIssues = Dictionary(result.issues.map { ($0.fieldID, $0.message) },
                                              uniquingKeysWith: { _, last in last })
                if let issue = result.issues.first {
                    PTFormAccessibilityAdapter.announceValidationFailure(issue)
                    PTFeedbackCenter.shared.emit(.validationFailure)
                    if configuration.validationPolicy.focusesFirstInvalidField {
                        focusField(issue.fieldID)
                    }
                    onEvent?(.validationChanged(issue.fieldID))
                }
                await refresh()
            } else if isValidationInvalidated(error) {
                await refresh()
            }
            if !isMutationInvalidated(error), !isCancellation(error) {
                PTFeedbackCenter.shared.emit(.error)
            }
            throw error
        }
    }

    private func focusNext(after id: PTFormFieldID) {
        guard let location = focusableLocation(for: id, step: 1) else {
            dismissUserEditing()
            return
        }
        focus(location: location)
    }

    private func focusPrevious(after id: PTFormFieldID) {
        guard let location = focusableLocation(for: id, step: -1) else { return }
        focus(location: location)
    }

    public func focusField(_ id: PTFormFieldID) {
        guard let location = appliedLocation(for: id,
                                            fieldIncarnation: appliedFieldIncarnations[id]) else { return }
        focus(location: location)
    }

    public func scrollToField(_ id: PTFormFieldID, animated: Bool = true) {
        guard let location = appliedLocation(for: id,
                                            fieldIncarnation: appliedFieldIncarnations[id]) else { return }
        listView.contentCollectionView.scrollToItem(at: IndexPath(item: location.itemIndex,
                                                                  section: location.sectionIndex),
                                                    at: .centeredVertically,
                                                    animated: animated)
    }

    private func focus(location: PTFormFieldLocation) {
        focus(location: location,
              expectedFieldIncarnation: appliedFieldIncarnations[location.fieldID])
    }

    private func focus(location: PTFormFieldLocation,
                       expectedFieldIncarnation: UInt64?,
                       expectedBindingToken: UUID? = nil,
                       expectedEditSessionToken: UUID? = nil) {
        guard let expectedFieldIncarnation,
              appliedFieldIncarnations[location.fieldID] == expectedFieldIncarnation else { return }
        let requestID = UUID()
        focusRequestID = requestID
        let originFieldID = currentlyFocusedFieldID()
        let indexPath = IndexPath(item: location.itemIndex, section: location.sectionIndex)
        pendingFocus = PendingFocus(requestID: requestID,
                                    fieldID: location.fieldID,
                                    fieldIncarnation: expectedFieldIncarnation,
                                    indexPath: indexPath,
                                    expectedBindingToken: expectedBindingToken,
                                    expectedEditSessionToken: expectedEditSessionToken,
                                    originFieldID: originFieldID)
        Task { @MainActor [weak self] in
            await Task.yield()
            await self?.resolvePendingFocus(requestID)
        }
    }

    private func resolvePendingFocus(_ requestID: UUID) async {
        guard isCurrentPendingFocus(requestID),
              let pending = pendingFocus,
              let location = appliedLocation(for: pending.fieldID,
                                             fieldIncarnation: pending.fieldIncarnation),
              IndexPath(item: location.itemIndex, section: location.sectionIndex) == pending.indexPath,
              isFocusOwnerStillValid(pending) else {
            finishPendingFocus(requestID)
            return
        }

        let collectionView = listView.contentCollectionView
        // There is exactly one scroll request for this focus receipt. UIKit may
        // create the cell only after the animated scroll has laid out; the
        // bounded retry below waits for that cell without issuing another
        // scroll that could fight a newer user gesture.
        collectionView.scrollToItem(at: pending.indexPath,
                                     at: .centeredVertically,
                                     animated: true)

        for attempt in 0..<24 {
            if attempt > 0 {
                try? await Task.sleep(nanoseconds: 16_000_000)
            }
            guard isCurrentPendingFocus(requestID),
                  let pending = pendingFocus,
                  let location = appliedLocation(for: pending.fieldID,
                                                 fieldIncarnation: pending.fieldIncarnation),
                  IndexPath(item: location.itemIndex, section: location.sectionIndex) == pending.indexPath,
                  isFocusOwnerStillValid(pending) else {
                finishPendingFocus(requestID)
                return
            }

            collectionView.layoutIfNeeded()
            guard let cell = collectionView.cellForItem(at: pending.indexPath) as? PTFormFieldCell,
                  cell.boundFieldID == pending.fieldID,
                  cell.boundFieldIncarnation == pending.fieldIncarnation,
                  pending.expectedBindingToken == nil || cell.renderBindingToken == pending.expectedBindingToken,
                  pending.expectedEditSessionToken == nil || cell.editSessionToken == pending.expectedEditSessionToken else {
                continue
            }
            finishPendingFocus(requestID)
            cell.focusField()
            return
        }
        finishPendingFocus(requestID)
    }

    private func isCurrentPendingFocus(_ requestID: UUID) -> Bool {
        focusRequestID == requestID && pendingFocus?.requestID == requestID
    }

    private func isFocusOwnerStillValid(_ pending: PendingFocus) -> Bool {
        if let currentFieldID = currentlyFocusedFieldID(),
           currentFieldID != pending.fieldID,
           currentFieldID != pending.originFieldID {
            return false
        }
        if let expectedEditSessionToken = pending.expectedEditSessionToken {
            guard expectedEditSessionTokens[pending.fieldID] == expectedEditSessionToken,
                  !dismissedEditSessions.contains(expectedEditSessionToken) else { return false }
        }
        return true
    }

    private func finishPendingFocus(_ requestID: UUID) {
        guard pendingFocus?.requestID == requestID else { return }
        pendingFocus = nil
    }

    private func appliedLocation(for id: PTFormFieldID,
                                fieldIncarnation: UInt64?) -> PTFormFieldLocation? {
        guard let fieldIncarnation,
              appliedFieldIncarnations[id] == fieldIncarnation,
              let location = appliedLocations.first(where: { $0.fieldID == id }) else { return nil }
        let collectionView = listView.contentCollectionView
        guard location.sectionIndex >= 0,
              location.sectionIndex < collectionView.numberOfSections,
              location.itemIndex >= 0,
              location.itemIndex < collectionView.numberOfItems(inSection: location.sectionIndex) else {
            return nil
        }
        return location
    }

    private func currentlyFocusedFieldID() -> PTFormFieldID? {
        listView.contentCollectionView.visibleCells
            .compactMap { $0 as? PTFormFieldCell }
            .first(where: { $0.isEditingField })?.boundFieldID
    }

    private func currentFocusIntent() -> FocusIntent? {
        for cell in listView.contentCollectionView.visibleCells.compactMap({ $0 as? PTFormFieldCell }) {
            guard cell.isEditingField,
                  let fieldID = cell.boundFieldID,
                  let fieldIncarnation = cell.boundFieldIncarnation,
                  appliedFieldIncarnations[fieldID] == fieldIncarnation else { continue }
            return FocusIntent(fieldID: fieldID,
                               wasEditing: true,
                               hadMarkedText: cell.hasMarkedText,
                               editSessionToken: cell.editSessionToken,
                               fieldIncarnation: fieldIncarnation)
        }
        return nil
    }

    private func shouldRestoreFocus(_ intent: FocusIntent) -> Bool {
        guard appliedLocation(for: intent.fieldID,
                              fieldIncarnation: intent.fieldIncarnation) != nil else { return false }
        // If the user explicitly hid the keyboard while an async refresh was
        // pending, do not resurrect it. A still-first-responder cell is already
        // the authoritative editing owner and needs no second focus call.
        if currentlyFocusedFieldID() == intent.fieldID { return false }
        if currentlyFocusedFieldID() != nil { return false }
        if dismissedEditSessions.contains(intent.editSessionToken) { return false }
        guard !intent.hadMarkedText else { return false }
        return expectedEditSessionTokens[intent.fieldID] == intent.editSessionToken
    }

    private func dismissUserEditing() {
        focusRequestID = UUID()
        pendingFocus = nil
        if let intent = currentFocusIntent() {
            rememberDismissedEditSession(intent.editSessionToken)
            expectedEditSessionTokens[intent.fieldID] = nil
        }
        endEditing(true)
    }

    private func markDeferredCompositionRefresh(ticket: UInt64,
                                                focusIntent: FocusIntent?) {
        guard let focusIntent,
              focusIntent.wasEditing,
              let bindingToken = listView.contentCollectionView.visibleCells
                  .compactMap({ $0 as? PTFormFieldCell })
                  .first(where: { $0.boundFieldID == focusIntent.fieldID
                      && $0.boundFieldIncarnation == focusIntent.fieldIncarnation
                      && $0.isEditingField })?.renderBindingToken else {
            return
        }
        if let current = deferredCompositionRefresh,
           current.refreshTicket > ticket {
            return
        }
        deferredCompositionRefreshPending = true
        deferredCompositionRefresh = DeferredCompositionRefresh(refreshTicket: ticket,
                                                                 fieldID: focusIntent.fieldID,
                                                                 fieldIncarnation: focusIntent.fieldIncarnation,
                                                                 editSessionToken: focusIntent.editSessionToken,
                                                                 bindingToken: bindingToken)
    }

    private func deferRefreshUntilCompositionEnds() {
        guard deferredCompositionRefreshTask == nil else { return }
        let taskToken = UUID()
        deferredCompositionRefreshTaskToken = taskToken
        deferredCompositionRefreshTask = Task { @MainActor [weak self] in
            var attempts = 0
            while !Task.isCancelled, attempts < 120 {
                try? await Task.sleep(nanoseconds: 50_000_000)
                guard let self else { return }
                attempts += 1
                guard self.window != nil, !self.isHidden else {
                    self.finishDeferredCompositionTask(taskToken)
                    return
                }
                guard self.deferredCompositionRefreshPending else {
                    self.finishDeferredCompositionTask(taskToken)
                    return
                }
                if self.currentFocusIntent()?.hadMarkedText != true {
                    self.finishDeferredCompositionTask(taskToken)
                    await self.refresh()
                    return
                }
            }
            self?.finishDeferredCompositionTask(taskToken)
        }
    }

    private func finishDeferredCompositionTask(_ taskToken: UUID) {
        guard deferredCompositionRefreshTaskToken == taskToken else { return }
        deferredCompositionRefreshTask = nil
        deferredCompositionRefreshTaskToken = nil
    }

    private func rememberDismissedEditSession(_ token: UUID) {
        guard dismissedEditSessions.insert(token).inserted else { return }
        dismissedEditSessionOrder.append(token)
        while dismissedEditSessionOrder.count > maximumDismissedEditSessions {
            dismissedEditSessions.remove(dismissedEditSessionOrder.removeFirst())
        }
    }

    private func handleEditingStateChange(fieldID: PTFormFieldID,
                                          isEditing: Bool,
                                          token: UUID,
                                          fieldIncarnation: UInt64?,
                                          bindingToken: UUID) {
        guard let fieldIncarnation,
              renderedFieldIncarnations[fieldID] == fieldIncarnation,
              renderedFieldBindings[fieldID] == bindingToken else { return }
        if isEditing {
            focusRequestID = UUID()
            pendingFocus = nil
            expectedEditSessionTokens[fieldID] = token
            dismissedEditSessions.remove(token)
            dismissedEditSessionOrder.removeAll { $0 == token }
            return
        }
        rememberDismissedEditSession(token)
        pendingFocus = nil
        if expectedEditSessionTokens[fieldID] == token {
            expectedEditSessionTokens.removeValue(forKey: fieldID)
        }
        // A system keyboard dismissal has now become authoritative. Reconcile
        // after the notification so a pending refresh cannot resurrect this
        // edit session.
        Task { @MainActor [weak self] in
            guard let self,
                  self.renderedFieldIncarnations[fieldID] == fieldIncarnation,
                  self.renderedFieldBindings[fieldID] == bindingToken,
                  self.expectedEditSessionTokens[fieldID] == nil else { return }
            await self.refresh()
        }
    }

    private func handleCompositionStateChange(fieldID: PTFormFieldID,
                                              fieldIncarnation: UInt64?,
                                              token: UUID,
                                              bindingToken: UUID,
                                              hasMarkedText: Bool) {
        guard deferredCompositionRefreshPending,
              let fieldIncarnation,
              let deferredCompositionRefresh,
              deferredCompositionRefresh.fieldID == fieldID,
              deferredCompositionRefresh.fieldIncarnation == fieldIncarnation,
              deferredCompositionRefresh.editSessionToken == token,
              deferredCompositionRefresh.bindingToken == bindingToken,
              renderedFieldIncarnations[fieldID] == fieldIncarnation,
              renderedFieldBindings[fieldID] == bindingToken else { return }
        guard let intent = currentFocusIntent(),
              intent.fieldID == fieldID,
              intent.fieldIncarnation == fieldIncarnation,
              intent.editSessionToken == token else { return }
        if hasMarkedText {
            return
        }
        requestDeferredCompositionRefresh()
    }

    private func requestDeferredCompositionRefresh() {
        guard deferredCompositionRefreshPending,
              window != nil,
              !isHidden,
              currentFocusIntent()?.hadMarkedText != true,
              deferredCompositionRefreshTask == nil else { return }
        let taskToken = UUID()
        deferredCompositionRefreshTaskToken = taskToken
        deferredCompositionRefreshTask = Task { @MainActor [weak self] in
            guard let self else { return }
            defer { self.finishDeferredCompositionTask(taskToken) }
            guard self.deferredCompositionRefreshPending,
                  self.currentFocusIntent()?.hadMarkedText != true else { return }
            await self.refresh()
        }
    }

    private func isMutationInvalidated(_ error: Error) -> Bool {
        guard let formError = error as? PTFormError else { return false }
        if case .mutationInvalidated = formError { return true }
        return false
    }

    private func isValidationInvalidated(_ error: Error) -> Bool {
        guard let formError = error as? PTFormError else { return false }
        if case .validationInvalidated = formError { return true }
        return false
    }

    private func isCancellation(_ error: Error) -> Bool {
        guard let formError = error as? PTFormError else {
            return error is CancellationError
        }
        if case .cancelled = formError { return true }
        return false
    }

    private func restoreFocusIfNeeded(for intent: FocusIntent) {
        guard let location = appliedLocation(for: intent.fieldID,
                                            fieldIncarnation: intent.fieldIncarnation) else { return }
        if let cell = listView.contentCollectionView.cellForItem(at: IndexPath(item: location.itemIndex,
                                                                                section: location.sectionIndex)) as? PTFormFieldCell,
           cell.boundFieldID == intent.fieldID,
           cell.boundFieldIncarnation == intent.fieldIncarnation,
           cell.editSessionToken == intent.editSessionToken,
           cell.isEditingField {
            return
        }
        focus(location: location,
              expectedFieldIncarnation: intent.fieldIncarnation,
              expectedEditSessionToken: intent.editSessionToken)
    }

    private func isCurrentRenderedBinding(for id: PTFormFieldID,
                                          fieldIncarnation: UInt64?,
                                          bindingToken: UUID) -> Bool {
        guard let fieldIncarnation,
              renderedFieldIncarnations[id] == fieldIncarnation,
              renderedFieldBindings[id] == bindingToken else { return false }
        return listView.contentCollectionView.visibleCells
            .compactMap { $0 as? PTFormFieldCell }
            .contains {
                $0.boundFieldID == id
                    && $0.boundFieldIncarnation == fieldIncarnation
                    && $0.renderBindingToken == bindingToken
            }
    }

    public override func didMoveToWindow() {
        super.didMoveToWindow()
        guard window != nil, !isHidden, deferredCompositionRefreshPending else { return }
        if currentFocusIntent()?.hadMarkedText == true {
            deferRefreshUntilCompositionEnds()
        } else {
            requestDeferredCompositionRefresh()
        }
    }

    public override func didMoveToSuperview() {
        super.didMoveToSuperview()
        guard window != nil, !isHidden, deferredCompositionRefreshPending else { return }
        if currentFocusIntent()?.hadMarkedText == true {
            deferRefreshUntilCompositionEnds()
        } else {
            requestDeferredCompositionRefresh()
        }
    }

    public override func layoutSubviews() {
        super.layoutSubviews()
        guard window != nil, !isHidden, deferredCompositionRefreshPending else { return }
        if currentFocusIntent()?.hadMarkedText == true {
            deferRefreshUntilCompositionEnds()
        } else {
            requestDeferredCompositionRefresh()
        }
    }

    private func focusableLocation(for id: PTFormFieldID, step: Int) -> PTFormFieldLocation? {
        focusableLocation(for: id,
                          step: step,
                          locations: appliedLocations,
                          fieldIncarnations: appliedFieldIncarnations)
    }

    private func renderFocusableLocation(for id: PTFormFieldID, step: Int) -> PTFormFieldLocation? {
        focusableLocation(for: id,
                          step: step,
                          locations: latestLocations,
                          fieldIncarnations: renderedFieldIncarnations)
    }

    private func focusableLocation(for id: PTFormFieldID,
                                   step: Int,
                                   locations candidateLocations: [PTFormFieldLocation],
                                   fieldIncarnations: [PTFormFieldID: UInt64]) -> PTFormFieldLocation? {
        let locations = candidateLocations.filter { location in
            guard fieldIncarnations[location.fieldID] != nil,
                  location.sectionIndex >= 0,
                  location.sectionIndex < listView.contentCollectionView.numberOfSections,
                  location.itemIndex >= 0,
                  location.itemIndex < listView.contentCollectionView.numberOfItems(inSection: location.sectionIndex) else {
                return false
            }
            guard let field = cachedFields[location.fieldID], field.isEnabled, !field.isReadOnly else { return false }
            return rendererRegistry.renderer(for: field.rendererIdentifier, kind: field.kind).focusBehavior != .notFocusable
        }
        guard let start = locations.firstIndex(where: { $0.fieldID == id }) else { return nil }
        let index = start + step
        return locations.indices.contains(index) ? locations[index] : nil
    }

    private func renderField(_ field: PTFormField) -> PTFormField {
        var result = field
        if result.configuration == nil {
            result.configuration = configuration.defaultFieldConfiguration
        }
        if field.kind == .action || field.kind == .detail || field.kind == .status {
            result.configuration?.titlePlacement = .hidden
        }
        if result.isLoading { result.isEnabled = false }
        switch configuration.interactionMode {
        case .editable:
            break
        case .readOnly:
            result.isReadOnly = true
        case .disabled:
            result.isEnabled = false
        }
        return result
    }

    private func formEnvironment() -> PTFormEnvironment {
        PTFormEnvironment(isReduceMotionEnabled: UIAccessibility.isReduceMotionEnabled,
                          isHighContrastEnabled: traitCollection.accessibilityContrast == .high,
                          layoutDirection: effectiveUserInterfaceLayoutDirection == .rightToLeft ? .rightToLeft : .leftToRight)
    }

    private func applyValidation(_ result: PTFormValidationResult,
                                 for id: PTFormFieldID,
                                 revision: UInt64) {
        guard !result.isStale else {
            validationIssues[id] = nil
            validationPresentationRevision = nil
            return
        }
        validationPresentationRevision = revision
        validationIssues[id] = result.issues.first?.message
        if let issue = result.issues.first, announcedIssueIDs.insert(id).inserted {
            PTFormAccessibilityAdapter.announceValidationFailure(issue)
            PTFeedbackCenter.shared.emit(.validationFailure)
        } else if result.issues.isEmpty {
            announcedIssueIDs.remove(id)
        }
    }

    public static func display(_ value: PTFormValue) -> String {
        switch value { case .empty: ""; case .string(let v): v; case .number(let v): String(v); case .boolean(let v): v ? "On" : "Off"; case .date(let v): v.formatted(); case .data: "Data" }
    }
}
#endif
