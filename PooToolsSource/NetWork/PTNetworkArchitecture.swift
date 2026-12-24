// English: Keep the Network architecture contracts separate from the legacy request facade.
// Español: Mantiene los contratos de arquitectura de Network separados de la fachada de solicitudes heredada.
// 中文：将 Network 架构契约与旧版请求门面分离。

import Foundation
#if SWIFT_PACKAGE
import PToolsCore
#endif
#if SWIFT_PACKAGE
import PToolsNetworkModelCore

// English: Import the umbrella Core target explicitly for standalone SwiftPM builds.
// Español: Importa explícitamente el target Core para las compilaciones SwiftPM independientes.
// 中文：独立 SwiftPM 编译时，显式导入 Core 聚合 target。
#if SWIFT_PACKAGE
import ptools
import PToolsNetworkCore
#endif
#endif

// English: Session values are captured once; changing Network.config does not rebuild an existing session.
// Español: Los valores de sesión se capturan una vez; cambiar Network.config no reconstruye una sesión existente.
// 中文：Session 配置只在初始化时捕获一次，修改 Network.config 不会重建已有 Session。
public struct PTNetworkSessionConfiguration: Equatable, Sendable {
    public let requestTimeout: TimeInterval
    public let downloadRequestTimeout: TimeInterval
    public let resourceTimeout: TimeInterval
    public let waitsForConnectivity: Bool
    public let memoryCapacity: Int
    public let diskCapacity: Int
    public let retryTimes: Int
    public let retryDelay: TimeInterval
    public let retryAPIStatusCode: Int

    public init(requestTimeout: TimeInterval = 20,
                downloadRequestTimeout: TimeInterval = 5,
                resourceTimeout: TimeInterval = 3600,
                waitsForConnectivity: Bool = true,
                memoryCapacity: Int = 20 * 1024 * 1024,
                diskCapacity: Int = 100 * 1024 * 1024,
                retryTimes: Int = 3,
                retryDelay: TimeInterval = 1.5,
                retryAPIStatusCode: Int = 502) {
        let safeRequestTimeout = PTRetryPolicy.normalizedDuration(requestTimeout)
        let safeDownloadTimeout = PTRetryPolicy.normalizedDuration(downloadRequestTimeout)
        self.requestTimeout = safeRequestTimeout
        self.downloadRequestTimeout = safeDownloadTimeout
        self.resourceTimeout = max(safeRequestTimeout, PTRetryPolicy.normalizedDuration(resourceTimeout))
        self.waitsForConnectivity = waitsForConnectivity
        self.memoryCapacity = max(0, memoryCapacity)
        self.diskCapacity = max(0, diskCapacity)
        self.retryTimes = max(0, retryTimes)
        self.retryDelay = PTRetryPolicy.normalizedDuration(retryDelay)
        self.retryAPIStatusCode = retryAPIStatusCode
    }

    public init(configuration: PTNetworkConfig) {
        self.init(requestTimeout: configuration.requestTimeout,
                  downloadRequestTimeout: configuration.downloadRequestTimeout,
                  resourceTimeout: configuration.resourceTimeout,
                  waitsForConnectivity: configuration.waitsForConnectivity,
                  retryTimes: configuration.retryTimes,
                  retryDelay: configuration.retryDelay,
                  retryAPIStatusCode: configuration.retryAPIStatusCode)
    }
}

// English: Providers supply dynamic request values without mutating session construction state.
// Español: Los proveedores suministran valores dinámicos sin mutar el estado de construcción de la sesión.
// 中文：Provider 提供动态请求值，但不修改 Session 的构造状态。
public protocol PTCredentialProvider: Sendable {
    func credential() async -> String?
}

public protocol PTRequestHeaderProvider: Sendable {
    func headers() async -> [String: String]
}

public protocol PTEndpointResolver: Sendable {
    func resolve(endpoint: String, environment: PTNetworkRequestEnvironment) async throws -> URL
}

