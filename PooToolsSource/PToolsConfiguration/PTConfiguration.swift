// English: Typed, vendor-neutral configuration and feature-flag infrastructure for iOS 17+.
// Español: Infraestructura de configuración y feature flags tipada y neutral frente a proveedores para iOS 17+.
// 中文：面向 iOS 17+ 的类型化、与厂商无关的配置和功能开关基础设施。

import Foundation

#if SWIFT_PACKAGE
import PToolsStorage
import PToolsStorageCore
#endif

public enum PTConfigurationEnvironment: String, Codable, Hashable, Sendable {
    case development
    case staging
    case production
}

public struct PTConfigKey<Value: Codable & Sendable>: Sendable {
    public let name: String
    public let defaultValue: Value

    public init(name: String, defaultValue: Value) {
        self.name = name
        self.defaultValue = defaultValue
    }
}

public enum PTConfigurationSource: String, Codable, Hashable, Sendable, CaseIterable {
    case defaults
    case bundle
    case environment
    case localOverride
    case remote
    case debugOverride
}

public enum PTFeatureFlagState: String, Codable, Hashable, Sendable {
    case enabled
    case disabled
    case conditional
    case unknown
}

public enum PTConfigurationCondition: Codable, Hashable, Sendable {
    case environment(PTConfigurationEnvironment)
    case minimumOSVersion(String)
    case minimumAppVersion(String)
    case locale(String)
    case deviceFamily(String)

    fileprivate func matches(_ context: PTConfigurationContext) -> Bool {
        switch self {
        case .environment(let value):
            return value == context.environment
        case .minimumOSVersion(let value):
            return PTConfigurationVersion.isAtLeast(context.osVersion, value)
        case .minimumAppVersion(let value):
            return PTConfigurationVersion.isAtLeast(context.appVersion, value)
        case .locale(let value):
            return context.locale.caseInsensitiveCompare(value) == .orderedSame
        case .deviceFamily(let value):
            return context.deviceFamily.caseInsensitiveCompare(value) == .orderedSame
        }
    }

}

public struct PTFeatureFlagDefinition: Codable, Hashable, Sendable {
    public let name: String
    public let defaultState: PTFeatureFlagState
    public let conditions: [PTConfigurationCondition]
    public let targeting: PTConfigurationTargeting?

    public init(name: String,
                defaultState: PTFeatureFlagState = .unknown,
                conditions: [PTConfigurationCondition] = [],
                targeting: PTConfigurationTargeting? = nil) {
        self.name = name
        self.defaultState = defaultState
        self.conditions = conditions
        self.targeting = targeting
    }

    fileprivate func evaluate(in context: PTConfigurationContext) -> PTFeatureFlagState {
        guard defaultState == .conditional else { return defaultState }
        let conditionsMatch = conditions.allSatisfy { $0.matches(context) }
        let targetingMatches = targeting?.matches(context) ?? true
        return conditionsMatch && targetingMatches ? .enabled : .disabled
    }
}

public struct PTConfigurationContext: Codable, Hashable, Sendable {
    public let environment: PTConfigurationEnvironment
    public let appVersion: String
    public let buildNumber: String
    public let osVersion: String
    public let deviceFamily: String
    public let locale: String

    public init(environment: PTConfigurationEnvironment = .production,
                appVersion: String = "0",
                buildNumber: String = "0",
                osVersion: String = ProcessInfo.processInfo.operatingSystemVersionString,
                deviceFamily: String = "unknown",
                locale: String = Locale.current.identifier) {
        self.environment = environment
        self.appVersion = appVersion
        self.buildNumber = buildNumber
        self.osVersion = osVersion
        self.deviceFamily = deviceFamily
        self.locale = locale
    }

    /// Stable, context-complete suffix for persisted configuration records.
    /// App/build/OS/locale changes must not reuse another context's snapshot.
    public var persistenceKeySuffix: String {
        let material = [environment.rawValue, appVersion, buildNumber, osVersion, deviceFamily, locale]
            .joined(separator: "\u{1F}")
        return Data(material.utf8).base64EncodedString()
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "=", with: "")
    }
}

public struct PTConfigurationSnapshot: Codable, Hashable, Sendable {
    public let context: PTConfigurationContext
    public let values: [String: Data]
    public let sources: [String: PTConfigurationSource]
    public let flags: [String: PTFeatureFlagState]
    public let createdAt: Date
    public let revision: UInt64

