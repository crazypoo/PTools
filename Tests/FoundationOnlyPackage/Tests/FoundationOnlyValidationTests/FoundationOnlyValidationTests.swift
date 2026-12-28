import Foundation
import XCTest
import PToolsCore
import PToolsDate
import PToolsLogging
import PToolsModelCore
import PToolsNetworkCore
import PToolsNetworkModelCore
import PToolsVariantCore

// PTJSONValue is owned by PToolsModelCore. PToolsCore keeps a compatibility
// alias for legacy clients, so this fixture must qualify the canonical owner
// instead of depending on import order.
private typealias FoundationJSONValue = PToolsModelCore.PTJSONValue

final class FoundationOnlyValidationTests: XCTestCase {
    func testFoundationProductsCanBeBuiltWithoutUIKitGraph() {
        XCTAssertTrue(String(describing: PTDateContext.self).isEmpty == false)
        XCTAssertTrue(String(describing: FoundationJSONValue.self).isEmpty == false)
        XCTAssertTrue(String(describing: PTNetworkTransportRequest.self).isEmpty == false)
        XCTAssertTrue(String(describing: PTVariant.self).isEmpty == false)
    }

    func testFoundationValuesRoundTripAndRejectMalformedInput() throws {
        let value = try FoundationJSONValue(jsonString: #"{"count":42,"items":[true,"ok"]}"#)
        XCTAssertEqual(try value.jsonString(), #"{"count":42,"items":[true,"ok"]}"#)

        XCTAssertThrowsError(try FoundationJSONValue(jsonString: #"{"count":01}"#))
        XCTAssertThrowsError(try FoundationJSONValue(data: Data(repeating: 0x20, count: 32),
                                                     limits: PTModelLimits(maxInputBytes: 16)))
    }

    func testFoundationTransportClampsTimeoutAndPreservesRequestContract() throws {
        let request = PTNetworkTransportRequest(
            url: try XCTUnwrap(URL(string: "https://example.com/api")),
            method: " post ",
            timeout: .infinity)
        XCTAssertEqual(request.method, "POST")
        XCTAssertEqual(request.timeout, PTNetworkTransportRequest.maximumSupportedTimeout)
        XCTAssertEqual(request.url.host, "example.com")
    }

    func testDateContextNormalizesCalendarAndVariantSelectionIsDeterministic() {
        let context = PTDateContext.posixUTC
        XCTAssertEqual(context.timeZone.secondsFromGMT(), 0)
        XCTAssertEqual(context.locale.identifier, "en_US_POSIX")

        let variant = PTVariant(rawKey: "color:red;size:m",
                                optionIDs: [0: "red", 1: "m"],
                                identifier: "sku-1",
                                price: 12.5,
                                stock: 3)
        var engine = PTVariantSelectionEngine(
            levels: [0, 1],
            options: [PTVariantOption(level: 0, id: "red"), PTVariantOption(level: 1, id: "m")],
            variants: [variant])
        let snapshot = engine.select(level: 0, optionID: "red")
        XCTAssertEqual(snapshot.matchedVariant, nil)
        XCTAssertEqual(snapshot.candidates, [variant])
        XCTAssertEqual(PTVariantSelectionEngine.keyTokens(from: variant.rawKey), ["color:red", "size:m"])
    }
}
