import Foundation

/// Public-API-only workload description used by the PT604 V2 A/B runbook.
/// It carries deterministic inputs but never records timings or user payloads.
public struct PT604HighFrequencyABWorkload: Sendable, Equatable {
    public let seed: UInt64
    public let itemCount: Int
    public let revision: Int

    public init(seed: UInt64 = 0x604_0002, itemCount: Int = 1_000, revision: Int = 0) {
        self.seed = seed
        self.itemCount = max(0, itemCount)
        self.revision = max(0, revision)
    }

    public func nextRevision() -> PT604HighFrequencyABWorkload {
        PT604HighFrequencyABWorkload(seed: seed, itemCount: itemCount, revision: revision + 1)
    }
}
