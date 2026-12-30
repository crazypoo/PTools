// English: Render opt-in platform diagnostics without exposing mutable service state.
// Español: Muestra diagnósticos de plataforma opcionales sin exponer estado mutable de los servicios.
// 中文：提供可选的平台诊断界面，但不暴露服务的可变状态。

import UIKit
#if SWIFT_PACKAGE
import ptools
#endif
#if SWIFT_PACKAGE
import PToolsBackgroundTasks
import PToolsConnectivity
import PToolsNotifications
import PToolsDebugCore
#endif

@MainActor
public final class PTPlatformDiagnosticsViewController: UIViewController, UITableViewDataSource {
    private let tableView = UITableView(frame: .zero, style: .insetGrouped)
    private var snapshot = PTDebugPlatformDiagnosticsSnapshot(items: [])
    private var refreshTask: Task<Void, Never>?

    public override func viewDidLoad() {
        super.viewDidLoad()
        title = "Platform Diagnostics"
        view.backgroundColor = .systemBackground
        tableView.dataSource = self
        tableView.alwaysBounceVertical = true
        tableView.frame = view.bounds
        tableView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(tableView)
        refresh()
    }

    public override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        refresh()
    }

    deinit {
        refreshTask?.cancel()
    }

    public func tableView(_ tableView: UITableView,
                          numberOfRowsInSection section: Int) -> Int {
        snapshot.items.count
    }

    public func tableView(_ tableView: UITableView,
                          cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "PTPlatformDiagnosticCell")
            ?? UITableViewCell(style: .subtitle, reuseIdentifier: "PTPlatformDiagnosticCell")
        let item = snapshot.items[indexPath.row]
        cell.textLabel?.text = item.titleKey.localized()
        cell.textLabel?.numberOfLines = 0
        cell.detailTextLabel?.text = item.value
        cell.detailTextLabel?.numberOfLines = 0
        return cell
    }

    private func refresh() {
        refreshTask?.cancel()
        refreshTask = Task { [weak self] in
            let connectivity = await PTConnectivityMonitor.shared.current()
            let connectivityDiagnostics = await PTConnectivityMonitor.shared.diagnostics()
            let background = PTBackgroundTasks.shared.diagnosticsSnapshot()
            let notificationStatus = await PTNotificationCenter.shared.authorizationStatus()
            let items = [
                PTDebugPlatformDiagnosticItem(id: "connectivity.status", titleKey: "platform.connectivity.status", value: connectivity.status.rawValue),
                PTDebugPlatformDiagnosticItem(id: "connectivity.interfaces", titleKey: "platform.connectivity.interfaces", value: connectivity.interfaces.map(\.rawValue).sorted().joined(separator: ", ")),
                PTDebugPlatformDiagnosticItem(id: "connectivity.constraints", titleKey: "platform.connectivity.constraints", value: "expensive=\(connectivity.isExpensive), constrained=\(connectivity.isConstrained)"),
                PTDebugPlatformDiagnosticItem(id: "connectivity.transitions", titleKey: "platform.connectivity.transitions", value: String(connectivityDiagnostics.transitionCount)),
                PTDebugPlatformDiagnosticItem(id: "background.registrations", titleKey: "platform.background.registrations", value: String(background.count)),
                PTDebugPlatformDiagnosticItem(id: "notifications.authorization", titleKey: "platform.notifications.authorization", value: String(notificationStatus.rawValue)),
                PTDebugPlatformDiagnosticItem(id: "storage.backends", titleKey: "platform.storage.backends", value: "typed actor backends available"),
                PTDebugPlatformDiagnosticItem(id: "routing.handlers", titleKey: "platform.routing.handlers", value: "registered route handlers")
            ]
            guard !Task.isCancelled else { return }
            self?.snapshot = PTDebugPlatformDiagnosticsSnapshot(items: items)
            self?.tableView.reloadData()
        }
    }
}
