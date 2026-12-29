//
//  PTLocalizationTests.swift
//  PTools
//
//  Foundation-only consumer checks for PT601-V12's resource owner.
//

import XCTest
@testable import PToolsLocalization

final class PTLocalizationTests: XCTestCase {
    func testSupportedLanguagesAreStableAndOrdered() {
        XCTAssertEqual(
            PTLocalizationCore.supportedLanguages,
            ["en", "es", "zh-Hans", "zh-Hant", "zh-HK"]
        )
    }

    func testChineseFallbackIsExplicit() {
        let available = PTLocalizationCore.supportedLanguages
        XCTAssertEqual(PTLocalizationCore.matchingLanguage("zh-TW", available: available), "zh-HK")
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
        XCTAssertEqual(service.snapshot.language, "zh-HK")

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
}
