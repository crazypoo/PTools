//  PooTools_Example
//
//  Created by 邓杰豪 on 10/13/24.
//  Copyright © 2024 crazypoo. All rights reserved.
//

import Foundation
#if SWIFT_PACKAGE
import PToolsLocalization
#endif

enum Texts {
    static func localized(_ key: String, fallback: String) -> String {
#if SWIFT_PACKAGE
        return PTLocalizationService.shared.localized(
            key,
            tableName: "Inspector",
            bundle: .module,
            fallback: fallback
        )
#else
        return NSLocalizedString(key, tableName: "Inspector", bundle: .main, value: fallback, comment: "Inspector text")
#endif
    }

    static func formatted(_ key: String, fallback: String, _ arguments: CVarArg...) -> String {
#if SWIFT_PACKAGE
        let locale = PTLocalizationService.shared.snapshot.locale
#else
        let locale = Locale.current
#endif
        return String(format: localized(key, fallback: fallback),
               locale: locale,
               arguments: arguments)
    }

    static var expandCollapseHint: String { localized("inspector.section.expandCollapseHint", fallback: "Expand or collapse this section") }
    static var collapsed: String { localized("inspector.section.collapsed", fallback: "Collapsed") }
    static var expanded: String { localized("inspector.section.expanded", fallback: "Expanded") }
    static var sensitivePreviewUnavailable: String { localized("inspector.preview.sensitiveUnavailable", fallback: "Sensitive preview unavailable") }
    static var `default`: String { localized("inspector.default", fallback: "Default") }
    static var actions: String { localized("inspector.actions", fallback: "Actions") }
    static var allHighlights: String { localized("inspector.allHighlights", fallback: "All Highlights") }
    static var cancel: String { localized("inspector.cancel", fallback: "Cancel") }
    static var children: String { localized("inspector.children", fallback: "Children") }
    static var clearImage: String { localized("inspector.clearImage", fallback: "Clear image") }
    static var collapse: String { localized("inspector.collapse", fallback: "Collapse") }
    static var copy: String { localized("inspector.copy", fallback: "Copy") }
    static var dismissView: String { localized("inspector.dismissView", fallback: "Dismiss View") }
    static var expand: String { localized("inspector.expand", fallback: "Expand") }
    static var importImage: String { localized("inspector.importImage", fallback: "Import image...") }
    static var lostConnectionToView: String { localized("inspector.lostConnectionToView", fallback: "Lost connection to view") }
    static var noElementInspector: String { localized("inspector.noElementInspector", fallback: "No Element Inspector") }
    static var open: String { localized("inspector.open", fallback: "Open") }
    static var presentInspector: String { localized("inspector.presentInspector", fallback: "Open Inspector...") }
    static var preview: String { localized("inspector.preview", fallback: "Preview") }
    static var searchViews: String { localized("inspector.searchViews", fallback: "Search Hierarchy") }

    static func inspect(_ name: Any) -> String {
        formatted("inspector.inspect", fallback: "Inspect %@...", String(describing: name))
    }

    static func inspectableViews(_ viewCount: Int, in className: String) -> String {
        switch viewCount {
        case 1:
            return formatted("inspector.inspectableView.single", fallback: "%d inspectable view in %@", viewCount, className)

        default:
            return formatted("inspector.inspectableView.plural", fallback: "%d inspectable views in %@", viewCount, className)
        }
    }

    static func allResults(count: Int, in elementName: String) -> String {
        switch count {
        case 1:
            return formatted("inspector.searchResult.single", fallback: "%d Search result in %@", count, elementName)

        default:
            return formatted("inspector.searchResult.plural", fallback: "%d Search results in %@", count, elementName)
        }
    }

    static func emptyLayer(with description: String) -> String {
        description
    }

    static func highlight(_ something: String) -> String {
        formatted("inspector.highlight", fallback: "Highlight %@", something)
    }

    static func enable(_ something: String) -> String {
        formatted("inspector.enable", fallback: "Enable %@", something)
    }

    static func select(_ something: String) -> String {
        formatted("inspector.select", fallback: "Select %@", something)
    }

    static func disable(_ something: String) -> String {
        formatted("inspector.disable", fallback: "Disable %@", something)
    }

    static func hide(_ something: String) -> String {
        formatted("inspector.hide", fallback: "Hide %@", something)
    }

    static func show(_ something: String) -> String {
        formatted("inspector.show", fallback: "Show %@", something)
    }

    static func highlighting(_ something: String) -> String {
        formatted("inspector.highlighting", fallback: "Highlighting %@", something)
    }

    static func open(_ something: String) -> String {
        formatted("inspector.openItem", fallback: "Open %@", something)
    }

    static func copy(_ something: String) -> String {
        formatted("inspector.copyItem", fallback: "Copy %@", something)
    }
}
