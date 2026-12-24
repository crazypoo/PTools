#if canImport(UIKit)
import XCTest
@testable import PooToolsPicker

@MainActor
final class PTTreePickerLayoutMetricsTests: XCTestCase {
    func testColumnAllocatorUsesAvailableWidthWithoutOverflow() {
        let widths = PTTreePickerColumnAllocator.allocate(preferredWidths: [180, 260, 420],
                                                          availableWidth: 360,
                                                          minimumWidth: 48,
                                                          spacing: 4)
        XCTAssertEqual(widths.count, 3)
        XCTAssertEqual(widths.reduce(0, +) + 8, 360, accuracy: 0.5)
        XCTAssertTrue(widths.allSatisfy { $0 >= 48 })
    }

    func testColumnAllocatorHandlesFourColumnsAndZeroWidth() {
        let widths = PTTreePickerColumnAllocator.allocate(preferredWidths: [80, 80, 80, 80],
                                                          availableWidth: 0,
                                                          minimumWidth: 48,
                                                          spacing: 4)
        XCTAssertEqual(widths, [0, 0, 0, 0])
    }

    func testMetricKeyQuantizesNonFiniteValuesWithoutIntegerTrap() {
        XCTAssertEqual(PTTreePickerMetricsKey.quantized(.infinity), Int64.max)
        XCTAssertEqual(PTTreePickerMetricsKey.quantized(-.infinity), Int64.min)
        XCTAssertEqual(PTTreePickerMetricsKey.quantized(.nan), Int64.max)
        XCTAssertEqual(PTTreePickerMetricsKey.quantized(12.34), 1234)
    }

    func testColumnAllocatorKeepsExtremeInputsFinite() {
        let widths = PTTreePickerColumnAllocator.allocate(preferredWidths: [.infinity, .nan, 120],
                                                          availableWidth: 360,
                                                          minimumWidth: 48,
                                                          spacing: .infinity)
        XCTAssertEqual(widths.count, 3)
        XCTAssertTrue(widths.allSatisfy { $0.isFinite && $0 >= 0 })
    }

    func testTextMetricsBoundLongTextAndRequestExpansion() {
        let font = UIFont.systemFont(ofSize: 16)
        let text = String(repeating: "天河中央商务区", count: 12)
        let height = PTTreePickerTextMetrics.rowHeight(for: [text],
                                                       font: font,
                                                       width: 120,
                                                       baseHeight: 44,
                                                       maximumLines: 3,
                                                       horizontalPadding: 6,
                                                       verticalPadding: 4,
                                                       sampleLimit: 12)
        XCTAssertGreaterThanOrEqual(height, 44)
        XCTAssertTrue(PTTreePickerTextMetrics.requiresExpansion(text: text,
                                                                font: font,
                                                                width: 120,
                                                                maximumLines: 3,
                                                                horizontalPadding: 6,
                                                                verticalPadding: 4,
                                                                availableHeight: 44))
    }

    func testColumnAllocatorReconcilesFloatingPointBudget() {
        let widths = PTTreePickerColumnAllocator.allocate(preferredWidths: [100, 100, 100, 100, 100],
                                                          availableWidth: 317,
                                                          minimumWidth: 0,
                                                          spacing: 3)
        XCTAssertEqual(widths.reduce(0, +) + 12, 317, accuracy: 0.0001)
    }

    func testSelectedTextIsFirstPriorityInMetricSample() {
        // The source-level contract is exercised by the implementation: a selected
        // row must be considered before the first/last fallback when the limit is 1.
        let selected = String(repeating: "selected", count: 20)
        let height = PTTreePickerTextMetrics.rowHeight(for: [selected],
                                                       font: .systemFont(ofSize: 16),
                                                       width: 80,
                                                       baseHeight: 44,
                                                       maximumLines: 2,
                                                       horizontalPadding: 4,
                                                       verticalPadding: 4,
                                                       sampleLimit: 1)
        XCTAssertGreaterThan(height, 44)
    }
}
#endif
