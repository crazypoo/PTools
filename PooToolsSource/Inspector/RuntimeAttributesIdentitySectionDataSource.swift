//  PooTools_Example
//
//  Created by 邓杰豪 on 10/13/24.
//  Copyright © 2024 crazypoo. All rights reserved.
//

import UIKit
#if SWIFT_PACKAGE
import PToolsDebugInspectorCore
import PToolsDebugInspectorRuntime
#endif

extension DefaultElementIdentityLibrary {
    final class RuntimeAttributesIdentitySectionDataSource: InspectorElementSectionDataSource {
        var state: InspectorElementSectionState = .collapsed

        let title = "Runtime Attributes"

        private(set) weak var object: NSObject?

        private let propertyNames: [String]

        private let hideUknownValues: Bool = true

        init(with object: NSObject) {
            self.object = object
            propertyNames = object
                .propertyNames()
                .sorted(by: <)
        }

        @MainActor var properties: [InspectorElementProperty] {
            guard let object = object else {
                return [
                    .infoNote(icon: .info, title: "No Inspectable Properties", text: .none)
                ]
            }

            #if SWIFT_PACKAGE
            var typedProperties: [InspectorElementProperty] = []
            if let view = object as? UIView {
                let descriptors = [
                    PTDebugInspectorPropertyDescriptor(
                        key: "isHidden", value: String(view.isHidden), kind: .boolean, isEditable: true),
                    PTDebugInspectorPropertyDescriptor(
                        key: "alpha", value: String(format: "%.2f", Double(view.alpha)), kind: .number, isEditable: true)
                ]
                typedProperties = descriptors.map { descriptor -> InspectorElementProperty in
                    InspectorElementProperty.inspectorProperty(
                        from: descriptor,
                        valueProvider: { [weak view] in
                            guard let view else { return descriptor.value }
                            switch descriptor.key {
                            case "isHidden": return String(view.isHidden)
                            case "alpha": return String(format: "%.2f", Double(view.alpha))
                            default: return descriptor.value
                            }
                        },
                        handler: { [weak view] value in
                            guard let view else { return }
                            switch descriptor.key {
                            case "isHidden":
                                switch value.lowercased() {
                                case "true", "1":
                                    if !PTDebugInspectorRuntime.shared.applyLocalMutation(to: view, property: .isHidden, value: "true") {
                                        view.isHidden = true
                                    }
                                case "false", "0":
                                    if !PTDebugInspectorRuntime.shared.applyLocalMutation(to: view, property: .isHidden, value: "false") {
                                        view.isHidden = false
                                    }
                                default: break
                                }
                            case "alpha":
                                guard let alpha = Double(value), alpha.isFinite,
                                      (0.1...1).contains(alpha) else { return }
                                if !PTDebugInspectorRuntime.shared.applyLocalMutation(to: view,
                                                                                         property: .alpha,
                                                                                         value: String(alpha)) {
                                    view.alpha = CGFloat(alpha)
                                }
                            default:
                                break
                            }
                        })
                }
            }

            let propertyNames = propertyNames.filter { $0 != "isHidden" && $0 != "alpha" }
            guard !propertyNames.isEmpty else {
                return typedProperties.isEmpty
                    ? [.infoNote(icon: .info, title: "No Inspectable Properties", text: .none)]
                    : typedProperties
            }
            #else
            let propertyNames = propertyNames
            #endif

            let legacyProperties: [InspectorElementProperty] = propertyNames.compactMap { property -> InspectorElementProperty? in
                let title = property
                    .replacingOccurrences(of: "_", with: "")
                    .camelCaseToWords()
                    .localizedCapitalized

                guard
                    object.responds(to: Selector(property)),
                    let result = object.safeValue(forKey: property)
                else {
                    if hideUknownValues {
                        return nil
                    }
                    return .textField(
                        title: title,
                        placeholder: .none,
                        axis: .horizontal,
                        value: { nil },
                        handler: nil
                    )
                }

                switch result {
                case let colorValue as UIColor:
                    return .colorPicker(
                        title: title,
                        color: { colorValue },
                        handler: nil
                    )
                case let imageValue as UIImage:
                    return .imagePicker(
                        title: title,
                        image: { imageValue },
                        handler: nil
                    )
                case let number as NSNumber:
                    return .stepper(
                        title: title,
                        value: { number.doubleValue },
                        range: { 0...max(1, number.doubleValue) },
                        stepValue: { 1 },
                        isDecimalValue: Double(number.intValue) != number.doubleValue,
                        handler: nil
                    )
                case let boolValue as Bool:
                    return .switch(
                        title: title,
                        isOn: { boolValue },
                        handler: nil
                    )
                case let size as CGSize:
                    return .cgSize(
                        title: title,
                        size: { size },
                        handler: nil
                    )
                case let point as CGPoint:
                    return .cgPoint(
                        title: title,
                        point: { point },
                        handler: nil
                    )
                case let rect as CGRect:
                    return .cgRect(
                        title: title,
                        rect: { rect },
                        handler: nil
                    )
                case let insets as NSDirectionalEdgeInsets:
                    return .directionalInsets(
                        title: title,
                        insets: { insets },
                        handler: nil
                    )
                case let insets as UIEdgeInsets:
                    return .edgeInsets(
                        title: title,
                        insets: { insets },
                        handler: nil
                    )
                case let view as UIView:
                    return .textView(
                        title: title,
                        placeholder: nil,
                        value: { view.elementDescription },
                        handler: nil
                    )
                case let aClass as AnyClass:
                    return .textField(
                        title: title,
                        placeholder: nil,
                        axis: .horizontal,
                        value: { String(describing: aClass) },
                        handler: nil
                    )
                case let object as NSObject:
                    return .textView(
                        title: title,
                        placeholder: nil,
                        value: { object.debugDescription },
                        handler: nil
                    )
                case let stringValue as String:
                    return .textView(
                        title: title,
                        placeholder: nil,
                        value: { stringValue },
                        handler: nil
                    )
                default:
                    return nil
                }
            }
            #if SWIFT_PACKAGE
            return typedProperties + legacyProperties
            #else
            return legacyProperties
            #endif
        }
    }
}
