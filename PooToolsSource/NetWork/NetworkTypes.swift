import Foundation

private enum PTNetworkSHA256 {
    private static let constants: [UInt32] = [
        0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1, 0x923f82a4, 0xab1c5ed5,
        0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3, 0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174,
        0xe49b69c1, 0xefbe4786, 0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
        0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147, 0x06ca6351, 0x14292967,
        0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13, 0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85,
        0xa2bfe8a1, 0xa81a664b, 0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
        0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a, 0x5b9cca4f, 0x682e6ff3,
        0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208, 0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2
    ]

    static func hex(_ data: Data) -> String {
        var bytes = Array(data)
        let bitLength = UInt64(bytes.count) &* 8
        bytes.append(0x80)
        while (bytes.count + 8) % 64 != 0 { bytes.append(0) }
        bytes.append(contentsOf: withUnsafeBytes(of: bitLength.bigEndian, Array.init))

        var hash: [UInt32] = [
            0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a,
            0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19
        ]
        for offset in stride(from: 0, to: bytes.count, by: 64) {
            var words = [UInt32](repeating: 0, count: 64)
            for index in 0..<16 {
                let base = offset + index * 4
                words[index] = UInt32(bytes[base]) << 24
                    | UInt32(bytes[base + 1]) << 16
                    | UInt32(bytes[base + 2]) << 8
                    | UInt32(bytes[base + 3])
            }
            for index in 16..<64 {
                let s0 = rotateRight(words[index - 15], 7) ^ rotateRight(words[index - 15], 18) ^ (words[index - 15] >> 3)
                let s1 = rotateRight(words[index - 2], 17) ^ rotateRight(words[index - 2], 19) ^ (words[index - 2] >> 10)
                words[index] = words[index - 16] &+ s0 &+ words[index - 7] &+ s1
            }

            var a = hash[0], b = hash[1], c = hash[2], d = hash[3]
            var e = hash[4], f = hash[5], g = hash[6], h = hash[7]
            for index in 0..<64 {
                let s1 = rotateRight(e, 6) ^ rotateRight(e, 11) ^ rotateRight(e, 25)
                let choose = (e & f) ^ ((~e) & g)
                let first = h &+ s1 &+ choose &+ constants[index] &+ words[index]
                let s0 = rotateRight(a, 2) ^ rotateRight(a, 13) ^ rotateRight(a, 22)
                let majority = (a & b) ^ (a & c) ^ (b & c)
                let second = s0 &+ majority
                h = g; g = f; f = e; e = d &+ first
                d = c; c = b; b = a; a = first &+ second
            }
            hash[0] &+= a; hash[1] &+= b; hash[2] &+= c; hash[3] &+= d
            hash[4] &+= e; hash[5] &+= f; hash[6] &+= g; hash[7] &+= h
        }
        return hash.map { String(format: "%08x", $0) }.joined()
    }

    private static func rotateRight(_ value: UInt32, _ amount: UInt32) -> UInt32 {
        (value >> amount) | (value << (32 - amount))
    }
}
import Alamofire
import os.lock
#if canImport(CryptoKit)
import CryptoKit
#endif
#if SWIFT_PACKAGE
import ptools
#endif
#if SWIFT_PACKAGE
import PToolsNetworkModelCore
#endif

@MainActor public let AppTestMode = "PT App network environment test".localized()
@MainActor public let AppCustomMode = "PT App network environment custom".localized()
@MainActor public let AppDisMode = "PT App network environment distribution".localized()

public enum NetworkCellularType: String, Sendable {
    case ALL = "Cellular"
    case Cellular2G = "2G"
    case Cellular3G = "3G"
    case Cellular4G = "4G"
    case Cellular5G = "5G"
}

// English: NetworkStatus is the canonical value type for connectivity snapshots.
// Español: NetworkStatus es el tipo de valor canónico para las instantáneas de conectividad.
// 中文：NetworkStatus 是网络连接状态快照的规范值类型。
public enum NetworkStatus: Sendable {
    case unknown
    case notReachable
    case wwan(type: NetworkCellularType)
    case wifi
    case requiresConnection
    case wiredEthernet
    case loopback
    case other
    case checking

