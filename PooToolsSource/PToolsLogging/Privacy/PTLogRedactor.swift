//
//  PTLogRedactor.swift
//  PToolsLogging
//
// English: Redacts sensitive log values before they reach persistent destinations.
// Español: Redacta los valores sensibles antes de que lleguen a destinos persistentes.
// 中文：在敏感日志写入持久化目标前进行脱敏。
//

import Foundation

public enum PTLogRedactor {
    public static let sensitiveKeys: Set<String> = [
        "password",
        "passwd",
        "token",
        "access_token",
        "refresh_token",
        "authorization",
        "cookie",
        "set-cookie",
        "secret",
        "private_key",
        "client_secret",
        "api_key",
        "session",
        "email",
        "phone",
        "mobile",
        "address",
        "user_id",
        "device_id",
        "latitude",
        "longitude"
    ]

    public static func isSensitiveKey(_ key: String) -> Bool {
        let normalizedKey = key.trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "-", with: "_")
        return sensitiveKeys.contains { normalizedKey == $0 || normalizedKey.contains($0) }
    }

    public static func redact(message: String, privacy: PTLogPrivacy) -> String {
        switch privacy {
        case .public:
            return redactText(message)
        case .privateData:
            return "[PRIVATE]"
        case .sensitive:
            return "[REDACTED]"
        }
    }

    // English: Redact common credential markers even when a legacy caller marked the whole message public.
    // Español: Oculta marcadores comunes de credenciales aunque un caller heredado haya marcado todo el mensaje como público.
    // 中文：即使旧调用方把整条消息标记为公开，也隐藏常见凭据标记。
    public static func redactText(_ value: String) -> String {
        var result = value
        let patterns: [(String, String)] = [
            (#"(?im)((?:authorization|cookie|set-cookie)\s*:\s*)[^\r\n]+"#, "$1[REDACTED]"),
            (#"(?i)\bBearer\s+[^\s,;&]+"#, "Bearer [REDACTED]"),
            (#"(?i)\b((?:access_token|refresh_token|token|api[_-]?key|password|passwd|secret|session|email|phone|mobile|user[_-]?id|device[_-]?id)\s*[:=]\s*)[^\s,;&]+"#, "$1[REDACTED]")
        ]
        for (pattern, replacement) in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern) else { continue }
            let range = NSRange(result.startIndex..<result.endIndex, in: result)
            result = regex.stringByReplacingMatches(in: result, range: range, withTemplate: replacement)
        }
        return result
    }

    public static func redact(metadata: PTLogMetadata,
                              privacy: PTLogPrivacy = .public) -> PTLogMetadata {
        metadata.reduce(into: PTLogMetadata()) { result, item in
            if isSensitiveKey(item.key) {
                result[item.key] = "[REDACTED]"
            } else {
                result[item.key] = redact(message: item.value, privacy: privacy)
            }
        }
    }

    public static func formatMetadata(_ metadata: PTLogMetadata,
                                     privacy: PTLogPrivacy = .public) -> String {
        let redacted = redact(metadata: metadata, privacy: privacy)
        guard !redacted.isEmpty else { return "" }
        return redacted.keys.sorted().compactMap { key in
            guard let value = redacted[key] else { return nil }
            return "\(key)=\(value)"
        }.joined(separator: " ")
    }

    // English: Create a safe immutable record for memory, Debug and Instruments consumers.
    // Español: Crea un registro inmutable y seguro para los consumidores de memoria, Debug e Instruments.
    // 中文：为内存、Debug 和 Instruments 消费者创建安全的不可变日志记录。
    public static func redact(record: PTLogRecord) -> PTLogRecord {
        PTLogRecord(sequence: record.sequence,
                    timestamp: record.timestamp,
                    level: record.level,
                    subsystem: record.subsystem,
                    category: record.category,
                    message: redact(message: record.message, privacy: record.privacy),
                    metadata: redact(metadata: record.metadata, privacy: record.privacy),
                    privacy: record.privacy,
                    file: record.file,
                    function: record.function,
                    line: record.line)
    }
}
