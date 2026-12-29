//
//  PTLocalizationService.swift
//  PToolsLocalization
//
//  Foundation-only runtime state, catalog lookup and formatting boundary.
//

import Foundation

/// A synchronous persistence boundary that can be replaced by an independent
/// host or test. The service calls it while holding its state lock, so a save
/// and the corresponding in-memory snapshot commit form one ordered operation.
public protocol PTLocalizationPersistence: Sendable {
    func loadLanguage() -> String?
    func saveLanguage(_ language: String)
}

/// The default persistence keeps the historical `MyAppLanguage` key so an
/// existing host does not lose the user's selected language during migration.
public final class PTUserDefaultsLocalizationPersistence: PTLocalizationPersistence, @unchecked Sendable {
    private let defaults: UserDefaults
    private let key: String
    private let lock = NSLock()

    public init(defaults: UserDefaults = .standard, key: String = "MyAppLanguage") {
        self.defaults = defaults
        self.key = key
    }

    public func loadLanguage() -> String? {
        lock.lock()
        defer { lock.unlock() }
        return defaults.string(forKey: key)
    }

    public func saveLanguage(_ language: String) {
        lock.lock()
        defer { lock.unlock() }
        defaults.set(language, forKey: key)
    }
}

/// The complete language state observed by UIKit adapters and independent
/// SwiftPM consumers. A revision changes only when the language changes.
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
/// The lock protects the snapshot, resource-bundle cache and persistence
/// commit boundary. Formatting takes one immutable snapshot and passes that
/// same value through lookup and `String(format:)`; it never reads language
/// state twice during one operation.
public final class PTLocalizationService: @unchecked Sendable {
    public static let shared = PTLocalizationService()

    private let lock = NSLock()
    private let persistence: any PTLocalizationPersistence
    private var currentSnapshot: PTLocalizationSnapshot
    private var languageBundles: [String: Bundle] = [:]

    public init(
        persistence: any PTLocalizationPersistence = PTUserDefaultsLocalizationPersistence(),
        initialLanguage: String? = nil,
        availableLanguages: [String] = PTLocalizationResourceBundle.supportedLanguages
    ) {
        self.persistence = persistence
        let storedLanguage = persistence.loadLanguage()
        let requested = storedLanguage ?? initialLanguage ?? PTLocalizationCore.defaultLanguage
        let resolved = PTLocalizationCore.matchingLanguage(requested, available: availableLanguages)
            ?? PTLocalizationCore.fallbackLanguage(available: availableLanguages)
        self.currentSnapshot = PTLocalizationSnapshot(language: resolved, revision: 0)

        // Normalize invalid historical storage once at ownership initialization;
        // normal snapshot reads never write or revert the persisted value.
        if storedLanguage != nil,
           PTLocalizationCore.normalized(storedLanguage ?? "") != resolved {
            persistence.saveLanguage(resolved)
        }
    }

    public var snapshot: PTLocalizationSnapshot {
        lock.lock()
        defer { lock.unlock() }
        return currentSnapshot
    }

    /// Commit language, persistence and the complete immutable snapshot in one
    /// service-owned critical section. Invalid identifiers use the explicit
    /// core fallback policy.
    @discardableResult
    public func commit(
        language requested: String,
        available: [String] = PTLocalizationResourceBundle.supportedLanguages
    ) -> PTLocalizationSnapshot {
        lock.lock()
        defer { lock.unlock() }

        let resolved = PTLocalizationCore.matchingLanguage(requested, available: available)
            ?? PTLocalizationCore.fallbackLanguage(available: available)
        guard resolved != currentSnapshot.language else {
            return currentSnapshot
        }

        // Persist first so a newly published snapshot is never observable
        // before the selected language has crossed the persistence boundary.
        persistence.saveLanguage(resolved)
        currentSnapshot = PTLocalizationSnapshot(
            language: resolved,
            revision: currentSnapshot.revision &+ 1
        )
        return currentSnapshot
    }

    /// Compatibility spelling for callers that already have a requested
    /// language. It still routes through the one commit owner.
    @discardableResult
    public func synchronize(language: String) -> PTLocalizationSnapshot {
        commit(language: language)
    }