    @MainActor public static func valueName(type: NetworkStatus) -> String {
        switch type {
        case .unknown: return "PT App network status unknow".localized()
        case .notReachable: return "PT App network status disconnect".localized()
        case .wwan(let subType): return subType.rawValue
        case .wifi: return "WIFI"
        case .requiresConnection: return "RequiresConnection"
        case .wiredEthernet: return "WiredEthernet"
        case .loopback: return "loopback"
        case .other: return "Other"
        case .checking: return "Checking"
        }
    }
}

// English: NetworkEnvironment is the canonical environment selector; the old spelling remains an alias below.
// Español: NetworkEnvironment es el selector de entorno canónico; la grafía antigua permanece como alias abajo.
// 中文：NetworkEnvironment 是规范的环境选择类型，旧拼写在下方保留为别名。
public enum NetworkEnvironment: Int, Sendable {
    case Development
    case Test
    case Distribution

    @MainActor public static func valueName(type: NetworkEnvironment) -> String {
        switch type {
        case .Development: return "PT App network environment custom".localized()
        case .Test: return "PT App network environment test".localized()
        case .Distribution: return "PT App network environment distribution".localized()
        }
    }
}

public typealias NetworkStatusBlock = @Sendable (NetworkStatus, NetworkEnvironment) -> Void

public typealias UploadProgress = @MainActor @Sendable (Progress) -> Void
public typealias FileDownloadSuccess = @MainActor @Sendable (AFDownloadResponse<URL?>) -> Void
public typealias FileDownloadFail = @MainActor @Sendable (Error?) -> Void

public var PTBaseURLMode: NetworkEnvironment {
    guard let sliderValue = PTCoreUserDefaultsWrapper.shared.AppServiceIdentifier else { return .Distribution }
    if sliderValue == "1" { return .Distribution }
    if sliderValue == "2" { return .Test }
    if sliderValue == "3" { return .Development }
    return .Distribution
}

public var PTSocketURLMode: NetworkEnvironment {
    guard let sliderValue = PTCoreUserDefaultsWrapper.shared.AppSocketServiceIdentifier else { return .Distribution }
    if sliderValue == "1" { return .Distribution }
    if sliderValue == "2" { return .Test }
    if sliderValue == "3" { return .Development }
    return .Distribution
}

public enum PTNetworkDedupPolicy: Sendable, Equatable, Hashable {
    case none
    case identical
    case custom(String)

    func getOptionName() -> String {
        switch self {
        case .none: return "none"
        case .identical: return "identical"
        case .custom(let string): return string
        }
    }
}

// English: Retry policy is an immutable value that prevents unsafe retries of non-idempotent requests.
// Español: La política de reintento es un valor inmutable que evita reintentos inseguros de solicitudes no idempotentes.
// 中文：重试策略是不可变值类型，用于避免对非幂等请求进行不安全重试。
public struct PTRetryPolicy: Sendable, Equatable {
    /// The largest delay accepted by the public retry policy.
    ///
    /// Keeping this bounded makes the policy safe to bridge to `Duration`, task
    /// sleeping and transfer APIs that eventually convert seconds to integer
    /// milliseconds. Normal retry values are unchanged.
    public static let maximumSupportedDelay: TimeInterval = 7 * 24 * 60 * 60

    public let maxAttempts: Int
    public let baseDelay: TimeInterval
    public let maxDelay: TimeInterval
    public let jitter: TimeInterval
    public let retryableStatusCodes: Set<Int>
    public let retryableURLErrorCodes: Set<Int>
    public let requiresIdempotencyKeyForUnsafeMethods: Bool

    public init(maxAttempts: Int = 3,
                baseDelay: TimeInterval = 1.5,
                maxDelay: TimeInterval = 8,
                jitter: TimeInterval = 0.4,
                retryableStatusCodes: Set<Int> = [408, 425, 429, 500, 502, 503, 504],
                retryableURLErrorCodes: Set<Int> = [NSURLErrorTimedOut,
                                                    NSURLErrorCannotFindHost,
                                                    NSURLErrorCannotConnectToHost,
                                                    NSURLErrorNetworkConnectionLost,
                                                    NSURLErrorDNSLookupFailed],
                requiresIdempotencyKeyForUnsafeMethods: Bool = true) {
        self.maxAttempts = max(0, maxAttempts)
        let safeBaseDelay = Self.normalizedDuration(baseDelay)
        self.baseDelay = safeBaseDelay
        self.maxDelay = max(safeBaseDelay, Self.normalizedDuration(maxDelay))
        self.jitter = Self.normalizedDuration(jitter)
        self.retryableStatusCodes = retryableStatusCodes
        self.retryableURLErrorCodes = retryableURLErrorCodes
        self.requiresIdempotencyKeyForUnsafeMethods = requiresIdempotencyKeyForUnsafeMethods
    }

