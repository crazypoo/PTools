//  PooTools_Example
//
//  Created by 邓杰豪 on 10/13/24.
//  Copyright © 2024 crazypoo. All rights reserved.
//

import UIKit

@MainActor
final class ContextMenuPresenter: NSObject, UIContextMenuInteractionDelegate {
    private let configurationProvider: (UIContextMenuInteraction) -> UIContextMenuConfiguration?

    private final class Entry {
        weak var view: UIView?
        let interaction: UIContextMenuInteraction

        init(view: UIView, interaction: UIContextMenuInteraction) {
            self.view = view
            self.interaction = interaction
        }
    }

    private var store: [ObjectIdentifier: Entry] = [:]

    init(configurationProvider: @escaping (UIContextMenuInteraction) -> UIContextMenuConfiguration?) {
        self.configurationProvider = configurationProvider
    }

    func addInteraction(to view: UIView) {
        let key = view.objectIdentifier

        guard
            view.canHostContextMenuInteraction,
            view.allSuperviews.filter({ $0 is InternalViewProtocol }).isEmpty,
            store[key] == nil
        else {
            return
        }

        let interaction = UIContextMenuInteraction(delegate: self)
        view.addInteraction(interaction)
        store[key] = Entry(view: view, interaction: interaction)
    }

    func removeInteraction(from view: UIView) {
        let key = view.objectIdentifier
        guard let entry = store.removeValue(forKey: key) else { return }
        entry.view?.removeInteraction(entry.interaction)
    }

    func removeAllInteractions() {
        let entries = Array(store.values)
        store.removeAll()
        entries.forEach { entry in
            entry.view?.removeInteraction(entry.interaction)
        }
    }

    func contextMenuInteraction(_ interaction: UIContextMenuInteraction,
                                configurationForMenuAtLocation location: CGPoint) -> UIContextMenuConfiguration?
    {
        configurationProvider(interaction)
    }
}
