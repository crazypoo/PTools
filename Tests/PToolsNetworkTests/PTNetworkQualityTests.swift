import Foundation
import XCTest
import Alamofire
import PToolsCore
import PToolsNetworkModelCore
@testable import PooToolsNetwork

// English: This test-only URLProtocol wrapper crosses GCD's callback boundary and owns no production state.
// Español: Este wrapper URLProtocol solo de pruebas cruza el límite de callbacks de GCD y no posee estado de producción.
// 中文：这个仅用于测试的 URLProtocol 包装器会跨越 GCD 回调边界，但不持有生产状态。
final class PTNetworkFixtureURLProtocol: URLProtocol, @unchecked Sendable {
    // English: Keep cancellation state local to each URLProtocol fixture instance.
    // Español: Mantiene el estado de cancelación local a cada instancia del fixture URLProtocol.
    // 中文：让取消状态只属于当前 URLProtocol 夹具实例。
    private var didStopLoading = false

    override class func canInit(with request: URLRequest) -> Bool {
        request.url?.scheme == "ptfixture"
    }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }

    override func startLoading() {
        guard let url = request.url else {
            client?.urlProtocol(self, didFailWithError: PTNetworkFixtureError.invalidURL)
            return
        }
        if url.path == "/identity",
           (request.value(forHTTPHeaderField: PTRequestIdentityPolicy.metadataHeader) != nil ||
            request.value(forHTTPHeaderField: "X-Request-Nonce") != "nonce-123") {
            client?.urlProtocol(self, didFailWithError: PTNetworkFixtureError.invalidURL)
            return
        }
        let response = HTTPURLResponse(url: url,
                                       statusCode: 200,
                                       httpVersion: nil,
                                       headerFields: ["Content-Type": "application/json"])
        let send: @Sendable () -> Void = { [weak self] in
            guard let self, !self.didStopLoading else { return }
            let data = Data(#"{"code":200,"msg":"ok","value":7}"#.utf8)
            if let response = response {
                self.client?.urlProtocol(self,
                                         didReceive: response,
                                         cacheStoragePolicy: .notAllowed)
            }
            self.client?.urlProtocol(self, didLoad: data)
            self.client?.urlProtocolDidFinishLoading(self)
        }
        if url.path == "/cancel" {
            DispatchQueue.global().asyncAfter(deadline: .now() + 0.25, execute: send)
        } else {
            send()
        }
    }

    override func stopLoading() {
        didStopLoading = true
    }
}

enum PTNetworkFixtureError: Error {
    case invalidURL
}

actor PTNetworkInvocationCounter {
    private var invocationCount = 0

    func increment() {
        invocationCount += 1
    }

    func value() -> Int {
        invocationCount
    }
}

actor PTNetworkRefreshFixture: PTNetworkAuthRefreshProvider {
    private(set) var refreshCount = 0

    func refreshToken() async throws -> String {
        refreshCount += 1
        try await Task.sleep(for: .milliseconds(20))
        return "refreshed-token"
    }
}

final class PTNetworkQualityTests: XCTestCase {
    private func makeRequest(body: String? = nil) -> URLRequest? {
        guard let url = URL(string: "https://example.com/items") else { return nil }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        if let body {
            request.httpBody = Data(body.utf8)
        }
        return request
    }

    func testTypedUploadCancellationTerminatesUnderlyingUploadStream() async {
        let consumerStarted = expectation(description: "typed upload consumer is awaiting an event")
        let sourceTerminated = expectation(description: "source upload stream terminated")
        let source = AsyncThrowingStream<PTNetworkUploadEvent, Error> { continuation in
            continuation.onTermination = { @Sendable _ in
                sourceTerminated.fulfill()
            }
        }
        let typed = Network.codableUploadStream(source: source, modelType: Int.self)
        let consumer = Task {
            var iterator = typed.makeAsyncIterator()
            consumerStarted.fulfill()
            _ = try? await iterator.next()
        }
        await fulfillment(of: [consumerStarted], timeout: 2)
        consumer.cancel()
        await fulfillment(of: [sourceTerminated], timeout: 3)
        await consumer.value
    }

