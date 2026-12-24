import Foundation
import XCTest
import PToolsCore
import PToolsModelCore
import PToolsNetworkCore
import PToolsNetworkModelCore
@testable import PooToolsNetwork

final class PTNetworkPhaseDTests: XCTestCase {
    func testExecutorCanUseExplicitHeadlessTransportSeam() async throws {
        let transport = PTPhaseDTransport()
        let executor = PTNetworkExecutor(network: Network(), transport: transport)
        let request = PTNetworkRequest(url: try XCTUnwrap(URL(string: "https://example.com/headless")))
        let response = try await executor.execute(request)

        XCTAssertEqual(response.statusCode, 200)
        XCTAssertEqual(response.data, Data("headless".utf8))
        let count = await transport.requestCount
        XCTAssertEqual(count, 1)
    }

    func testPublicRequestIdentityIsStableAndProtectsCredentials() throws {
        var first = URLRequest(url: try XCTUnwrap(URL(string: "https://example.com/items")))
        first.httpMethod = "post"
        first.httpBody = Data(#"{"b":2,"a":1}"#.utf8)
        first.setValue("account-a", forHTTPHeaderField: "token")
        first.setValue("nonce-1", forHTTPHeaderField: "X-Request-Nonce")

        var second = first
        second.httpBody = Data(#"{"a":1,"b":2}"#.utf8)
        second.setValue("nonce-2", forHTTPHeaderField: "X-Request-Nonce")

        let firstIdentity = PTNetworkRequestIdentity(request: first,
                                                     responseTypeName: "Fixture",
                                                     ignoringHeaders: ["X-Request-Nonce"])
        let secondIdentity = PTNetworkRequestIdentity(request: second,
                                                      responseTypeName: "Fixture",
                                                      ignoringHeaders: ["X-Request-Nonce"])
        XCTAssertEqual(firstIdentity, secondIdentity)

        var otherAccount = second
        otherAccount.setValue("account-b", forHTTPHeaderField: "token")
        XCTAssertNotEqual(firstIdentity,
                          PTNetworkRequestIdentity(request: otherAccount,
                                                   responseTypeName: "Fixture",
                                                   ignoringHeaders: ["X-Request-Nonce"]))
    }

    func testExactAndCoreJSONBridgesRemainExplicit() throws {
        let data = Data(#"{"value":9007199254740993,"fraction":1.25}"#.utf8)
        let exact = try PTNetworkJSONValueBridge.decodeExact(data)
        let core = try PTNetworkJSONValueBridge.decodeCore(data)
        let exactData = try PTNetworkJSONValueBridge.encodeExact(exact)
        let coreData = try PTNetworkJSONValueBridge.encodeCore(core)
        XCTAssertFalse(exactData.isEmpty)
        XCTAssertFalse(coreData.isEmpty)
        XCTAssertNotEqual(exactData, Data())
    }
}

private actor PTPhaseDTransport: PTNetworkTransport {
    private(set) var requestCount = 0

    func send(_ request: PTNetworkTransportRequest) async throws -> PTNetworkTransportResponse {
        requestCount += 1
        return PTNetworkTransportResponse(request: request,
                                          url: request.url,
                                          statusCode: 200,
                                          headers: ["Content-Type": "text/plain"],
                                          data: Data("headless".utf8))
    }
}
