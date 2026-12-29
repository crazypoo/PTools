//  PooTools_Example
//
//  Created by 邓杰豪 on 10/13/24.
//  Copyright © 2024 crazypoo. All rights reserved.
//

import UIKit

extension DefaultElementAttributesLibrary {
    final class TextFieldAttributesSectionDataSource: InspectorElementSectionDataSource {
        var state: InspectorElementSectionState = .collapsed

        let title = "Text Field"

        private(set) weak var textField: UITextField?

        init?(with object: NSObject) {
            guard let textField = object as? UITextField else { return nil }

            self.textField = textField
        }

        private enum Property: String, Swift.CaseIterable {
            case text = "Text"
            case textColor = "Color"
            case fontName = "Font Name"
            case fontSize = "Font Size"
            case adjustsFontSizeToFitWidth = "Automatically Adjusts Font"
            case textAlignment = "Alignment"
            case placeholder = "Placeholder"
            case groupImages = "Images"
            case background = "Background Image"
            case disabledBackground = "Disabled Background Image"
            case groupBorder = "Border"
            case borderStyle = "Border Style"
            case groupClearButton = "Buttons"
            case clearButton = "Clear Button"
            case clearWhenEditingBegins = "Clear When Editing Begins"
            case groupAdditionalFontOptions = "Additional Font Options"
            case minFontSize = "Min Font Size"
            case groupTextInputTraits = "Text Input Traits"
            case textContentType = "Content Type"
            case autocapitalizationType = "Capitalization"
            case autocorrectionType = "Correction"
            case smartDashesType = "Smart Dashes"
            case smartQuotesType = "Smart Quotes"
            case spellCheckingType = "Spell Checking"
            case keyboardType = "Keyboard Type"
            case keyboardAppearance = "Keyboard Look"
            case returnKey = "Return Key"
            case enablesReturnKeyAutomatically = "Auto-enable Return Key"
            case isSecureTextEntry = "Secure Text Entry"
        }

