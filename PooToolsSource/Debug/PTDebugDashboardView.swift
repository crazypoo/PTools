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

private struct PTDebugDashboardMetadataPayload: Codable, Sendable {
    let schema: String
    let generatedAt: Date
    let health: String
    let lifecycle: PTDebugLifecycleSnapshot
    let modules: [PTDebugModuleStatus]
}

private struct PTDebugDashboardTimelinePayload: Codable, Sendable {
    let schema: String
    let generatedAt: Date
    let events: [PTDebugTimelineItem]
    let hasGap: Bool
    let droppedEventCount: UInt64
}

@MainActor
public final class PTDebugDashboardViewController: UIViewController {
    private let dashboardView = PTDebugDashboardView()
    private var eventObserverToken: UUID?
    private var refreshTask: Task<Void, Never>?
    private var eventCursor: UInt64 = 0
    private var timeline: [PTDebugEvent] = []
    private var hasTimelineGap = false
    private var droppedEventCount: UInt64 = 0
    private var latestSnapshot: PTDebugDashboardSnapshot?
    private var lastEnvironmentChange: PTDebugEnvironmentChange?

    public override func loadView() {
        view = dashboardView
    }

    public override func viewDidLoad() {
        super.viewDidLoad()
        navigationItem.title = localized("debug.dashboard.title", fallback: "Debug Dashboard")
        navigationItem.leftBarButtonItem = UIBarButtonItem(
            title: localized("debug.dashboard.settings", fallback: "Settings"),
            style: .plain,
            target: self,
            action: #selector(showEnvironmentSettings))
        navigationItem.rightBarButtonItem = UIBarButtonItem(
            title: localized("debug.dashboard.export", fallback: "Export"),
            style: .plain,
            target: self,
            action: #selector(showExportOptions))
    }

    public override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        installLiveUpdates()
        refresh()
    }

    public override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        removeLiveUpdates()
    }