    func testRequestKeyUsesStableJSONBodyIdentity() {
        guard let first = makeRequest(body: "{\"b\":2,\"a\":1}"),
              let second = makeRequest(body: "{\"a\":1,\"b\":2}") else {
            XCTFail("无法创建测试请求")
            return
        }

        let firstKey = RequestKey(request: first, responseType: String.self)
        let secondKey = RequestKey(request: second, responseType: String.self)

        XCTAssertEqual(firstKey, secondKey)
        XCTAssertEqual(firstKey.hashValue, secondKey.hashValue)
    }

    func testVolatileHeaderIdentityIsExplicitAndKeepsAccountAndLanguageIsolation() {
        var first = URLRequest(url: URL(string: "https://example.com/categories")!)
        first.httpMethod = "GET"
        first.setValue("1000", forHTTPHeaderField: "ts")
        first.setValue("account-A", forHTTPHeaderField: "token")
        first.setValue("en", forHTTPHeaderField: "language")
        var second = first
        second.setValue("1001", forHTTPHeaderField: "ts")

        // Default preserves full header identity; no app silently changes semantics.
        XCTAssertNotEqual(RequestKey(request: first, responseType: String.self), RequestKey(request: second, responseType: String.self))

        first.setValue("ts,token,language", forHTTPHeaderField: PTRequestIdentityPolicy.metadataHeader)
        second.setValue("ts,token,language", forHTTPHeaderField: PTRequestIdentityPolicy.metadataHeader)
        XCTAssertEqual(RequestKey(request: first, responseType: String.self), RequestKey(request: second, responseType: String.self))

        var otherAccount = second
        otherAccount.setValue("account-B", forHTTPHeaderField: "token")
        XCTAssertNotEqual(RequestKey(request: first, responseType: String.self), RequestKey(request: otherAccount, responseType: String.self))

        var otherLanguage = second
        otherLanguage.setValue("zh", forHTTPHeaderField: "language")
        XCTAssertNotEqual(RequestKey(request: first, responseType: String.self), RequestKey(request: otherLanguage, responseType: String.self))
    }