    public init(context: PTConfigurationContext,
                values: [String: Data] = [:],
                sources: [String: PTConfigurationSource] = [:],
                flags: [String: PTFeatureFlagState] = [:],
                createdAt: Date = .now,
                revision: UInt64 = 0) {
        self.context = context
        self.values = values
        self.sources = sources
        self.flags = flags
        self.createdAt = createdAt
        self.revision = revision
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        context = try container.decode(PTConfigurationContext.self, forKey: .context)
        values = try container.decode([String: Data].self, forKey: .values)
        sources = try container.decodeIfPresent([String: PTConfigurationSource].self, forKey: .sources) ?? [:]
        flags = try container.decodeIfPresent([String: PTFeatureFlagState].self, forKey: .flags) ?? [:]
        createdAt = try container.decodeIfPresent(Date.self, forKey: .createdAt) ?? .now
        revision = try container.decodeIfPresent(UInt64.self, forKey: .revision) ?? 0
    }

    private enum CodingKeys: String, CodingKey {
        case context, values, sources, flags, createdAt, revision
    }

    public func value<Value: Codable & Sendable>(for key: PTConfigKey<Value>) throws -> Value {
        guard let data = values[key.name] else { return key.defaultValue }
        do {
            return try JSONDecoder().decode(Value.self, from: data)
        } catch {
            throw PTConfigurationError.decodingFailed(key.name)
        }
    }

    public func flagState(for name: String) -> PTFeatureFlagState {
        flags[name] ?? .unknown
    }

    public func source(for key: String) -> PTConfigurationSource? {
        sources[key]
    }

    public func isEnabled(_ name: String) -> Bool {
        flagState(for: name) == .enabled
    }

    public func isKillSwitchActive(_ name: String) -> Bool {
        guard let data = values["kill-switch.\(name)"],
              let active = try? JSONDecoder().decode(Bool.self, from: data) else { return false }
        return active
    }
}

public enum PTConfigurationError: Error, Codable, Hashable, Sendable {
    case invalidKey
    case encodingFailed(String)
    case decodingFailed(String)
    case remoteProviderFailed
    case remoteHTTPStatus(Int)
    case killSwitchActive(String)
    case signedConfigurationExpired
    case signatureInvalid
    case duplicateFlag(String)
    case refreshSuperseded
    case storageFailed(String)
}

// English: Targeting values are evaluated before a feature becomes visible to the caller.
// Español: Los valores de targeting se evalúan antes de exponer una feature al caller.
// 中文：功能开关对调用方可见前，先统一评估这些定向条件。
public struct PTConfigurationTargeting: Codable, Hashable, Sendable {
    public let environment: PTConfigurationEnvironment?
    public let minimumAppVersion: String?
    public let minimumBuildNumber: Int?
    public let locale: String?
    public let deviceFamily: String?
    public let percentage: Int?
    public let stableIdentifier: String?

    public init(environment: PTConfigurationEnvironment? = nil,
                minimumAppVersion: String? = nil,
                minimumBuildNumber: Int? = nil,
                locale: String? = nil,
                deviceFamily: String? = nil,
                percentage: Int? = nil,
                stableIdentifier: String? = nil) {
        self.environment = environment
        self.minimumAppVersion = minimumAppVersion
        self.minimumBuildNumber = minimumBuildNumber
        self.locale = locale
        self.deviceFamily = deviceFamily
        self.percentage = percentage
        self.stableIdentifier = stableIdentifier
    }

    public func matches(_ context: PTConfigurationContext) -> Bool {
        if let environment, environment != context.environment { return false }
        if let minimumAppVersion,
           !PTConfigurationVersion.isAtLeast(context.appVersion, minimumAppVersion) { return false }
        if let minimumBuildNumber,
           (Int(context.buildNumber) ?? 0) < minimumBuildNumber { return false }
        if let locale,
           context.locale.caseInsensitiveCompare(locale) != .orderedSame { return false }
        if let deviceFamily,
           context.deviceFamily.caseInsensitiveCompare(deviceFamily) != .orderedSame { return false }
        if let percentage {
            let key = stableIdentifier ?? context.appVersion + ":" + context.buildNumber
            let hash = key.utf8.reduce(UInt64(0)) { ($0 &* 31) &+ UInt64($1) }
            if Int(hash % 100) >= min(max(percentage, 0), 100) { return false }
        }
        return true
    }
}

