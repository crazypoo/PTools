//
//  NSObject+InspectorEX.swift
//  PooTools_Example
//
//  Created by 邓杰豪 on 10/13/24.
//  Copyright © 2024 crazypoo. All rights reserved.
//

import Foundation
import UIKit
import ObjectiveC

private final class PTInspectorDebounceStore: NSObject {
    var tasks: [String: Task<Void, Never>] = [:]
    var generations: [String: UInt64] = [:]

    deinit {
        tasks.values.forEach { $0.cancel() }
    }
}

private final class PTInspectorDebounceInvocation: @unchecked Sendable {
    let selector: Selector
    let object: Any?

    init(selector: Selector, object: Any?) {
        self.selector = selector
        self.object = object
    }
}

// This byte is used only as the stable identity of an Objective-C associated
// object key. The value itself is never read or mutated as shared state;
// `objc_getAssociatedObject`/`objc_setAssociatedObject` only use its address.
// Marking that storage explicitly avoids Swift 6 treating the legacy ObjC key
// token as an unsafe global mutable value.
private nonisolated(unsafe) var ptInspectorDebounceStoreKey: UInt8 = 0

extension NSObjectProtocol where Self: NSObject {
    @MainActor
    func debounce(_ aSelector: Selector, after delay: TimeInterval, object: Any? = nil) {
        let store: PTInspectorDebounceStore
        if let existing = objc_getAssociatedObject(self, &ptInspectorDebounceStoreKey) as? PTInspectorDebounceStore {
            store = existing
        }
        else {
            let created = PTInspectorDebounceStore()
            objc_setAssociatedObject(self, &ptInspectorDebounceStoreKey, created, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
            store = created
        }

        let key = "\(NSStringFromSelector(aSelector))|\(String(describing: object))"
        store.tasks[key]?.cancel()
        let generation = (store.generations[key] ?? 0) &+ 1
        store.generations[key] = generation
        let boundedDelay = delay.isFinite ? min(60, max(0, delay)) : 0
        let nanoseconds = UInt64(boundedDelay * 1_000_000_000)
        let invocation = PTInspectorDebounceInvocation(selector: aSelector, object: object)

        let task = Task { @MainActor [weak self] in
            do {
                try await Task.sleep(nanoseconds: nanoseconds)
            }
            catch {
                return
            }
            guard let self, !Task.isCancelled,
                  let store = objc_getAssociatedObject(self, &ptInspectorDebounceStoreKey) as? PTInspectorDebounceStore,
                  store.generations[key] == generation else {
                return
            }
            self.perform(invocation.selector, with: invocation.object)
            store.tasks[key] = nil
        }
        store.tasks[key] = task
    }
    
    var _classesForCoder: [AnyClass] {
        var array = [classForCoder]

        var objectClass: AnyClass = classForCoder

        while objectClass.superclass() != nil {
            guard let superclass = objectClass.superclass() else {
                break
            }

            array.append(superclass)
            objectClass = superclass
        }

        return array
    }
}

extension NSObject: Create {}

extension NSObject {
    static let propertyNamesDenyList = [
        "UINavigationBar._contentViewHidden",
        "UITextView.PINEntrySeparatorIndexes",
        "UITextView.acceptsDictationSearchResults",
        "UITextView.acceptsEmoji",
        "UITextView.acceptsFloatingKeyboard",
        "UITextView.acceptsInitialEmojiKeyboard",
        "UITextView.acceptsPayloads",
        "UITextView.acceptsSplitKeyboard",
        "UITextView.autocapitalizationType",
        "UITextView.autocorrectionContext",
        "UITextView.autocorrectionType",
        "UITextView.contentsIsSingleValue",
        "UITextView.deferBecomingResponder",
        "UITextView.disableHandwritingKeyboard",
        "UITextView.disableInputBars",
        "UITextView.disablePrediction",
        "UITextView.displaySecureEditsUsingPlainText",
        "UITextView.displaySecureTextUsingPlainText",
        "UITextView.emptyContentReturnKeyType",
        "UITextView.enablesReturnKeyAutomatically",
        "UITextView.enablesReturnKeyOnNonWhiteSpaceContent",
        "UITextView.floatingKeyboardEdgeInsets",
        "UITextView.forceDefaultDictationInfo",
        "UITextView.forceDictationKeyboardType",
        "UITextView.forceFloatingKeyboard",
        "UITextView.hasDefaultContents",
        "UITextView.hidePrediction",
        "UITextView.inputContextHistory",
        "UITextView.insertionPointColor",
        "UITextView.insertionPointWidth",
        "UITextView.isCarPlayIdiom",
        "UITextView.isSingleLineDocument",
        "UITextView.keyboardAppearance",
        "UITextView.keyboardType",
        "UITextView.learnsCorrections",
        "UITextView.loadKeyboardsForSiriLanguage",
        "UITextView.passwordRules",
        "UITextView.preferOnlineDictation",
        "UITextView.preferredKeyboardStyle",
        "UITextView.recentInputIdentifier",
        "UITextView.responseContext",
        "UITextView.returnKeyGoesToNextResponder",
        "UITextView.returnKeyType",
        "UITextView.selectionBarColor",
        "UITextView.selectionBorderColor",
        "UITextView.selectionBorderWidth",
        "UITextView.selectionCornerRadius",
        "UITextView.selectionDragDotImage",
        "UITextView.selectionEdgeInsets",
        "UITextView.selectionHighlightColor",
        "UITextView.shortcutConversionType",
        "UITextView.showDictationButton",
        "UITextView.smartDashesType",
        "UITextView.smartInsertDeleteType",
        "UITextView.smartQuotesType",
        "UITextView.spellCheckingType",
        "UITextView.supplementalLexicon",
        "UITextView.supplementalLexiconAmbiguousItemIcon",
        "UITextView.suppressReturnKeyStyling",
        "UITextView.textContentType",
        "UITextView.textLoupeVisibility",
        "UITextView.textScriptType",
        "UITextView.textSelectionBehavior",
        "UITextView.textSuggestionDelegate",
        "UITextView.textTrimmingSet",
        "UITextView.underlineColorForSpelling",
        "UITextView.underlineColorForTextAlternatives",
        "UITextView.useAutomaticEndpointing",
        "UITextView.useInterfaceLanguageForLocalization",
        "UITextView.validTextRange",
        "UITextField.textTrimmingSet",
        "WKContentView._wk_printedDocument",
        "WKWebView._wk_printedDocument"
    ]

