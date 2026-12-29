//  PooTools_Example
//
//  Created by 邓杰豪 on 10/13/24.
//  Copyright © 2024 crazypoo. All rights reserved.
//

import UIKit

typealias Command = Inspector.Command

public extension Inspector {
    struct Command: Hashable {
        public typealias Closure = @MainActor @Sendable () -> Void

        public var title: String

        public var icon: UIImage?

        public var keyInput: String?

        public var modifierFlags: UIKeyModifierFlags

        public let isSelected: Bool

        @HashableValue var closure: Closure?

        var isEnabled: Bool {
            closure != nil
        }

        @MainActor
        public init(
            title: String,
            icon: UIImage?,
            keyInput: String? = .none,
            modifierFlags: UIKeyModifierFlags = [],
            isSelected: Bool = false,
            closure: Closure?
        ) {
            self.title = title
            self.icon = icon?.resized(.actionIconSize)
            self.keyInput = keyInput
            self.modifierFlags = modifierFlags
            self.isSelected = isSelected
            self.closure = closure
        }

        public static func == (lhs: Self, rhs: Self) -> Bool {
            lhs.title == rhs.title &&
                lhs.keyInput == rhs.keyInput &&
                lhs.modifierFlags == rhs.modifierFlags &&
                lhs.isSelected == rhs.isSelected
        }

        public func hash(into hasher: inout Hasher) {
            hasher.combine(title)
            hasher.combine(keyInput)
            hasher.combine(modifierFlags.rawValue)
            hasher.combine(isSelected)
        }
    }
}

extension Inspector.Command: Comparable {
    private var comparableTitle: String { "\(isSelected ? "0" : "1")-\(title)" }

    public static func < (lhs: Inspector.Command, rhs: Inspector.Command) -> Bool {
        lhs.comparableTitle < rhs.comparableTitle
    }
}

// MARK: - Internal Convenience

extension Command {
    @MainActor
    private static var keyCommandSettings: InspectorConfiguration.KeyCommandSettings {
        Inspector.sharedInstance.configuration.keyCommands
    }

    @MainActor
    static func emptyLayer(_ title: String) -> Command {
        Command(title: title, icon: .emptyLayerAction, closure: .none)
    }

    @MainActor
    static func layer(_ title: String, isSelected: Bool, at index: Int, closure: @escaping Closure) -> Command {
        .init(
            title: title,
            icon: .layerAction,
            keyInput: String(index),
            modifierFlags: keyCommandSettings.layerToggleModifierFlags,
            isSelected: isSelected,
            closure: closure
        )
    }

    @MainActor
    static func showAllLayers(closure: @escaping Closure) -> Command {
        Command(
            title: Texts.select("All"),
            icon: .layerActionShowAll,
            keyInput: keyCommandSettings.allLayersToggleInput,
            modifierFlags: keyCommandSettings.layerToggleModifierFlags,
            closure: closure
        )
    }

    @MainActor
    static func hideVisibleLayers(closure: @escaping Closure) -> Command {
        Command(
            title: Texts.hide("All"),
            icon: .layerActionHideAll,
            keyInput: keyCommandSettings.allLayersToggleInput,
            modifierFlags: keyCommandSettings.layerToggleModifierFlags,
            closure: closure
        )
    }

    @MainActor
    static func presentInspector(animated: Bool = true) -> Command {
        Command(title: Texts.presentInspector.lowercased(),
                icon: nil,
                keyInput: keyCommandSettings.presentationOptions.input,
                modifierFlags: keyCommandSettings.presentationOptions.modifierFlags) {
            Task {
                Inspector.present(animated: animated)
            }
        }
    }

    @MainActor
    static func inspectElement(_ element: ViewHierarchyElementReference,
                               displayName: String? = .none,
                               icon: UIImage? = .none,
                               keyInput: String? = .none,
                               modifierFlags: UIKeyModifierFlags = [],
                               with closure: @escaping Closure) -> Command
    {
        Command(
            title: displayName ?? element.displayName,
            icon: icon ?? element.cachedIconImage,
            keyInput: keyInput,
            modifierFlags: modifierFlags,
            closure: closure
        )
    }
}
