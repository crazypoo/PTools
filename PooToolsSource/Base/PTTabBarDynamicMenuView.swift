import UIKit

// G2 staging: menu rows are lightweight, independently owned representations.
// Never move a live tab's imageContent/Lottie view into a reused table cell.
@MainActor
struct PTTabBarDynamicMenuRow {
    let id: String
    let title: String
    let image: UIImage?
    let selected: Bool
    let badge: PTBadgeContent?

    static func rows(configs: [PTTabBarItemConfig], state: PTTabBarDynamicState,
                     badges: PTTabBarDynamicBadgeStore) -> [Self] {
        var byID: [String: PTTabBarItemConfig] = [:]
        for config in configs { byID[config.dynamicIdentity] = config }
        return state.projection.overflowIDs.compactMap { id in
            guard let config = byID[id] else { return nil }
            let selected = state.selectedID == id
            let image = selected ? (config.content.systemSelectedImage ?? config.content.systemImage) : config.content.systemImage
            return Self(id: id, title: config.title, image: image, selected: selected, badge: badges.values[id])
        }
    }
}

@MainActor
final class PTTabBarDynamicMenuView: UIView, UITableViewDataSource, UITableViewDelegate {
    let tableView = UITableView(frame: .zero, style: .plain)
    private(set) var rows: [PTTabBarDynamicMenuRow] = []
    var onSelect: ((String) -> Void)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        tableView.backgroundColor = .clear
        tableView.separatorStyle = .none
        tableView.rowHeight = UITableView.automaticDimension
        tableView.estimatedRowHeight = 52
        tableView.dataSource = self
        tableView.delegate = self
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "overflow")
        tableView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(tableView)
        NSLayoutConstraint.activate([
            tableView.leadingAnchor.constraint(equalTo: leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: trailingAnchor),
            tableView.topAnchor.constraint(equalTo: topAnchor),
            tableView.bottomAnchor.constraint(equalTo: bottomAnchor)
        ])
        accessibilityViewIsModal = false
    }

    required init?(coder: NSCoder) { nil }

    func apply(rows: [PTTabBarDynamicMenuRow], revealSelection: Bool = false) {
        self.rows = rows
        tableView.reloadData()
        if revealSelection, let index = rows.firstIndex(where: { $0.selected }) {
            tableView.layoutIfNeeded()
            tableView.scrollToRow(at: IndexPath(row: index, section: 0), at: .none, animated: false)
        }
    }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { rows.count }

    func tableView(_ tableView: UITableView, heightForRowAt indexPath: IndexPath) -> CGFloat {
        UITableView.automaticDimension
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "overflow", for: indexPath)
        let row = rows[indexPath.row]
        var content = UIListContentConfiguration.cell()
        content.text = row.title.isEmpty ? NSLocalizedString("Tab", comment: "Overflow tab fallback") : row.title
        content.textProperties.numberOfLines = 0
        content.secondaryTextProperties.numberOfLines = 0
        content.image = row.image ?? UIImage(systemName: "circle")
        content.imageProperties.maximumSize = CGSize(width: 28, height: 28)
        if let badge = row.badge {
            content.secondaryText = PTBadgeLayoutMetrics.displayText(for: badge, configuration: .init())
                ?? NSLocalizedString("Unread", comment: "Unread tab badge")
            content.secondaryTextProperties.color = .systemRed
        }
        cell.contentConfiguration = content
        cell.backgroundColor = .clear
        cell.accessoryType = row.selected ? .checkmark : .none
        cell.accessibilityTraits = row.selected ? [.button, .selected] : [.button]
        cell.accessibilityValue = content.secondaryText
        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: false)
        guard rows.indices.contains(indexPath.row) else { return }
        onSelect?(rows[indexPath.row].id)
    }
}