    public func localized(
        _ key: String,
        tableName: String? = nil,
        bundle: Bundle = PTLocalizationResourceBundle.bundle,
        fallback: String? = nil
    ) -> String {
        localized(
            key,
            tableName: tableName,
            bundle: bundle,
            fallback: fallback,
            snapshot: snapshot
        )
    }

    /// Typed-key overload for independent SwiftPM consumers.
    public func localized(
        _ key: PTLocalizationKey,
        tableName: String? = nil,
        bundle: Bundle = PTLocalizationResourceBundle.bundle,
        fallback: String? = nil
    ) -> String {
        localized(key.rawValue, tableName: tableName, bundle: bundle, fallback: fallback)
    }

    public func formatted(
        _ key: String,
        tableName: String? = nil,
        bundle: Bundle = PTLocalizationResourceBundle.bundle,
        fallback: String? = nil,
        arguments: CVarArg...
    ) -> String {
        formattedArguments(
            key,
            tableName: tableName,
            bundle: bundle,
            fallback: fallback,
            arguments: arguments
        )
    }

    /// Array boundary used by legacy variadic facades, which cannot forward a
    /// variadic array directly. Lookup and formatting still share one snapshot.
    public func formattedArguments(
        _ key: String,
        tableName: String? = nil,
        bundle: Bundle = PTLocalizationResourceBundle.bundle,
        fallback: String? = nil,
        arguments: [CVarArg]
    ) -> String {
        let state = snapshot
        let template = localized(
            key,
            tableName: tableName,
            bundle: bundle,
            fallback: fallback,
            snapshot: state
        )
        return String(format: template, locale: state.locale, arguments: arguments)
    }

    /// Typed-key formatting keeps the placeholder-bearing key visible at the
    /// call site while preserving the existing CVarArg compatibility boundary.
    public func formatted(
        _ key: PTLocalizationKey,
        tableName: String? = nil,
        bundle: Bundle = PTLocalizationResourceBundle.bundle,
        fallback: String? = nil,
        arguments: CVarArg...
    ) -> String {
        formattedArguments(
            key.rawValue,
            tableName: tableName,
            bundle: bundle,
            fallback: fallback,
            arguments: arguments
        )
    }

    public func localizedPlural(
        _ key: String,
        count: Int,
        tableName: String? = nil,
        bundle: Bundle = PTLocalizationResourceBundle.bundle,
        fallback: String? = nil
    ) -> String {
        formattedArguments(
            key,
            tableName: tableName,
            bundle: bundle,
            fallback: fallback,
            arguments: [count]
        )
    }

    /// Plural formatting entry point. The catalog owns the plural variation;
    /// this method supplies the typed numeric argument using the same snapshot.
    public func localizedPlural(
        _ key: PTLocalizationKey,
        count: Int,
        tableName: String? = nil,
        bundle: Bundle = PTLocalizationResourceBundle.bundle,
        fallback: String? = nil
    ) -> String {
        localizedPlural(
            key.rawValue,
            count: count,
            tableName: tableName,
            bundle: bundle,
            fallback: fallback
        )
    }

    private func localized(
        _ key: String,
        tableName: String?,
        bundle: Bundle,
        fallback: String?,
        snapshot: PTLocalizationSnapshot
    ) -> String {
        let table = normalizedTableName(tableName)
        let localizedBundle = bundleForLocalization(snapshot.language, in: bundle)

        // Do not use `value == key` as the missing test: a valid translation
        // is allowed to intentionally equal its key. A private sentinel keeps
        // found and missing distinct for both legacy tables and compiled
        // String Catalog resources exposed by Bundle.
        let missingSentinel = "\u{001D}PTLocalizationMissing\u{001D}\(key)\u{001D}"
        let value = localizedBundle.localizedString(
            forKey: key,
            value: missingSentinel,
            table: table
        )
        if value != missingSentinel {
            return value
        }

        // Compiled String Catalog entries are exposed through Bundle's
        // localizedString API as well, so the sentinel above remains the
        // single found/missing decision point. This keeps a real translation
        // equal to its key distinct from an absent entry.
        return fallback ?? key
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