    public func refresh() {
        let lifecycle = PTDebugManager.shared.lifecycleSnapshot
        let readResult = PTDebugEventCenter.shared.read(after: eventCursor,
                                                        limit: eventCursor == 0 ? 2_048 : 512)
        if eventCursor > 0, readResult.nextSequence <= eventCursor {
            // PTDebugEventCenter can be reset by a test host or a new Debug
            // session. Restart the cursor instead of permanently waiting for
            // sequence numbers that no longer exist.
            eventCursor = 0
            timeline.removeAll(keepingCapacity: true)
            hasTimelineGap = false
            droppedEventCount = 0
            refresh()
            return
        }
        if eventCursor == 0 {
            timeline = readResult.events
            // The first bounded read can already start after sequence 1 when
            // the event ring has evicted older entries. Keep that evidence so
            // the Dashboard does not present a partial history as complete.
            hasTimelineGap = readResult.firstAvailableSequence > 1
        } else if !readResult.events.isEmpty {
            let expected = eventCursor == UInt64.max ? UInt64.max : eventCursor + 1
            if readResult.firstAvailableSequence > expected,
               readResult.events[0].sequence > expected {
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
        let firstTimelineSequence = timeline.first?.sequence ?? eventCursor
        let firstAvailableSequence = hasTimelineGap && firstTimelineSequence > 0
            ? firstTimelineSequence - 1
            : firstTimelineSequence
        let snapshot = PTDebugDashboardSnapshot.make(
            lifecycle: lifecycle,
            events: PTDebugEventReadResult(events: timeline,
                                           firstAvailableSequence: firstAvailableSequence,
                                           nextSequence: eventCursor == UInt64.max ? UInt64.max : eventCursor + 1,
                                           droppedCount: droppedEventCount))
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
        let message = "Log \(settings.maximumLogBytes) bytes · Timeline \(settings.maximumTimelineEvents) events · Network \(settings.maximumNetworkRecords) records"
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
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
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
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        alert.popoverPresentationController?.barButtonItem = navigationItem.rightBarButtonItem
        present(alert, animated: true)
    }

    private func previewDiagnosticPackage(includeTimeline: Bool) {
        guard let snapshot = latestSnapshot else {
            presentMessage(title: localized("debug.dashboard.export.nothing.title", fallback: "Nothing to export"), message: localized("debug.dashboard.export.nothing.message", fallback: "The Dashboard has not produced a snapshot yet."))
            return
        }
        let sections = diagnosticSections(snapshot: snapshot, includeTimeline: includeTimeline)
        guard !sections.isEmpty,
              let preview = try? JSONEncoder().encode(PTDebugDiagnosticPackageDocument(sections: sections)) else {
            presentMessage(title: localized("debug.dashboard.export.encodeFailed.title", fallback: "Export unavailable"), message: localized("debug.dashboard.export.encodeFailed.message", fallback: "The typed diagnostic snapshot could not be encoded."))
            return
        }
        let selection = PTDebugDiagnosticPackageSelection(
            includedSections: Set(sections.map(\.kind)),
            maximumBytes: PTDebugManager.shared.environmentSettings.maximumLogBytes * 4)
        let confirmationMessage = String(format: localized("debug.dashboard.export.confirm.message", fallback: "%d typed sections · %d preview bytes\nSensitive values are redacted before writing."), sections.count, preview.count)
        let alert = UIAlertController(
            title: localized("debug.dashboard.export.confirm.title", fallback: "Confirm diagnostic package"),
            message: confirmationMessage,
            preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: localized("debug.dashboard.export.createShare", fallback: "Create and share"), style: .default) { [weak self] _ in
            self?.writeAndShareDiagnosticPackage(selection: selection, sections: sections)
        })
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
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
            lifecycle: snapshot.lifecycle,
            modules: snapshot.modules)
        if let data = try? encoder.encode(metadata) {
            result.append(PTDebugDiagnosticSection(
                kind: .metadata,
                content: PTDebugRedactedDiagnosticContent(String(decoding: data, as: UTF8.self))))
        }
        if includeTimeline {
            let timeline = PTDebugDashboardTimelinePayload(
                schema: "PTools.DebugDashboardTimeline/1",
                generatedAt: snapshot.generatedAt,
                events: snapshot.timeline,
                hasGap: snapshot.hasTimelineGap,
                droppedEventCount: snapshot.droppedEventCount)
            if let data = try? encoder.encode(timeline) {
                result.append(PTDebugDiagnosticSection(
                    kind: .performance,
                    content: PTDebugRedactedDiagnosticContent(String(decoding: data, as: UTF8.self))))
            }
        }
        return result
    }

    private func writeAndShareDiagnosticPackage(
        selection: PTDebugDiagnosticPackageSelection,
        sections: [PTDebugDiagnosticSection]
    ) {
        let writer = PTDebugDiagnosticPackageWriter(
            maximumBytes: selection.maximumBytes)
        Task { [sections] in
            do {
                let lease = try await writer.write(selection: selection, sections: sections)
                let data = try await writer.read(lease)
                try await writer.release(lease)
                await MainActor.run {
                    guard let package = PTDebugShareManager.authorizedDiagnosticPackage(
                        data: data,
                        fileName: "DebugDiagnostic-\(UUID().uuidString).json",
                        capability: .console) else { return }
                    PTDebugShareManager.shareDiagnosticPackage(package)
                }
            } catch {
                await MainActor.run {
                    PTNSLogConsole("Unable to create Debug diagnostic package: \(error.localizedDescription)", levelType: .error)
                }
            }
        }
    }

    private func presentMessage(title: String, message: String) {
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default))
        present(alert, animated: true)
    }

    private func installLiveUpdates() {
        guard eventObserverToken == nil else { return }
        eventObserverToken = PTDebugEventCenter.shared.addObserver { [weak self] _ in
            // The event center owns a synchronous callback type. Hop once to
            // MainActor, then let scheduleRefresh coalesce the actual render.
            Task { @MainActor [weak self] in
                self?.scheduleRefresh()
            }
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
        if let eventObserverToken {
            PTDebugEventCenter.shared.removeObserver(eventObserverToken)
            self.eventObserverToken = nil
        }
        refreshTask?.cancel()
        refreshTask = nil
    }

    private func localized(_ key: String, fallback: String) -> String {
        let value = key.localized()
        return value == key ? fallback : value
    }
}
