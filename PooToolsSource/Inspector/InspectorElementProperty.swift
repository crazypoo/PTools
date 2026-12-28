//  PooTools_Example
//
//  Created by 邓杰豪 on 10/13/24.
//  Copyright © 2024 crazypoo. All rights reserved.
//

import UIKit
#if SWIFT_PACKAGE
import ptools
import PToolsDebugInspectorCore
#endif

public enum InspectorElementProperty {
    public struct PreviewTarget {
        internal let reference: ViewHierarchyElement

        @MainActor public init(view: UIView) {
            reference = ViewHierarchyElement(with: view, iconProvider: .default)
        }
    }

    case preview(target: PreviewTarget)

    case colorPicker(title: String,
                     emptyTitle: String = "No color",
                     color: ColorProvider,
                     handler: ColorHandler? = .none)

    case group(title: String, subtitle: String? = nil)

    case infoNote(icon: InspectorElemenPropertyNoteIcon? = .info,
                  title: String? = nil,
                  text: String? = nil)

    case separator

    case imagePicker(title: String,
                     axis: NSLayoutConstraint.Axis = .vertical,
                     image: ImageProvider,
                     handler: ImageHandler? = .none)

    case optionsList(title: String,
                     emptyTitle: String = "Unspecified",
                     axis: NSLayoutConstraint.Axis = .horizontal,
                     options: [(title: Swift.CustomStringConvertible, icon: UIImage?)],
                     selectedIndex: SelectionProvider,
                     handler: SelectionHandler? = .none)

    public static func optionsList(title: String,
                                   emptyTitle: String = "Unspecified",
                                   axis: NSLayoutConstraint.Axis = .horizontal,
                                   options: [String],
                                   selectedIndex: @escaping SelectionProvider,
                                   handler: SelectionHandler? = .none) -> InspectorElementProperty
    {
        .optionsList(
            title: title,
            emptyTitle: emptyTitle,
            axis: axis,
            options: options.map { (title: $0, icon: .none) },
            selectedIndex: selectedIndex,
            handler: handler
        )
    }

    case textButtonGroup(title: String,
                         axis: NSLayoutConstraint.Axis = .vertical,
                         texts: [String],
                         selectedIndex: SelectionProvider,
                         handler: SelectionHandler? = .none)

    case imageButtonGroup(title: String,
                          axis: NSLayoutConstraint.Axis = .vertical,
                          images: [UIImage],
                          selectedIndex: SelectionProvider,
                          handler: SelectionHandler? = .none)

    case stepper(title: String,
                 value: DoubleProvider,
                 range: DoubleClosedRangeProvider,
                 stepValue: DoubleProvider,
                 isDecimalValue: Bool,
                 handler: DoubleHandler? = .none)

    case textField(title: String,
                   placeholder: String?,
                   axis: NSLayoutConstraint.Axis = .vertical,
                   value: StringProvider,
                   handler: StringHandler? = .none)

    case textView(title: String,
                  placeholder: String?,
                  value: StringProvider,
                  handler: StringHandler? = .none)

    case `switch`(title: String,
                  isOn: BoolProvider,
                  handler: BoolHandler? = .none)

    case cgRect(title: String,
                rect: CGRectProvider,
                handler: CGRectHandler? = .none)

    case cgPoint(title: String,
                 point: CGPointProvider,
                 handler: CGPointHandler? = .none)

    case cgSize(title: String,
                size: CGSizeProvider,
                handler: CGSizeHandler? = .none)

    case uiOffset(title: String,
                  offset: UIOffsetProvider,
                  handler: UIOffsetHandler? = .none)

    case directionalInsets(title: String,
                           insets: NSDirectionalEdgeInsetsProvider,
                           handler: NSDirectionalEdgeInsetsHandler? = .none)

    case edgeInsets(title: String,
                    insets: UIEdgeInsetsProvider,
                    handler: UIEdgeInsetsHandler? = .none)

}

/// A short-lived local Inspector edit token. It prevents a queued control
/// callback from mutating a replacement element after the panel, scene, or
/// value generation has changed. This is intentionally not Codable or
/// persistent: Inspector edits are debug-session state only.
struct InspectorElementMutationToken: Equatable {
    let ownerID: ObjectIdentifier
    let sceneID: String?
    let generation: UInt64
}

extension InspectorElementProperty {
    var isControl: Bool {
        switch self {
        case .group, .separator, .infoNote:
            return false

        default:
            return true
        }
    }