    public func allowsRetry(for request: URLRequest, statusCode: Int?, error: Error?) -> Bool {
        guard request.httpBodyStream == nil || request.httpBody != nil else { return false }
        let method = (request.httpMethod ?? "GET").uppercased()
        let safeMethods = ["GET", "HEAD", "PUT", "DELETE", "OPTIONS", "TRACE"]
        if requiresIdempotencyKeyForUnsafeMethods,
           !safeMethods.contains(method),
           request.value(forHTTPHeaderField: "Idempotency-Key")?.isEmpty != false {
            return false
        }
        if let statusCode { return retryableStatusCodes.contains(statusCode) }
        guard let error else { return false }
        let nsError = error as NSError
        return nsError.domain == NSURLErrorDomain && retryableURLErrorCodes.contains(nsError.code)
    }

    public func delay(for attempt: Int, retryAfter: TimeInterval? = nil, isExpensive: Bool = false) -> TimeInterval {
        if let retryAfter, retryAfter.isFinite {
            return min(Self.normalizedDuration(retryAfter), maxDelay)
        }
        let exponent = min(max(0, attempt > 1 ? attempt - 1 : 0), 30)
        let multiplier = isExpensive ? 2.0 : 1.0
        let randomJitter = jitter == 0 ? 0 : Double.random(in: 0...jitter)
        let backoff = baseDelay * pow(2, Double(exponent)) * multiplier
        let safeBackoff = backoff.isFinite ? backoff : Self.maximumSupportedDelay
        return min(max(0, safeBackoff + randomJitter), maxDelay, Self.maximumSupportedDelay)
    }

    /// Converts seconds to integer milliseconds without trapping on malformed
    /// configuration or platform-sized integer overflow.
    public static func milliseconds(from duration: TimeInterval) -> Int {
        let safeDuration = normalizedDuration(duration)
        return Int((safeDuration * 1_000).rounded(.towardZero))
    }

    public static func normalizedDuration(_ duration: TimeInterval) -> TimeInterval {
        guard duration.isFinite else { return 0 }
        return min(max(0, duration), maximumSupportedDelay)
    }
}

// English: Opt-in request identity normalization. Authentication and response-variant headers
// are never ignored, even when an application mistakenly includes them in the configuration.
enum PTRequestIdentityPolicy {
    static let metadataHeader = "PT-Identity-Ignored-Headers"
    private static let protectedHeaders: Set<String> = [
        "authorization", "proxy-authorization", "cookie", "token", "x-api-key",
        "x-auth-token", "language", "accept-language", "package", "sign",
        "signature", "host"
    ]

    static func ignoredHeaderNames(in request: URLRequest) -> Set<String> {
        let value = request.value(forHTTPHeaderField: metadataHeader) ?? ""
        let requested = Set(value.split(separator: ",").map {
            $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        })
        return requested.subtracting(protectedHeaders)
    }

    static func headerIdentity(in request: URLRequest, ignoring controls: Set<String> = []) -> String {
        // Controls are caller input too. Normalize and subtract the protected
        // set after merging so a mistakenly supplied token/language header
        // cannot widen the opt-in ignore policy.
        let normalizedControls = Set(controls.map {
            $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        })
        let ignored = ignoredHeaderNames(in: request)
            .union(normalizedControls)
            .subtracting(protectedHeaders)
            .union([metadataHeader.lowercased()])
        return (request.allHTTPHeaderFields ?? [:])
            .filter { !ignored.contains($0.key.lowercased()) }
            .map { key, value in
                let normalizedKey = key.lowercased()
                // Length-prefix each field to avoid ambiguous concatenations
                // when a custom header contains separators.
                return "\(normalizedKey.utf8.count):\(normalizedKey)=\(value.utf8.count):\(value)"
            }
            .sorted()
            .joined(separator: "\n")
    }
}

