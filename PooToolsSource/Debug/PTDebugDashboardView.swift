import UIKit
#if SWIFT_PACKAGE
import PToolsDebugCore
import ptools
#endif

/// A compact, scene-owned dashboard renderer. It consumes one immutable
/// snapshot and does not start collectors or mutate Debug preferences.
@MainActor
public final class PTDebugDashboardView: UIView {
    private let healthLabel = UILabel()
    private let summaryLabel = UILabel()
    private let scrollView = UIScrollView()
    private let contentStack = UIStackView()
    private let moduleStack = UIStackView()
    private let timelineStack = UIStackView()
    private var moduleLabels: [String: UILabel] = [:]
    private var timelineLabels: [UILabel] = []

    public override init(frame: CGRect) {
        super.init(frame: frame)
        configure()
    }

    public required init?(coder: NSCoder) {
        super.init(coder: coder)
        configure()
    }

    public func render(snapshot: PTDebugDashboardSnapshot) {
        let healthTitle = localized("debug.dashboard.health", fallback: "Debug health")
        let healthValue = localized("debug.dashboard.health.\(snapshot.health)",
                                    fallback: snapshot.health.capitalized)
        healthLabel.text = "\(healthTitle): \(healthValue)"

        let modulesTitle = localized("debug.dashboard.modules", fallback: "modules")
        let eventsTitle = localized("debug.dashboard.events", fallback: "events")
        var summary = "\(snapshot.modules.count) \(modulesTitle) · \(snapshot.timeline.count) \(eventsTitle)"
        if snapshot.hasTimelineGap {
            summary += " · " + localized("debug.dashboard.timelineGap", fallback: "timeline gap")
        }
        if snapshot.droppedEventCount > 0 {
            summary += " · " + localized("debug.dashboard.droppedEvents", fallback: "dropped events")
            summary += " \(snapshot.droppedEventCount)"
        }
        summaryLabel.text = summary
        let moduleIDs = Set(snapshot.modules.map(\.id))
        let staleModuleIDs = moduleLabels.keys.filter { !moduleIDs.contains($0) }
        for id in staleModuleIDs {
            guard let label = moduleLabels[id] else { continue }
            moduleStack.removeArrangedSubview(label)
            label.removeFromSuperview()
            moduleLabels.removeValue(forKey: id)
        }
        for module in snapshot.modules {
            let label = moduleLabels[module.id] ?? makeModuleLabel(module.id)
            let fallbackTitle = module.capability.rawValue
                .replacingOccurrences(of: "-", with: " ")
                .replacingOccurrences(of: "mockLocation", with: "mock location")
                .capitalized
            let title = localized(module.titleKey, fallback: fallbackTitle)
            let state = localized("debug.dashboard.state.\(module.state.rawValue)",
                                  fallback: module.state.rawValue.capitalized)
            label.text = "\(title): \(state)"
            moduleLabels[module.id] = label
            label.accessibilityLabel = title
            label.accessibilityValue = state
        }

        let recentEvents = Array(snapshot.timeline.suffix(8).reversed())
        while timelineLabels.count < recentEvents.count {
            let label = makeTimelineLabel()
            timelineLabels.append(label)
            timelineStack.addArrangedSubview(label)
        }
        while timelineLabels.count > recentEvents.count {
            let label = timelineLabels.removeLast()
            timelineStack.removeArrangedSubview(label)
            label.removeFromSuperview()
        }
        for (index, event) in recentEvents.enumerated() {
            let label = timelineLabels[index]
            label.text = "\(event.name) · \(event.severity.rawValue.capitalized)"
            label.accessibilityLabel = event.name
            label.accessibilityValue = event.severity.rawValue
        }
    }

    private func makeModuleLabel(_ id: String) -> UILabel {
        let label = UILabel()
        label.font = .preferredFont(forTextStyle: .subheadline)
        label.adjustsFontForContentSizeCategory = true
        label.numberOfLines = 0
        label.accessibilityIdentifier = "ptools.debug.dashboard.module.\(id)"
        moduleStack.addArrangedSubview(label)
        return label
    }

