//
//  PTPerformanceBaseline.swift
//  PToolsCore
//
// English: Deterministic, device-neutral performance comparison contracts.
// Español: Contratos deterministas y neutrales al dispositivo para comparar rendimiento.
// 中文：与设备无关的确定性性能比较契约。
//

import Foundation

public struct PTPerformanceSampleSet: Codable, Equatable, Sendable {
    public let name: String
    public let samples: [Double]

    public init(name: String, samples: [Double]) {
        self.name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        self.samples = samples.filter { $0.isFinite && $0 >= 0 }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(name: try container.decode(String.self, forKey: .name),
                  samples: try container.decode([Double].self, forKey: .samples))
    }

    public var median: Double? {
        percentile(0.5)
    }

    public var p95: Double? {
        percentile(0.95)
    }

    public var count: Int { samples.count }

    public func percentile(_ value: Double) -> Double? {
        guard !samples.isEmpty, value.isFinite else { return nil }
        let probability = min(1, max(0, value))
        let sorted = samples.sorted()
        guard sorted.count > 1 else { return sorted[0] }
        let position = probability * Double(sorted.count - 1)
        let lowerIndex = Int(position.rounded(.down))
        let upperIndex = min(sorted.count - 1, lowerIndex + 1)
        let fraction = position - Double(lowerIndex)
        let result = sorted[lowerIndex] + (sorted[upperIndex] - sorted[lowerIndex]) * fraction
        return result.isFinite ? result : nil
    }
}

public struct PTPerformanceRegressionPolicy: Codable, Equatable, Sendable {
    public let maximumMedianIncreaseRatio: Double
    public let maximumP95IncreaseRatio: Double
    public let maximumAbsoluteIncrease: Double?

    public init(maximumMedianIncreaseRatio: Double = 0.10,
                maximumP95IncreaseRatio: Double = 0.15,
                maximumAbsoluteIncrease: Double? = nil) {
        self.maximumMedianIncreaseRatio = Self.validRatio(maximumMedianIncreaseRatio)
        self.maximumP95IncreaseRatio = Self.validRatio(maximumP95IncreaseRatio)
        if let maximumAbsoluteIncrease, maximumAbsoluteIncrease.isFinite {
            self.maximumAbsoluteIncrease = max(0, maximumAbsoluteIncrease)
        } else {
            self.maximumAbsoluteIncrease = nil
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let absoluteIncrease = try container.decodeIfPresent(Double.self, forKey: .maximumAbsoluteIncrease)
        self.init(
            maximumMedianIncreaseRatio: try container.decodeIfPresent(Double.self, forKey: .maximumMedianIncreaseRatio) ?? 0.10,
            maximumP95IncreaseRatio: try container.decodeIfPresent(Double.self, forKey: .maximumP95IncreaseRatio) ?? 0.15,
            maximumAbsoluteIncrease: absoluteIncrease
        )
    }

    private static func validRatio(_ value: Double) -> Double {
        guard value.isFinite else { return 0 }
        return max(0, value)
    }
}

public struct PTPerformanceComparisonResult: Equatable, Sendable {
    public enum Status: String, Codable, Sendable {
        case pass
        case regression
        case insufficientEvidence
    }

    public let status: Status
    public let reasons: [String]

    public init(status: Status, reasons: [String] = []) {
        self.status = status
        self.reasons = reasons
    }

    public var rollbackRecommended: Bool { status == .regression }
}

public enum PTPerformanceComparator {
    public static func compare(
        baseline: PTPerformanceSampleSet,
        current: PTPerformanceSampleSet,
        policy: PTPerformanceRegressionPolicy = .init()
    ) -> PTPerformanceComparisonResult {
        guard baseline.name == current.name,
              let baselineMedian = baseline.median,
              let currentMedian = current.median,
              let baselineP95 = baseline.p95,
              let currentP95 = current.p95,
              baseline.count > 0,
              current.count > 0 else {
            return PTPerformanceComparisonResult(status: .insufficientEvidence,
                                                  reasons: ["matching samples are required"])
        }

        var reasons: [String] = []
        if exceeds(current: currentMedian,
                   baseline: baselineMedian,
                   ratio: policy.maximumMedianIncreaseRatio,
                   absolute: policy.maximumAbsoluteIncrease) {
            reasons.append("median")
        }
        if exceeds(current: currentP95,
                   baseline: baselineP95,
                   ratio: policy.maximumP95IncreaseRatio,
                   absolute: policy.maximumAbsoluteIncrease) {
            reasons.append("p95")
        }
        return PTPerformanceComparisonResult(status: reasons.isEmpty ? .pass : .regression,
                                              reasons: reasons)
    }

    private static func exceeds(current: Double,
                                baseline: Double,
                                ratio: Double,
                                absolute: Double?) -> Bool {
        guard baseline.isFinite, current.isFinite else { return true }
        let ratioLimit = baseline <= 0 ? 0 : baseline * (1 + ratio)
        let absoluteLimit = absolute.map { baseline + $0 } ?? .greatestFiniteMagnitude
        return current > min(ratioLimit, absoluteLimit)
    }
}
