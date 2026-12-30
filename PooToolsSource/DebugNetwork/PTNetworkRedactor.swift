// English: Redaction is applied before copy, sharing, export, and debug events.
// Español: La redacción se aplica antes de copiar, compartir, exportar y publicar eventos Debug.
// 中文：复制、分享、导出和 Debug 事件发布前统一执行脱敏。

import Foundation

public struct PTNetworkSensitiveKeyRegistry: Sendable, Codable, Equatable {
    public var keys: Set<String>

    public init(keys: Set<String> = [
        "authorization", "proxy-authorization", "cookie", "set-cookie", "x-api-key",
        "api_key", "token", "access_token", "refresh_token", "password", "passwd",
        "secret", "session", "code", "email", "phone", "mobile", "address",
        "user_id", "device_id", "latitude", "longitude"
    ]) {
        self.keys = Set(keys.map(Self.normalize))
    }

    public func contains(_ key: String) -> Bool {
        let normalized = Self.normalize(key)
        return keys.contains { normalized == $0 || normalized.contains($0) }
    }

    private static func normalize(_ value: String) -> String {
        value.trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "-", with: "_")
    }
}

public struct PTNetworkPrivacyPolicy: Sendable, Codable, Equatable {
    public static let redactedBinaryMarker = Data("[REDACTED_BINARY]".utf8)

    public var registry: PTNetworkSensitiveKeyRegistry
    public var replacement: String

    public init(registry: PTNetworkSensitiveKeyRegistry = .init(), replacement: String = "[REDACTED]") {
        self.registry = registry
        self.replacement = replacement
    }

    public static let `default` = PTNetworkPrivacyPolicy()

    public func redact(_ request: PTNetworkRequestSnapshot) -> PTNetworkRequestSnapshot {
        let contentType = request.headers.first { $0.key.caseInsensitiveCompare("Content-Type") == .orderedSame }?.value
        return PTNetworkRequestSnapshot(url: redact(request.url),
                                        method: request.method,
                                        headers: redact(request.headers),
                                        body: redact(request.body, mimeType: contentType),
                                        startedAt: request.startedAt)
    }

    public func redact(_ response: PTNetworkCaptureResponseSnapshot) -> PTNetworkCaptureResponseSnapshot {
        PTNetworkCaptureResponseSnapshot(statusCode: response.statusCode,
                                  headers: redact(response.headers),
                                  mimeType: response.mimeType,
                                  body: redact(response.body, mimeType: response.mimeType))
    }

    public func redact(_ redirect: PTNetworkRedirectSnapshot) -> PTNetworkRedirectSnapshot {
        PTNetworkRedirectSnapshot(from: redact(redirect.from),
                                  to: redact(redirect.to),
                                  statusCode: redirect.statusCode,
                                  timestamp: redirect.timestamp)
    }

    public func redact(_ error: PTNetworkCaptureError) -> PTNetworkCaptureError {
        PTNetworkCaptureError(domain: error.domain,
                              code: error.code,
                              description: redactText(error.description),
                              failureReason: error.failureReason.map(redactText))
    }

    public func redact(_ body: PTNetworkBodyCapture, mimeType: String? = nil) -> PTNetworkBodyCapture {
        switch body {
        case .none:
            return .none
        case let .complete(data, totalBytes):
            return .complete(data: redact(data, mimeType: mimeType), totalBytes: totalBytes)
        case let .truncated(preview, capturedBytes, totalBytes):
            return .truncated(preview: redact(preview, mimeType: mimeType),
                              capturedBytes: capturedBytes,
                              totalBytes: totalBytes)
        case let .file(_, preview, totalBytes):
            // A file URL is a storage capability, not a safe export value.
            // Convert it to a bounded preview so redacted records cannot leak
            // local paths or hand an exporter a live file handle.
            return .truncated(preview: preview.map { redact($0, mimeType: mimeType) }
                                ?? Self.redactedBinaryMarker,
                              capturedBytes: Int64(preview?.count ?? 0),
                              totalBytes: totalBytes)
        }
    }

