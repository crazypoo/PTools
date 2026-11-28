import Foundation
import XCTest
@testable import PooToolsMotion

final class PTDeviceMotionSessionTests: XCTestCase {
    func testCalibrationIdentityAndNormalization() {
        let reference = PTDeviceMotionQuaternion(x: 1, y: 2, z: 3, w: 4)
        let relative = reference.relative(to: reference)
        XCTAssertEqual(relative.x, 0, accuracy: 1e-10)
        XCTAssertEqual(relative.y, 0, accuracy: 1e-10)
        XCTAssertEqual(relative.z, 0, accuracy: 1e-10)
        XCTAssertEqual(abs(relative.w), 1, accuracy: 1e-10)
        XCTAssertEqual(PTDeviceMotionQuaternion(x: 0, y: 0, z: 0, w: 0).normalized, .identity)
    }

    func testQuarterTurnAndEulerWrap() {
        let angle = Double.pi / 4
        let q = PTDeviceMotionQuaternion(x: sin(angle), y: 0, z: 0, w: cos(angle))
        XCTAssertEqual(q.eulerDegrees.x, 90, accuracy: 1e-8)
        let a = 179 * Double.pi / 360
        let b = -179 * Double.pi / 360
        let ref = PTDeviceMotionQuaternion(x: 0, y: 0, z: sin(a), w: cos(a))
        let value = PTDeviceMotionQuaternion(x: 0, y: 0, z: sin(b), w: cos(b))
        XCTAssertEqual(value.relative(to: ref).eulerDegrees.z, 2, accuracy: 1e-8)
    }

    func testConfigurationBounds() {
        XCTAssertTrue(PTDeviceMotionConfiguration(sampleRate: 30).isValid)
        XCTAssertTrue(PTDeviceMotionConfiguration(sampleRate: 60).isValid)
        XCTAssertFalse(PTDeviceMotionConfiguration(sampleRate: 0).isValid)
        XCTAssertFalse(PTDeviceMotionConfiguration(sampleRate: .infinity).isValid)
        XCTAssertFalse(PTDeviceMotionConfiguration(sampleRate: 121).isValid)
    }

    @MainActor
    func testInvalidStartAndIdempotentStop() {
        let session = PTDeviceMotionSession()
        XCTAssertThrowsError(try session.start(configuration: .init(sampleRate: 0))) {
            XCTAssertEqual($0 as? PTDeviceMotionSessionError, .invalidConfiguration)
        }
        session.stop()
        session.stop()
        XCTAssertFalse(session.isRunning)
        XCTAssertNil(session.latestSample)
    }
}
