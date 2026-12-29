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
}