    public func redact(_ url: URL) -> URL {
        guard var components = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
            return url
        }
        components.user = nil
        components.password = nil
        components.queryItems = (components.queryItems ?? []).map { item in
            guard registry.contains(item.name) else { return item }
            return URLQueryItem(name: item.name, value: replacement)
        }
        let pathSegments = components.path.split(separator: "/", omittingEmptySubsequences: false)
        var redactedPathSegments = pathSegments.map(String.init)
        for index in redactedPathSegments.indices {
            let segment = redactedPathSegments[index]
            if registry.contains(segment), redactedPathSegments.index(after: index) < redactedPathSegments.endIndex {
                let nextIndex = redactedPathSegments.index(after: index)
                redactedPathSegments[nextIndex] = replacement
            }
            redactedPathSegments[index] = redactText(segment)
        }
        components.path = redactedPathSegments.joined(separator: "/")
        if components.fragment != nil { components.fragment = replacement }
        return components.url ?? url
    }

    public func redact(_ headers: [String: String]) -> [String: String] {
        headers.reduce(into: [:]) { result, pair in
            result[pair.key] = registry.contains(pair.key) ? replacement : redactText(pair.value)
        }
    }

    public func redact(_ data: Data, mimeType: String?) -> Data {
        guard let mimeType else { return Self.redactedBinaryMarker }
        if mimeType.localizedCaseInsensitiveContains("json") {
            guard var object = try? JSONSerialization.jsonObject(with: data) else {
                return Self.redactedBinaryMarker
            }
            redactJSON(&object)
            return (try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys]))
                ?? Self.redactedBinaryMarker
        }
        guard mimeType.localizedCaseInsensitiveContains("text") || mimeType.localizedCaseInsensitiveContains("urlencoded"),
              let text = String(data: data, encoding: .utf8) else {
            return Self.redactedBinaryMarker
        }
        return Data(redactText(text).utf8)
    }

    private func redactText(_ value: String) -> String {
        var result = value
        let patterns: [(String, String)] = [
            (#"(?im)((?:authorization|cookie|set-cookie)\s*:\s*)[^\r\n]+"#, "$1\(replacement)"),
            (#"(?i)\bBearer\s+[^\s,;&]+"#, "Bearer \(replacement)"),
            (#"(?i)([\"']?(?:access_token|refresh_token|token|api[_-]?key|password|passwd|secret|session|email|phone|mobile|user[_-]?id|device[_-]?id)[\"']?\s*[:=]\s*[\"']?)[^\s,;&\"']+"#, "$1\(replacement)"),
            (#"(?i)([?&](?:access_token|refresh_token|token|api[_-]?key|password|passwd|secret|session|email|phone|mobile|user[_-]?id|device[_-]?id)=)[^&#]+"#, "$1\(replacement)")
        ]
        for (pattern, replacementTemplate) in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern) else { continue }
            let range = NSRange(result.startIndex..<result.endIndex, in: result)
            result = regex.stringByReplacingMatches(in: result, range: range, withTemplate: replacementTemplate)
        }
        return result
    }

    private func redactJSON(_ value: inout Any) {
        if var dictionary = value as? [String: Any] {
            for key in dictionary.keys {
                if registry.contains(key) {
                    dictionary[key] = replacement
                } else if var child = dictionary[key] {
                    redactJSON(&child)
                    dictionary[key] = child
                }
            }
            value = dictionary
            return
        }
        if var array = value as? [Any] {
            for index in array.indices {
                redactJSON(&array[index])
            }
            value = array
        }
    }
}

public enum PTNetworkRedactor {
    public static func redact(url: URL, policy: PTNetworkPrivacyPolicy = .default) -> URL {
        policy.redact(url)
    }

    public static func redact(headers: [String: String], policy: PTNetworkPrivacyPolicy = .default) -> [String: String] {
        policy.redact(headers)
    }

    public static func redact(record: PTNetworkCaptureRecord,
                              policy: PTNetworkPrivacyPolicy = .default) -> PTNetworkCaptureRecord {
        record.redacted(using: policy)
    }
}
