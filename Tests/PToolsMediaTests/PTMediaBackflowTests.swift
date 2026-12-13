import AVFoundation
import XCTest
@testable import PToolsCore
@testable import ptools
@testable import PooToolsMediaViewer

@MainActor
final class PTMediaBackflowTests: XCTestCase {
    func testConfigurationSnapshotOwnsArraysAndCallbacks() {
        let configuration = PTMediaBrowserConfig()
        var callbackCount = 0
        configuration.moreActionEX = ["first"]
        configuration.moreActionCallbacks = [{ _, _ in callbackCount += 1 }]

        let snapshot = configuration.makeSnapshot()
        configuration.moreActionEX.append("second")
        configuration.moreActionCallbacks.removeAll()

        XCTAssertEqual(snapshot.moreActionEX, ["first"])
        XCTAssertEqual(snapshot.moreActionCallbacks.count, 1)
        snapshot.moreActionCallbacks[0](0, nil)
        XCTAssertEqual(callbackCount, 1)
    }

    func testPlaybackOwnerTransferIsIdempotentAndDoesNotReleaseTransferredOwner() {
        let scope = PTMediaResourceScope()
        let player = AVPlayer()
        guard let resourceID = scope.track(player: player,
                                            owner: .browser(scope.identifier)) else {
            return XCTFail("resource scope rejected a live player")
        }

        let browser = PTMediaPlaybackOwner.browser(scope.identifier)
        let fullScreen = PTMediaPlaybackOwner.fullScreen(scope.identifier)
        XCTAssertTrue(scope.ownership.transfer(resourceID: resourceID,
                                               from: browser,
                                               to: fullScreen))
        XCTAssertTrue(scope.ownership.transfer(resourceID: resourceID,
                                               from: browser,
                                               to: fullScreen))
        XCTAssertFalse(scope.ownership.release(resourceID: resourceID, owner: browser))
        XCTAssertEqual(scope.ownership.owner(of: resourceID), fullScreen)
        XCTAssertTrue(scope.ownership.release(resourceID: resourceID, owner: fullScreen))
    }

    func testTemporaryLeaseDoesNotReportAnActiveConcurrentOwnerAsOrphan() async {
        let store = PTTemporaryResourceLeaseStore()
        let url = URL(fileURLWithPath: "/tmp/ptools-media-test.mp4")
        let start = Date(timeIntervalSince1970: 100)
        let first = UUID()
        let second = UUID()

        _ = await store.acquire(url: url, ownerID: first, ttl: 10, now: start)
        _ = await store.acquire(url: url, ownerID: second, ttl: 20, now: start)
        let firstReap = await store.reapExpired(now: start.addingTimeInterval(11))
        let secondReap = await store.reapExpired(now: start.addingTimeInterval(21))
        XCTAssertTrue(firstReap.isEmpty)
        XCTAssertEqual(secondReap, [url])
    }
}