public enum PTConfigurationVersion {
    public static func isAtLeast(_ lhs: String, _ rhs: String) -> Bool {
        guard let left = parse(lhs), let right = parse(rhs) else { return false }
        for index in 0..<max(left.core.count, right.core.count) {
            let l = index < left.core.count ? left.core[index] : 0
            let r = index < right.core.count ? right.core[index] : 0
            if l != r { return l > r }
        }
        switch (left.prerelease, right.prerelease) {
        case (nil, nil): return true
        case (nil, .some): return true
        case (.some, nil): return false
        case let (.some(leftParts), .some(rightParts)):
            for index in 0..<max(leftParts.count, rightParts.count) {
                guard index < leftParts.count else { return true }
                guard index < rightParts.count else { return false }
                let l = leftParts[index]
                let r = rightParts[index]
                if l == r { continue }
                return comparePrereleaseIdentifiers(l, r) > 0
            }
            return true
        }
    }

    private struct ParsedVersion {
        let core: [Int]
        let prerelease: [String]?
        let buildMetadata: [String]?
    }

    private static func parse(_ value: String) -> ParsedVersion? {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        // Match the complete input. firstMatch on an unanchored expression
        // previously accepted values such as "1.2.3-invalid suffix".
        let pattern = #"^([0-9]+(?:\.[0-9]+)*)(?:-([0-9A-Za-z-]+(?:\.[0-9A-Za-z-]+)*))?(?:\+([0-9A-Za-z-]+(?:\.[0-9A-Za-z-]+)*))?$"#
        guard let expression = try? NSRegularExpression(pattern: pattern),
              let match = expression.firstMatch(in: trimmed,
                                                range: NSRange(trimmed.startIndex..., in: trimmed)),
              match.range.location == 0,
              match.range.length == trimmed.utf16.count,
              let coreRange = Range(match.range(at: 1), in: trimmed) else {
            return nil
        }
        let coreParts = trimmed[coreRange].split(separator: ".", omittingEmptySubsequences: false)
        var core: [Int] = []
        for part in coreParts {
            let value = String(part)
            guard value == "0" || !value.hasPrefix("0"),
                  let component = Int(value) else { return nil }
            core.append(component)
        }
        guard !core.isEmpty else { return nil }

        let prerelease: [String]?
        if match.range(at: 2).location != NSNotFound,
           let range = Range(match.range(at: 2), in: trimmed) {
            let parts = trimmed[range].split(separator: ".").map(String.init)
            guard !parts.isEmpty,
                  parts.allSatisfy({
                      !$0.isEmpty && (!isNumericIdentifier($0) || $0 == "0" || !$0.hasPrefix("0"))
                  }) else { return nil }
            prerelease = parts
        } else {
            prerelease = nil
        }

        let buildMetadata: [String]?
        if match.range(at: 3).location != NSNotFound,
           let range = Range(match.range(at: 3), in: trimmed) {
            let parts = trimmed[range].split(separator: ".").map(String.init)
            guard !parts.isEmpty, parts.allSatisfy({ !$0.isEmpty }) else { return nil }
            buildMetadata = parts
        } else {
            buildMetadata = nil
        }
        return ParsedVersion(core: core, prerelease: prerelease, buildMetadata: buildMetadata)
    }

    private static func isNumericIdentifier(_ value: String) -> Bool {
        !value.isEmpty && value.unicodeScalars.allSatisfy { scalar in
            scalar.value >= 48 && scalar.value <= 57
        }
    }

    /// SemVer compares numeric prerelease identifiers by numeric value without
    /// converting them to Int, so valid arbitrarily large identifiers remain
    /// comparable instead of being rejected for integer overflow.
    private static func comparePrereleaseIdentifiers(_ lhs: String, _ rhs: String) -> Int {
        let leftIsNumeric = isNumericIdentifier(lhs)
        let rightIsNumeric = isNumericIdentifier(rhs)
        switch (leftIsNumeric, rightIsNumeric) {
        case (true, true):
            if lhs.count != rhs.count { return lhs.count > rhs.count ? 1 : -1 }
            return lhs == rhs ? 0 : (lhs > rhs ? 1 : -1)
        case (true, false): return -1
        case (false, true): return 1
        case (false, false): return lhs == rhs ? 0 : (lhs > rhs ? 1 : -1)
        }
    }
}

