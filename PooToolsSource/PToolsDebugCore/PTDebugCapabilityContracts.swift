import Foundation

/// A Debug capability is independently requestable.  The enum intentionally
/// stays Foundation-only so policy and lifecycle tests do not import UIKit.
public enum PTDebugCapability: String, CaseIterable, Codable, Hashable, Sendable {
    case console
    case lifecycle
    case network
    case crash
    case leak
    case mockLocation
    case inspector
    case performance
    case fileInventory
    case defaultsInventory
    case trackingEyes
    case studio

    public var isRemoteCapable: Bool {
        switch self {
        case .studio, .network, .inspector:
            return true
        default:
            return false
        }
    }
}

public enum PTDebugAccessLevel: String, Codable, Hashable, Sendable {
    case localView
    case localWrite
    case share
    case remote
}

public struct PTDebugCapabilityPolicy: Codable, Equatable, Sendable {
    public let manuallyAllowed: Set<PTDebugCapability>
    public let automaticallyAllowed: Set<PTDebugCapability>
    public let access: [PTDebugCapability: Set<PTDebugAccessLevel>]

    public init(
        manuallyAllowed: Set<PTDebugCapability> = Set(PTDebugCapability.allCases),
        automaticallyAllowed: Set<PTDebugCapability> = [.console],
        access: [PTDebugCapability: Set<PTDebugAccessLevel>] = PTDebugCapabilityPolicy.defaultAccess
    ) {
        self.manuallyAllowed = manuallyAllowed
        self.automaticallyAllowed = automaticallyAllowed
        self.access = access
    }

#if DEBUG
    public static let safeDefault = PTDebugCapabilityPolicy()
#else
    public static let safeDefault = PTDebugCapabilityPolicy(automaticallyAllowed: [])
#endif

    public func permits(_ capability: PTDebugCapability, automatic: Bool) -> Bool {
        (automatic ? automaticallyAllowed : manuallyAllowed).contains(capability)
    }

    public func permits(_ level: PTDebugAccessLevel, for capability: PTDebugCapability) -> Bool {
        access[capability, default: []].contains(level)
    }

    public static let defaultAccess: [PTDebugCapability: Set<PTDebugAccessLevel>] = {
        var result: [PTDebugCapability: Set<PTDebugAccessLevel>] = [:]
        for capability in PTDebugCapability.allCases {
            result[capability] = [.localView]
        }
        result[.console, default: []].insert(.localWrite)
        result[.network, default: []].insert(.localWrite)
        result[.crash, default: []].insert(.localWrite)
        result[.leak, default: []].insert(.localWrite)
        result[.fileInventory, default: []].insert(.localWrite)
        result[.defaultsInventory, default: []].insert(.localWrite)
        result[.studio, default: []].insert(.remote)
        return result
    }()
}

public struct PTDebugCapabilityRequest: Equatable, Sendable {
    public let capability: PTDebugCapability
    public let owner: String
    public let sceneID: String?
    public let sessionID: UUID
    public let automatic: Bool

    public init(capability: PTDebugCapability,
                owner: String,
                sceneID: String? = nil,
                sessionID: UUID = UUID(),
                automatic: Bool = false) {
        self.capability = capability
        self.owner = owner
        self.sceneID = sceneID
        self.sessionID = sessionID
        self.automatic = automatic
    }
}

public enum PTDebugLifecycleState: String, Codable, Sendable {
    case stopped
    case starting
    case running
    case stopping
    case failed
}

public struct PTDebugLifecycleSnapshot: Codable, Equatable, Sendable {
    public let state: PTDebugLifecycleState
    public let generation: UInt64
    public let activeCapabilities: Set<PTDebugCapability>
    public let ownerCount: Int
    public let lastError: String?

    public init(state: PTDebugLifecycleState = .stopped,
                generation: UInt64 = 0,
                activeCapabilities: Set<PTDebugCapability> = [],
                ownerCount: Int = 0,
                lastError: String? = nil) {
        self.state = state
        self.generation = generation
        self.activeCapabilities = activeCapabilities
        self.ownerCount = ownerCount
        self.lastError = lastError
    }
}

public struct PTDebugConfigurationLimits: Equatable, Sendable {
    public let minimumFontSize: Double
    public let maximumFontSize: Double
    public let maximumDimension: Double
    public let maximumCoordinate: Double
    public let latitudeRange: ClosedRange<Double>
    public let longitudeRange: ClosedRange<Double>

    public static let `default` = PTDebugConfigurationLimits(
        minimumFontSize: 6,
        maximumFontSize: 96,
        maximumDimension: 16_384,
        maximumCoordinate: 1_000_000,
        latitudeRange: -90...90,
        longitudeRange: -180...180
    )

