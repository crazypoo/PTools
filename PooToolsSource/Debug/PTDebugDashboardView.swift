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
    private let stack = UIStackView()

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
        stack.arrangedSubviews.forEach {
            stack.removeArrangedSubview($0)
            $0.removeFromSuperview()
        }
        for module in snapshot.modules {
            let label = UILabel()
            let fallbackTitle = module.capability.rawValue
                .replacingOccurrences(of: "-", with: " ")
                .replacingOccurrences(of: "mockLocation", with: "mock location")
                .capitalized
            let title = localized(module.titleKey, fallback: fallbackTitle)
            let state = localized("debug.dashboard.state.\(module.state.rawValue)",
                                  fallback: module.state.rawValue.capitalized)
            label.text = "\(title): \(state)"
            label.font = .preferredFont(forTextStyle: .subheadline)
            label.adjustsFontForContentSizeCategory = true
            label.numberOfLines = 1
            label.accessibilityLabel = title
            label.accessibilityValue = state
            stack.addArrangedSubview(label)
        }
        for event in snapshot.timeline.suffix(8).reversed() {
            let label = UILabel()
            label.text = "\(event.name) · \(event.severity.rawValue.capitalized)"
            label.font = .preferredFont(forTextStyle: .caption1)
            label.adjustsFontForContentSizeCategory = true
            label.textColor = .secondaryLabel
            label.numberOfLines = 2
            stack.addArrangedSubview(label)
        }
    }

    private func localized(_ key: String, fallback: String) -> String {
        let value = key.localized()
        return value == key ? fallback : value
    }

    private func configure() {
        backgroundColor = .systemBackground
        healthLabel.font = .preferredFont(forTextStyle: .headline)
        healthLabel.adjustsFontForContentSizeCategory = true
        summaryLabel.font = .preferredFont(forTextStyle: .subheadline)
        summaryLabel.adjustsFontForContentSizeCategory = true
        summaryLabel.textColor = .secondaryLabel
        stack.axis = .vertical
        stack.spacing = 8
        addSubview(healthLabel)
        addSubview(summaryLabel)
        addSubview(stack)
        healthLabel.translatesAutoresizingMaskIntoConstraints = false
        summaryLabel.translatesAutoresizingMaskIntoConstraints = false
        stack.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            healthLabel.topAnchor.constraint(equalTo: topAnchor, constant: 16),
            healthLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 16),
            healthLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -16),
            summaryLabel.topAnchor.constraint(equalTo: healthLabel.bottomAnchor, constant: 4),
            summaryLabel.leadingAnchor.constraint(equalTo: healthLabel.leadingAnchor),
            summaryLabel.trailingAnchor.constraint(equalTo: healthLabel.trailingAnchor),
            stack.topAnchor.constraint(equalTo: summaryLabel.bottomAnchor, constant: 12),
            stack.leadingAnchor.constraint(equalTo: healthLabel.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: healthLabel.trailingAnchor),
            stack.bottomAnchor.constraint(lessThanOrEqualTo: bottomAnchor, constant: -16)
        ])
        accessibilityIdentifier = "ptools.debug.dashboard"
    }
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

    public override func loadView() {
        view = dashboardView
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
        dashboardView.render(snapshot: PTDebugDashboardSnapshot.make(
            lifecycle: lifecycle,
            events: PTDebugEventReadResult(events: timeline,
                                           firstAvailableSequence: firstAvailableSequence,
                                           nextSequence: eventCursor == UInt64.max ? UInt64.max : eventCursor + 1,
                                           droppedCount: droppedEventCount)))
    }

    private func installLiveUpdates() {
        guard eventObserverToken == nil else { return }
        eventObserverToken = PTDebugEventCenter.shared.addObserver { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.refresh()
            }
        }
        refreshTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                self.refresh()
                do {
                    try await Task.sleep(for: .milliseconds(500))
                } catch {
                    return
                }
            }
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
}
