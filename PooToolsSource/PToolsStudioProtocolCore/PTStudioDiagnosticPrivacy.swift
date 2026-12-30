import Foundation

/// Foundation-only privacy gate shared by Studio diagnostics and Debug producers.
/// Identities, parent references, and protocol version remain stable; only
/// human-readable content is redacted before transport or export.
public enum PTStudioDiagnosticPrivacy {
    private static let sensitiveKeys = [
        "authorization", "cookie", "token", "password", "secret",
        "credential", "private", "keychain", "sessionid", "apikey"
    ]

    public static func scrub(_ value: String) -> String {
        var result = String(value.prefix(256))
        let patterns: [(String, String)] = [
            (#"(?i)\b(bearer\s+)[a-z0-9._~+/-]+"#, "$1[REDACTED]"),
            (#"(?i)\b(token|password|secret|api[_-]?key|authorization)\s*[:=]\s*[^\s&,;]+"#, "$1=[REDACTED]"),
            (#"(?i)[a-z0-9._%+-]+@[a-z0-9.-]+\.[a-z]{2,}"#, "[REDACTED_EMAIL]"),
            (#"(?i)(https?://[^\s?#]+)\?[^\s#]+"#, "$1?[REDACTED]")
        ]
        for (pattern, replacement) in patterns {
            result = result.replacingOccurrences(of: pattern, with: replacement,
                                                  options: .regularExpression)
        }
        return result
    }

    public static func sanitize(_ reply: PTStudioDiagnosticReply) -> PTStudioDiagnosticReply {
        let entries = reply.entries.prefix(1_200).map { item in
            let attributes = item.attributes.filter { pair in
                !sensitiveKeys.contains(where: {
                    pair.key.replacingOccurrences(of: "_", with: "").lowercased().contains($0)
                })
            }.mapValues { scrub($0) }
            // Runtime collectors already omit secure previews. Keep the wire
            // boundary fail-closed for custom producers as well.
            let normalizedSensitivePreviewKeys = Set([
                "securetextentry", "issecuretextentry", "sensitivepreview"
            ])
            let hasSensitivePreview = item.attributes.contains { pair in
                let key = pair.key
                    .filter { $0 != "_" && $0 != "-" }
                    .lowercased()
                let value = pair.value.trimmingCharacters(in: .whitespacesAndNewlines)
                    .lowercased()
                return normalizedSensitivePreviewKeys.contains(key) &&
                    ["true", "1", "yes"].contains(value)
            }
            let constraints = item.constraints.prefix(80).map { constraint in
                PTStudioConstraint(
                    identifier: constraint.identifier.map(scrub),
                    firstItem: scrub(constraint.firstItem),
                    secondItem: constraint.secondItem.map(scrub),
                    axis: constraint.axis,
                    relation: constraint.relation,
                    constant: constraint.constant,
                    multiplier: constraint.multiplier,
                    priority: constraint.priority,
                    isActive: constraint.isActive,
                    canEditConstant: constraint.canEditConstant,
                    canEditPriority: constraint.canEditPriority,
                    canEditIdentifier: constraint.canEditIdentifier)
            }
            return PTStudioDiagnosticEntry(
                id: item.id, parentID: item.parentID, kind: item.kind,
                name: scrub(item.name), detail: item.detail.map(scrub),
                frame: item.frame, attributes: attributes,
                constraints: Array(constraints),
                previewBase64: hasSensitivePreview ? nil : item.previewBase64.flatMap { preview in
                    preview.utf8.count <= 120_000 ? preview : nil
                })
        }
        return PTStudioDiagnosticReply(
            id: reply.id, sessionID: reply.sessionID,
            success: reply.success, sceneIdentifier: reply.sceneIdentifier, message: reply.message.map(scrub),
            snapshotRevision: reply.snapshotRevision,
            entries: entries)
    }
}