// English: HUD presentation belongs to an outer UI adapter instead of the transport layer.
// Español: La presentación del HUD pertenece a un adaptador UI externo y no a la capa de transporte.
// 中文：HUD 展示由外层 UI 适配器负责，不属于传输层。
@MainActor
public protocol PTNetworkHUDPlugin: AnyObject, Sendable {
    func show()
    func hide()
}

// English: The registry exposes an immutable plugin snapshot for a Network instance.
// Español: El registro expone una instantánea inmutable de plugins para una instancia de Network.
// 中文：插件注册表为每个 Network 实例提供不可变插件快照。
public struct PTNetworkPluginRegistry: Sendable {
    private let values: [NetworkPlugin]

    public init(plugins: [NetworkPlugin] = []) {
        self.values = plugins
    }

    public func snapshot() -> [NetworkPlugin] {
        values
    }
}

// English: PTNetworkRequest is the transport-neutral request contract for new integrations.
// Español: PTNetworkRequest es el contrato de solicitud neutral al transporte para nuevas integraciones.
// 中文：PTNetworkRequest 是面向新集成的传输无关请求契约。
public struct PTNetworkRequest: Sendable, Hashable {
    public let url: URL
    public let method: String
    public let headers: [String: String]
    public let body: Data?
    public let cachePolicy: PTNetworkCachePolicy
    public let cacheExpiration: TimeInterval
    public let deduplication: PTNetworkDedupPolicy

    public init(url: URL,
                method: String = "GET",
                headers: [String: String] = [:],
                body: Data? = nil,
                cachePolicy: PTNetworkCachePolicy = .cacheElseNetwork,
                cacheExpiration: TimeInterval = 300,
                deduplication: PTNetworkDedupPolicy = .identical) {
        self.url = url
        self.method = method.uppercased()
        self.headers = headers
        self.body = body
        self.cachePolicy = cachePolicy
        self.cacheExpiration = cacheExpiration.isFinite ? max(0, cacheExpiration) : 0
        self.deduplication = deduplication
    }
}

// English: PTNetworkResponse preserves the original transport API with immutable response values.
// Español: PTNetworkResponse conserva la API de transporte original con valores de respuesta inmutables.
// 中文：PTNetworkResponse 保留原有传输 API，并只暴露不可变响应值。
public struct PTNetworkResponse: Sendable {
    public let request: PTNetworkRequest
    public let statusCode: Int?
    public let headers: [String: String]
    public let data: Data?

    public init(request: PTNetworkRequest,
                statusCode: Int?,
                headers: [String: String],
                data: Data?) {
        self.request = request
        self.statusCode = statusCode
        self.headers = headers
        self.data = data
    }

    public var payload: PTNetworkResponsePayload? {
        guard let data else { return nil }
        return PTNetworkResponsePayload(url: request.url, data: data,
                                        metadata: PTResponseMetadata(statusCode: statusCode,
                                                                      headers: headers))
    }
}

// English: A refresh provider is the only authentication capability the transport layer needs to know.
// Español: El proveedor de renovación es la única capacidad de autenticación que necesita conocer el transporte.
// 中文：刷新 Provider 是传输层唯一需要了解的认证能力。
public protocol PTNetworkAuthRefreshProvider: Sendable {
    func refreshToken() async throws -> String
}

public enum PTNetworkAuthRefreshError: Error, LocalizedError, Sendable, Equatable {
    case invalidated

    public var errorDescription: String? {
        "Authentication refresh was invalidated by a session change."
    }
}

