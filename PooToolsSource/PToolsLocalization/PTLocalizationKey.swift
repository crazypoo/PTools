//
//  PTLocalizationKey.swift
//  PToolsLocalization
//
//  Foundation-only typed key boundary for runtime text.
//

import Foundation

/// A catalog key that can cross module boundaries without losing its identity.
///
/// The raw value remains the String Catalog key so existing `String.localized()`
/// call sites can migrate incrementally. Keeping the type in the Foundation-only
/// resource module also prevents UIKit-facing code from inventing a second key
/// registry.
public struct PTLocalizationKey: RawRepresentable, Hashable, Sendable, ExpressibleByStringLiteral {
    public let rawValue: String

    public init(rawValue: String) {
        self.rawValue = rawValue
    }

    public init(stringLiteral value: String) {
        self.init(rawValue: value)
    }
}
