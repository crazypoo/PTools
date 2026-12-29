//  PooTools_Example
//
//  Created by 邓杰豪 on 10/13/24.
//  Copyright © 2024 crazypoo. All rights reserved.
//

import UIKit

extension DefaultElementAttributesLibrary {
    final class TextViewAttributesSectionDataSource: InspectorElementSectionDataSource {
        var state: InspectorElementSectionState = .collapsed

        let title = "Text View"

        private weak var textView: UITextView?

        init?(with object: NSObject) {
            guard let textView = object as? UITextView else { return nil }

            self.textView = textView
        }

        private enum Property: String, Swift.CaseIterable {
            case text = "Text"
            case textColor = "Color"
            case fontName = "Font Name"
            case fontSize = "Font Size"
            case adjustsFontForContentSizeCategory = "Automatically Adjusts Font"
            case textAlignment = "Alignment"
            case groupBehavior = "Behavior"
            case isEditable = "Editable"
            case isSelectable = "Selectable"
            case groupDataDetectors = "Data Detectors"
            case dataDetectorPhoneNumber = "Phone Number"
            case dataDetectorLink = "Link"
            case dataDetectorAddress = "Address"
            case dataDetectorCalendarEvent = "Calendar Event"
            case dataDetectorShipmentTrackingNumber = "Shipment Tracking Number"
            case dataDetectorFlightNumber = "Flight Number"
            case dataDetectorLookupSuggestion = "Lookup Suggestion"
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
            guard let textView = textView else { return [] }

