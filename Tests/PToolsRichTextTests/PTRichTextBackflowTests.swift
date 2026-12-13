import XCTest
@testable import PToolsCore
@testable import PToolsUIFoundation

final class PTRichTextBackflowTests: XCTestCase {
    func testPureHTMLParserStripsExecutableContentAndDecodesEntities() {
        let value = PTRichTextHTMLParser.plainText(from: "<p>Hello&nbsp;<b>world</b></p><script>alert(1)</script>&#x1F30A;")

        XCTAssertEqual(value, "Hello world\n🌊")
    }

    @MainActor
    func testHTMLImportIsUsableFromOneMainActorEntryPointAndHasEmptyPolicy() async {
        let success = await PTRichTextHTMLImporter.convert("<p>hello <strong>world</strong></p>")
        XCTAssertEqual(success.state, .success)
        XCTAssertEqual(success.richText.plainText, "hello world")

        let empty = await PTRichTextHTMLImporter.convert("<script>only code</script>")
        XCTAssertEqual(empty.state, .empty)
        XCTAssertTrue(empty.richText.isEmpty)
    }

    @MainActor
    func testRichTextCacheHonorsTTLAndDistinctRenderDimensions() {
        var clock = Date(timeIntervalSince1970: 1_000)
        let cache = PTRichTextCache(policy: PTCachePolicy(countLimit: 4,
                                                          costLimit: 1024,
                                                          expiration: 10,
                                                          namespace: "test"),
                                     now: { clock })
        let firstContext = PTRichTextRenderContext(fontSignature: "body-14",
                                                    themeIdentifier: "light",
                                                    localeIdentifier: "en_US",
                                                    constrainedWidth: 100,
                                                    displayScale: 2,
                                                    contentSizeCategory: "M")
        let secondContext = PTRichTextRenderContext(fontSignature: "body-14",
                                                     themeIdentifier: "dark",
                                                     localeIdentifier: "en_US",
                                                     constrainedWidth: 100,
                                                     displayScale: 2,
                                                     contentSizeCategory: "M")
        let firstKey = PTRichTextCacheKey(contentHash: "same", context: firstContext)
        let secondKey = PTRichTextCacheKey(contentHash: "same", context: secondContext)
        cache.insert(NSAttributedString(string: "light"), for: firstKey)

        XCTAssertNotNil(cache.value(for: firstKey))
        XCTAssertNil(cache.value(for: secondKey))
        clock = clock.addingTimeInterval(11)
        XCTAssertNil(cache.value(for: firstKey))
    }

    @MainActor
    func testMeasurementKeyIncludesWidthAndScale() {
        let text = PTRichText("a long piece of text that must wrap")
        let first = text.measuredSize(constrainedTo: CGSize(width: 80, height: 200),
                                      context: PTRichTextRenderContext(fontSignature: "system",
                                                                       constrainedWidth: 80,
                                                                       displayScale: 2,
                                                                       contentSizeCategory: "M"))
        let second = text.measuredSize(constrainedTo: CGSize(width: 240, height: 200),
                                       context: PTRichTextRenderContext(fontSignature: "system",
                                                                        constrainedWidth: 240,
                                                                        displayScale: 3,
                                                                        contentSizeCategory: "M"))
        XCTAssertGreaterThanOrEqual(first.height, second.height)
    }
}
