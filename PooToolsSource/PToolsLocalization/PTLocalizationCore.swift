//
//  PTLocalizationCore.swift
//  PToolsLocalization
//
//  Foundation-only language normalization and fallback rules.
//

import Foundation

/// Pure language policy shared by the resource owner and UIKit-facing facade.
public enum PTLocalizationCore {
    public static let supportedLanguages = ["en", "es", "zh-Hans", "zh-Hant", "zh-HK"]
    public static let defaultLanguage = "zh-Hans"

    public static func normalized(_ identifier: String) -> String {
        identifier.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "_", with: "-")
    }

    /// Normalize a bundle language inventory while preserving the host's
    /// declared order. `Base` is only removed when the caller asks for the
    /// selectable (non-Base) inventory.
    public static func normalizedLanguages(
        _ languages: [String],
        excludingBase: Bool = true
    ) -> [String] {
        var result: [String] = []
        var seen = Set<String>()
        for language in languages {
            let normalizedLanguage = normalized(language)
            guard !normalizedLanguage.isEmpty,
                  !(excludingBase && normalizedLanguage.caseInsensitiveCompare("Base") == .orderedSame),
                  seen.insert(normalizedLanguage).inserted else {
                continue
            }
            result.append(normalizedLanguage)
        }
        return result
    }

    /// The public app language inventory is the host application's actual
    /// selectable set. PTools' resource locales are only the fallback when a
    /// standalone package consumer has not declared a host inventory.
    public static func selectableLanguages(
        hostAvailable: [String],
        libraryAvailable: [String] = PTLocalizationCore.supportedLanguages,
        excludingBase: Bool = true
    ) -> [String] {
        let host = normalizedLanguages(hostAvailable, excludingBase: excludingBase)
        if !host.isEmpty {
            return host
        }
        let library = normalizedLanguages(libraryAvailable, excludingBase: excludingBase)
        return library.isEmpty ? normalizedLanguages(supportedLanguages, excludingBase: excludingBase) : library
    }

    /// Resolve exact locale first, then apply explicit Chinese script/region
    /// policy, and only then use a same-language fallback for non-Chinese
    /// locales. This prevents zh-HK from depending on bundle ordering.
    public static func matchingLanguage(_ requested: String, available: [String]) -> String? {
        let requested = normalized(requested)
        guard !requested.isEmpty else { return nil }
        if let exact = available.first(where: { normalized($0).caseInsensitiveCompare(requested) == .orderedSame }) {
            return normalized(exact)
        }
        if let chinese = chineseFallback(for: requested, available: available) {
            return chinese
        }
        guard let requestedLanguageCode = languageCode(for: requested) else { return nil }
        return available.first { languageCode(for: normalized($0)) == requestedLanguageCode }.map(normalized)
    }

    public static func fallbackLanguage(available: [String], developmentLanguage: String? = nil) -> String {
        for candidate in [defaultLanguage, developmentLanguage, "en"] {
            guard let candidate else { continue }
            if let match = matchingLanguage(candidate, available: available) {
                return match
            }
        }
        return normalized(available.first ?? defaultLanguage)
    }

    private static func chineseFallback(for requested: String, available: [String]) -> String? {
        let components = normalized(requested)
            .lowercased()
            .split(separator: "-")
            .map(String.init)
        guard components.first == "zh" else { return nil }

        let script = components.dropFirst().first(where: { $0.count == 4 })
        let region = components.dropFirst()
            .first(where: { $0.count == 2 || $0.count == 3 })?
            .uppercased()
        let preferred: [String]
        if script == "hans" || region == "CN" || region == "SG" {
            preferred = ["zh-Hans"]
        } else if script == "hant" {
            preferred = ["zh-Hant", "zh-HK"]
        } else if region == "HK" {
            preferred = ["zh-HK", "zh-Hant"]
        } else if region == "TW" {
            preferred = ["zh-Hant", "zh-HK"]
        } else if components.count == 1 {
            preferred = [defaultLanguage, "zh-Hant", "zh-HK"]
        } else {
            return nil
        }
        return preferred.compactMap { preferredLanguage in
            available.first {
                normalized($0).caseInsensitiveCompare(preferredLanguage) == .orderedSame
            }
        }.map(normalized).first
    }

    private static func languageCode(for identifier: String) -> String? {
        Locale(identifier: identifier).language.languageCode?.identifier.lowercased()
    }
}
