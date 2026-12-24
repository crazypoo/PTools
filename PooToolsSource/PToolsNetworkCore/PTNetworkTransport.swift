//
//  PTNetworkTransport.swift
//  PToolsNetworkCore
//
// English: Foundation-only request/response transport contracts for headless consumers.
// Español: Contratos de transporte de solicitudes/respuestas basados solo en Foundation.
// 中文：仅依赖 Foundation 的请求/响应传输契约，供 headless consumer 使用。
//

import Foundation

public enum PTNetworkTransportError: Error, LocalizedError, Sendable, Equatable {
    case invalidRequest(String)
    case cancelled
    case timedOut
    case httpStatus(code: Int, body: Data?)
    case underlying(domain: String, code: Int, message: String)

    public var errorDescription: String? {
        switch self {
        case .invalidRequest(let message): return "Invalid network request: \(message)"
        case .cancelled: return "The network request was cancelled."
        case .timedOut: return "The network request timed out."
        case .httpStatus(let code, _): return "The network request returned HTTP status \(code)."
        case .underlying(_, _, let message): return message
        }
    }
}

/// A generation-scoped identity for one logical request resource.
/// Older callbacks must not be allowed to publish after a newer generation starts.
public struct PTNetworkRequestTicket: Sendable, Hashable, Equatable {
    public let id: UUID
    public let resourceKey: String
    public let generation: UInt64

    public init(id: UUID = UUID(), resourceKey: String, generation: UInt64) {
        self.id = id
        self.resourceKey = resourceKey
        self.generation = generation
    }
}

public enum PTNetworkRequestLifecycleError: Error, LocalizedError, Sendable, Equatable {
    case staleResponse(resourceKey: String, generation: UInt64)

    public var errorDescription: String? {
        switch self {
        case .staleResponse(let resourceKey, let generation):
            return "A stale response was discarded for \(resourceKey) at generation \(generation)."
        }
    }
}

/// Coordinates request generations without retaining task or UI objects.
public actor PTNetworkRequestLifecycle {
    private var generations: [String: UInt64] = [:]

    public init() {}

    public func begin(resourceKey: String) -> PTNetworkRequestTicket {
        let next = generations[resourceKey, default: 0] &+ 1
        generations[resourceKey] = next
        return PTNetworkRequestTicket(resourceKey: resourceKey, generation: next)
    }

    public func isCurrent(_ ticket: PTNetworkRequestTicket) -> Bool {
        generations[ticket.resourceKey] == ticket.generation
    }

    public func invalidate(resourceKey: String) {
        generations[resourceKey] = generations[resourceKey, default: 0] &+ 1
    }

    public func invalidateAll() {
        for key in generations.keys {
            generations[key, default: 0] &+= 1
        }
    }
}

public struct PTNetworkTransportRequest: Sendable, Hashable {
    public static let maximumSupportedTimeout: TimeInterval = 7 * 24 * 60 * 60

    public let url: URL
    public let method: String
    public let headers: [String: String]
    public let body: Data?
    public let timeout: TimeInterval

    public init(url: URL,
                method: String = "GET",
                headers: [String: String] = [:],
                body: Data? = nil,
                timeout: TimeInterval = 60) {
        self.url = url
        self.method = method.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        self.headers = headers
        self.body = body
        self.timeout = timeout.isFinite ? min(max(0, timeout), Self.maximumSupportedTimeout) : 0
    }

    fileprivate func urlRequest() throws -> URLRequest {
        guard !method.isEmpty else {
            throw PTNetworkTransportError.invalidRequest("HTTP method cannot be empty")
        }
        guard let scheme = url.scheme?.lowercased(), ["http", "https"].contains(scheme),
              url.host?.isEmpty == false, url.user == nil, url.password == nil else {
            throw PTNetworkTransportError.invalidRequest("URL must be an http(s) URL without credentials")
        }
        var request = URLRequest(url: url, timeoutInterval: timeout)
        request.httpMethod = method
        headers.forEach { request.setValue($0.value, forHTTPHeaderField: $0.key) }
        request.httpBody = body
        return request
    }
}

public struct PTNetworkTransportResponse: Sendable {
    public let request: PTNetworkTransportRequest
    public let url: URL?
    public let statusCode: Int
    public let headers: [String: String]
    public let data: Data

    public init(request: PTNetworkTransportRequest,
                url: URL?,
                statusCode: Int,
                headers: [String: String],
                data: Data) {
        self.request = request
        self.url = url
        self.statusCode = statusCode
        self.headers = headers
        self.data = data
    }
}

public protocol PTNetworkTransport: Sendable {
    func send(_ request: PTNetworkTransportRequest) async throws -> PTNetworkTransportResponse
}

/// A small URLSession transport. Authentication refresh, retry, caching and UI presentation
/// deliberately remain outside this target so a headless consumer can choose its own policies.
public actor PTURLSessionNetworkTransport: PTNetworkTransport {
    private let session: URLSession

    public init(session: URLSession = .shared) {
        self.session = session
    }

    public func send(_ request: PTNetworkTransportRequest) async throws -> PTNetworkTransportResponse {
        let urlRequest = try request.urlRequest()
        do {
            let (data, response) = try await session.data(for: urlRequest)
            guard let httpResponse = response as? HTTPURLResponse else {
                throw PTNetworkTransportError.underlying(domain: "PToolsNetworkCore",
                                                         code: -1,
                                                         message: "The response was not an HTTP response.")
            }
            let headers = httpResponse.allHeaderFields.reduce(into: [String: String]()) { result, item in
                guard let key = item.key as? String else { return }
                result[key] = String(describing: item.value)
            }
            return PTNetworkTransportResponse(request: request,
                                              url: httpResponse.url,
                                              statusCode: httpResponse.statusCode,
                                              headers: headers,
                                              data: data)
        } catch is CancellationError {
            throw PTNetworkTransportError.cancelled
        } catch let error as URLError where error.code == .cancelled {
            throw PTNetworkTransportError.cancelled
        } catch let error as URLError where error.code == .timedOut {
            throw PTNetworkTransportError.timedOut
        } catch let error as PTNetworkTransportError {
            throw error
        } catch {
            let nsError = error as NSError
            throw PTNetworkTransportError.underlying(domain: nsError.domain,
                                                     code: nsError.code,
                                                     message: nsError.localizedDescription)
        }
    }
}

public extension PTNetworkTransportResponse {
    /// Validates the shared transport status policy. `304 Not Modified` is
    /// accepted by default because the legacy Network facade treats it as a
    /// cache-valid response; headless callers may opt out explicitly.
    func validatedStatus(allowNotModified: Bool = true) throws -> Self {
        guard (200..<300).contains(statusCode) || (allowNotModified && statusCode == 304) else {
            throw PTNetworkTransportError.httpStatus(code: statusCode, body: data)
        }
        return self
    }
}
