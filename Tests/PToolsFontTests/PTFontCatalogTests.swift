// English: Verify the generated canonical font catalog.
// Español: Verifica el catálogo canónico de fuentes generado.
// 中文：验证生成的规范字体目录。

import XCTest
@testable import PToolsFontCatalogCore

@MainActor
final class PTFontCatalogTests: XCTestCase {
    func testCatalogHasUniqueNames() {
        let fonts = PTFontCatalog.allFonts
        XCTAssertFalse(fonts.isEmpty)
        XCTAssertEqual(Set(fonts.map(\.postScriptName)).count, fonts.count)
        XCTAssertTrue(fonts.allSatisfy { !$0.familyName.isEmpty })
    }

    func testFamilyAndPostScriptLookupUseTheSameCatalog() {
        let knownFont = PTFont.pingFangSCRegular
        XCTAssertEqual(PTFontCatalog.font(named: knownFont.postScriptName), knownFont)
        XCTAssertTrue(PTFontCatalog.fonts(family: knownFont.familyName).contains(knownFont))
        XCTAssertTrue(PTFontCatalog.contains(postScriptName: knownFont.postScriptName))
    }

}