public protocol PTConfigurationProvider: Sendable {
    func values(for context: PTConfigurationContext) async throws -> [String: Data]
}

public actor PTConfigurationStore {
    private let context: PTConfigurationContext
    private let provider: (any PTConfigurationProvider)?
    private let storage: PTStorage?
    private var layers: [PTConfigurationSource: [String: Data]]
    private var definitions: [String: PTFeatureFlagDefinition]
    private let invalidFlagNames: Set<String>
    private var currentSnapshot: PTConfigurationSnapshot
    private var refreshGeneration = 0

    private var persistedSnapshotKey: PTStorageKey<PTConfigurationSnapshot> {
        PTStorageKey<PTConfigurationSnapshot>("configuration.snapshot.\(context.persistenceKeySuffix)")
    }

    private let legacySnapshotKey = PTStorageKey<PTConfigurationSnapshot>("configuration.snapshot")

    public init(context: PTConfigurationContext = .init(),
                defaults: [String: Data] = [:],
                bundle: [String: Data] = [:],
                environment: [String: Data] = [:],
                localOverrides: [String: Data] = [:],
                flags: [PTFeatureFlagDefinition] = [],
                provider: (any PTConfigurationProvider)? = nil,
                storage: PTStorage? = nil) {
        self.context = context
        self.provider = provider
        self.storage = storage
        self.layers = [
            .defaults: defaults,
            .bundle: bundle,
            .environment: environment,
            .localOverride: localOverrides
        ]
        var definitions: [String: PTFeatureFlagDefinition] = [:]
        var invalidFlagNames: Set<String> = []
        for flag in flags {
            let name = flag.name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty else {
                invalidFlagNames.insert(flag.name)
                continue
            }
            guard definitions[name] == nil else {
                invalidFlagNames.insert(name)
                continue
            }
            definitions[name] = flag
        }
        self.definitions = definitions
        self.invalidFlagNames = invalidFlagNames
        self.currentSnapshot = PTConfigurationSnapshot(context: context)
    }

    public func refresh() async throws -> PTConfigurationSnapshot {
        guard invalidFlagNames.isEmpty else {
            throw PTConfigurationError.duplicateFlag(invalidFlagNames.sorted().first ?? "")
        }
        refreshGeneration &+= 1
        let generation = refreshGeneration
        let previousRemoteLayer = layers[.remote]
        if let provider {
            do {
                let values = try await provider.values(for: context)
                guard generation == refreshGeneration else { throw PTConfigurationError.refreshSuperseded }
                try validateRemoteValues(values)
                layers[.remote] = values
            } catch {
                if let error = error as? PTConfigurationError, error == .refreshSuperseded {
                    throw error
                }
                if let storage,
                   let cached = try? await loadPersistedSnapshot(from: storage),
                   cached.context == context {
                    guard generation == refreshGeneration else { throw PTConfigurationError.refreshSuperseded }
                    currentSnapshot = cached
                    return cached
                }
                guard generation == refreshGeneration else { throw PTConfigurationError.refreshSuperseded }
                if !currentSnapshot.values.isEmpty { return currentSnapshot }
                throw PTConfigurationError.remoteProviderFailed
            }
        }

        var resolved: [String: Data] = [:]
        var resolvedSources: [String: PTConfigurationSource] = [:]
        for source in [PTConfigurationSource.defaults,
                       .bundle,
                       .environment,
                       .localOverride,
                       .remote,
            .debugOverride] {
            for (key, value) in layers[source] ?? [:] {
                resolved[key] = value
                resolvedSources[key] = source
            }
        }

        var resolvedFlags: [String: PTFeatureFlagState] = [:]
        for definition in definitions.values {
            if let data = resolved[flagKey(definition.name)],
               let state = try? JSONDecoder().decode(PTFeatureFlagState.self, from: data) {
                resolvedFlags[definition.name] = state == .conditional
                    ? definition.evaluate(in: context)
                    : state
            } else {
                resolvedFlags[definition.name] = definition.evaluate(in: context)
            }
        }

        guard generation == refreshGeneration else { throw PTConfigurationError.refreshSuperseded }
        let snapshot = PTConfigurationSnapshot(context: context,
                                               values: resolved,
                                               sources: resolvedSources,
                                               flags: resolvedFlags,
                                               revision: UInt64(max(0, generation)))
        if let storage {
            do {
                try await storage.set(snapshot,
                                      for: persistedSnapshotKey)
            } catch {
                if generation == refreshGeneration {
                    layers[.remote] = previousRemoteLayer
                }
                if generation != refreshGeneration {
                    throw PTConfigurationError.refreshSuperseded
                }
                throw PTConfigurationError.storageFailed(String(describing: error))
            }
            guard generation == refreshGeneration else { throw PTConfigurationError.refreshSuperseded }
        }
        currentSnapshot = snapshot
        return snapshot
    }

    public func snapshot() -> PTConfigurationSnapshot {
        currentSnapshot
    }

    public func value<Value: Codable & Sendable>(for key: PTConfigKey<Value>) throws -> Value {
        try currentSnapshot.value(for: key)
    }

    public func value<Value: Codable & Sendable>(for key: PTConfigKey<Value>,
                                                 in snapshot: PTConfigurationSnapshot) throws -> Value {
        try snapshot.value(for: key)
    }

    public func ensureKillSwitchIsInactive(_ name: String,
                                           in snapshot: PTConfigurationSnapshot? = nil) throws {
        let value = snapshot ?? currentSnapshot
        if value.isKillSwitchActive(name) {
            throw PTConfigurationError.killSwitchActive(name)
        }
    }

    public func setLocalOverride<Value: Codable & Sendable>(_ value: Value,
                                                            for key: PTConfigKey<Value>) throws {
        try set(value, for: key, source: .localOverride)
    }

    public func setFlag(_ state: PTFeatureFlagState, name: String,
                       source: PTConfigurationSource = .localOverride) throws {
        guard !name.isEmpty else { throw PTConfigurationError.invalidKey }
        try set(state, for: PTConfigKey(name: flagKey(name), defaultValue: .unknown), source: source)
    }

    public func loadCachedSnapshot() async throws -> PTConfigurationSnapshot? {
        guard let storage,
              let cached = try await loadPersistedSnapshot(from: storage) else {
            return nil
        }
        guard cached.context == context else { return nil }
        refreshGeneration = max(refreshGeneration, Int(min(cached.revision, UInt64(Int.max))))
        currentSnapshot = cached
        return cached
    }

    private func loadPersistedSnapshot(from storage: PTStorage) async throws -> PTConfigurationSnapshot? {
        if let scoped = try await storage.value(for: persistedSnapshotKey) {
            return scoped
        }
        // Read the pre-V5 key only as a migration source, and only accept a
        // snapshot whose embedded context is an exact match.
        guard let legacy = try await storage.value(for: legacySnapshotKey),
              legacy.context == context else { return nil }
        try? await storage.set(legacy, for: persistedSnapshotKey)
        return legacy
    }

#if DEBUG
    public func setDebugOverride<Value: Codable & Sendable>(_ value: Value,
                                                             for key: PTConfigKey<Value>) throws {
        try set(value, for: key, source: .debugOverride)
    }

    public func resetDebugOverrides() {
        layers[.debugOverride] = nil
    }
#endif

    private func set<Value: Codable & Sendable>(_ value: Value,
                                                for key: PTConfigKey<Value>,
                                                source: PTConfigurationSource) throws {
        guard !key.name.isEmpty else { throw PTConfigurationError.invalidKey }
        do {
            layers[source, default: [:]][key.name] = try JSONEncoder().encode(value)
        } catch {
            throw PTConfigurationError.encodingFailed(key.name)
        }
    }

    private func flagKey(_ name: String) -> String { "flag.\(name)" }

    private func validateRemoteValues(_ values: [String: Data]) throws {
        guard values.count <= 10_000 else { throw PTConfigurationError.remoteProviderFailed }
        for (key, value) in values {
            guard !key.isEmpty,
                  key.count <= 256,
                  !key.unicodeScalars.contains(where: { $0.value < 0x20 || $0.value == 0x7F }),
                  value.count <= 1_048_576 else {
                throw PTConfigurationError.remoteProviderFailed
            }
        }
    }
}
