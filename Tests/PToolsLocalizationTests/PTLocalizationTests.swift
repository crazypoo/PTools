//
//  PTLocalizationTests.swift
//  PTools
//
//  Foundation-only consumer checks for PT601-V12's resource owner.
//

import XCTest
@testable import PToolsLocalization

final class PTLocalizationTests: XCTestCase {
    private final class MemoryPersistence: PTLocalizationPersistence, @unchecked Sendable {
        private let lock = NSLock()
        private var value: String?

        init(value: String? = nil) {
            self.value = value
        }

        func loadLanguage() -> String? {
            lock.lock()
            defer { lock.unlock() }
            return value
        }

        func saveLanguage(_ language: String) {
            lock.lock()
            defer { lock.unlock() }
            value = language
        }
    }

    func testSupportedLanguagesAreStableAndOrdered() {
        XCTAssertEqual(
            PTLocalizationCore.supportedLanguages,
            ["en", "es", "zh-Hans", "zh-Hant", "zh-HK"]
        )
    }

    func testSelectableLanguagesPreferTheHostInventory() {
        XCTAssertEqual(
            PTLocalizationCore.selectableLanguages(
                hostAvailable: ["Base", "en"],
                libraryAvailable: PTLocalizationCore.supportedLanguages
            ),
            ["en"]
        )
        XCTAssertEqual(
            PTLocalizationCore.selectableLanguages(
                hostAvailable: ["en", "ja", "km"],
                libraryAvailable: PTLocalizationCore.supportedLanguages
            ),
            ["en", "ja", "km"]
        )
    }

    func testResourceLanguagesRemainSeparateForStandalonePreview() {
        XCTAssertEqual(
            PTLocalizationCore.selectableLanguages(
                hostAvailable: [],
                libraryAvailable: PTLocalizationCore.supportedLanguages
            ),
            PTLocalizationCore.supportedLanguages
        )
        XCTAssertEqual(
            PTLocalizationCore.supportedLanguages,
            ["en", "es", "zh-Hans", "zh-Hant", "zh-HK"]
        )
    }

    func testChineseFallbackIsExplicit() {
        let available = PTLocalizationCore.supportedLanguages
        XCTAssertEqual(PTLocalizationCore.matchingLanguage("zh-TW", available: available), "zh-Hant")
        XCTAssertEqual(PTLocalizationCore.matchingLanguage("zh-Hant-TW", available: available), "zh-Hant")
        XCTAssertEqual(PTLocalizationCore.matchingLanguage("zh-HK", available: available), "zh-HK")
        XCTAssertEqual(PTLocalizationCore.matchingLanguage("zh-Hans-CN", available: available), "zh-Hans")
        XCTAssertEqual(PTLocalizationCore.matchingLanguage("zh-CN", available: available), "zh-Hans")
        XCTAssertEqual(PTLocalizationCore.matchingLanguage("zh", available: available), "zh-Hans")
    }

    func testTypedKeyRetainsCatalogIdentity() {
        let key: PTLocalizationKey = "PT Button cancel"
        XCTAssertEqual(key.rawValue, "PT Button cancel")
    }

    func testCatalogBundleIsOwnedByThisModule() {
        XCTAssertTrue(PTLocalizationResourceBundle.bundle.path(forResource: "Localizable", ofType: "xcstrings") != nil
            || PTLocalizationResourceBundle.bundle.localizations.contains("en"))
    }

    func testServiceKeepsRevisionStableForSameLanguage() {
        let service = PTLocalizationService.shared
        let first = service.commit(language: "en")
        let second = service.commit(language: "en")
        XCTAssertEqual(first, second)

        let changed = service.commit(language: "zh-Hans")
        XCTAssertGreaterThanOrEqual(changed.revision, first.revision)
        XCTAssertEqual(changed.language, "zh-Hans")
    }

    func testServiceResolvesRegionalFallbackAndTypedFormatting() {
        let service = PTLocalizationService.shared
        _ = service.commit(language: "zh-TW")
        XCTAssertEqual(service.snapshot.language, "zh-Hant")

        let key: PTLocalizationKey = "Found %d results"
        let value = service.formatted(key, fallback: "Found %d results", arguments: 3)
        XCTAssertFalse(value.isEmpty)
    }

    func testServiceSupportsPluralFormattingBoundary() {
        let service = PTLocalizationService.shared
        _ = service.commit(language: "en")
        let key: PTLocalizationKey = "Found %d results"
        XCTAssertEqual(service.localizedPlural(key, count: 2, fallback: "Found %d results"), "Found 2 results")
    }

    func testInjectedPersistenceIsLoadedAndCommittedWithSnapshot() {
        let persistence = MemoryPersistence(value: "es")
        let service = PTLocalizationService(
            persistence: persistence,
            initialLanguage: "en"
        )

        XCTAssertEqual(service.snapshot.language, "es")
        let first = service.snapshot
        let changed = service.commit(language: "zh-TW")
        XCTAssertEqual(changed.language, "zh-Hant")
        XCTAssertEqual(persistence.loadLanguage(), "zh-Hant")
        XCTAssertEqual(changed.revision, first.revision + 1)
        XCTAssertEqual(service.snapshot.locale.identifier, "zh-Hant")
    }

    func testHostLanguagesAreNotReplacedByLibraryLanguages() {
        let service = PTLocalizationService(
            persistence: MemoryPersistence(),
            initialLanguage: "ja",
            availableLanguages: PTLocalizationCore.supportedLanguages,
            hostAvailableLanguages: ["en", "ja", "km"]
        )

        XCTAssertEqual(service.snapshot.language, "ja")

        let committed = service.commit(
            language: "km",
            hostAvailableLanguages: ["en", "ja", "km"]
        )
        XCTAssertEqual(committed.language, "km")
        XCTAssertEqual(service.snapshot.language, "km")
    }

    func testInvalidHostLanguageUsesTheHostFallbackPolicy() {
        let service = PTLocalizationService(
            persistence: MemoryPersistence(),
            initialLanguage: "missing",
            availableLanguages: PTLocalizationCore.supportedLanguages,
            hostAvailableLanguages: ["ja", "km"]
        )

        XCTAssertEqual(service.snapshot.language, "ja")
        XCTAssertEqual(
            service.commit(
                language: "missing",
                hostAvailableLanguages: ["ja", "km"]
            ).language,
            "ja"
        )
    }

    func testServiceDoesNotTreatAKeyEqualTranslationAsMissing() {
        let service = PTLocalizationService(
            persistence: MemoryPersistence(value: "en"),
            initialLanguage: "en"
        )

        XCTAssertEqual(service.localized("Cancel", fallback: "fallback-value"), "Cancel")
        XCTAssertEqual(service.localized("Missing PT601 key", fallback: "fallback-value"), "fallback-value")
    }
}