// English: Public, deterministic request identity for custom transports, cache adapters,
// and observability consumers. Authentication and locale headers stay protected by default.
// Español: Identidad pública y determinista para transports, cachés y observabilidad;
// las cabeceras de autenticación y locale permanecen protegidas por defecto.
// 中文：为自定义 transport、缓存适配器和可观测性消费者提供公开、确定性的请求身份；认证与语言请求头默认受保护。
public struct PTNetworkRequestIdentity: Sendable, Hashable {
    public let namespace: String
    public let method: String
    public let responseType: String
    // Only one-way digests are retained. The stored `url` name is kept for
    // source compatibility inside this file, but it is never the raw URL;
    // Mirror, Hashable and debug descriptions therefore cannot expose it.
    private let url: String
    private let bodyDigestValue: String
    private let headersDigestValue: String
    private let bodyIsOpaqueStream: Bool

    public init(request: URLRequest,
                responseTypeName: String = "Never",
                namespace: String = "global",
                ignoringHeaders: Set<String> = []) {
        self.namespace = namespace
        let rawURL = request.url?.absoluteString ?? ""
        self.url = Self.sha256Hex(Self.framed([rawURL]))
        self.method = (request.httpMethod ?? "GET").uppercased()
        let opaqueStream = request.httpBodyStream != nil && request.httpBody == nil
        self.bodyIsOpaqueStream = opaqueStream
        let bodyMaterial: String
        if opaqueStream {
            // A stream cannot be rewound or inspected here.  A unique opaque
            // identity prevents accidental deduplication of two unknown bodies.
            bodyMaterial = "opaque-stream:\(UUID().uuidString)"
        } else {
            bodyMaterial = request.httpBody?.sortedJSONData()?.base64EncodedString()
                ?? request.httpBody?.base64EncodedString()
                ?? ""
        }
        self.bodyDigestValue = Self.sha256Hex(Self.framed([bodyMaterial]))
        let headers = PTRequestIdentityPolicy.headerIdentity(in: request,
                                                             ignoring: ignoringHeaders)
        self.headersDigestValue = Self.sha256Hex(Self.framed([headers]))
        self.responseType = responseTypeName
    }

    public var canonicalRepresentation: String {
        redactedCanonicalRepresentation
    }

    /// A one-way identity suitable for logs, cache diagnostics, and metrics.
    /// Raw URL/body/header identity material never crosses the public API.
    public var digest: String {
        Self.sha256Hex(Self.framed([
            namespace, method, url, bodyDigestValue, headersDigestValue, responseType
        ]))
    }

    /// A one-way digest of the request URL. The raw URL is intentionally not
    /// stored in this identity value; transport code remains the owner of it.
    public var urlDigest: String { url }

    public var bodyDigest: String {
        bodyDigestValue
    }

    public var headersDigest: String {
        headersDigestValue
    }

    public var isReplaySafe: Bool { !bodyIsOpaqueStream }

    public var redactedCanonicalRepresentation: String {
        return [
            "namespaceDigest=\(Self.sha256Hex(Self.framed([namespace])))",
            "method=\(method)",
            "urlDigest=\(url)",
            "bodyDigest=\(bodyDigest)",
            "headersDigest=\(headersDigest)",
            "responseTypeDigest=\(Self.sha256Hex(Self.framed([responseType])))",
            "identityDigest=\(digest)"
        ].joined(separator: ";")
    }

    private static func framed(_ values: [String]) -> String {
        values.map { "\($0.utf8.count):\($0)" }.joined(separator: "|")
    }

    private static func redacted(_ value: String) -> String {
        value.unicodeScalars.allSatisfy { scalar in
            scalar.value >= 0x20 && scalar.value != 0x3B && scalar.value != 0x0A && scalar.value != 0x0D
        } ? value : "<redacted>"
    }

    private static func sha256Hex(_ value: String) -> String {
        let data = Data(value.utf8)
#if canImport(CryptoKit)
        return SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
#else
        return PTNetworkSHA256.hex(data)
#endif
    }
}