    var hasHandler: Bool {
        switch self {
        case .stepper(_, _, _, _, _, .some),
             .colorPicker(_, _, _, .some),
             .switch(_, _, .some),
             .textButtonGroup(_, _, _, _, .some),
             .imageButtonGroup(_, _, _, _, .some),
             .optionsList(_, _, _, _, _, .some),
             .textField(_, _, _, _, .some),
             .textView(_, _, _, .some),
             .imagePicker(_, _, _, .some),
             .cgRect(_, _, .some),
             .cgSize(_, _, .some),
             .uiOffset(_, _, .some),
             .cgPoint(_, _, .some),
             .edgeInsets(_, _, .some),
             .directionalInsets(_, _, .some):
            return true

        case .stepper,
             .colorPicker,
             .switch,
             .textButtonGroup,
             .imageButtonGroup,
             .optionsList,
             .textField,
             .textView,
             .group,
             .separator,
             .imagePicker,
             .cgRect,
             .cgSize,
             .uiOffset,
             .cgPoint,
             .directionalInsets,
             .edgeInsets,
             .infoNote,
             .preview:
            return false
        }
    }
}

// MARK: - Value Handlers

public extension InspectorElementProperty {
    typealias Handler<Value> = (Value) -> Void

    typealias BoolHandler = Handler<Bool>
    typealias CGColorHandler = Handler<CGColor?>
    typealias CGFloatHandler = Handler<CGFloat>
    typealias CGPointHandler = Handler<CGPoint?>
    typealias CGRectHandler = Handler<CGRect?>
    typealias CGSizeHandler = Handler<CGSize?>
    typealias ColorHandler = Handler<UIColor?>
    typealias DoubleHandler = Handler<Double>
    typealias FloatHandler = Handler<Float>
    typealias FontHandler = Handler<UIFont?>
    typealias ImageHandler = Handler<UIImage?>
    typealias IntHandler = Handler<Int>
    typealias NSDirectionalEdgeInsetsHandler = Handler<NSDirectionalEdgeInsets>
    typealias SelectionHandler = Handler<Int?>
    typealias StringHandler = Handler<String?>
    typealias UIEdgeInsetsHandler = Handler<UIEdgeInsets>
    typealias UIOffsetHandler = Handler<UIOffset>
}

// MARK: - Value Providers

public extension InspectorElementProperty {
    typealias Provider<Value> = () -> Value

    typealias BoolProvider = Provider<Bool>
    typealias CGColorProvider = Provider<CGColor?>
    typealias CGFloatClosedRangeProvider = Provider<ClosedRange<CGFloat>>
    typealias CGFloatProvider = Provider<CGFloat>
    typealias CGPointProvider = Provider<CGPoint>
    typealias CGRectProvider = Provider<CGRect>
    typealias CGSizeProvider = Provider<CGSize>
    typealias ColorProvider = Provider<UIColor?>
    typealias DoubleClosedRangeProvider = Provider<ClosedRange<Double>>
    typealias DoubleProvider = Provider<Double>
    typealias FloatClosedRangeProvider = Provider<ClosedRange<Float>>
    typealias FloatProvider = Provider<Float>
    typealias FontProvider = Provider<UIFont?>
    typealias ImageProvider = Provider<UIImage?>
    typealias IntClosedRangeProvider = Provider<ClosedRange<Int>>
    typealias IntProvider = Provider<Int>
    typealias NSDirectionalEdgeInsetsProvider = Provider<NSDirectionalEdgeInsets>
    typealias SelectionProvider = Provider<Int?>
    typealias StringProvider = Provider<String?>
    typealias UIEdgeInsetsProvider = Provider<UIEdgeInsets>
    typealias UIOffsetProvider = Provider<UIOffset>
}

#if SWIFT_PACKAGE
/// Converts a Core snapshot descriptor into a local Inspector control without
/// exposing UIKit values to the Core target. The caller supplies the typed
/// Runtime mutation closure; read-only descriptors never receive a handler.
public extension InspectorElementProperty {
    @MainActor
    static func inspectorProperty(
        from descriptor: PTDebugInspectorPropertyDescriptor,
        valueProvider: (() -> String)? = nil,
        handler: ((String) -> Void)? = nil
    ) -> InspectorElementProperty {
        let currentValue: () -> String = {
            valueProvider?() ?? descriptor.value
        }
        let title = NSLocalizedString(
            descriptor.localizationKey,
            tableName: nil,
            bundle: .main,
            value: descriptor.key.replacingOccurrences(of: "_", with: " ").localizedCapitalized,
            comment: "Inspector property title")

        switch descriptor.kind {
        case .boolean where descriptor.isEditable:
            return .switch(
                title: title,
                isOn: { currentValue().lowercased() == "true" },
                handler: { handler?($0 ? "true" : "false") })

        case .number where descriptor.isEditable:
            guard let initialValue = Double(currentValue()), initialValue.isFinite else {
                return .textView(title: title, placeholder: nil, value: currentValue)
            }
            let span = max(100, abs(initialValue) * 4 + 100)
            let step = initialValue.rounded() == initialValue ? 1.0 : 0.1
            return .stepper(
                title: title,
                value: { Double(currentValue()) ?? initialValue },
                range: { (initialValue - span)...(initialValue + span) },
                stepValue: { step },
                isDecimalValue: step != 1,
                handler: { handler?(String($0)) })

        case .boolean, .number, .text:
            return .textView(title: title, placeholder: nil, value: currentValue)
        }
    }
}
#endif
