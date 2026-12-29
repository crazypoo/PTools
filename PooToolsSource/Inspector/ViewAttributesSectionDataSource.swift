//  PooTools_Example
//
//  Created by 邓杰豪 on 10/13/24.
//  Copyright © 2024 crazypoo. All rights reserved.
//

import UIKit
#if SWIFT_PACKAGE
import PToolsDebugInspectorRuntime
#endif

extension DefaultElementAttributesLibrary {
    @MainActor
    final class ViewAttributesSectionDataSource: InspectorElementSectionDataSource {
        var state: InspectorElementSectionState = .collapsed

        let title = "View"

        private weak var view: UIView?

        init?(with object: NSObject) {
            guard let view = object as? UIView else { return nil }

            self.view = view
        }

        private enum Property: String, Swift.CaseIterable {
            case contentMode = "Content Mode"
            case semanticContentAttribute = "Semantic Content"
            case tag = "Tag"
            case accessibilityGroup = "Accessibility"
            case accessibilityIdentifier = "Accessibility Identifier"
            case accessibilityIdentifierFooter
            case accessibilityLabel = "Accessibility Label"
            case accessibilityLabelFooter
            case groupInteraction = "Interaction"
            case isUserInteractionEnabled = "User Interaction Enabled"
            case isMultipleTouchEnabled = "Multiple Touch Enabled"
            case groupAlphaAndColors = "Alpha And Colors"
            case alpha = "Alpha"
            case backgroundColor = "Background"
            case tintColor = "Tint"
            case groupDrawing = "Drawing"
            case isOpaque = "Opaque"
            case isHidden = "Hidden"
            case clearsContextBeforeDrawing = "Clears Graphic Context"
            case clipsToBounds = "Clips To Bounds"
            case autoresizesSubviews = "Autoresize Subviews"
        }

