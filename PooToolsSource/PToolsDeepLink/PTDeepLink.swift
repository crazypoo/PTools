// English: Normalize URL schemes and universal links into Foundation route requests.
// Español: Normaliza esquemas URL y universal links en solicitudes de rutas de Foundation.
// 中文：将 URL Scheme 和 Universal Link 归一化为 Foundation 路由请求。

import Foundation
#if SWIFT_PACKAGE
import PToolsRouteCore
#endif

public struct PTDeepLinkConfiguration: Sendable, Equatable {
    public let schemes: Set<String>
    public let universalLinkHosts: Set<String>
    public let customSchemeHosts: [String: Set<String>]
    public let customSchemePorts: [String: Set<Int>]

    public init(schemes: Set<String> = [],
                universalLinkHosts: Set<String> = [],
                customSchemeHosts: [String: Set<String>] = [:],
                customSchemePorts: [String: Set<Int>] = [:]) {
        self.schemes = Set(schemes.map(Self.normalize).filter { !$0.isEmpty })
        self.universalLinkHosts = Set(universalLinkHosts.map(Self.normalizeHost).filter { !$0.isEmpty })
        var normalizedHosts: [String: Set<String>] = [:]
        for (key, hosts) in customSchemeHosts {
            normalizedHosts[Self.normalize(key), default: []].formUnion(hosts.map(Self.normalizeHost).filter { !$0.isEmpty })
        }
        self.customSchemeHosts = normalizedHosts
        var normalizedPorts: [String: Set<Int>] = [:]
        for (key, ports) in customSchemePorts {
            normalizedPorts[Self.normalize(key), default: []].formUnion(ports.filter { (1...65_535).contains($0) })
        }
        self.customSchemePorts = normalizedPorts
    }

    private static func normalize(_ value: String) -> String {
        value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    fileprivate static func normalizeHost(_ value: String) -> String {
        normalize(value).trimmingCharacters(in: CharacterSet(charactersIn: "."))
    }
}

public enum PTDeepLinkError: Error, Sendable, Equatable {
    case invalidURL
    case unsupportedScheme
    case unsupportedHost
    case missingRoute
}

public enum PTDeepLinkParser {
    public static func request(from url: URL,
                               configuration: PTDeepLinkConfiguration = .init()) throws -> PTRouteRequest {
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let scheme = components.scheme?.lowercased() else {
            throw PTDeepLinkError.invalidURL
        }

        let isUniversalLink = scheme == "http" || scheme == "https"
        if isUniversalLink {
            guard let host = components.host.map(PTDeepLinkConfiguration.normalizeHost),
                  !host.isEmpty,
                  configuration.universalLinkHosts.contains(host),
                  components.user == nil,
                  components.password == nil,
                  Self.isASCIIHost(host),
                  Self.isDefaultPort(components.port, scheme: scheme) else {
                throw PTDeepLinkError.unsupportedHost
            }
        } else {
            guard configuration.schemes.contains(scheme),
                  components.user == nil,
                  components.password == nil else {
                throw PTDeepLinkError.unsupportedScheme
            }
            if let host = components.host, !host.isEmpty {
                let normalizedHost = PTDeepLinkConfiguration.normalizeHost(host)
                guard Self.isASCIIHost(normalizedHost),
                      configuration.customSchemeHosts[scheme].map({ $0.isEmpty || $0.contains(normalizedHost) }) ?? true else {
                    throw PTDeepLinkError.unsupportedHost
                }
            }
            if let port = components.port {
                guard let allowedPorts = configuration.customSchemePorts[scheme], allowedPorts.contains(port) else {
                    throw PTDeepLinkError.unsupportedHost
                }
            }
        }

        var segments: [String] = []
        if !isUniversalLink, let host = components.host, !host.isEmpty {
            segments.append(host)
        }
        segments.append(contentsOf: components.path.split(separator: "/").map(String.init))
        guard let routeName = segments.first, !routeName.isEmpty else {
            throw PTDeepLinkError.missingRoute
        }

        var parameters: [String: PTRouteParameter] = [:]
        for (index, value) in segments.dropFirst().enumerated() {
            parameters["path\(index)"] = try parameter(for: value)
        }
        var seenQueryNames = Set<String>()
        for item in components.queryItems ?? [] {
            guard !item.name.isEmpty, let value = item.value else { continue }
            let key = item.name.lowercased()
            if !seenQueryNames.insert(key).inserted {
                if Self.isSecuritySensitiveQueryKey(key) { throw PTDeepLinkError.invalidURL }
                continue
            }
            if Self.isSecuritySensitiveQueryKey(key) { throw PTDeepLinkError.invalidURL }
            parameters[item.name] = try parameter(for: value)
        }

        let source: PTRouteSource = isUniversalLink ? .universalLink : .urlScheme
        return PTRouteRequest(route: PTRoute(id: PTRouteID(rawValue: routeName),
                                             pathComponents: segments),
                              parameters: parameters,
                              source: source)
    }

    public static func request(from userActivity: NSUserActivity,
                               configuration: PTDeepLinkConfiguration = .init()) throws -> PTRouteRequest {
        if let webpageURL = userActivity.webpageURL {
            return try request(from: webpageURL, configuration: configuration).with(source: .userActivity)
        }
        guard !userActivity.activityType.isEmpty else { throw PTDeepLinkError.missingRoute }
        return PTRouteRequest(route: PTRoute(id: PTRouteID(rawValue: userActivity.activityType)),
                              source: .userActivity)
    }

    public static func request(fromSpotlight spotlightActivity: NSUserActivity,
                               configuration: PTDeepLinkConfiguration = .init()) throws -> PTRouteRequest {
        try request(from: spotlightActivity, configuration: configuration).with(source: .spotlight)
    }

    private static func parameter(for value: String) throws -> PTRouteParameter {
        if let bool = Bool(value.lowercased()) { return .boolean(bool) }
        if let integer = Int64(value) { return .integer(integer) }
        if let double = Double(value) {
            guard double.isFinite else { throw PTDeepLinkError.invalidURL }
            return .double(double)
        }
        if let url = URL(string: value), url.scheme != nil { return .url(url) }
        return .string(value)
    }

    private static func isSecuritySensitiveQueryKey(_ key: String) -> Bool {
        key == "route" || key == "action" || key == "token" || key == "scheme" || key == "host" || key == "port" || key.hasPrefix("path")
    }

    private static func isASCIIHost(_ host: String) -> Bool {
        !host.isEmpty && host.unicodeScalars.allSatisfy { scalar in
            (scalar.value >= 0x30 && scalar.value <= 0x39) ||
            (scalar.value >= 0x41 && scalar.value <= 0x5A) ||
            (scalar.value >= 0x61 && scalar.value <= 0x7A) ||
            scalar.value == 0x2D || scalar.value == 0x2E || scalar.value == 0x3A
        }
    }

    private static func isDefaultPort(_ port: Int?, scheme: String) -> Bool {
        guard let port else { return true }
        return (scheme == "http" && port == 80) || (scheme == "https" && port == 443)
    }
}

public struct PTDeepLinkContract: Sendable, Equatable {
    public let configuration: PTDeepLinkConfiguration

    public init(configuration: PTDeepLinkConfiguration) {
        self.configuration = configuration
    }

    public func request(from url: URL) throws -> PTRouteRequest {
        try PTDeepLinkParser.request(from: url, configuration: configuration)
    }

    public func request(from userActivity: NSUserActivity) throws -> PTRouteRequest {
        try PTDeepLinkParser.request(from: userActivity, configuration: configuration)
    }
}