    public init(minimumFontSize: Double,
                maximumFontSize: Double,
                maximumDimension: Double,
                maximumCoordinate: Double,
                latitudeRange: ClosedRange<Double>,
                longitudeRange: ClosedRange<Double>) {
        self.minimumFontSize = minimumFontSize
        self.maximumFontSize = maximumFontSize
        self.maximumDimension = maximumDimension
        self.maximumCoordinate = maximumCoordinate
        self.latitudeRange = latitudeRange
        self.longitudeRange = longitudeRange
    }
}

public enum PTDebugConfigurationValidation {
    public static func finite(_ value: Double, fallback: Double) -> Double {
        value.isFinite ? value : fallback
    }

    public static func bounded(_ value: Double,
                               fallback: Double,
                               range: ClosedRange<Double>) -> Double {
        let safe = finite(value, fallback: fallback)
        return range.contains(safe) ? safe : fallback
    }

    public static func optionalBounded(_ value: Double?, range: ClosedRange<Double>) -> Double? {
        guard let value, value.isFinite, range.contains(value) else { return nil }
        return value
    }
}

/// A single privacy decision point for local UI, local files, sharing and
/// Studio.  Unknown capability/level combinations are denied by construction.
public struct PTDebugPrivacyMatrix: Codable, Equatable, Sendable {
    public let policy: PTDebugCapabilityPolicy

    public init(policy: PTDebugCapabilityPolicy = .safeDefault) {
        self.policy = policy
    }

    public func isAllowed(_ level: PTDebugAccessLevel,
                          capability: PTDebugCapability,
                          automatic: Bool = false) -> Bool {
        policy.permits(capability, automatic: automatic) && policy.permits(level, for: capability)
    }
}

public struct PTDebugFileLease: Codable, Equatable, Sendable, Identifiable {
    public let id: UUID
    public let relativePath: String
    public let byteCount: Int64

    public init(id: UUID = UUID(), relativePath: String, byteCount: Int64) {
        self.id = id
        self.relativePath = relativePath
        self.byteCount = byteCount
    }
}

public enum PTDebugFileLeaseError: Error, Equatable, Sendable {
    case invalidRelativePath
    case outsideRoot
    case symlinkNotAllowed
    case leaseNotFound
    case fileAlreadyExists
}

/// Owns only files created by Debug.  Callers never pass an arbitrary URL to
/// delete; they receive a lease and must release that lease to remove the file.
public actor PTDebugFileLeaseStore {
    public let rootURL: URL
    private var leases: [UUID: PTDebugFileLease] = [:]

    public init(rootURL: URL) {
        self.rootURL = rootURL.standardizedFileURL
    }

    public func create(relativePath: String, data: Data) throws -> PTDebugFileLease {
        let url = try secureURL(for: relativePath)
        let manager = FileManager.default
        guard !manager.fileExists(atPath: url.path) else { throw PTDebugFileLeaseError.fileAlreadyExists }
        try manager.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: url, options: [.withoutOverwriting])
        let lease = PTDebugFileLease(relativePath: relativePath, byteCount: Int64(data.count))
        leases[lease.id] = lease
        return lease
    }

    public func release(_ lease: PTDebugFileLease) throws {
        guard leases.removeValue(forKey: lease.id) != nil else {
            throw PTDebugFileLeaseError.leaseNotFound
        }
        let url = try secureURL(for: lease.relativePath)
        try? FileManager.default.removeItem(at: url)
    }

    public func activeLeases() -> [PTDebugFileLease] {
        leases.values.sorted { $0.relativePath < $1.relativePath }
    }

    private func secureURL(for relativePath: String) throws -> URL {
        guard !relativePath.isEmpty,
              !relativePath.hasPrefix("/"),
              !relativePath.split(separator: "/").contains("..") else {
            throw PTDebugFileLeaseError.invalidRelativePath
        }
        let candidate = rootURL.appendingPathComponent(relativePath).standardizedFileURL
        guard candidate.path == rootURL.path || candidate.path.hasPrefix(rootURL.path + "/") else {
            throw PTDebugFileLeaseError.outsideRoot
        }
        if let values = try? candidate.resourceValues(forKeys: [.isSymbolicLinkKey]),
           values.isSymbolicLink == true {
            throw PTDebugFileLeaseError.symlinkNotAllowed
        }
        return candidate
    }
}

public struct PTDebugCleanupBag: Sendable {
    private var cleanups: [@Sendable () -> Void] = []

    public init() {}

    public mutating func insert(_ cleanup: @escaping @Sendable () -> Void) {
        cleanups.append(cleanup)
    }

    public mutating func cancelAll() {
        cleanups.reversed().forEach { $0() }
        cleanups.removeAll(keepingCapacity: false)
    }

    public var count: Int { cleanups.count }
}