        var properties: [InspectorElementProperty] {
            guard let view = view else { return [] }

            return Property.allCases.compactMap { property in
                switch property {
                case .contentMode:
                    return .optionsList(
                        title: property.rawValue,
                        options: InspectorUIKitOptionCatalog.contentModes.map(\.description),
                        selectedIndex: { InspectorUIKitOptionCatalog.contentModes.firstIndex(of: view.contentMode) }
                    ) {
                        guard let newIndex = $0 else { return }

                        let contentMode = InspectorUIKitOptionCatalog.contentModes[newIndex]
                        view.contentMode = contentMode
                    }
                case .semanticContentAttribute:
                    return .optionsList(
                        title: property.rawValue,
                        options: InspectorUIKitOptionCatalog.semanticContentAttributes.map(\.description),
                        selectedIndex: { InspectorUIKitOptionCatalog.semanticContentAttributes.firstIndex(of: view.semanticContentAttribute) }
                    ) {
                        guard let newIndex = $0 else { return }

                        let semanticContentAttribute = InspectorUIKitOptionCatalog.semanticContentAttributes[newIndex]
                        view.semanticContentAttribute = semanticContentAttribute
                    }
                case .tag:
                    return .integerStepper(
                        title: property.rawValue,
                        value: { view.tag },
                        range: { 0...100 },
                        stepValue: { 1 }
                    ) { newValue in
                        view.tag = newValue
                    }
                case .accessibilityLabel:
                    return .textView(
                        title: property.rawValue,
                        placeholder: view.accessibilityLabel?.trimmed ?? property.rawValue,
                        value: { view.accessibilityLabel }
                    ) { accessibilityLabel in
                        view.accessibilityLabel = accessibilityLabel
                    }
                case .accessibilityIdentifierFooter:
                    return .infoNote(icon: .none, text: "An identifier can be used to uniquely identify an element in the scripts you write using the UI Automation interfaces. Using an identifier allows you to avoid inappropriately setting or accessing an element’s accessibility label.")
                case .accessibilityLabelFooter:
                    return .infoNote(icon: .none, text: "A succinct label in a localized string that identifies the accessibility element to the user.")
                case .accessibilityIdentifier:
                    return .textField(
                        title: property.rawValue,
                        placeholder: view.accessibilityIdentifier?.trimmed ?? property.rawValue,
                        value: { view.accessibilityIdentifier }
                    ) { accessibilityIdentifier in
                        view.accessibilityIdentifier = accessibilityIdentifier
                        view._highlightView?.updateElementName()
                    }
                case .groupInteraction, .accessibilityGroup:
                    return .group(title: property.rawValue)

                case .isUserInteractionEnabled:
                    return .switch(
                        title: property.rawValue,
                        isOn: {
                            guard let element = view._highlightView?.element as? ViewHierarchyElement else {
                                return view.isUserInteractionEnabled
                            }
                            return element.isUnderlyingViewUserInteractionEnabled
                        }
                    ) { isUserInteractionEnabled in
                        guard let element = view._highlightView?.element as? ViewHierarchyElement else {
                            view.isUserInteractionEnabled = isUserInteractionEnabled
                            return
                        }
                        element.isUnderlyingViewUserInteractionEnabled = isUserInteractionEnabled
                    }
                case .isMultipleTouchEnabled:
                    return .switch(
                        title: property.rawValue,
                        isOn: { view.isMultipleTouchEnabled }
                    ) { isMultipleTouchEnabled in
                        view.isMultipleTouchEnabled = isMultipleTouchEnabled
                    }
                case .groupAlphaAndColors:
                    return .separator

                case .alpha:
                    return .cgFloatStepper(
                        title: property.rawValue,
                        value: { view.alpha },
                        range: { 0...1 },
                        stepValue: { 0.05 }
                    ) { alpha in
                        #if SWIFT_PACKAGE
                        if !PTDebugInspectorRuntime.shared.applyLocalMutation(to: view,
                                                                              property: .alpha,
                                                                              value: String(describing: alpha)) {
                            view.alpha = alpha
                        }
                        #else
                        view.alpha = alpha
                        #endif
                    }
                case .backgroundColor:
                    return .colorPicker(
                        title: property.rawValue,
                        color: { view.backgroundColor }
                    ) { backgroundColor in
                        view.backgroundColor = backgroundColor
                    }
                case .tintColor:
                    return .colorPicker(
                        title: property.rawValue,
                        color: { view.tintColor }
                    ) { tintColor in
                        view.tintColor = tintColor
                    }
                case .groupDrawing:
                    return .group(title: property.rawValue)

                case .isOpaque:
                    return .switch(
                        title: property.rawValue,
                        isOn: { view.isOpaque }
                    ) { isOpaque in
                        view.isOpaque = isOpaque
                    }
                case .isHidden:
                    return .switch(
                        title: property.rawValue,
                        isOn: { view.isHidden }
                    ) { isHidden in
                        #if SWIFT_PACKAGE
                        if !PTDebugInspectorRuntime.shared.applyLocalMutation(to: view,
                                                                              property: .isHidden,
                                                                              value: String(isHidden)) {
                            view.isHidden = isHidden
                        }
                        #else
                        view.isHidden = isHidden
                        #endif
                    }
                case .clearsContextBeforeDrawing:
                    return .switch(
                        title: property.rawValue,
                        isOn: { view.clearsContextBeforeDrawing }
                    ) { clearsContextBeforeDrawing in
                        view.clearsContextBeforeDrawing = clearsContextBeforeDrawing
                    }
                case .clipsToBounds:
                    return .switch(
                        title: property.rawValue,
                        isOn: { view.clipsToBounds }
                    ) { clipsToBounds in
                        view.clipsToBounds = clipsToBounds
                    }
                case .autoresizesSubviews:
                    return .switch(
                        title: property.rawValue,
                        isOn: { view.autoresizesSubviews }
                    ) { autoresizesSubviews in
                        view.autoresizesSubviews = autoresizesSubviews
                    }
                }
            }
        }
    }
}