    private func makeTimelineLabel() -> UILabel {
        let label = UILabel()
        label.font = .preferredFont(forTextStyle: .caption1)
        label.adjustsFontForContentSizeCategory = true
        label.textColor = .secondaryLabel
        label.numberOfLines = 0
        return label
    }

    private func localized(_ key: String, fallback: String) -> String {
        let value = key.localized()
        return value == key ? fallback : value
    }

    private func configure() {
        backgroundColor = .systemBackground
        healthLabel.font = .preferredFont(forTextStyle: .headline)
        healthLabel.adjustsFontForContentSizeCategory = true
        healthLabel.numberOfLines = 0
        summaryLabel.font = .preferredFont(forTextStyle: .subheadline)
        summaryLabel.adjustsFontForContentSizeCategory = true
        summaryLabel.textColor = .secondaryLabel
        summaryLabel.numberOfLines = 0
        contentStack.axis = .vertical
        contentStack.spacing = 12
        moduleStack.axis = .vertical
        moduleStack.spacing = 8
        timelineStack.axis = .vertical
        timelineStack.spacing = 8
        addSubview(scrollView)
        scrollView.addSubview(contentStack)
        contentStack.addArrangedSubview(healthLabel)
        contentStack.addArrangedSubview(summaryLabel)
        contentStack.addArrangedSubview(moduleStack)
        contentStack.addArrangedSubview(timelineStack)
        scrollView.alwaysBounceVertical = true
        scrollView.keyboardDismissMode = .onDrag
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        contentStack.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: bottomAnchor),
            contentStack.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: 16),
            contentStack.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor, constant: 16),
            contentStack.trailingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.trailingAnchor, constant: -16),
            contentStack.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -16),
            contentStack.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor, constant: -32)
        ])
        accessibilityIdentifier = "ptools.debug.dashboard"
    }
}

private struct PTDebugDashboardModuleExport: Codable, Sendable {
    let id: String
    let capability: String
    let state: String
    let generation: UInt64
    let remoteCapable: Bool
}

private struct PTDebugDashboardMetadataPayload: Codable, Sendable {
    let schema: String
    let generatedAt: Date
    let health: String
    let lifecycleState: String
    let lifecycleGeneration: UInt64
    let activeCapabilityCount: Int
    let ownerCount: Int
    let modules: [PTDebugDashboardModuleExport]
}

private struct PTDebugDashboardTimelineEventExport: Codable, Sendable {
    let kind: String
    let severity: String
    let sequence: UInt64
    let count: Int
}

private struct PTDebugDashboardTimelinePayload: Codable, Sendable {
    let schema: String
    let generatedAt: Date
    let events: [PTDebugDashboardTimelineEventExport]
    let hasGap: Bool
    let droppedEventCount: UInt64
    let omittedUnknownEventCount: Int
}

@MainActor
public final class PTDebugDashboardViewController: PTBaseViewController {
    private let dashboardView = PTDebugDashboardView()
    private var eventObserverToken: UUID?
    private var refreshTask: Task<Void, Never>?
    private var liveUpdateGeneration: UInt64 = 0
    private var catchUpPagesRemaining = 0
    private var eventEpoch: UInt64?
    private var eventCursor: UInt64 = 0
    private var timeline: [PTDebugEvent] = []
    private var hasTimelineGap = false
    private var droppedEventCount: UInt64 = 0
    private var latestSnapshot: PTDebugDashboardSnapshot?
    private var lastEnvironmentChange: PTDebugEnvironmentChange?
    private var exportTask: Task<Void, Never>?

    lazy var settingButton : PTActionLayoutButton = {
        let view = PTActionLayoutButton()
        view.layoutStyle = .title
        view.setTitle(localized("debug.dashboard.settings", fallback: "Settings"), state: .normal)
        view.bounds = CGRectMake(0, 0, view.getKitCurrentDimension(), PTAppBaseConfig.share.navBarButtonSize)
        view.addActionHandlers { sender in
            self.showEnvironmentSettings()
        }
        return view
    }()
    
