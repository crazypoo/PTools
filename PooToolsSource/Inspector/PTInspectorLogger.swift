//
//  PTInspectorLogger.swift
//  PooTools_Example
//

import Foundation

/// The Inspector's smallest logging owner. It keeps diagnostic messages out
/// of the umbrella logger and never logs arbitrary object descriptions without
/// a bounded, redacted string.
enum PTInspectorLogger {
    static func debug(_ parts: Any...) {
        write(parts, level: "DEBUG")
    }

    static func warning(_ parts: Any...) {
        write(parts, level: "WARNING")
    }

    static func error(_ parts: Any...) {
        write(parts, level: "ERROR")
    }

    static func error(_ error: Error) {
        write([error.localizedDescription], level: "ERROR")
    }

    private static func write(_ parts: [Any], level: String) {
        let message = scrub(parts.map(String.init(describing:)).joined(separator: " "))
        guard !message.isEmpty else { return }
        #if DEBUG
        NSLog("[PTools Inspector][%@] %@", level, message)
        #endif
    }

    private static func scrub(_ value: String) -> String {
        let bounded = String(value.prefix(512))
        let sensitiveKeys = ["authorization", "password", "token", "cookie", "secret"]
        return sensitiveKeys.reduce(bounded) { result, key in
            result.replacingOccurrences(
                of: "(?i)\\b\(key)\\s*[:=]\\s*[^,;\\s]+",
                with: "\(key)=<redacted>",
                options: .regularExpression
            )
        }
    }
}
