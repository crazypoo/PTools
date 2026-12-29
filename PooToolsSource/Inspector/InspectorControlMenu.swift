//
//  InspectorControlMenu.swift
//  PToolsDebugInspectorUI
//
//  English: Inspector-local native menu support. It keeps the Inspector UI
//  independent from the legacy umbrella control-menu implementation.
//  Español: Soporte de menús nativos local al Inspector, independiente del
//  umbrella heredado.
//  中文：Inspector 自有的原生菜单支持，避免依赖旧 umbrella 控件菜单实现。
//

import UIKit

@MainActor
protocol InspectorNativeControlMenuHost: AnyObject {}

@MainActor
enum InspectorControlMenuTrigger {
    case longPress
    case primaryAction
}

@MainActor
struct InspectorControlMenuSelectionItem<ID: Hashable> {
    let id: ID
    let title: String
    let selectedImage: UIImage?

    init(id: ID, title: String, selectedImage: UIImage? = nil) {
        self.id = id
        self.title = title
        self.selectedImage = selectedImage
    }
}

@MainActor
private enum InspectorControlMenuAssociation {
    static var coordinator: UInt8 = 0
}

@MainActor
final class InspectorControlMenuCoordinator: NSObject, UIContextMenuInteractionDelegate {
    typealias Provider = @MainActor () -> UIMenu?

    weak var control: UIControl?

    private let trigger: InspectorControlMenuTrigger
    private var provider: Provider?
    private var interaction: UIContextMenuInteraction?
    private var originalButtonMenu: UIMenu?
    private var originalButtonShowsPrimaryAction = false
    private var originalContextMenuEnabled = false
    private var originalShowsPrimaryAction = false

    init(control: UIControl,
         trigger: InspectorControlMenuTrigger,
         provider: @escaping Provider) {
        self.control = control
        self.trigger = trigger
        self.provider = provider
        super.init()

        if let button = control as? UIButton {
            originalButtonMenu = button.menu
            originalButtonShowsPrimaryAction = button.showsMenuAsPrimaryAction
        } else if control is InspectorNativeControlMenuHost {
            originalContextMenuEnabled = control.isContextMenuInteractionEnabled
            originalShowsPrimaryAction = control.showsMenuAsPrimaryAction
        }
    }

    func install() {
        guard let control, control.isUserInteractionEnabled else { return }

        if let button = control as? UIButton {
            button.menu = provider?()
            button.showsMenuAsPrimaryAction = trigger == .primaryAction
            return
        }

        if control is InspectorNativeControlMenuHost {
            control.isContextMenuInteractionEnabled = true
            control.showsMenuAsPrimaryAction = trigger == .primaryAction
            return
        }

        guard trigger == .longPress,
              !control.interactions.contains(where: { $0 is UIContextMenuInteraction })
        else { return }

        let interaction = UIContextMenuInteraction(delegate: self)
        control.addInteraction(interaction)
        self.interaction = interaction
    }

    func remove() {
        guard let control else {
            provider = nil
            return
        }

        if let button = control as? UIButton {
            if button.menu != nil {
                button.menu = originalButtonMenu
            }
            button.showsMenuAsPrimaryAction = originalButtonShowsPrimaryAction
        } else if control is InspectorNativeControlMenuHost {
            control.isContextMenuInteractionEnabled = originalContextMenuEnabled
            control.showsMenuAsPrimaryAction = originalShowsPrimaryAction
        }

        if let interaction {
            control.removeInteraction(interaction)
        }
        interaction = nil
        provider = nil
    }

    static func configuration(for control: UIControl,
                              location: CGPoint) -> UIContextMenuConfiguration? {
        guard let coordinator = objc_getAssociatedObject(
            control,
            &InspectorControlMenuAssociation.coordinator
        ) as? InspectorControlMenuCoordinator else {
            return nil
        }
        return coordinator.configuration(for: location)
    }

    func contextMenuInteraction(_ interaction: UIContextMenuInteraction,
                                configurationForMenuAtLocation location: CGPoint) -> UIContextMenuConfiguration? {
        configuration(for: location)
    }

    private func configuration(for location: CGPoint) -> UIContextMenuConfiguration? {
        guard let control,
              control.isEnabled,
              control.isUserInteractionEnabled else {
            return nil
        }
        return UIContextMenuConfiguration(identifier: nil,
                                          previewProvider: nil) { [weak self] _ in
            self?.provider?()
        }
    }
}

@MainActor
extension UIControl {
    func inspectorSetSelectionMenuProvider<ID: Hashable>(
        trigger: InspectorControlMenuTrigger = .primaryAction,
        items: @escaping @MainActor () -> [InspectorControlMenuSelectionItem<ID>],
        selectedID: @escaping @MainActor () -> ID?,
        selectionChanged: @escaping @MainActor (ID) -> Void
    ) {
        inspectorRemoveMenu()

        let coordinator = InspectorControlMenuCoordinator(
            control: self,
            trigger: trigger
        ) {
            let actions = items().map { item in
                UIAction(
                    title: item.title,
                    image: item.id == selectedID()
                        ? (item.selectedImage ?? UIImage(systemName: "checkmark"))
                        : nil
                ) { _ in
                    selectionChanged(item.id)
                }
            }
            return actions.isEmpty ? nil : UIMenu(title: "", children: actions)
        }

        objc_setAssociatedObject(
            self,
            &InspectorControlMenuAssociation.coordinator,
            coordinator,
            .OBJC_ASSOCIATION_RETAIN_NONATOMIC
        )
        coordinator.install()
    }

    func inspectorRemoveMenu() {
        guard let coordinator = objc_getAssociatedObject(
            self,
            &InspectorControlMenuAssociation.coordinator
        ) as? InspectorControlMenuCoordinator else {
            return
        }
        coordinator.remove()
        objc_setAssociatedObject(
            self,
            &InspectorControlMenuAssociation.coordinator,
            nil,
            .OBJC_ASSOCIATION_RETAIN_NONATOMIC
        )
    }
}