    lazy var exportButton : PTActionLayoutButton = {
        let view = PTActionLayoutButton()
        view.layoutStyle = .title
        view.setTitle(localized("debug.dashboard.export", fallback: "Export"), state: .normal)
        view.bounds = CGRectMake(0, 0, view.getKitCurrentDimension(), PTAppBaseConfig.share.navBarButtonSize)
        view.addActionHandlers { sender in
            self.showExportOptions()
        }
        return view
    }()
    
    public override func loadView() {
        view = dashboardView
    }

    public override func viewDidLoad() {
        super.viewDidLoad()
        pt_Title = localized("debug.dashboard.title", fallback: "Debug Dashboard")
        setCustomRightButtons(buttons: [settingButton,exportButton])
    }

    public override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        installLiveUpdates()
        catchUpPagesRemaining = 8
        refresh()
    }

    public override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        removeLiveUpdates()
        exportTask?.cancel()
        exportTask = nil
    }

    public func refresh() {
        let lifecycle = PTDebugManager.shared.lifecycleSnapshot
        var readResult = PTDebugEventCenter.shared.read(after: eventCursor, limit: 512)

        // Epoch is the explicit reset fence. A sequence number from a
        // previous Debug session is never compared with the new session's
        // producer head, so old and new windows cannot be mixed.
        if let eventEpoch, eventEpoch != readResult.epoch {
            eventCursor = 0
            timeline.removeAll(keepingCapacity: true)
            hasTimelineGap = false
            droppedEventCount = 0
            readResult = PTDebugEventCenter.shared.read(after: 0, limit: 512)
        }
        eventEpoch = readResult.epoch

        if eventCursor == 0 {
            timeline = readResult.events
            hasTimelineGap = readResult.hasGap
        } else if !readResult.events.isEmpty {
            if readResult.hasGap {
                hasTimelineGap = true
                timeline = readResult.events
            } else {
                timeline.append(contentsOf: readResult.events)
                timeline = Array(timeline.suffix(512))
            }
        }
        if let last = readResult.events.last {
            eventCursor = max(eventCursor, last.sequence)
        }
        droppedEventCount = max(droppedEventCount, readResult.droppedCount)

        let hasUnreadBacklog = !readResult.events.isEmpty && readResult.nextSequence > eventCursor
        if hasUnreadBacklog, catchUpPagesRemaining > 0 {
            catchUpPagesRemaining -= 1
            scheduleRefresh()
        } else if !hasUnreadBacklog {
            catchUpPagesRemaining = 0
        }

        let firstTimelineSequence = timeline.first?.sequence ?? eventCursor
        let snapshot = PTDebugDashboardSnapshot.make(
            lifecycle: lifecycle,
            events: PTDebugEventReadResult(events: timeline,
                                           firstAvailableSequence: firstTimelineSequence,
                                           nextSequence: eventCursor == UInt64.max ? UInt64.max : eventCursor + 1,
                                           droppedCount: droppedEventCount,
                                           epoch: eventEpoch ?? readResult.epoch,
                                           hasGap: hasTimelineGap))
        latestSnapshot = snapshot
        dashboardView.render(snapshot: snapshot)
    }

    @objc private func showEnvironmentSettings() {
        guard PTDebugManager.shared.isAllowed(.localWrite, capability: .console) else {
            presentMessage(title: localized("debug.dashboard.settings.unavailable.title", fallback: "Debug settings unavailable"),
                           message: localized("debug.dashboard.settings.unavailable.message", fallback: "Local Debug write access is not enabled."))
            return
        }
        let settings = PTDebugManager.shared.environmentSettings
        let message = String(format: localized("debug.dashboard.settings.summary",
                                               fallback: "Log %d bytes · Timeline %d events · Network %d records"),
                             settings.maximumLogBytes,
                             settings.maximumTimelineEvents,
                             settings.maximumNetworkRecords)
        let alert = UIAlertController(title: localized("debug.dashboard.settings.title", fallback: "Typed Debug settings"), message: message, preferredStyle: .actionSheet)
        alert.addAction(UIAlertAction(title: localized("debug.dashboard.settings.apply", fallback: "Apply bounded profile"), style: .default) { [weak self] _ in
            guard let self else { return }
            let currentPolicy = PTDebugManager.shared.capabilityPolicy
            let profile = PTDebugEnvironmentSettings(
                maximumLogBytes: 1_000_000,
                maximumTimelineEvents: 2_048,
                maximumNetworkRecords: 512,
                enabledCapabilities: currentPolicy.manuallyAllowed)
            guard let change = PTDebugManager.shared.applyEnvironmentSettings(profile) else {
                self.presentMessage(title: self.localized("debug.dashboard.settings.applyFailed.title", fallback: "Settings not applied"),
                                    message: self.localized("debug.dashboard.settings.applyFailed.message", fallback: "An active Debug capability does not fit the requested profile."))
                return
            }
            self.lastEnvironmentChange = change
            self.presentMessage(title: self.localized("debug.dashboard.settings.applied.title", fallback: "Settings applied"),
                                message: self.localized("debug.dashboard.settings.applied.message", fallback: "Budgets and capability enablement are now active."))
        })
        if let lastEnvironmentChange {
            alert.addAction(UIAlertAction(title: localized("debug.dashboard.settings.rollback", fallback: "Rollback last change"), style: .destructive) { [weak self] _ in
                guard let self else { return }
                if PTDebugManager.shared.rollbackEnvironmentSettings(lastEnvironmentChange) {
                    self.lastEnvironmentChange = nil
                    self.presentMessage(title: self.localized("debug.dashboard.settings.rollbackSuccess.title", fallback: "Settings rolled back"), message: self.localized("debug.dashboard.settings.rollbackSuccess.message", fallback: "The previous typed Debug environment was restored."))
                } else {
                    self.presentMessage(title: self.localized("debug.dashboard.settings.rollbackFailed.title", fallback: "Rollback rejected"), message: self.localized("debug.dashboard.settings.rollbackFailed.message", fallback: "The environment changed after this token was issued."))
                }
            })
        }
        alert.addAction(UIAlertAction(title: localized("debug.common.cancel", fallback: "Cancel"), style: .cancel))
        alert.popoverPresentationController?.barButtonItem = navigationItem.leftBarButtonItem
        present(alert, animated: true)
    }

    @objc private func showExportOptions() {
        guard PTDebugManager.shared.isAllowed(.share, capability: .console) else {
            presentMessage(title: localized("debug.dashboard.export.unavailable.title", fallback: "Export unavailable"),
                           message: localized("debug.dashboard.export.unavailable.message", fallback: "Explicit local Debug share access is required."))
            return
        }
        let alert = UIAlertController(title: localized("debug.dashboard.export.title", fallback: "Diagnostic package"),
                                      message: localized("debug.dashboard.export.message", fallback: "Select typed sections. Metadata is always included; no free-form text is exported."),
                                      preferredStyle: .actionSheet)
        alert.addAction(UIAlertAction(title: localized("debug.dashboard.export.metadataOnly", fallback: "Metadata only"), style: .default) { [weak self] _ in
            self?.previewDiagnosticPackage(includeTimeline: false)
        })
        alert.addAction(UIAlertAction(title: localized("debug.dashboard.export.metadataTimeline", fallback: "Metadata + timeline"), style: .default) { [weak self] _ in
            self?.previewDiagnosticPackage(includeTimeline: true)
        })
        alert.addAction(UIAlertAction(title: localized("debug.common.cancel", fallback: "Cancel"), style: .cancel))
        alert.popoverPresentationController?.barButtonItem = navigationItem.rightBarButtonItem
        present(alert, animated: true)
    }

    private func previewDiagnosticPackage(includeTimeline: Bool) {
        guard let snapshot = latestSnapshot else {
            presentMessage(title: localized("debug.dashboard.export.nothing.title", fallback: "Nothing to export"), message: localized("debug.dashboard.export.nothing.message", fallback: "The Dashboard has not produced a snapshot yet."))
            return
        }
        let sections = diagnosticSections(snapshot: snapshot, includeTimeline: includeTimeline)
        guard !sections.isEmpty else {
            presentMessage(title: localized("debug.dashboard.export.encodeFailed.title", fallback: "Export unavailable"), message: localized("debug.dashboard.export.encodeFailed.message", fallback: "The typed diagnostic snapshot could not be encoded."))
            return
        }
        let selection = PTDebugDiagnosticPackageSelection(
            includedSections: Set(sections.map(\.kind)),
            maximumBytes: min(PTDebugManager.shared.environmentSettings.maximumLogBytes,
                              PTDebugDiagnosticPackageWriter.defaultMaximumBytes))
        exportTask?.cancel()
        let writer = PTDebugDiagnosticPackageWriter(maximumBytes: selection.maximumBytes)
        exportTask = Task { @MainActor [weak self] in
            do {
                let artifact = try await writer.makeArtifact(
                    selection: selection,
                    sections: sections,
                    fileName: "DebugDiagnostic-\(UUID().uuidString).json")
                guard let self, !Task.isCancelled, self.viewIfLoaded?.window != nil else { return }
                self.presentDiagnosticConfirmation(artifact: artifact, writer: writer, sectionCount: sections.count)
            } catch {
                guard let self, !Task.isCancelled else { return }
                self.presentMessage(title: self.localized("debug.dashboard.export.encodeFailed.title", fallback: "Export unavailable"),
                                    message: self.localized("debug.dashboard.export.encodeFailed.message", fallback: "The typed diagnostic snapshot could not be encoded."))
            }
        }
    }

    private func presentDiagnosticConfirmation(artifact: PTDebugDiagnosticPackageArtifact,
                                               writer: PTDebugDiagnosticPackageWriter,
                                               sectionCount: Int) {
        let confirmationMessage = String(format: localized("debug.dashboard.export.confirm.message", fallback: "%d typed sections · %d preview bytes\nSensitive values are redacted before writing."), sectionCount, artifact.data.count)
        let alert = UIAlertController(
            title: localized("debug.dashboard.export.confirm.title", fallback: "Confirm diagnostic package"),
            message: confirmationMessage,
            preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: localized("debug.dashboard.export.createShare", fallback: "Create and share"), style: .default) { [weak self] _ in
            self?.writeAndShareDiagnosticPackage(artifact: artifact, writer: writer)
        })
        alert.addAction(UIAlertAction(title: localized("debug.common.cancel", fallback: "Cancel"), style: .cancel))
        present(alert, animated: true)
    }

    private func diagnosticSections(snapshot: PTDebugDashboardSnapshot,
                                   includeTimeline: Bool) -> [PTDebugDiagnosticSection] {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        var result: [PTDebugDiagnosticSection] = []
        let metadata = PTDebugDashboardMetadataPayload(
            schema: "PTools.DebugDashboardMetadata/1",
            generatedAt: snapshot.generatedAt,
            health: snapshot.health,
            lifecycleState: snapshot.lifecycle.state.rawValue,
            lifecycleGeneration: snapshot.lifecycle.generation,
            activeCapabilityCount: snapshot.lifecycle.activeCapabilities.count,
            ownerCount: snapshot.lifecycle.ownerCount,
            modules: snapshot.modules.map {
                PTDebugDashboardModuleExport(id: $0.id,
                                             capability: $0.capability.rawValue,
                                             state: $0.state.rawValue,
                                             generation: $0.generation,
                                             remoteCapable: $0.isRemoteCapable)
            })
        if let data = try? encoder.encode(metadata) {
            result.append(PTDebugDiagnosticSection(
                kind: .metadata,
                content: PTDebugRedactedDiagnosticContent(String(decoding: data, as: UTF8.self))))
        }
        if includeTimeline {
            let allowedEvents: [PTDebugDashboardTimelineEventExport] = snapshot.timeline.compactMap { item in
                guard let kind = Self.exportableEventKind(item.name) else { return nil }
                return PTDebugDashboardTimelineEventExport(kind: kind,
                                                           severity: item.severity.rawValue,
                                                           sequence: item.sequence,
                                                           count: 1)
            }
            let timeline = PTDebugDashboardTimelinePayload(
                schema: "PTools.DebugDashboardTimeline/1",
                generatedAt: snapshot.generatedAt,
                events: allowedEvents,
                hasGap: snapshot.hasTimelineGap,
                droppedEventCount: snapshot.droppedEventCount,
                omittedUnknownEventCount: snapshot.timeline.count - allowedEvents.count)
            if let data = try? encoder.encode(timeline) {
                result.append(PTDebugDiagnosticSection(
                    kind: .performance,
                    content: PTDebugRedactedDiagnosticContent(String(decoding: data, as: UTF8.self))))
            }
        }
        return result
    }

    private func writeAndShareDiagnosticPackage(artifact: PTDebugDiagnosticPackageArtifact,
                                                writer: PTDebugDiagnosticPackageWriter) {
        exportTask?.cancel()
        exportTask = Task { @MainActor [weak self] in
            var lease: PTDebugFileLease?
            do {
                guard let self,
                      !Task.isCancelled,
                      self.viewIfLoaded?.window != nil,
                      PTDebugManager.shared.isAllowed(.share, capability: .console) else { return }
                lease = try await writer.write(artifact)
                let persisted = try await writer.read(lease!)
                guard persisted == artifact.data else {
                    throw PTDebugDiagnosticPackageError.invalidArtifact
                }
                try await writer.release(lease!)
                lease = nil
                guard !Task.isCancelled,
                      self.viewIfLoaded?.window != nil,
                      PTDebugManager.shared.isAllowed(.share, capability: .console) else { return }
                PTDebugShareManager.shareDiagnosticPackage(artifact, presenter: self)
            } catch {
                if let lease { try? await writer.release(lease) }
                guard !Task.isCancelled else { return }
                PTNSLogConsole("Unable to create Debug diagnostic package: \(error.localizedDescription)", levelType: .error)
            }
        }
    }

    private static func exportableEventKind(_ name: String) -> String? {
        switch name {
        case "debug.lifecycle": return "lifecycle"
        case "network.request": return "network"
        case "debug.crash": return "crash"
        case "debug.performance": return "performance"
        case "debug.inspector": return "inspector"
        default: return nil
        }
    }

    private func presentMessage(title: String, message: String) {
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: localized("debug.common.ok", fallback: "OK"), style: .default))
        present(alert, animated: true)
    }

    private func installLiveUpdates() {
        guard eventObserverToken == nil else { return }
        liveUpdateGeneration &+= 1
        let installationGeneration = liveUpdateGeneration
        eventObserverToken = PTDebugEventCenter.shared.addObserver { [weak self] _ in
            guard let self,
                  self.liveUpdateGeneration == installationGeneration,
                  self.eventObserverToken != nil else { return }
            self.catchUpPagesRemaining = max(self.catchUpPagesRemaining, 8)
            self.scheduleRefresh()
        }
    }

    private func scheduleRefresh() {
        guard refreshTask == nil else { return }
        refreshTask = Task { @MainActor [weak self] in
            do {
                try await Task.sleep(for: .milliseconds(100))
            } catch {
                return
            }
            guard !Task.isCancelled, let self else { return }
            self.refreshTask = nil
            self.refresh()
        }
    }

    private func removeLiveUpdates() {
        liveUpdateGeneration &+= 1
        if let eventObserverToken {
            PTDebugEventCenter.shared.removeObserver(eventObserverToken)
            self.eventObserverToken = nil
        }
        refreshTask?.cancel()
        refreshTask = nil
        catchUpPagesRemaining = 0
    }

    private func localized(_ key: String, fallback: String) -> String {
        let value = key.localized()
        return value == key ? fallback : value
    }
}
