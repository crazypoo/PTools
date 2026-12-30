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
        healthLabel.text = "Debug health: \(snapshot.health)"
        summaryLabel.text = "\(snapshot.modules.count) modules · \(snapshot.timeline.count) events" +
            (snapshot.hasTimelineGap ? " · timeline gap" : "")
        stack.arrangedSubviews.forEach {
            stack.removeArrangedSubview($0)
            $0.removeFromSuperview()
        }
        for module in snapshot.modules {
            let label = UILabel()
            label.text = "\(module.titleKey.localized()): \(module.state.rawValue)"
            label.font = .preferredFont(forTextStyle: .subheadline)
            label.numberOfLines = 1
            label.accessibilityLabel = module.titleKey
            label.accessibilityValue = module.state.rawValue
            stack.addArrangedSubview(label)
        }
        for event in snapshot.timeline.suffix(8).reversed() {
            let label = UILabel()
            label.text = "(event.name) · (event.severity.rawValue)"
            label.font = .preferredFont(forTextStyle: .caption1)
            label.textColor = .secondaryLabel
            label.numberOfLines = 2
            stack.addArrangedSubview(label)
        }
    }

    private func configure() {
        backgroundColor = .systemBackground
        healthLabel.font = .preferredFont(forTextStyle: .headline)
        summaryLabel.font = .preferredFont(forTextStyle: .subheadline)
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

    public override func loadView() {
        view = dashboardView
    }

    public override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        refresh()
    }

    public func refresh() {
        let lifecycle = PTDebugManager.shared.lifecycleSnapshot
        let events = PTDebugEventCenter.shared.read(after: 0, limit: 512)
        dashboardView.render(snapshot: PTDebugDashboardSnapshot.make(
            lifecycle: lifecycle, events: events))
    }
}
