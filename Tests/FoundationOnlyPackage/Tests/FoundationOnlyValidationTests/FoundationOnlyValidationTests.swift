import XCTest
import PToolsCore
import PToolsDate
import PToolsLogging
import PToolsModelCore
import PToolsNetworkCore
import PToolsNetworkModelCore
import PToolsVariantCore

final class FoundationOnlyValidationTests: XCTestCase {
    func testFoundationProductsCanBeBuiltWithoutUIKitGraph() {
        XCTAssertTrue(String(describing: PTDateContext.self).isEmpty == false)
        XCTAssertTrue(String(describing: PTJSONValue.self).isEmpty == false)
        XCTAssertTrue(String(describing: PTNetworkTransportRequest.self).isEmpty == false)
        XCTAssertTrue(String(describing: PTVariant.self).isEmpty == false)
    }
}
