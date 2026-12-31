import XCTest
@testable import ptools

final class PTCollectionV3ClosureTests: XCTestCase {
    func testLoadMoreTokenSeparatesGenerationAndRequestIdentity() {
        let first = PTCollectionLoadMoreToken(generation: 7, modelRevision: 11)
        let retry = PTCollectionLoadMoreToken(generation: 7, modelRevision: 11)
        let nextPage = PTCollectionLoadMoreToken(generation: 8, modelRevision: 11)

        XCTAssertNotEqual(first, retry)
        XCTAssertNotEqual(first, nextPage)
        XCTAssertEqual(first.generation, retry.generation)
        XCTAssertEqual(first.modelRevision, retry.modelRevision)
    }

    func testRefreshTokenKeepsUnderlyingControlTokensInOneReceipt() {
        let header = PTRefreshToken(generation: 3)
        let footer = PTRefreshToken(generation: 4)
        let receipt = PTCollectionRefreshToken(generation: 9,
                                               modelRevision: 21,
                                               headerToken: header,
                                               footerToken: footer)

        XCTAssertEqual(receipt.headerToken, header)
        XCTAssertEqual(receipt.footerToken, footer)
        XCTAssertNil(receipt.autoFooterToken)
        XCTAssertEqual(receipt.generation, 9)
        XCTAssertEqual(receipt.modelRevision, 21)
    }
}