    func propertyNames() -> [String] {
        var propertyCount: UInt32 = 0
        var propertyNames: [String] = []

        guard
            let propertyListPointer = class_copyPropertyList(type(of: self), &propertyCount),
            propertyCount > .zero
        else {
            return []
        }

        for index in 0 ..< Int(propertyCount) {
            let pointer = propertyListPointer[index]

            guard let propertyName = NSString(utf8String: property_getName(pointer)) as String?
            else { continue }

            propertyNames.append(propertyName)
        }

        free(propertyListPointer)
        return propertyNames.uniqueValues()
    }

    @MainActor
    func safeValue(forKey key: String) -> Any? {
        let fullName = "\(_classNameWithoutQualifiers).\(key)"

        if Self.propertyNamesDenyList.contains(fullName) {
            return nil
        }

        // Never fall back to NSObject.value(forKey:).  A reflected property
        // can be backed by an arbitrary ObjC getter, including a private or
        // side-effecting implementation.  Inspector values are intentionally
        // a typed, read-only allow-list instead.
        return inspectorTypedValue(forKey: key)
    }

    @MainActor
    private func inspectorTypedValue(forKey key: String) -> Any? {
        if let textField = self as? UITextField {
            guard !textField.isSecureTextEntry else { return nil }
            switch key {
            case "text": return textField.text
            case "placeholder": return textField.placeholder
            case "textColor": return textField.textColor
            case "font": return textField.font
            case "textAlignment": return NSNumber(value: textField.textAlignment.rawValue)
            case "clearButtonMode": return NSNumber(value: textField.clearButtonMode.rawValue)
            default: break
            }
        }

        if let textView = self as? UITextView {
            guard !textView.isSecureTextEntry else { return nil }
            switch key {
            case "text": return textView.text
            case "textColor": return textView.textColor
            case "font": return textView.font
            case "textAlignment": return NSNumber(value: textView.textAlignment.rawValue)
            case "editable": return textView.isEditable
            case "selectable": return textView.isSelectable
            default: break
            }
        }

        if let label = self as? UILabel {
            switch key {
            case "text": return label.text
            case "attributedText": return label.attributedText
            case "textColor": return label.textColor
            case "font": return label.font
            case "numberOfLines": return NSNumber(value: label.numberOfLines)
            case "textAlignment": return NSNumber(value: label.textAlignment.rawValue)
            case "adjustsFontSizeToFitWidth": return label.adjustsFontSizeToFitWidth
            default: break
            }
        }

        if let imageView = self as? UIImageView {
            switch key {
            case "image": return imageView.image
            case "highlightedImage": return imageView.highlightedImage
            case "isHighlighted": return imageView.isHighlighted
            case "animationImages": return imageView.animationImages
            default: break
            }
        }

        if let button = self as? UIButton {
            switch key {
            case "isEnabled": return button.isEnabled
            case "isSelected": return button.isSelected
            case "isHighlighted": return button.isHighlighted
            case "currentTitle": return button.currentTitle
            case "currentImage": return button.currentImage
            case "tintColor": return button.tintColor
            default: break
            }
        }

        if let control = self as? UIControl {
            switch key {
            case "isEnabled": return control.isEnabled
            case "isSelected": return control.isSelected
            case "isHighlighted": return control.isHighlighted
            case "contentHorizontalAlignment": return NSNumber(value: control.contentHorizontalAlignment.rawValue)
            case "contentVerticalAlignment": return NSNumber(value: control.contentVerticalAlignment.rawValue)
            default: break
            }
        }

        if let scrollView = self as? UIScrollView {
            switch key {
            case "contentSize": return scrollView.contentSize
            case "contentOffset": return scrollView.contentOffset
            case "contentInset": return scrollView.contentInset
            case "scrollIndicatorInsets":
                let vertical = scrollView.verticalScrollIndicatorInsets
                let horizontal = scrollView.horizontalScrollIndicatorInsets
                return UIEdgeInsets(
                    top: vertical.top,
                    left: horizontal.left,
                    bottom: vertical.bottom,
                    right: horizontal.right
                )
            case "isScrollEnabled": return scrollView.isScrollEnabled
            case "bounces": return scrollView.bounces
            case "alwaysBounceVertical": return scrollView.alwaysBounceVertical
            case "alwaysBounceHorizontal": return scrollView.alwaysBounceHorizontal
            case "minimumZoomScale": return scrollView.minimumZoomScale
            case "maximumZoomScale": return scrollView.maximumZoomScale
            default: break
            }
        }

        if let view = self as? UIView {
            switch key {
            case "accessibilityIdentifier": return view.accessibilityIdentifier
            case "alpha": return view.alpha
            case "backgroundColor": return view.backgroundColor
            case "bounds": return view.bounds
            case "center": return view.center
            case "clipsToBounds": return view.clipsToBounds
            case "contentMode": return NSNumber(value: view.contentMode.rawValue)
            case "frame": return view.frame
            case "isHidden": return view.isHidden
            case "isOpaque": return view.isOpaque
            case "isUserInteractionEnabled": return view.isUserInteractionEnabled
            case "tag": return NSNumber(value: view.tag)
            case "tintColor": return view.tintColor
            case "transform": return view.transform
            case "semanticContentAttribute": return NSNumber(value: view.semanticContentAttribute.rawValue)
            case "translatesAutoresizingMaskIntoConstraints": return view.translatesAutoresizingMaskIntoConstraints
            default: break
            }
        }

        return nil
    }
}

