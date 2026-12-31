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
    private var latestLocations: [PTFormFieldLocation] = []
    private var validationIssues: [PTFormFieldID: String] = [:]
    private var announcedIssueIDs: Set<PTFormFieldID> = []
    private var refreshTask: Task<Void, Never>?
    private var refreshTicket: UInt64 = 0
    private var pendingFieldIDs: Set<PTFormFieldID> = []
    private var actionReceipts: [PTFormFieldID: UUID] = [:]
    private var fieldMutationTasks: [PTFormFieldID: Task<Void, Never>] = [:]
    private var fieldMutationReceipts: [PTFormFieldID: UUID] = [:]
    private var renderedFieldIncarnations: [PTFormFieldID: UInt64] = [:]
    private var renderedFieldBindings: [PTFormFieldID: UUID] = [:]
    private var dismissedEditSessions = Set<UUID>()
    private var dismissedEditSessionOrder: [UUID] = []
    private let maximumDismissedEditSessions = 64
    private var expectedEditSessionTokens: [PTFormFieldID: UUID] = [:]
    private var deferredCompositionRefreshTask: Task<Void, Never>?
    private var deferredCompositionRefreshPending = false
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
            let fieldIncarnation = self.renderedFieldIncarnations[box.field.id]
            cell.configure(field: field,
                           sectionID: section.identifier,
                           renderer: self.rendererRegistry.renderer(for: field.rendererIdentifier,
                                                                     kind: field.kind),
                           issue: self.renderedValidationIssues[box.field.id],
                           themeAdapter: self.formTheme,
                           environment: self.formEnvironment(),
                           keyboardCoordinator: self.keyboardCoordinator,
                           hasPrevious: self.focusableLocation(for: field.id, step: -1) != nil,
                           hasNext: self.focusableLocation(for: field.id, step: 1) != nil,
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
                           onPrevious: { [weak self] in self?.focusPrevious(after: field.id) },
                           onNext: { [weak self] in self?.focusNext(after: field.id) },
                           onDone: { [weak self] in self?.dismissUserEditing() })
            self.renderedFieldBindings[box.field.id] = cell.renderBindingToken
            return cell
        }
        listView.collectionDidSelect = { [weak self] _, section, indexPath in
            guard let field = (section.rows?[safe: indexPath.item]?.dataModel as? PTFormFieldBox)?.field else { return }
            self?.dispatchAction(for: field)
        }
        refreshTask = Task { @MainActor [weak self] in
            await self?.refresh()
        }
    }

    public func refresh() async {
        refreshTicket &+= 1
        let ticket = refreshTicket
        let focusIntent = currentFocusIntent()
        if focusIntent?.hadMarkedText == true {
            deferredCompositionRefreshPending = true
            deferRefreshUntilCompositionEnds()
            return
        }
        if deferredCompositionRefreshPending {
            deferredCompositionRefreshPending = false
        }
        let snapshot = await form.makeSnapshot()
        guard ticket == refreshTicket,
              !Task.isCancelled else { return }
        if currentFocusIntent()?.hadMarkedText == true {
            deferredCompositionRefreshPending = true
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
                  snapshot.fieldIncarnations[id] != nil else {
                invalidateAction(for: id)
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
        // Diffable may still be holding the old cell immediately after this
        // call. Restore focus only from the latest apply completion and only
        // when the same field still represents the user's editing intent.
        listView.showCollectionDetail(collectionData: sections,
                                      animated: false,
                                      finishTask: { [weak self, focusIntent, ticket] _ in
            guard let self,
                  ticket == self.refreshTicket,
                  let focusIntent,
                  focusIntent.wasEditing,
                  self.shouldRestoreFocus(focusIntent) else { return }
            self.restoreFocusIfNeeded(for: focusIntent)
        })
    }

    private func invalidateAction(for id: PTFormFieldID, receipt: UUID? = nil) {
        guard let current = actionReceipts[id], receipt == nil || current == receipt else { return }
        actionReceipts[id] = nil
        pendingFieldIDs.remove(id)
    }

    private func dispatchAction(for field: PTFormField) {
        guard field.isEnabled, !field.isReadOnly, !field.isLoading,
              !pendingFieldIDs.contains(field.id), let actionID = field.actionID else { return }
        guard let operation = onActionRequest else {
            onEvent?(.action(actionID))
            return
        }
        // Reserve synchronously so two taps cannot queue overlapping async operations.
        let receipt = UUID()
        actionReceipts[field.id] = receipt
        pendingFieldIDs.insert(field.id)
        let fieldIncarnation = renderedFieldIncarnations[field.id]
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
        pendingFieldIDs.insert(id)
        guard let descriptor = await form.actionDescriptor(for: id,
                                                           requiresVisibleField: true),
              actionReceipts[id] == receipt else {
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
        guard actionReceipts[id] == receipt else { throw PTFormError.mutationInvalidated }
        var lease: PTFormMutationLease?
        let cleanup: @MainActor () async -> Void = { [weak self] in
            guard let self else { return }
            if let lease {
                try? await self.form.setFieldLoading(false, for: id, using: lease)
                await self.form.releaseFieldMutation(lease)
            }
            self.invalidateAction(for: id, receipt: receipt)
        }
        do {
            lease = try await form.beginActionMutation(for: id,
                                                       actionID: actionID,
                                                       fieldIncarnation: fieldIncarnation,
                                                       requiresVisibleField: true)
            guard actionReceipts[id] == receipt,
                  !Task.isCancelled,
                  let lease else {
                await cleanup()
                throw PTFormError.mutationInvalidated
            }
            try await form.setFieldLoading(true, for: id, using: lease)
            await refresh()
            guard actionReceipts[id] == receipt,
                  !Task.isCancelled,
                  await form.isCurrentActionMutation(lease) else {
                await cleanup()
                throw PTFormError.mutationInvalidated
            }
            try await operation()
            guard actionReceipts[id] == receipt,
                  !Task.isCancelled,
                  await form.isCurrentActionMutation(lease) else {
                await cleanup()
                throw PTFormError.cancelled
            }
            try await form.setFieldLoading(false, for: id, using: lease)
            await form.releaseFieldMutation(lease)
            invalidateAction(for: id, receipt: receipt)
            await refresh()
        } catch {
            let wasCurrent = actionReceipts[id] == receipt
            await cleanup()
            await refresh()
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
            invalidateAction(for: invalidation.fieldID)
        }
        await refresh()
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
        let receipt = UUID()
        fieldMutationReceipts[id] = receipt
        if needsApproval { pendingFieldIDs.insert(id) }

        let task = Task { @MainActor [weak self] in
            guard let self else { return }
            var lease: PTFormMutationLease?
            let isCurrent = { @MainActor [weak self] in
                guard let self else { return false }
                return !Task.isCancelled
                    && self.fieldMutationReceipts[id] == receipt
                    && self.isCurrentRenderedBinding(for: id,
                                                     fieldIncarnation: fieldIncarnation,
                                                     bindingToken: bindingToken)
            }
            let cleanup: @MainActor () async -> Bool = { [weak self] in
                guard let self else { return false }
                if let lease {
                    if needsApproval {
                        try? await self.form.setFieldLoading(false, for: id, using: lease)
                    }
                    await self.form.releaseFieldMutation(lease)
                }
                guard self.fieldMutationReceipts[id] == receipt else { return false }
                self.fieldMutationReceipts[id] = nil
                self.fieldMutationTasks[id] = nil
                if needsApproval { self.pendingFieldIDs.remove(id) }
                return true
            }
            do {
                lease = try await form.beginFieldMutation(for: id,
                                                          expectedFieldIncarnation: fieldIncarnation,
                                                          requiresVisibleField: true)
                guard isCurrent() else {
                    _ = await cleanup()
                    return
                }
                if needsApproval {
                    if let lease {
                        try await form.setFieldLoading(true, for: id, using: lease)
                    }
                    await refresh()
                    guard isCurrent() else {
                        _ = await cleanup()
                        return
                    }
                }
                guard isCurrent() else {
                    _ = await cleanup()
                    return
                }
                let committed = try await onValueChangeRequest?(id, value) ?? value
                guard isCurrent(), let lease else {
                    _ = await cleanup()
                    return
                }
                try await form.setValue(committed, for: id, using: lease)
                guard isCurrent() else {
                    _ = await cleanup()
                    return
                }
                validationIssues[id] = nil
                validationPresentationRevision = nil
                onEvent?(.valueChanged(id, committed))
                if configuration.validationPolicy.trigger == .onChange {
                    let validationStartRevision = await form.revision
                    let result = await form.validateField(id)
                    let validationRevision = await form.revision
                    guard isCurrent() else {
                        _ = await cleanup()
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
                if isCurrent(), !isMutationInvalidated(error) {
                    PTFeedbackCenter.shared.emit(.error)
                }
            }
            let didCleanup = await cleanup()
            if didCleanup {
                await refresh()
            }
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
        guard let location = latestLocations.first(where: { $0.fieldID == id }) else { return }
        focus(location: location)
    }

    public func scrollToField(_ id: PTFormFieldID, animated: Bool = true) {
        guard let location = latestLocations.first(where: { $0.fieldID == id }) else { return }
        listView.contentCollectionView.scrollToItem(at: IndexPath(item: location.itemIndex,
                                                                  section: location.sectionIndex),
                                                    at: .centeredVertically,
                                                    animated: animated)
    }

    private func focus(location: PTFormFieldLocation) {
        focus(location: location,
              expectedFieldIncarnation: renderedFieldIncarnations[location.fieldID])
    }

    private func focus(location: PTFormFieldLocation,
                       expectedFieldIncarnation: UInt64?,
                       expectedBindingToken: UUID? = nil) {
        let initialIndexPath = IndexPath(item: location.itemIndex, section: location.sectionIndex)
        listView.contentCollectionView.scrollToItem(at: initialIndexPath,
                                                    at: .centeredVertically,
                                                    animated: true)
        Task { @MainActor [weak self] in
            await Task.yield()
            guard let self,
                  let currentIncarnation = self.renderedFieldIncarnations[location.fieldID],
                  currentIncarnation == expectedFieldIncarnation,
                  let resolvedLocation = self.latestLocations.first(where: { $0.fieldID == location.fieldID }) else { return }
            let resolvedIndexPath = IndexPath(item: resolvedLocation.itemIndex,
                                              section: resolvedLocation.sectionIndex)
            self.listView.contentCollectionView.scrollToItem(at: resolvedIndexPath,
                                                              at: .centeredVertically,
                                                              animated: false)
            guard let cell = self.listView.contentCollectionView.cellForItem(at: resolvedIndexPath) as? PTFormFieldCell,
                  cell.boundFieldID == location.fieldID,
                  cell.boundFieldIncarnation == currentIncarnation,
                  expectedBindingToken == nil || cell.renderBindingToken == expectedBindingToken else { return }
            cell.focusField()
        }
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
                  let fieldIncarnation = renderedFieldIncarnations[fieldID] else { continue }
            return FocusIntent(fieldID: fieldID,
                               wasEditing: true,
                               hadMarkedText: cell.hasMarkedText,
                               editSessionToken: cell.editSessionToken,
                               fieldIncarnation: fieldIncarnation)
        }
        return nil
    }

    private func shouldRestoreFocus(_ intent: FocusIntent) -> Bool {
        guard latestLocations.contains(where: { $0.fieldID == intent.fieldID }) else { return false }
        // If the user explicitly hid the keyboard while an async refresh was
        // pending, do not resurrect it. A still-first-responder cell is already
        // the authoritative editing owner and needs no second focus call.
        if currentlyFocusedFieldID() == intent.fieldID { return false }
        if currentlyFocusedFieldID() != nil { return false }
        if dismissedEditSessions.contains(intent.editSessionToken) { return false }
        guard intent.fieldIncarnation == renderedFieldIncarnations[intent.fieldID] else { return false }
        guard !intent.hadMarkedText else { return false }
        guard let location = latestLocations.first(where: { $0.fieldID == intent.fieldID }),
              let cell = listView.contentCollectionView.cellForItem(at: IndexPath(item: location.itemIndex,
                                                                                     section: location.sectionIndex)) as? PTFormFieldCell,
              cell.boundFieldID == intent.fieldID,
              cell.boundFieldIncarnation == intent.fieldIncarnation,
              cell.editSessionToken == intent.editSessionToken else { return false }
        return true
    }

    private func dismissUserEditing() {
        if let intent = currentFocusIntent() {
            rememberDismissedEditSession(intent.editSessionToken)
            expectedEditSessionTokens[intent.fieldID] = nil
        }
        endEditing(true)
    }

    private func deferRefreshUntilCompositionEnds() {
        guard deferredCompositionRefreshTask == nil else { return }
        deferredCompositionRefreshTask = Task { @MainActor [weak self] in
            var attempts = 0
            while !Task.isCancelled, attempts < 120 {
                try? await Task.sleep(nanoseconds: 50_000_000)
                guard let self else { return }
                attempts += 1
                guard self.window != nil, !self.isHidden else {
                    self.deferredCompositionRefreshTask = nil
                    return
                }
                guard self.deferredCompositionRefreshPending else {
                    self.deferredCompositionRefreshTask = nil
                    return
                }
                if self.currentFocusIntent()?.hadMarkedText != true {
                    self.deferredCompositionRefreshTask = nil
                    await self.refresh()
                    return
                }
            }
            self?.deferredCompositionRefreshTask = nil
        }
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
            expectedEditSessionTokens[fieldID] = token
            dismissedEditSessions.remove(token)
            dismissedEditSessionOrder.removeAll { $0 == token }
            return
        }
        rememberDismissedEditSession(token)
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
        guard renderedFieldIncarnations[intent.fieldID] == intent.fieldIncarnation,
              let location = latestLocations.first(where: { $0.fieldID == intent.fieldID }) else { return }
        let indexPath = IndexPath(item: location.itemIndex, section: location.sectionIndex)
        guard let cell = listView.contentCollectionView.cellForItem(at: indexPath) as? PTFormFieldCell,
              cell.boundFieldID == intent.fieldID,
              cell.boundFieldIncarnation == intent.fieldIncarnation,
              cell.editSessionToken == intent.editSessionToken,
              !cell.isEditingField else { return }
        focus(location: location,
              expectedFieldIncarnation: intent.fieldIncarnation)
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
        deferRefreshUntilCompositionEnds()
    }

    private func focusableLocation(for id: PTFormFieldID, step: Int) -> PTFormFieldLocation? {
        let locations = latestLocations.filter { location in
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
