import Foundation
import CryptoKit

/// Stable wire-level fingerprinting belongs to the protocol owner, not the
/// UIKit-free Inspector snapshot core. Preview bytes are excluded so a wire
/// response can change its thumbnail without changing hierarchy identity.
public enum PTStudioDiagnosticSignature {
    public static func fingerprint(entries: [PTStudioDiagnosticEntry]) -> String? {
        let descriptors = entries.map { entry in
            PTStudioDiagnosticEntry(
                id: entry.id,
                parentID: entry.parentID,
                kind: entry.kind,
                name: entry.name,
                detail: entry.detail,
                frame: entry.frame,
                attributes: entry.attributes,
                constraints: entry.constraints,
                previewBase64: nil
            )
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(descriptors) else { return nil }
        let digest = SHA256.hash(data: data)
        return digest.map { String(format: "%02x", $0) }.joined()
    }
}
