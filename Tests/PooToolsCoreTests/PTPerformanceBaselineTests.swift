import XCTest
@testable import PToolsCore

final class PTPerformanceBaselineTests: XCTestCase {
    func testSampleSetCalculatesDeterministicMedianAndP95() {
        let samples = PTPerformanceSampleSet(name: "scroll.frame-ms",
                                              samples: [5, 1, 4, 2, 3])

        XCTAssertEqual(samples.count, 5)
        XCTAssertEqual(samples.median, 3)
        XCTAssertEqual(samples.p95, 4.8, accuracy: 0.0001)
    }

    func testComparatorReturnsPassForWithinThresholdSamples() {
        let baseline = PTPerformanceSampleSet(name: "layout.ms", samples: [10, 10, 11, 12, 12])
        let current = PTPerformanceSampleSet(name: "layout.ms", samples: [10, 11, 11, 12, 13])
        let result = PTPerformanceComparator.compare(baseline: baseline,
                                                     current: current,
                                                     policy: .init(maximumMedianIncreaseRatio: 0.2,
                                                                   maximumP95IncreaseRatio: 0.2))

        XCTAssertEqual(result.status, .pass)
        XCTAssertFalse(result.rollbackRecommended)
    }

    func testComparatorRecommendsRollbackForP95Regression() {
        let baseline = PTPerformanceSampleSet(name: "memory.bytes", samples: [100, 100, 100, 100])
        let current = PTPerformanceSampleSet(name: "memory.bytes", samples: [100, 100, 100, 140])
        let result = PTPerformanceComparator.compare(baseline: baseline,
                                                     current: current,
                                                     policy: .init(maximumMedianIncreaseRatio: 0.05,
                                                                   maximumP95IncreaseRatio: 0.05))

        XCTAssertEqual(result.status, .regression)
        XCTAssertTrue(result.rollbackRecommended)
        XCTAssertTrue(result.reasons.contains("p95"))
    }
}
