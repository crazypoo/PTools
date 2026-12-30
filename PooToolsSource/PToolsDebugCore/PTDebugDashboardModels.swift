import Foundation
#if SWIFT_PACKAGE
@_exported import PToolsDebugConsoleCore
#endif

/// Stable, value-only state used by the Debug dashboard and any future host
/// UI.  The dashboard never receives a collector, UIView or mutable service.
public enum PTDebugModuleState: String, Codable, Sendable, Equatable {
    case inactive
    case starting
    case running
    case failed
    case unavailable
}

public struct PTDebugModuleDescriptor: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let titleKey: String
    public let capability: PTDebugCapability
    public let isRemoteCapable: Bool

    public init(id: String,
                titleKey: String,
                capability: PTDebugCapability,
                isRemoteCapable: Bool = false) {
        self.id = id.trimmingCharacters(in: .whitespacesAndNewlines)
        self.titleKey = titleKey.trimmingCharacters(in: .whitespacesAndNewlines)
        self.capability = capability
        self.isRemoteCapable = isRemoteCapable
    }
}

/// A typed registry is deliberately separate from PTDebugManager's UIKit
/// registration.  It gives Dashboard/consumer code a deterministic catalog
/// without making the Foundation target depend on the Debug UI.
public struct PTDebugCapabilityRegistry: Codable, Sendable, Equatable {
    public let modules: [PTDebugModuleDescriptor]

    public init(modules: [PTDebugModuleDescriptor]) {
        var seen = Set<String>()
        self.modules = modules
            .filter { !$0.id.isEmpty && seen.insert($0.id).inserted }
            .sorted { $0.id < $1.id }
    }

    public static let standard = PTDebugCapabilityRegistry(modules: [
        .init(id: "console", titleKey: "debug.module.console", capability: .console),
        .init(id: "lifecycle", titleKey: "debug.module.lifecycle", capability: .lifecycle),
        .init(id: "network", titleKey: "debug.module.network", capability: .network, isRemoteCapable: true),
        .init(id: "crash", titleKey: "debug.module.crash", capability: .crash),
        .init(id: "leak", titleKey: "debug.module.leak", capability: .leak),
        .init(id: "mock-location", titleKey: "debug.module.mockLocation", capability: .mockLocation),
        .init(id: "inspector", titleKey: "debug.module.inspector", capability: .inspector, isRemoteCapable: true),
        .init(id: "performance", titleKey: "debug.module.performance", capability: .performance),
        .init(id: "file-inventory", titleKey: "debug.module.fileInventory", capability: .fileInventory),
        .init(id: "defaults-inventory", titleKey: "debug.module.defaultsInventory", capability: .defaultsInventory),
        .init(id: "tracking-eyes", titleKey: "debug.module.trackingEyes", capability: .trackingEyes),
        .init(id: "studio", titleKey: "debug.module.studio", capability: .studio, isRemoteCapable: true)
    ])
}

public struct PTDebugModuleStatus: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let titleKey: String
    public let capability: PTDebugCapability
    public let state: PTDebugModuleState
    public let detail: String?
    public let generation: UInt64
    public let isRemoteCapable: Bool

    public init(id: String,
                titleKey: String,
                capability: PTDebugCapability,
                state: PTDebugModuleState,
                detail: String? = nil,
                generation: UInt64 = 0,
                isRemoteCapable: Bool = false) {
        self.id = id
        self.titleKey = titleKey
        self.capability = capability
        self.state = state
        self.detail = detail.map { String($0.prefix(240)) }
        self.generation = generation
        self.isRemoteCapable = isRemoteCapable
    }
}

public enum PTDebugTimelineSeverity: String, Codable, Sendable, Equatable {
    case trace
    case info
    case warning
    case error
}

public struct PTDebugTimelineItem: Codable, Sendable, Equatable, Identifiable {
    public let id: UUID
    public let date: Date
    public let sequence: UInt64
    public let name: String
    public let source: String
    public let severity: PTDebugTimelineSeverity
    public let detail: String?
    public let sceneID: String?

