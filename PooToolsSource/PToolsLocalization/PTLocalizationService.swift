//
//  PTLocalizationService.swift
//  PToolsLocalization
//
//  Foundation-only runtime state, catalog lookup and formatting boundary.
//

import Foundation

/// The complete language state observed by UIKit adapters and independent
/// SwiftPM consumers.  A revision changes only when the language changes.
public struct PTLocalizationSnapshot: Equatable, Sendable {
    public let language: String
    public let localeIdentifier: String
    public let revision: UInt64

    public init(language: String, revision: UInt64) {
        self.language = language
        self.localeIdentifier = language
        self.revision = revision
    }

    public var locale: Locale {
        Locale(identifier: localeIdentifier)
    }
}

/// Foundation-only localization state and resource lookup.
///
/// The store owns one atomic language/locale/revision snapshot. UIKit-facing
/// targets may observe their own notifications, but they must not maintain a
/// second mutable localization state machine.
public final class PTLocalizationService: @unchecked Sendable {
    public static let shared = PTLocalizationService()

    private let lock = NSLock()
    private var currentSnapshot = PTLocalizationSnapshot(
        language: PTLocalizationCore.defaultLanguage,
        revision: 0
    )
    private var languageBundles: [String: Bundle] = [:]

    private init() {}

    public var snapshot: PTLocalizationSnapshot {
        lock.lock()
        defer { lock.unlock() }
        return currentSnapshot
    }

    /// Commit a requested language and return the resulting complete snapshot.
    /// Invalid or unavailable identifiers use the explicit core fallback policy.
    @discardableResult
    public func commit(language requested: String,
                       available: [String] = PTLocalizationResourceBundle.supportedLanguages) -> PTLocalizationSnapshot {
        lock.lock()
        defer { lock.unlock() }

        let resolved = PTLocalizationCore.matchingLanguage(requested, available: available)
            ?? PTLocalizationCore.fallbackLanguage(available: available)
        guard resolved != currentSnapshot.language else {
            return currentSnapshot
        }

        currentSnapshot = PTLocalizationSnapshot(
            language: resolved,
            revision: currentSnapshot.revision &+ 1
        )
        return currentSnapshot
    }

    /// Synchronize the store with an already-resolved host language without
    /// requiring the host to duplicate fallback or revision logic.
    @discardableResult
    public func synchronize(language: String) -> PTLocalizationSnapshot {
        commit(language: language)
    }

    public func localized(_ key: String,
                          tableName: String? = nil,
                          bundle: Bundle = PTLocalizationResourceBundle.bundle,
                          fallback: String? = nil) -> String {
        let snapshot = self.snapshot
        let table = normalizedTableName(tableName)
        let localizedBundle = bundleForLocalization(snapshot.language, in: bundle)
        let value = localizedBundle.localizedString(forKey: key, value: nil, table: table)
        if value != key {
            return value
        }

        // A catalog can be emitted directly on the bundle by Xcode. Keep the
        // explicit locale for that case, while avoiding Bundle.main lookup.
        let resource = LocalizedStringResource(
            String.LocalizationValue(key),
            table: table,
            locale: snapshot.locale,
            bundle: .atURL(bundle.bundleURL),
            comment: ""
        )
        let catalogValue = String(localized: resource)
        return catalogValue == key ? (fallback ?? key) : catalogValue
    }

    /// Typed-key overload for independent SwiftPM consumers.
    public func localized(_ key: PTLocalizationKey,
                          tableName: String? = nil,
                          bundle: Bundle = PTLocalizationResourceBundle.bundle,
                          fallback: String? = nil) -> String {
        localized(key.rawValue, tableName: tableName, bundle: bundle, fallback: fallback)
    }

    public func formatted(_ key: String,
                          tableName: String? = nil,
                          bundle: Bundle = PTLocalizationResourceBundle.bundle,
                          fallback: String? = nil,
                          arguments: CVarArg...) -> String {
        let state = snapshot
        let template = localized(key, tableName: tableName, bundle: bundle, fallback: fallback)
        return String(format: template, locale: state.locale, arguments: arguments)
    }

    /// Typed-key formatting keeps the placeholder-bearing key visible at the
    /// call site while preserving the existing CVarArg compatibility boundary.
    public func formatted(_ key: PTLocalizationKey,
                          tableName: String? = nil,
                          bundle: Bundle = PTLocalizationResourceBundle.bundle,
                          fallback: String? = nil,
                          arguments: CVarArg...) -> String {
        let state = snapshot
        let template = localized(key.rawValue,
                                 tableName: tableName,
                                 bundle: bundle,
                                 fallback: fallback)
        return String(format: template, locale: state.locale, arguments: arguments)
    }

    /// Plural formatting entry point.  The catalog owns the plural variation;
    /// this method supplies the typed numeric argument using the current
    /// locale.  Catalogs that expose only one form remain source compatible.
    public func localizedPlural(_ key: PTLocalizationKey,
                                count: Int,
                                tableName: String? = nil,
                                bundle: Bundle = PTLocalizationResourceBundle.bundle,
                                fallback: String? = nil) -> String {
        formatted(key.rawValue,
                  tableName: tableName,
                  bundle: bundle,
                  fallback: fallback,
                  arguments: count)
    }

    private func normalizedTableName(_ tableName: String?) -> String? {
        guard let tableName else { return nil }
        let trimmed = tableName.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private func bundleForLocalization(_ language: String, in bundle: Bundle) -> Bundle {
        let normalized = PTLocalizationCore.normalized(language)
        lock.lock()
        if bundle === PTLocalizationResourceBundle.bundle,
           let cached = languageBundles[normalized] {
            lock.unlock()
            return cached
        }
        lock.unlock()

        let available = bundle.localizations
        let matched = PTLocalizationCore.matchingLanguage(normalized, available: available) ?? normalized
        let resolved = bundle.path(forResource: matched, ofType: "lproj")
            .flatMap(Bundle.init(path:)) ?? bundle

        if bundle === PTLocalizationResourceBundle.bundle {
            lock.lock()
            languageBundles[normalized] = resolved
            lock.unlock()
        }
        return resolved
    }
}
