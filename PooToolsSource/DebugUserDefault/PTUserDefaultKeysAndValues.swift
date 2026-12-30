//
//  PTUserDefaultKeysAndValues.swift
//  PooTools_Example
//

import UIKit
#if SWIFT_PACKAGE
import ptools
#endif

@MainActor
final class PTUserDefaultKeysAndValues: NSObject {
    static let shares = PTUserDefaultKeysAndValues()

    enum ValueKind: String {
        case string
        case boolean
        case integer
        case decimal
        case date
        case data
        case collection
        case unknown
    }

    struct Entry {
        let key: String
        let kind: ValueKind
        let displayValue: String
        let editValue: String?
        let canEdit: Bool
        let canDelete: Bool
        let isSensitive: Bool
    }

    var showAllUserDefaultsKeys = false

    func entries() -> [Entry] {
        let persistentKeys = appPersistentKeys()
        let allValues = UserDefaults.standard.dictionaryRepresentation()
        let keys = (showAllUserDefaultsKeys ? Array(allValues.keys) : Array(persistentKeys))
            .filter { !$0.contains("LocalConsole_") && !$0.contains("LocalConsole.") }
            .sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }

        return keys.compactMap { key in
            guard let value = allValues[key] else { return nil }
            let isAppOwned = persistentKeys.contains(key)
            let isSensitive = Self.isSensitiveKey(key)
            let kind = Self.kind(of: value)
            let rawText = Self.editText(of: value, kind: kind)
            return Entry(key: key,
                         kind: kind,
                         displayValue: isSensitive ? "[REDACTED]" : Self.displayText(of: value, kind: kind),
                         editValue: isSensitive ? nil : rawText,
                         canEdit: isAppOwned && !isSensitive && Self.isEditable(kind: kind),
                         canDelete: isAppOwned && !key.hasPrefix("PTools.Debug."),
                         isSensitive: isSensitive)
        }
    }

    /// Compatibility projection for existing Debug menus. Values are already
    /// redacted; callers must use `setValue(_:for:)` for typed mutations.
    func keyAndValues() -> [[String: Any]] {
        entries().map { [$0.key: $0.displayValue] }
    }

    func setValue(_ text: String, for entry: Entry) -> Bool {
        guard entry.canEdit,
              let current = UserDefaults.standard.object(forKey: entry.key),
              let value = Self.parse(text, as: entry.kind, current: current) else { return false }
        UserDefaults.standard.set(value, forKey: entry.key)
        return true
    }

    func removeValue(for entry: Entry) -> Bool {
        guard entry.canDelete else { return false }
        UserDefaults.standard.removeObject(forKey: entry.key)
        return true
    }

    func entry(for key: String) -> Entry? {
        entries().first { $0.key == key }
    }

    private func appPersistentKeys() -> Set<String> {
        guard let bundleIdentifier = Bundle.main.bundleIdentifier,
              let values = UserDefaults.standard.persistentDomain(forName: bundleIdentifier) else {
            return []
        }
        return Set(values.keys)
    }

    private static func isSensitiveKey(_ key: String) -> Bool {
        let normalized = key.lowercased().replacingOccurrences(of: "-", with: "_")
        return ["token", "password", "passwd", "secret", "authorization", "cookie",
                "api_key", "apikey", "private_key", "email", "phone", "mobile",
                "session", "credential"].contains { normalized.contains($0) }
    }

    private static func kind(of value: Any) -> ValueKind {
        switch value {
        case is String: return .string
        case is Bool: return .boolean
        case let number as NSNumber:
            return String(cString: number.objCType) == "d" || String(cString: number.objCType) == "f"
                ? .decimal
                : .integer
        case is Date: return .date
        case is Data: return .data
        case is [Any], is [String: Any]: return .collection
        default: return .unknown
        }
    }

    private static func isEditable(kind: ValueKind) -> Bool {
        switch kind {
        case .string, .boolean, .integer, .decimal, .date, .data:
            return true
        case .collection, .unknown:
            return false
        }
    }

    private static func displayText(of value: Any, kind: ValueKind) -> String {
        switch kind {
        case .data:
            return "Data(\((value as? Data)?.count ?? 0) bytes)"
        case .date:
            return (value as? Date).map { ISO8601DateFormatter().string(from: $0) } ?? String(describing: value)
        default:
            return String(describing: value)
        }
    }

    private static func editText(of value: Any, kind: ValueKind) -> String? {
        switch kind {
        case .data:
            return (value as? Data)?.base64EncodedString()
        case .date:
            return (value as? Date).map { ISO8601DateFormatter().string(from: $0) }
        case .collection, .unknown:
            return nil
        default:
            return String(describing: value)
        }
    }

    private static func parse(_ text: String, as kind: ValueKind, current: Any) -> Any? {
        switch kind {
        case .string:
            return text
        case .boolean:
            switch text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
            case "true", "yes", "1": return true
            case "false", "no", "0": return false
            default: return nil
            }
        case .integer:
            guard let value = Int(text.trimmingCharacters(in: .whitespacesAndNewlines)) else { return nil }
            if current is Int8 { return Int8(exactly: value) }
            if current is Int16 { return Int16(exactly: value) }
            if current is Int32 { return Int32(exactly: value) }
            if current is Int64 { return Int64(value) }
            return value
        case .decimal:
            guard let value = Double(text.trimmingCharacters(in: .whitespacesAndNewlines)), value.isFinite else { return nil }
            return current is Float ? Float(value) : value
        case .date:
            return ISO8601DateFormatter().date(from: text)
        case .data:
            return Data(base64Encoded: text)
        case .collection, .unknown:
            return nil
        }
    }
}