    public init(id: UUID = UUID(),
                date: Date = Date(),
                sequence: UInt64 = 0,
                name: String,
                source: String,
                severity: PTDebugTimelineSeverity = .info,
                detail: String? = nil,
                sceneID: String? = nil) {
        self.id = id
        self.date = date
        self.sequence = sequence
        self.name = String(name.prefix(160))
        self.source = String(source.prefix(120))
        self.severity = severity
        self.detail = detail.map { String($0.prefix(240)) }
        self.sceneID = sceneID.map { String($0.prefix(160)) }
    }

    public init(event: PTDebugEvent) {
        let rawSeverity = event.payload["severity"]?.lowercased()
        let severity = PTDebugTimelineSeverity(rawValue: rawSeverity ?? "") ??
            (event.name.contains("error") || event.name.contains("crash") ? .error : .info)
        let detail = event.payload
            .filter { $0.key != "severity" }
            .sorted { $0.key < $1.key }
            .map { "\($0.key)=\($0.value)" }
            .joined(separator: " · ")
        self.init(id: event.id, date: event.date, sequence: event.sequence,
                  name: event.name, source: event.source, severity: severity,
                  detail: detail.isEmpty ? nil : detail, sceneID: event.sceneID)
    }
}

public struct PTDebugDashboardSnapshot: Codable, Sendable, Equatable {
    public let generatedAt: Date
    public let lifecycle: PTDebugLifecycleSnapshot
    public let modules: [PTDebugModuleStatus]
    public let timeline: [PTDebugTimelineItem]
    public let hasTimelineGap: Bool
    public let droppedEventCount: UInt64

    public init(generatedAt: Date = Date(),
                lifecycle: PTDebugLifecycleSnapshot,
                modules: [PTDebugModuleStatus],
                timeline: [PTDebugTimelineItem],
                hasTimelineGap: Bool = false,
                droppedEventCount: UInt64 = 0) {
        self.generatedAt = generatedAt
        self.lifecycle = lifecycle
        self.modules = Array(modules.prefix(128))
        self.timeline = Array(timeline.suffix(512))
        self.hasTimelineGap = hasTimelineGap
        self.droppedEventCount = droppedEventCount
    }

    public var health: String {
        if lifecycle.state == .failed || modules.contains(where: { $0.state == .failed }) {
            return "failed"
        }
        if hasTimelineGap || droppedEventCount > 0 {
            return "degraded"
        }
        return lifecycle.state == .running ? "healthy" : "idle"
    }

    public static func make(lifecycle: PTDebugLifecycleSnapshot,
                            events: PTDebugEventReadResult,
                            registry: PTDebugCapabilityRegistry = .standard) -> Self {
        let modules = registry.modules.map { descriptor -> PTDebugModuleStatus in
            let state: PTDebugModuleState
            if lifecycle.state == .failed && lifecycle.activeCapabilities.contains(descriptor.capability) {
                state = .failed
            } else if lifecycle.state == .starting && lifecycle.activeCapabilities.contains(descriptor.capability) {
                state = .starting
            } else if lifecycle.activeCapabilities.contains(descriptor.capability) {
                state = .running
            } else {
                state = .inactive
            }
            return PTDebugModuleStatus(id: descriptor.id,
                                       titleKey: descriptor.titleKey,
                                       capability: descriptor.capability,
                                       state: state,
                                       detail: lifecycle.lastError,
                                       generation: lifecycle.generation,
                                       isRemoteCapable: descriptor.isRemoteCapable)
        }
        return Self(lifecycle: lifecycle,
                    modules: modules,
                    timeline: events.events.map(PTDebugTimelineItem.init(event:)),
                    hasTimelineGap: events.hasGap,
                    droppedEventCount: events.droppedCount)
    }
}