// English: One in-flight refresh is shared by all requests that receive an authentication failure.
// Español: Una sola renovación en vuelo es compartida por todas las solicitudes con fallo de autenticación.
// 中文：所有遇到认证失败的请求共享同一个进行中的刷新任务。
public actor PTNetworkAuthRefreshCoordinator {
    private var refreshTask: Task<String, Error>?
    private var epoch: UInt64 = 0

    public init() {}

    public func refresh(using provider: any PTNetworkAuthRefreshProvider) async throws -> String {
        let expectedEpoch = epoch
        if let refreshTask {
            let token = try await refreshTask.value
            guard expectedEpoch == epoch else { throw PTNetworkAuthRefreshError.invalidated }
            return token
        }
        let task = Task { try await provider.refreshToken() }
        refreshTask = task
        defer {
            // An invalidation may have started a newer refresh before this task
            // finishes. Do not clear that newer task from the old cleanup path.
            if epoch == expectedEpoch { refreshTask = nil }
        }
        let token = try await task.value
        guard expectedEpoch == epoch else { throw PTNetworkAuthRefreshError.invalidated }
        return token
    }

    public func invalidate() {
        epoch &+= 1
        refreshTask?.cancel()
        refreshTask = nil
    }
}

// English: The executor is the typed facade over the existing Network transport pipeline.
// Español: El ejecutor es la fachada tipada sobre el pipeline de transporte Network existente.
// 中文：执行器是现有 Network 传输管线之上的类型化门面。
public actor PTNetworkExecutor {
    public static let shared = PTNetworkExecutor(network: .share)
    private let network: Network
#if SWIFT_PACKAGE
    // English: Optional headless transport seam. The legacy facade remains the default;
    // hosts can inject the Foundation-only transport when they explicitly own policies.
    // Español: Seam opcional headless. La fachada heredada sigue siendo predeterminada;
    // el host puede inyectar el transporte Foundation-only cuando posee las políticas.
    // 中文：可选的 headless 传输 seam。默认仍走旧门面；宿主明确拥有策略时可注入 Foundation-only transport。
    private let transport: (any PTNetworkTransport)?
#endif

#if SWIFT_PACKAGE
    public init(network: Network = .share,
                transport: (any PTNetworkTransport)? = nil) {
        self.network = network
        self.transport = transport
    }
#else
    public init(network: Network = .share) {
        self.network = network
    }
#endif

    public func execute(_ request: PTNetworkRequest) async throws -> PTNetworkResponse {
#if SWIFT_PACKAGE
        if let transport {
            let headlessRequest = PTNetworkTransportRequest(
                url: request.url,
                method: request.method,
                headers: request.headers,
                body: request.body,
                timeout: network.requestEnvironment.requestTimeout)
            do {
                let response = try await transport.send(headlessRequest)
                    .validatedStatus(allowNotModified: true)
                return PTNetworkResponse(request: request,
                                         statusCode: response.statusCode,
                                         headers: response.headers,
                                         data: response.data)
            } catch {
                throw PTNetworkError.typed(from: error)
            }
        }
#endif
        var urlRequest = URLRequest(url: request.url)
        urlRequest.httpMethod = request.method
        request.headers.forEach { urlRequest.setValue($0.value, forHTTPHeaderField: $0.key) }
        urlRequest.cachePolicyType = request.cachePolicy
        urlRequest.cacheExpire = request.cacheExpiration
        urlRequest.dedupPolicy = request.deduplication
        urlRequest.httpBody = request.body

        do {
            let snapshot = try await network.executeRequest(url: request.url.absoluteString,
                                                             request: urlRequest,
                                                             uploadBody: nil)
            if let statusCode = snapshot.metadata.statusCode,
               !(200..<300).contains(statusCode),
               statusCode != 304 {
                throw PTNetworkError.httpStatus(code: statusCode, body: snapshot.data)
            }
            return PTNetworkResponse(request: request,
                                     statusCode: snapshot.metadata.statusCode,
                                     headers: snapshot.metadata.headers,
                                     data: snapshot.data)
        } catch let error as PTNetworkError {
            throw error
        } catch {
            throw PTNetworkError.typed(from: error)
        }
    }

    public func execute<Output: Sendable>(_ request: PTNetworkRequest,
                                          decoder: PTNetworkResponseDecoder<Output>) async throws -> (PTNetworkResponse, Output) {
        let response = try await execute(request)
        guard let payload = response.payload else {
            throw PTNetworkDecodeError.emptyPayload
        }
        return (response, try decoder.decode(payload))
    }
}