public struct RequestKey: Hashable, Sendable {
    let namespace: String
    let url: String
    let method: String
    let paramsHash: String
    let headersHash: String
    let responseType: String

    init<T>(request: URLRequest,
            responseType: T.Type = Never.self,
            namespace: String = "global") {
        let identity = PTNetworkRequestIdentity(request: request,
                                                responseTypeName: String(reflecting: responseType),
                                                namespace: namespace)
        self.namespace = identity.namespace
        self.url = identity.urlDigest
        self.method = identity.method
        self.paramsHash = identity.bodyDigest
        self.headersHash = identity.headersDigest
        self.responseType = identity.responseType
    }
}

public struct PTNetworkConfig: Sendable {
    public var requestTimeout: TimeInterval = 20
    public var downloadRequestTimeout: TimeInterval = 5
    public var resourceTimeout: TimeInterval = 3600

    public var serverAddress: String = ""
    public var serverAddress_dev: String = ""
    public var socketAddress: String = ""
    public var socketAddress_dev: String = ""

    public var userToken: String = ""
    public var retryTimes: Int = 3
    public var retryDelay: TimeInterval = 1.5
    public var retryAPIStatusCode: Int = 502

    public var networkCacheOption: PTNetworkCachePolicy = .cacheElseNetwork
    public var networkCacheExpiration: String = "600"
    public var networkDedupOption: PTNetworkDedupPolicy = .custom("auto")
    /// Header names excluded from cache and in-flight request identity, not from the wire.
    /// Keep this empty by default; the caller must opt in only for non-semantic headers
    /// such as a request timestamp. Authentication/locale headers are always protected.
    public var requestIdentityIgnoredHeaders: Set<String> = []

    public var maxDiskSize: Int64 = 100 * 1024 * 1024
    public var cleanThreshold: Double = 0.7
    public var cleanCachePreSec: TimeInterval = 60
    public var logMaxCount: Double = 3000

    public var waitsForConnectivity: Bool = true

    public init() {}
}

// English: Freeze the request values needed by an instance before asynchronous execution begins.
// Español: Congela los valores necesarios para una solicitud de instancia antes de iniciar la ejecución asíncrona.
// 中文：在异步执行开始前固定实例请求所需的配置值。
public struct PTNetworkRequestEnvironment: Sendable {
    public let serverAddress: String
    public let socketAddress: String
    public let userToken: String
    public let requestTimeout: TimeInterval
    public let downloadRequestTimeout: TimeInterval
    public let resourceTimeout: TimeInterval
    public let cachePolicy: PTNetworkCachePolicy
    public let cacheExpiration: String
    public let dedupPolicy: PTNetworkDedupPolicy
    public let waitsForConnectivity: Bool

    public init(configuration: PTNetworkConfig) {
        serverAddress = configuration.serverAddress
        socketAddress = configuration.socketAddress
        userToken = configuration.userToken
        requestTimeout = PTRetryPolicy.normalizedDuration(configuration.requestTimeout)
        downloadRequestTimeout = PTRetryPolicy.normalizedDuration(configuration.downloadRequestTimeout)
        resourceTimeout = max(requestTimeout, PTRetryPolicy.normalizedDuration(configuration.resourceTimeout))
        cachePolicy = configuration.networkCacheOption
        cacheExpiration = configuration.networkCacheExpiration
        dedupPolicy = configuration.networkDedupOption
        waitsForConnectivity = configuration.waitsForConnectivity
    }
}

// English: Canonical value-type name for new Network integrations; PTNetworkConfig remains source-compatible.
// Español: Nombre canónico basado en valor para nuevas integraciones; PTNetworkConfig conserva la compatibilidad.
// 中文：为新的 Network 集成提供统一值类型名称，同时保留 PTNetworkConfig 兼容性。
public typealias PTNetworkConfiguration = PTNetworkConfig

