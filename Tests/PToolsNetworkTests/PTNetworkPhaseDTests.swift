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

    func testInjectedTransportUsesExplicit304PolicyAndTypedHTTPFailures() async throws {
        let request = PTNetworkRequest(url: try XCTUnwrap(URL(string: "https://example.com/cache")))
        let cached = PTNetworkExecutor(network: Network(),
                                       transport: PTPhaseDTransport(statusCode: 304,
                                                                    payload: Data("cached".utf8)))
        let response = try await cached.execute(request)
        XCTAssertEqual(response.statusCode, 304)
        XCTAssertEqual(response.data, Data("cached".utf8))

        let unavailable = PTNetworkExecutor(network: Network(),
                                            transport: PTPhaseDTransport(statusCode: 503,
                                                                         payload: Data("busy".utf8)))
        do {
            _ = try await unavailable.execute(request)
            XCTFail("A non-success status must not be returned as a successful response")
        } catch let error as PTNetworkError {
            guard case .httpStatus(let code, let body) = error else {
                return XCTFail("Unexpected typed network error: \(error)")
            }
            XCTAssertEqual(code, 503)
            XCTAssertEqual(body, Data("busy".utf8))
        }
    }

    func testRetryPolicyBoundsMalformedDurationsAndLargeAttempts() {
        let policy = PTRetryPolicy(maxAttempts: Int.max,
                                   baseDelay: .infinity,
                                   maxDelay: .nan,
                                   jitterRatio: .infinity)
        let delay = policy.delay(for: Int.max,
                                 retryAfter: .infinity,
                                 isExpensive: false)
        XCTAssertTrue(delay.isFinite)
        XCTAssertGreaterThanOrEqual(delay, 0)
        XCTAssertLessThanOrEqual(delay, PTRetryPolicy.maximumSupportedDelay)
        XCTAssertEqual(PTRetryPolicy.milliseconds(from: .infinity), 0)
    }

    func testTransportErrorMappingPreservesCancellationTimeoutAndStatus() {
        XCTAssertEqual(PTNetworkError.typed(from: PTNetworkTransportError.cancelled), .cancelled)
        XCTAssertEqual(PTNetworkError.typed(from: PTNetworkTransportError.timedOut), .timeout)
        XCTAssertEqual(PTNetworkError.typed(from: PTNetworkTransportError.httpStatus(code: 429, body: nil)),
                       .httpStatus(code: 429, body: nil))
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

    func testIdentityControlsCannotIgnoreProtectedHeadersAndCanonicalLogsAreRedacted() throws {
        var request = URLRequest(url: try XCTUnwrap(URL(string: "https://example.com/items?private=1")))
        request.httpMethod = "POST"
        request.httpBody = Data(#"{"secret":"payload"}"#.utf8)
        request.setValue("account-a", forHTTPHeaderField: "token")
        request.setValue("en", forHTTPHeaderField: "language")
        request.setValue("nonce-a", forHTTPHeaderField: "X-Request-Nonce")

        let first = PTNetworkRequestIdentity(request: request,
                                             responseTypeName: "Fixture",
                                             ignoringHeaders: ["X-Request-Nonce", "token", "language"])
        var secondRequest = request
        secondRequest.setValue("account-b", forHTTPHeaderField: "token")
        secondRequest.setValue("zh", forHTTPHeaderField: "language")
        let second = PTNetworkRequestIdentity(request: secondRequest,
                                              responseTypeName: "Fixture",
                                              ignoringHeaders: ["X-Request-Nonce", "token", "language"])

        XCTAssertNotEqual(first, second)
        XCTAssertFalse(first.canonicalRepresentation.contains("account-a"))
        XCTAssertFalse(first.canonicalRepresentation.contains("payload"))
        XCTAssertFalse(first.canonicalRepresentation.contains("private=1"))
        let reflected = String(reflecting: first)
        XCTAssertFalse(reflected.contains("https://example.com"))
        XCTAssertFalse(reflected.contains("account-a"))
        XCTAssertFalse(reflected.contains("payload"))
        XCTAssertEqual(first.urlDigest.count, 64)
        XCTAssertEqual(first.digest.count, 64)
    }

    func testStreamBodyIdentityIsOpaqueAndNotReplaySafe() throws {
        var request = URLRequest(url: try XCTUnwrap(URL(string: "https://example.com/stream")))
        request.httpBodyStream = InputStream(data: Data(repeating: 7, count: 16))
        let identity = PTNetworkRequestIdentity(request: request)
        XCTAssertFalse(identity.isReplaySafe)
        XCTAssertEqual(identity.bodyDigest.count, 64)
        XCTAssertNotEqual(identity,
                          PTNetworkRequestIdentity(request: request))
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
    private let statusCode: Int
    private let payload: Data

    init(statusCode: Int = 200, payload: Data = Data("headless".utf8)) {
        self.statusCode = statusCode
        self.payload = payload
    }

    func send(_ request: PTNetworkTransportRequest) async throws -> PTNetworkTransportResponse {
        requestCount += 1
        return PTNetworkTransportResponse(request: request,
                                          url: request.url,
                                          statusCode: statusCode,
                                          headers: ["Content-Type": "text/plain"],
                                          data: payload)
    }
}
