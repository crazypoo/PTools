import XCTest
@testable import PToolsApplicationLinks

@MainActor
final class PTApplicationLinksContractTests: XCTestCase {
    func testBuiltInCatalogHasNoStructuralIssues() {
        XCTAssertTrue(PTApplicationCatalog.validationIssues.isEmpty,
                      "catalog issues: \(PTApplicationCatalog.validationIssues)")
    }

    func testRouterKeepsNativeThenWebFallbackOrder() {
        let caller = PTRecordingApplicationCaller { url in
            url.scheme == "https"
        }
        let router = PTApplicationLinkRouter(caller: caller)
        let request = PTApplicationLinkRequest(
            application: PTApplicationDescriptor(
                identifier: "demo",
                scheme: "demo:",
                fallbackURL: "https://example.com/"),
            nativePath: .init(pathComponents: ["open"]),
            webPath: .init(pathComponents: ["fallback"], queryParameters: ["q": "hello world"]))

        XCTAssertTrue(router.open(request))
        XCTAssertEqual(caller.openedURLs.last?.absoluteString,
                       "https://example.com/fallback?q=hello%20world")
    }
}