        @MainActor var properties: [InspectorElementProperty] {
            guard let textField = textField else { return [] }

            return Property.allCases.compactMap { property in
                switch property {
                case .text:
                    return .textField(
                        title: property.rawValue,
                        placeholder: textField.text.isNilOrEmpty ? property.rawValue : textField.text,
                        value: { textField.text }
                    ) { text in
                        textField.text = text
                    }
                case .textColor:
                    return .colorPicker(
                        title: property.rawValue,
                        color: { textField.textColor }
                    ) { textColor in
                        textField.textColor = textColor
                    }
                case .fontName:
                    return .fontNamePicker(
                        title: property.rawValue,
                        fontProvider: { textField.font }
                    ) { font in
                        guard let font = font else {
                            return
                        }

                        textField.font = font
                    }
                case .fontSize:
                    return .fontSizeStepper(
                        title: property.rawValue,
                        fontProvider: { textField.font }
                    ) { font in
                        guard let font = font else {
                            return
                        }

                        textField.font = font
                    }
                case .textAlignment:
                    let allCases = InspectorUIKitOptionCatalog.textAlignments.withImages

                    return .imageButtonGroup(
                        title: property.rawValue,
                        images: allCases.compactMap(\.image),
                        selectedIndex: { allCases.firstIndex(of: textField.textAlignment) }
                    ) {
                        guard let newIndex = $0 else { return }

                        let textAlignment = allCases[newIndex]

                        textField.textAlignment = textAlignment
                    }
                case .placeholder:
                    return .textField(
                        title: property.rawValue,
                        placeholder: textField.placeholder.isNilOrEmpty ? property.rawValue : textField.placeholder,
                        value: { textField.placeholder }
                    ) { placeholder in
                        textField.placeholder = placeholder
                    }
                case .groupImages:
                    return .group(title: property.rawValue)

                case .background:
                    return .imagePicker(
                        title: property.rawValue,
                        image: { textField.background }
                    ) { background in
                        textField.background = background
                    }
                case .disabledBackground:
                    return .imagePicker(
                        title: property.rawValue,
                        image: { textField.disabledBackground }
                    ) { disabledBackground in
                        textField.disabledBackground = disabledBackground
                    }
                case .groupBorder:
                    return .separator

                case .borderStyle:
                    let allCases = InspectorUIKitOptionCatalog.borderStyles.withImages

                    return .imageButtonGroup(
                        title: property.rawValue,
                        axis: .vertical,
                        images: allCases.compactMap(\.image),
                        selectedIndex: { allCases.firstIndex(of: textField.borderStyle) }
                    ) {
                        guard let newIndex = $0 else { return }

                        let borderStyle = allCases[newIndex]

                        textField.borderStyle = borderStyle
                    }
                case .groupClearButton:
                    return .separator

                case .clearButton:
                    return .optionsList(
                        title: property.rawValue,
                        options: InspectorUIKitOptionCatalog.textFieldViewModes.map(\.description),
                        selectedIndex: { InspectorUIKitOptionCatalog.textFieldViewModes.firstIndex(of: textField.clearButtonMode) }
                    ) {
                        guard let newIndex = $0 else { return }

                        let clearButtonMode = InspectorUIKitOptionCatalog.textFieldViewModes[newIndex]

                        textField.clearButtonMode = clearButtonMode
                    }
                case .clearWhenEditingBegins:
                    return .switch(
                        title: property.rawValue,
                        isOn: { textField.clearsOnBeginEditing }
                    ) { clearsOnBeginEditing in
                        textField.clearsOnBeginEditing = clearsOnBeginEditing
                    }
                case .groupAdditionalFontOptions:
                    return .separator

                case .minFontSize:
                    return .cgFloatStepper(
                        title: property.rawValue,
                        value: { textField.minimumFontSize },
                        range: { 0...256 },
                        stepValue: { 1 }
                    ) { minimumFontSize in
                        textField.minimumFontSize = minimumFontSize
                    }
                case .adjustsFontSizeToFitWidth:
                    return .switch(
                        title: property.rawValue,
                        isOn: { textField.adjustsFontSizeToFitWidth }
                    ) { adjustsFontSizeToFitWidth in
                        textField.adjustsFontSizeToFitWidth = adjustsFontSizeToFitWidth
                    }

                case .groupTextInputTraits:
                    return .group(title: property.rawValue)

                case .textContentType:
                    return .optionsList(
                        title: property.rawValue,
                        options: InspectorUIKitOptionCatalog.textContentTypes.map(\.description),
                        selectedIndex: {
                            guard let textContentType = textField.textContentType else {
                                return nil
                            }

                            return InspectorUIKitOptionCatalog.textContentTypes.firstIndex(of: textContentType)
                        }
                    ) {
                        guard let newIndex = $0 else { return }

                        let textContentType = InspectorUIKitOptionCatalog.textContentTypes[newIndex]

                        textField.textContentType = textContentType
                    }
                case .autocapitalizationType:
                    return .optionsList(
                        title: property.rawValue,
                        options: InspectorUIKitOptionCatalog.autocapitalizationTypes.map(\.description),
                        selectedIndex: { InspectorUIKitOptionCatalog.autocapitalizationTypes.firstIndex(of: textField.autocapitalizationType) }
                    ) {
                        guard let newIndex = $0 else { return }

                        let autocapitalizationType = InspectorUIKitOptionCatalog.autocapitalizationTypes[newIndex]

                        textField.autocapitalizationType = autocapitalizationType
                    }
                case .autocorrectionType:
                    return .optionsList(
                        title: property.rawValue,
                        options: InspectorUIKitOptionCatalog.autocorrectionTypes.map(\.description),
                        selectedIndex: { InspectorUIKitOptionCatalog.autocorrectionTypes.firstIndex(of: textField.autocorrectionType) }
                    ) {
                        guard let newIndex = $0 else { return }

                        let autocorrectionType = InspectorUIKitOptionCatalog.autocorrectionTypes[newIndex]

                        textField.autocorrectionType = autocorrectionType
                    }
                case .smartDashesType:
                    return .optionsList(
                        title: property.rawValue,
                        options: InspectorUIKitOptionCatalog.smartDashesTypes.map(\.description),
                        selectedIndex: { InspectorUIKitOptionCatalog.smartDashesTypes.firstIndex(of: textField.smartDashesType) }
                    ) {
                        guard let newIndex = $0 else { return }

                        let smartDashesType = InspectorUIKitOptionCatalog.smartDashesTypes[newIndex]

                        textField.smartDashesType = smartDashesType
                    }
                case .smartQuotesType:
                    return .optionsList(
                        title: property.rawValue,
                        options: InspectorUIKitOptionCatalog.smartQuotesTypes.map(\.description),
                        selectedIndex: { InspectorUIKitOptionCatalog.smartQuotesTypes.firstIndex(of: textField.smartQuotesType) }
                    ) {
                        guard let newIndex = $0 else { return }

                        let smartQuotesType = InspectorUIKitOptionCatalog.smartQuotesTypes[newIndex]

                        textField.smartQuotesType = smartQuotesType
                    }
                case .spellCheckingType:
                    return .optionsList(
                        title: property.rawValue,
                        options: InspectorUIKitOptionCatalog.spellCheckingTypes.map(\.description),
                        selectedIndex: { InspectorUIKitOptionCatalog.spellCheckingTypes.firstIndex(of: textField.spellCheckingType) }
                    ) {
                        guard let newIndex = $0 else { return }

                        let spellCheckingType = InspectorUIKitOptionCatalog.spellCheckingTypes[newIndex]

                        textField.spellCheckingType = spellCheckingType
                    }
                case .keyboardType:
                    return .optionsList(
                        title: property.rawValue,
                        options: InspectorUIKitOptionCatalog.keyboardTypes.map(\.description),
                        selectedIndex: { InspectorUIKitOptionCatalog.keyboardTypes.firstIndex(of: textField.keyboardType) }
                    ) {
                        guard let newIndex = $0 else { return }

                        let keyboardType = InspectorUIKitOptionCatalog.keyboardTypes[newIndex]

                        textField.keyboardType = keyboardType
                    }
                case .keyboardAppearance:
                    return .optionsList(
                        title: property.rawValue,
                        options: InspectorUIKitOptionCatalog.keyboardAppearances.map(\.description),
                        selectedIndex: { InspectorUIKitOptionCatalog.keyboardAppearances.firstIndex(of: textField.keyboardAppearance) }
                    ) {
                        guard let newIndex = $0 else { return }

                        let keyboardAppearance = InspectorUIKitOptionCatalog.keyboardAppearances[newIndex]

                        textField.keyboardAppearance = keyboardAppearance
                    }
                case .returnKey:
                    return .optionsList(
                        title: property.rawValue,
                        options: InspectorUIKitOptionCatalog.returnKeyTypes.map(\.description),
                        selectedIndex: { InspectorUIKitOptionCatalog.returnKeyTypes.firstIndex(of: textField.returnKeyType) }
                    ) {
                        guard let newIndex = $0 else { return }

                        let returnKeyType = InspectorUIKitOptionCatalog.returnKeyTypes[newIndex]

                        textField.returnKeyType = returnKeyType
                    }
                case .enablesReturnKeyAutomatically:
                    return .switch(
                        title: property.rawValue,
                        isOn: { textField.enablesReturnKeyAutomatically }
                    ) { enablesReturnKeyAutomatically in
                        textField.enablesReturnKeyAutomatically = enablesReturnKeyAutomatically
                    }
                case .isSecureTextEntry:
                    return .switch(
                        title: property.rawValue,
                        isOn: { textField.isSecureTextEntry }
                    ) { isSecureTextEntry in
                        textField.isSecureTextEntry = isSecureTextEntry
                    }
                }
            }
        }
    }
}