    func testTimestampNormalizationAlsoMatchesCachedResponse() async throws {
        let url = URL(string: "https://example.com/categories/\(UUID().uuidString)")!
        var original = URLRequest(url: url)
        original.httpMethod = "GET"
        original.setValue("1000", forHTTPHeaderField: "ts")
        original.setValue("account-A", forHTTPHeaderField: "token")
        original.setValue("ts", forHTTPHeaderField: PTRequestIdentityPolicy.metadataHeader)

        let data = Data(#"{"code":200,"msg":[]}"#.utf8)
        await NetworkCache.shared.save(data: data, request: original, expire: 90)

        var later = original
        later.setValue("1001", forHTTPHeaderField: "ts")
        let cached = await NetworkCache.shared.read(request: later)
        XCTAssertEqual(cached, data)

        later.setValue("account-B", forHTTPHeaderField: "token")
        let separated = await NetworkCache.shared.read(request: later)
        XCTAssertNil(separated)

        later.setValue("account-A", forHTTPHeaderField: "token")
        later.setValue(nil, forHTTPHeaderField: PTRequestIdentityPolicy.metadataHeader)
        let excluded = await NetworkCache.shared.read(request: later)
        XCTAssertNil(excluded)
    }

    func testCustomURLRequestUsesConfigWithoutPToolsManagedHeaders() {
        var config = PTNetworkConfig()
        config.requestIdentityIgnoredHeaders = ["X-Request-Nonce", "token"]
        var first = URLRequest(url: URL(string: "https://example.com/categories")!)
        first.httpMethod = "GET"
        first.setValue("nonce-1", forHTTPHeaderField: "X-Request-Nonce")
        first.setValue("custom-account", forHTTPHeaderField: "X-User-Key")
        first.setValue("account-token", forHTTPHeaderField: "token")

        // No PTools-specific header is required from the application.
        let defaultKey = RequestKey(request: first, responseType: String.self)
        Network.applyRequestIdentityConfiguration(&first, configuration: config)
        var second = first
        second.setValue("nonce-2", forHTTPHeaderField: "X-Request-Nonce")
        XCTAssertEqual(RequestKey(request: first, responseType: String.self),
                       RequestKey(request: second, responseType: String.self))
        XCTAssertNotEqual(defaultKey, RequestKey(request: second, responseType: String.self))

        second.setValue("another-account", forHTTPHeaderField: "X-User-Key")
        XCTAssertNotEqual(RequestKey(request: first, responseType: String.self),
                          RequestKey(request: second, responseType: String.self))

        // Identity normalization never strips protected credentials.
        second.setValue("custom-account", forHTTPHeaderField: "X-User-Key")
        second.setValue("other-token", forHTTPHeaderField: "token")
        XCTAssertNotEqual(RequestKey(request: first, responseType: String.self),
                          RequestKey(request: second, responseType: String.self))

        var unset = PTNetworkConfig()
        unset.requestIdentityIgnoredHeaders = []
        Network.applyRequestIdentityConfiguration(&second, configuration: unset)
        XCTAssertNil(second.value(forHTTPHeaderField: PTRequestIdentityPolicy.metadataHeader))

        let originalHeaders = Network.prepareRequestHeaders(header: HTTPHeaders(["X-User-Key":"custom-account"]),
                                                             jsonRequest: false,
                                                             configuration: config)
        XCTAssertNil(originalHeaders.value(for: PTRequestIdentityPolicy.metadataHeader))
    }

    func testCustomURLRequestCacheKeysRespectOptInAndTenantIdentity() async throws {
        var config = PTNetworkConfig()
        config.requestIdentityIgnoredHeaders = ["X-Request-Nonce"]
        let url = URL(string: "https://example.com/custom-category/\(UUID().uuidString)")!
        var original = URLRequest(url: url)
        original.httpMethod = "GET"
        original.setValue("nonce-1", forHTTPHeaderField: "X-Request-Nonce")
        original.setValue("tenant-a", forHTTPHeaderField: "X-Tenant-Key")
        Network.applyRequestIdentityConfiguration(&original, configuration: config)

        let body = Data(#"{"code":200,"items":[1,2,3]}"#.utf8)
        await NetworkCache.shared.save(data: body, request: original, expire: 90)

        var newer = URLRequest(url: url)
        newer.httpMethod = "GET"
        newer.setValue("nonce-2", forHTTPHeaderField: "X-Request-Nonce")
        newer.setValue("tenant-a", forHTTPHeaderField: "X-Tenant-Key")
        Network.applyRequestIdentityConfiguration(&newer, configuration: config)
        let hit = await NetworkCache.shared.read(request: newer)
        XCTAssertEqual(hit, body)

        newer.setValue("tenant-b", forHTTPHeaderField: "X-Tenant-Key")
        let crossTenant = await NetworkCache.shared.read(request: newer)
        XCTAssertNil(crossTenant)
    }

    func testIdentityMetadataNeverLeavesTheTransportBoundary() async throws {
        var config = PTNetworkConfig()
        config.requestIdentityIgnoredHeaders = ["X-Request-Nonce"]
        let network = Network(configuration: config,
                              plugins: [],
                              protocolClasses: [PTNetworkFixtureURLProtocol.self])
        var request = URLRequest(url: URL(string: "ptfixture://identity/identity")!)
        request.httpMethod = "GET"
        request.setValue("nonce-123", forHTTPHeaderField: "X-Request-Nonce")
        let response = try await network.executeRequest(url: request.url!.absoluteString,
                                                        request: request)
        XCTAssertEqual(response.metadata.statusCode, 200)
    }

    func testOneHundredConcurrentIdenticalRequestsShareOneOperation() async throws {
        guard let request = makeRequest(body: "{\"value\":1}") else {
            XCTFail("无法创建测试请求")
            return
        }

        let counter = PTNetworkInvocationCounter()
        let work: @Sendable () async throws -> PTBaseStructModel<String> = {
            await counter.increment()
            try await Task.sleep(nanoseconds: 20_000_000)
            var result = PTBaseStructModel<String>()
            result.customerModel = "ok"
            return result
        }

        let completedCount = try await withThrowingTaskGroup(of: PTBaseStructModel<String>.self) { group in
            for _ in 0..<100 {
                group.addTask {
                    try await RequestDeduplicator.shared.execute(request: request,
                                                                  policy: .identical,
                                                                  task: work)
                }
            }

            var count = 0
            while let _ = try await group.next() {
                count += 1
            }
            return count
        }

        let invocationCount = await counter.value()
        XCTAssertEqual(completedCount, 100)
        XCTAssertEqual(invocationCount, 1)
    }

    func testMeasureRequestKeyConstructionForOneHundredRequests() {
        let requests = (0..<100).compactMap { index in
            makeRequest(body: "{\"index\":\(index)}")
        }
        XCTAssertEqual(requests.count, 100)

        measure {
            _ = requests.map { RequestKey(request: $0, responseType: String.self) }
        }
    }

    func testParameterEncodingAndNilModelTypeUseTheSameWireRequest() async throws {
        let url = "https://example.com/ptmodel-legacy-\(UUID().uuidString)"
        let parameters: Parameters = ["id": 17, "query": "PTools"]
        var seeded = try URLRequest(url: url, method: .get,
                                    headers: Network.prepareRequestHeaders(header: nil,
                                                                          jsonRequest: false,
                                                                          cachePolicy: .cacheElseNetwork))
        seeded = try Network.encodeParameters(parameters,
                                              into: seeded,
                                              encoder: URLEncoding.default,
                                              jsonRequest: false)
        let payload = Data(#"{"code":200,"msg":"cached","value":7}"#.utf8)
        await NetworkCache.shared.save(data: payload,
                                       request: seeded,
                                       expire: 60,
                                       headers: ["Content-Type": "application/json"],
                                       statusCode: 200)

        let result: PTBaseStructModel<PTNetworkFixtureModel> = try await Network.requestCodableApi(
            needGobal: false,
            urlStr: url,
            method: .get,
            parameters: parameters,
            cachePolicy: .cacheElseNetwork,
            modelType: nil,
            encoder: URLEncoding.default)
        XCTAssertEqual(result.resultData, payload)
        XCTAssertNil(result.customerModel)
        XCTAssertTrue(result.originalString.contains("cached"))
    }

    func testLegacyBodyUploadAndTypedResponseParsingShareTheSameSnapshotContract() async throws {
        let payload = Data(#"{"code":200,"msg":"ok","value":7}"#.utf8)
        let snapshot = PTNetworkResponseSnapshot(url: "ptfixture://response",
                                                  data: payload,
                                                  metadata: PTResponseMetadata(statusCode: 200,
                                                                                headers: ["Content-Type": "application/json"]))
        let typed = try Network.parseCodableResponse(snapshot, modelType: PTNetworkFixtureModel.self)
        XCTAssertEqual(typed.customerModel?.value, 7)

        let network = Network(configuration: PTNetworkConfig(),
                              plugins: [],
                              protocolClasses: [PTNetworkFixtureURLProtocol.self])
        var request = URLRequest(url: URL(string: "ptfixture://upload")!)
        request.httpMethod = "POST"
        let body = Data("body".utf8)
        let transport = try await network.executeRequest(url: request.url!.absoluteString,
                                                         request: request,
                                                         uploadBody: body)
        XCTAssertEqual(transport.data, payload)
    }

    // English: Exercise the typed executor and canonical transport against the same host fixture.
    // Español: Ejecuta el executor tipado y el transporte canónico contra el mismo fixture de host.
    // 中文：让类型化执行器和规范传输同时经过同一个宿主夹具，冻结统一的响应契约。
    func testTypedAndCanonicalHostEndpointsShareTransportContract() async throws {
        let network = Network(configuration: PTNetworkConfig(),
                              plugins: [],
                              protocolClasses: [PTNetworkFixtureURLProtocol.self])
        let request = PTNetworkRequest(url: URL(string: "ptfixture://typed")!,
                                       method: "POST",
                                       body: Data("body".utf8),
                                       cachePolicy: .none,
                                       deduplication: .none)
        let executor = PTNetworkExecutor(network: network)
        let (typedResponse, typedModel) = try await executor.execute(
            request,
            decoder: .ptModel(PTNetworkFixtureModel.self))

        var canonicalRequest = URLRequest(url: request.url)
        canonicalRequest.httpMethod = request.method
        canonicalRequest.httpBody = request.body
        canonicalRequest.cachePolicyType = .none
        canonicalRequest.dedupPolicy = .none
        let canonicalResponse = try await network.executeRequest(
            url: request.url.absoluteString,
            request: canonicalRequest)

        XCTAssertEqual(typedModel.value, 7)
        XCTAssertEqual(typedResponse.statusCode, 200)
        XCTAssertEqual(typedResponse.data, canonicalResponse.data)
    }

    func testCanonicalTransportCancellationPropagatesToTheUnderlyingRequest() async throws {
        let network = Network(configuration: PTNetworkConfig(),
                              plugins: [],
                              protocolClasses: [PTNetworkFixtureURLProtocol.self])
        let request = URLRequest(url: URL(string: "ptfixture://cancel/cancel")!)
        let task = Task {
            try await network.executeRequest(url: request.url!.absoluteString,
                                             request: request)
        }
        try await Task.sleep(for: .milliseconds(20))
        task.cancel()
        do {
            _ = try await task.value
            XCTFail("Expected transport cancellation")
        } catch is CancellationError {
            // English: Expected cancellation reaches the canonical transport boundary.
            // Español: La cancelación esperada llega al límite de transporte canónico.
            // 中文：预期的取消已传递到规范传输边界。
        }
    }

    func testUnsafeRetryRequiresAnIdempotencyKey() {
        let policy = PTRetryPolicy(maxAttempts: 3, jitter: 0)
        var post = URLRequest(url: URL(string: "https://example.com/write")!)
        post.httpMethod = "POST"
        XCTAssertFalse(policy.allowsRetry(for: post, statusCode: 503, error: nil))

        post.setValue("request-1", forHTTPHeaderField: "Idempotency-Key")
        XCTAssertTrue(policy.allowsRetry(for: post, statusCode: 503, error: nil))
    }

    func testRetryDelayHonorsServerHintAndCapsExponentialBackoff() {
        let policy = PTRetryPolicy(maxAttempts: 5,
                                   baseDelay: 1,
                                   maxDelay: 4,
                                   jitter: 0)
        XCTAssertEqual(policy.delay(for: 2, retryAfter: 10), 4)
        XCTAssertEqual(policy.delay(for: 3), 4)
        XCTAssertEqual(policy.delay(for: 1), 1)
    }

    func testAuthenticationRefreshCoordinatorSharesOneInFlightRefresh() async throws {
        let provider = PTNetworkRefreshFixture()
        let coordinator = PTNetworkAuthRefreshCoordinator()
        let tokens = try await withThrowingTaskGroup(of: String.self) { group in
            for _ in 0..<20 {
                group.addTask { try await coordinator.refresh(using: provider) }
            }
            var values: [String] = []
            while let value = try await group.next() { values.append(value) }
            return values
        }
        XCTAssertEqual(tokens, Array(repeating: "refreshed-token", count: 20))
        let refreshCount = await provider.refreshCount
        XCTAssertEqual(refreshCount, 1)
    }
}

private struct PTNetworkFixtureModel: Codable, Sendable {
    let value: Int
}