            return Property.allCases.compactMap { property in
                switch property {
                case .text:
                    return .textView(
                        title: property.rawValue,
                        placeholder: textView.text,
                        value: { textView.text }
                    ) { text in
                        textView.text = text
                    }
                case .textColor:
                    return .colorPicker(
                        title: property.rawValue,
                        color: { textView.textColor }
                    ) { textColor in
                        textView.textColor = textColor
                    }
                case .fontName:
                    return .fontNamePicker(
                        title: property.rawValue,
                        fontProvider: { textView.font }
                    ) { font in
                        guard let font = font else { return }

                        textView.font = font
                    }
                case .fontSize:
                    return .fontSizeStepper(
                        title: property.rawValue,
                        fontProvider: { textView.font }
                    ) { font in
                        guard let font = font else { return }

                        textView.font = font
                    }
                case .adjustsFontForContentSizeCategory:
                    return .switch(
                        title: property.rawValue,
                        isOn: { textView.adjustsFontForContentSizeCategory }
                    ) { adjustsFontForContentSizeCategory in
                        textView.adjustsFontForContentSizeCategory = adjustsFontForContentSizeCategory
                    }

                case .textAlignment:
                    let allCases = InspectorUIKitOptionCatalog.textAlignments.withImages

                    return .imageButtonGroup(
                        title: property.rawValue,
                        images: allCases.compactMap(\.image),
                        selectedIndex: { allCases.firstIndex(of: textView.textAlignment) }
                    ) {
                        guard let newIndex = $0 else { return }

                        let textAlignment = allCases[newIndex]
                        textView.textAlignment = textAlignment
                    }
                case .groupBehavior:
                    return .group(title: property.rawValue)

                case .isEditable:
                    return .switch(
                        title: property.rawValue,
                        isOn: { textView.isEditable }
                    ) { isEditable in
                        textView.isEditable = isEditable
                    }
                case .isSelectable:
                    return .switch(
                        title: property.rawValue,
                        isOn: { textView.isSelectable }
                    ) { isSelectable in
                        textView.isSelectable = isSelectable
                    }

                case .groupDataDetectors:
                    return .group(title: property.rawValue)

                case .dataDetectorPhoneNumber:
                    return .dataDetectorType(textView: textView, dataDetectorType: .phoneNumber)

                case .dataDetectorLink:
                    return .dataDetectorType(textView: textView, dataDetectorType: .link)

                case .dataDetectorAddress:
                    return .dataDetectorType(textView: textView, dataDetectorType: .address)

                case .dataDetectorCalendarEvent:
                    return .dataDetectorType(textView: textView, dataDetectorType: .calendarEvent)

                case .dataDetectorShipmentTrackingNumber:
                    return .dataDetectorType(textView: textView, dataDetectorType: .shipmentTrackingNumber)

                case .dataDetectorFlightNumber:
                    return .dataDetectorType(textView: textView, dataDetectorType: .flightNumber)

                case .dataDetectorLookupSuggestion:
                    return .dataDetectorType(textView: textView, dataDetectorType: .lookupSuggestion)

                case .groupTextInputTraits:
                    return .group(title: property.rawValue)

                case .textContentType:
                    return .optionsList(
                        title: property.rawValue,
                        options: InspectorUIKitOptionCatalog.textContentTypes.map(\.description),
                        selectedIndex: {
                            guard let textContentType = textView.textContentType else {
                                return nil
                            }

                            return InspectorUIKitOptionCatalog.textContentTypes.firstIndex(of: textContentType)
                        }
                    ) {
                        guard let newIndex = $0 else { return }

                        let textContentType = InspectorUIKitOptionCatalog.textContentTypes[newIndex]
                        textView.textContentType = textContentType
                    }

                case .autocapitalizationType:
                    return .optionsList(
                        title: property.rawValue,
                        options: InspectorUIKitOptionCatalog.autocapitalizationTypes.map(\.description),
                        selectedIndex: { InspectorUIKitOptionCatalog.autocapitalizationTypes.firstIndex(of: textView.autocapitalizationType) }
                    ) {
                        guard let newIndex = $0 else { return }

                        let autocapitalizationType = InspectorUIKitOptionCatalog.autocapitalizationTypes[newIndex]
                        textView.autocapitalizationType = autocapitalizationType
                    }

                case .autocorrectionType:
                    return .optionsList(
                        title: property.rawValue,
                        options: InspectorUIKitOptionCatalog.autocorrectionTypes.map(\.description),
                        selectedIndex: { InspectorUIKitOptionCatalog.autocorrectionTypes.firstIndex(of: textView.autocorrectionType) }
                    ) {
                        guard let newIndex = $0 else { return }

                        let autocorrectionType = InspectorUIKitOptionCatalog.autocorrectionTypes[newIndex]
                        textView.autocorrectionType = autocorrectionType
                    }

                case .smartDashesType:
                    return .optionsList(
                        title: property.rawValue,
                        options: InspectorUIKitOptionCatalog.smartDashesTypes.map(\.description),
                        selectedIndex: { InspectorUIKitOptionCatalog.smartDashesTypes.firstIndex(of: textView.smartDashesType) }
                    ) {
                        guard let newIndex = $0 else { return }

                        let smartDashesType = InspectorUIKitOptionCatalog.smartDashesTypes[newIndex]
                        textView.smartDashesType = smartDashesType
                    }

                case .smartQuotesType:
                    return .optionsList(
                        title: property.rawValue,
                        options: InspectorUIKitOptionCatalog.smartQuotesTypes.map(\.description),
                        selectedIndex: { InspectorUIKitOptionCatalog.smartQuotesTypes.firstIndex(of: textView.smartQuotesType) }
                    ) {
                        guard let newIndex = $0 else { return }

                        let smartQuotesType = InspectorUIKitOptionCatalog.smartQuotesTypes[newIndex]
                        textView.smartQuotesType = smartQuotesType
                    }

                case .spellCheckingType:
                    return .optionsList(
                        title: property.rawValue,
                        options: InspectorUIKitOptionCatalog.spellCheckingTypes.map(\.description),
                        selectedIndex: { InspectorUIKitOptionCatalog.spellCheckingTypes.firstIndex(of: textView.spellCheckingType) }
                    ) {
                        guard let newIndex = $0 else { return }

                        let spellCheckingType = InspectorUIKitOptionCatalog.spellCheckingTypes[newIndex]
                        textView.spellCheckingType = spellCheckingType
                    }

                case .keyboardType:
                    return .optionsList(
                        title: property.rawValue,
                        options: InspectorUIKitOptionCatalog.keyboardTypes.map(\.description),
                        selectedIndex: { InspectorUIKitOptionCatalog.keyboardTypes.firstIndex(of: textView.keyboardType) }
                    ) {
                        guard let newIndex = $0 else { return }

                        let keyboardType = InspectorUIKitOptionCatalog.keyboardTypes[newIndex]
                        textView.keyboardType = keyboardType
                    }

                case .keyboardAppearance:
                    return .optionsList(
                        title: property.rawValue,
                        options: InspectorUIKitOptionCatalog.keyboardAppearances.map(\.description),
                        selectedIndex: { InspectorUIKitOptionCatalog.keyboardAppearances.firstIndex(of: textView.keyboardAppearance) }
                    ) {
                        guard let newIndex = $0 else { return }

                        let keyboardAppearance = InspectorUIKitOptionCatalog.keyboardAppearances[newIndex]
                        textView.keyboardAppearance = keyboardAppearance
                    }
                case .returnKey:
                    return .optionsList(
                        title: property.rawValue,
                        options: InspectorUIKitOptionCatalog.returnKeyTypes.map(\.description),
                        selectedIndex: { InspectorUIKitOptionCatalog.returnKeyTypes.firstIndex(of: textView.returnKeyType) }
                    ) {
                        guard let newIndex = $0 else { return }

                        let returnKeyType = InspectorUIKitOptionCatalog.returnKeyTypes[newIndex]
                        textView.returnKeyType = returnKeyType
                    }
                case .enablesReturnKeyAutomatically:
                    return .switch(
                        title: property.rawValue,
                        isOn: { textView.enablesReturnKeyAutomatically }
                    ) { enablesReturnKeyAutomatically in
                        textView.enablesReturnKeyAutomatically = enablesReturnKeyAutomatically
                    }
                case .isSecureTextEntry:
                    return .switch(
                        title: property.rawValue,
                        isOn: { textView.isSecureTextEntry }
                    ) { isSecureTextEntry in
                        textView.isSecureTextEntry = isSecureTextEntry
                    }
                }
            }
        }
    }
}