// English: Keep concurrency support types in an existing Network source file so every build entry includes them.
// Español: Mantiene los tipos de soporte de concurrencia en un archivo existente de Network para que todas las entradas de compilación los incluyan.
// 中文：将并发支撑类型放入已有的 Network 源文件，确保所有构建入口都会编译它们。
public actor RequestDeduplicator {
    public static let shared = RequestDeduplicator()

    private struct RunningTask {
        let id: UUID
        let task: Any
        var waiterCount: Int
    }

    // English: Type erasure stays inside this actor; callers only receive Sendable results.
    // Español: La eliminación de tipos permanece dentro de este actor; los llamadores reciben solo resultados Sendable.
    // 中文：类型擦除只存在于 actor 内部，调用方只会收到 Sendable 结果。
    private var runningTasks: [RequestKey: RunningTask] = [:]

    private init() {}

    public func execute<T: Sendable>(
        request: URLRequest,
        policy: PTNetworkDedupPolicy,
        task: @escaping @Sendable () async throws -> PTBaseStructModel<T>
    ) async throws -> PTBaseStructModel<T> {
        guard request.httpBodyStream == nil || request.httpBody != nil else {
            return try await task()
        }
        switch policy {
        case .none:
            return try await task()
        default:
            let key = RequestKey(request: request, responseType: T.self)
            let taskID: UUID
            let sharedTask: Task<PTBaseStructModel<T>, Error>

            if var entry = runningTasks[key],
               let existingTask = entry.task as? Task<PTBaseStructModel<T>, Error> {
                entry.waiterCount += 1
                runningTasks[key] = entry
                taskID = entry.id
                sharedTask = existingTask
            } else {
                let newID = UUID()
                let newTask = Task { try await task() }
                runningTasks[key] = RunningTask(id: newID,
                                                task: newTask,
                                                waiterCount: 1)
                taskID = newID
                sharedTask = newTask
            }

            let releaseWaiter: @Sendable () -> Void = {
                Task {
                    let shouldCancel = await self.releaseWaiter(key: key, id: taskID)
                    if shouldCancel {
                        sharedTask.cancel()
                    }
                }
            }
            let releaseGate = PTNetworkOnceGate()
            let releaseOnce: @Sendable () -> Void = {
                releaseGate.run(releaseWaiter)
            }

            do {
                let result = try await withTaskCancellationHandler(operation: {
                    try await sharedTask.value
                }, onCancel: releaseOnce)
                releaseOnce()
                try Task.checkCancellation()
                return result
            } catch {
                releaseOnce()
                throw error
            }
        }
    }

    internal func executeRaw(
        request: URLRequest,
        policy: PTNetworkDedupPolicy,
        namespace: String = "global",
        task: @escaping @Sendable () async throws -> PTNetworkResponseSnapshot
    ) async throws -> PTNetworkResponseSnapshot {
        guard request.httpBodyStream == nil || request.httpBody != nil else {
            return try await task()
        }
        switch policy {
        case .none:
            return try await task()
        default:
            let key = RequestKey(request: request,
                                 responseType: PTNetworkResponseSnapshot.self,
                                 namespace: namespace)
            let taskID: UUID
            let sharedTask: Task<PTNetworkResponseSnapshot, Error>

            if var entry = runningTasks[key],
               let existingTask = entry.task as? Task<PTNetworkResponseSnapshot, Error> {
                entry.waiterCount += 1
                runningTasks[key] = entry
                taskID = entry.id
                sharedTask = existingTask
            } else {
                let newID = UUID()
                let newTask = Task { try await task() }
                runningTasks[key] = RunningTask(id: newID,
                                                task: newTask,
                                                waiterCount: 1)
                taskID = newID
                sharedTask = newTask
            }

            let releaseWaiter: @Sendable () -> Void = {
                Task {
                    let shouldCancel = await self.releaseWaiter(key: key, id: taskID)
                    if shouldCancel {
                        sharedTask.cancel()
                    }
                }
            }
            let releaseGate = PTNetworkOnceGate()
            let releaseOnce: @Sendable () -> Void = {
                releaseGate.run(releaseWaiter)
            }

            do {
                let result = try await withTaskCancellationHandler(operation: {
                    try await sharedTask.value
                }, onCancel: releaseOnce)
                releaseOnce()
                try Task.checkCancellation()
                return result
            } catch {
                releaseOnce()
                throw error
            }
        }
    }

    private func releaseWaiter(key: RequestKey, id: UUID) -> Bool {
        guard var entry = runningTasks[key], entry.id == id else { return false }
        entry.waiterCount -= 1
        guard entry.waiterCount <= 0 else {
            runningTasks[key] = entry
            return false
        }
        runningTasks.removeValue(forKey: key)
        return true
    }
}

