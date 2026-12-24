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
                                                                verticalPadding: 4))
    }
}
#endif
