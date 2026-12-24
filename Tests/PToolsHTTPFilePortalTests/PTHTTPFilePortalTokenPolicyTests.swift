import Foundation
import XCTest
@testable import PToolsHTTPFilePortal

final class PTHTTPFilePortalTokenPolicyTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_000_000)

    func testAcceptsGeneratedLengthTokenWithinLifetime() {
        let token = String(repeating: "a", count: PTHTTPFilePortalTokenPolicy.minimumByteCount)
        XCTAssertTrue(PTHTTPFilePortalTokenPolicy.isValid(token,
                                                         expiresAt: now.addingTimeInterval(60),
                                                         now: now))
    }

    func testRejectsMissingExpiredAndOverBudgetTokens() {
        XCTAssertFalse(PTHTTPFilePortalTokenPolicy.isValid("", expiresAt: now.addingTimeInterval(60), now: now))
        XCTAssertFalse(PTHTTPFilePortalTokenPolicy.isValid(String(repeating: "a", count: 32),
                                                          expiresAt: now,
                                                          now: now))
        XCTAssertFalse(PTHTTPFilePortalTokenPolicy.isValid(String(repeating: "a", count: PTHTTPFilePortalTokenPolicy.maximumByteCount + 1),
                                                          expiresAt: now.addingTimeInterval(60),
                                                          now: now))
        XCTAssertFalse(PTHTTPFilePortalTokenPolicy.isValid(String(repeating: "a", count: 32),
                                                          expiresAt: now.addingTimeInterval(PTHTTPFilePortalTokenPolicy.maximumLifetime + 1),
                                                          now: now))
    }

    func testRejectsTokensThatCannotBePlacedInARestrictedCookie() {
        XCTAssertFalse(PTHTTPFilePortalTokenPolicy.isValid(String(repeating: "a", count: 31) + "=",
                                                          expiresAt: now.addingTimeInterval(60),
                                                          now: now))
        XCTAssertFalse(PTHTTPFilePortalTokenPolicy.isValid(String(repeating: "a", count: 31) + ";x",
                                                          expiresAt: now.addingTimeInterval(60),
                                                          now: now))
        XCTAssertTrue(PTHTTPFilePortalTokenPolicy.isValid(String(repeating: "a", count: 31) + "-",
                                                         expiresAt: now.addingTimeInterval(60),
                                                         now: now))
    }

    func testConstantTimeComparatorHandlesDifferentLengthsWithoutNarrowing() {
        let longToken = String(repeating: "x", count: 1_024)
        XCTAssertTrue(PTHTTPFilePortalTokenPolicy.constantTimeEqual(longToken, longToken))
        XCTAssertFalse(PTHTTPFilePortalTokenPolicy.constantTimeEqual(longToken, "x"))
        XCTAssertFalse(PTHTTPFilePortalTokenPolicy.constantTimeEqual(longToken,
                                                                     String(repeating: "y", count: 1_024)))
    }
}
