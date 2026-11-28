import Foundation
import XCTest
@testable import PToolsBluetooth

final class PTBluetoothRequestRegistryTests: XCTestCase {
    func testDuplicateRequestDoesNotReplaceExistingContinuation() {
        var registry = PTBluetoothRequestRegistry<Int>()
        let original = UUID(), duplicate = UUID()
        XCTAssertTrue(registry.insert(1, key: "peer|write", token: original))
        XCTAssertFalse(registry.insert(2, key: "peer|write", token: duplicate))
        XCTAssertTrue(registry.matches(key: "peer|write", token: original))
        XCTAssertFalse(registry.matches(key: "peer|write", token: duplicate))
        XCTAssertEqual(registry.removeValue(forKey: "peer|write"), 1)
        XCTAssertNil(registry.removeValue(forKey: "peer|write"))
    }

    func testOldTimerCannotMatchReusedKey() {
        var registry = PTBluetoothRequestRegistry<Int>()
        let old = UUID(), new = UUID()
        XCTAssertTrue(registry.insert(1, key: "peer|read", token: old))
        XCTAssertEqual(registry.removeValue(forKey: "peer|read"), 1)
        XCTAssertTrue(registry.insert(2, key: "peer|read", token: new))
        XCTAssertFalse(registry.matches(key: "peer|read", token: old))
        XCTAssertTrue(registry.matches(key: "peer|read", token: new))
        XCTAssertEqual(registry["peer|read"], 2)
    }

    func testIndependentOperationsRemainIndependent() {
        var registry = PTBluetoothRequestRegistry<Int>()
        let first = UUID(), second = UUID()
        XCTAssertTrue(registry.insert(10, key: "a|read", token: first))
        XCTAssertTrue(registry.insert(20, key: "b|read", token: second))
        XCTAssertEqual(registry.removeValue(forKey: "a|read"), 10)
        XCTAssertTrue(registry.matches(key: "b|read", token: second))
        XCTAssertEqual(registry.values, [20])
    }

    func testUUIDNormalizationAndCodableSystemState() throws {
        let uuid = PTBluetoothUUID(rawValue: "8d7e0001-6b5a-4c99-a110-4e454f4e0001")
        XCTAssertEqual(uuid.rawValue, "8D7E0001-6B5A-4C99-A110-4E454F4E0001")
        let state = PTBluetoothSystemState.poweredOff
        XCTAssertEqual(try JSONDecoder().decode(PTBluetoothSystemState.self, from: JSONEncoder().encode(state)), state)
    }
}


extension PTBluetoothRequestRegistryTests {
    func testRSSICallbackFenceDrainsLateCallbackBeforeNextRequest() {
        var fence = PTRSSICallbackFence()
        XCTAssertTrue(fence.start("a"))
        XCTAssertTrue(fence.contains("a"))
        // Timeouts/cancellations release the continuation but retain the callback fence.
        XCTAssertFalse(fence.start("a"))
        XCTAssertTrue(fence.start("b"))
        XCTAssertTrue(fence.consume("a"))
        XCTAssertFalse(fence.consume("a"))
        XCTAssertTrue(fence.start("a"))
        fence.invalidate("a")
        XCTAssertFalse(fence.contains("a"))
        XCTAssertTrue(fence.contains("b"))
    }
}