// English: This bridge makes an async download continuation finish exactly once without an actor hop.
// Español: Este puente garantiza que la continuación de una descarga asíncrona termine una sola vez sin cambiar de actor.
// 中文：这个桥接器保证异步下载 continuation 只结束一次，并且不需要切换 actor。
final class PTDownloadCancellationBridge: Sendable {
    private struct State: Sendable {
        var didFinish = false
        var cancellationRequested = false
        var cancelUnderlying: (@Sendable () -> Void)?
        var resumeCancellation: (@Sendable () -> Void)?
    }

    private let state = OSAllocatedUnfairLock(initialState: State())

    func install(resumeCancellation: @escaping @Sendable () -> Void) {
        let callback = state.withLock { state -> (@Sendable () -> Void)? in
            guard !state.didFinish else { return nil }
            state.resumeCancellation = resumeCancellation
            guard state.cancellationRequested else { return nil }
            state.didFinish = true
            state.cancelUnderlying = nil
            state.resumeCancellation = nil
            return resumeCancellation
        }
        callback?()
    }

    func install(cancelUnderlying: @escaping @Sendable () -> Void) {
        let shouldCancel = state.withLock { state -> Bool in
            guard !state.didFinish else { return state.cancellationRequested }
            state.cancelUnderlying = cancelUnderlying
            return state.cancellationRequested
        }
        if shouldCancel {
            cancelUnderlying()
        }
    }

    func finish() -> Bool {
        state.withLock { state in
            guard !state.didFinish else { return false }
            state.didFinish = true
            state.cancelUnderlying = nil
            state.resumeCancellation = nil
            return true
        }
    }

    func cancel() {
        let callbacks = state.withLock { state -> ((@Sendable () -> Void)?, (@Sendable () -> Void)?) in
            guard !state.didFinish else { return (nil, nil) }
            state.cancellationRequested = true
            let cancelUnderlying = state.cancelUnderlying
            state.cancelUnderlying = nil
            guard let resumeCancellation = state.resumeCancellation else {
                return (cancelUnderlying, nil)
            }
            state.didFinish = true
            state.resumeCancellation = nil
            return (cancelUnderlying, resumeCancellation)
        }
        callbacks.0?()
        callbacks.1?()
    }
}

// English: This gate releases one deduplicated waiter exactly once.
// Español: Esta compuerta libera exactamente una vez a cada espera deduplicada.
// 中文：这个闸门保证去重请求的每个等待者只释放一次。
private struct PTNetworkOnceGate: Sendable {
    private let didRun = OSAllocatedUnfairLock(initialState: false)

    func run(_ action: @escaping @Sendable () -> Void) {
        let shouldRun = didRun.withLock { didRun in
            guard !didRun else { return false }
            didRun = true
            return true
        }
        if shouldRun {
            action()
        }
    }
}

// English: This bridge cancels upload preparation and the Alamofire request from stream termination.
// Español: Este puente cancela la preparación y la solicitud de Alamofire al terminar el stream.
// 中文：这个桥接器在流结束时同时取消上传准备任务和 Alamofire 请求。
final class PTNetworkUploadCancellation: Sendable {
    private struct State: Sendable {
        var preparationTask: Task<Void, Never>?
        var request: UploadRequest?
        var isCancelled = false
    }

    private let state = OSAllocatedUnfairLock(initialState: State())

    func install(preparationTask: Task<Void, Never>) {
        let shouldCancel = state.withLock { state -> Bool in
            guard !state.isCancelled else { return true }
            state.preparationTask = preparationTask
            return false
        }
        if shouldCancel {
            preparationTask.cancel()
        }
    }

    func install(request: UploadRequest) {
        let shouldCancel = state.withLock { state -> Bool in
            guard !state.isCancelled else { return true }
            state.request = request
            return false
        }
        if shouldCancel {
            request.cancel()
        }
    }

    func cancel() {
        let resources = state.withLock { state -> (Task<Void, Never>?, UploadRequest?) in
            state.isCancelled = true
            let resources = (state.preparationTask, state.request)
            state.preparationTask = nil
            state.request = nil
            return resources
        }
        resources.0?.cancel()
        resources.1?.cancel()
    }
}
