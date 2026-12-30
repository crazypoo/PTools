import XCTest
@testable import ptools

@MainActor
struct PT603CollectionPerformanceFixture {
    static let supportedRowCounts = [100, 1_000, 10_000]
    static let supportedSectionCounts = [1, 10, 100]

    static func sections(rowCount: Int,
                         sectionCount: Int,
                         seed: UInt64 = 0x603_0001) -> [PTSection] {
        precondition(rowCount >= 0)
        precondition(sectionCount > 0)
        let normalizedSectionCount = min(max(sectionCount, 1), max(rowCount, 1))
        var generator = Generator(seed: seed)
        var sections: [PTSection] = []
        sections.reserveCapacity(normalizedSectionCount)
        var remaining = rowCount

        for sectionIndex in 0..<normalizedSectionCount {
            let sectionsLeft = normalizedSectionCount - sectionIndex
            let count = sectionsLeft == 1 ? remaining : remaining / sectionsLeft
            remaining -= count
            let rows = (0..<count).map { localIndex -> PTRows in
                let globalIndex = rowCount - remaining - count + localIndex
                let heightBucket = generator.next() % 7
                return PTRows(title: title(globalIndex: globalIndex, bucket: heightBucket),
                              ID: "PT603Cell",
                              diffId: "pt603-s\(sectionIndex)-r\(localIndex)",
                              diffHash: Int(generator.next() & 0x7fff))
            }
            sections.append(PTSection(identifier: "pt603-section-\(sectionIndex)",
                                      rows: rows))
        }
        return sections
    }

    static func identities(rowCount: Int,
                           sectionCount: Int,
                           seed: UInt64 = 0x603_0001) -> [String] {
        sections(rowCount: rowCount, sectionCount: sectionCount, seed: seed)
            .flatMap { ($0.rows ?? []).map(.diffId) }
    }

    private static func title(globalIndex: Int, bucket: UInt64) -> String {
        switch bucket {
        case 0: return "PT603 short \(globalIndex)"
        case 1: return "PT603 中文 \(globalIndex)"
        case 2: return "PT603 medium text \(globalIndex) \(globalIndex % 19)"
        case 3: return "PT603 long text \(globalIndex) " + String(repeating: "x", count: 24)
        case 4: return "PT603 emoji \(globalIndex) 🚲🌊"
        case 5: return "PT603 RTL \(globalIndex) العربية"
        default: return "PT603 tail \(globalIndex)"
        }
    }

    private struct Generator {
        var state: UInt64

        mutating func next() -> UInt64 {
            state = state &* 2862933555777941757 &+ 3037000493
            return state
        }
    }
}

@MainActor
final class PTCollectionPerformanceFixtureTests: XCTestCase {
    func testFixtureIsDeterministicForAllBaselineSizes() {
        for count in PT603CollectionPerformanceFixture.supportedRowCounts {
            let first = PT603CollectionPerformanceFixture.identities(rowCount: count, sectionCount: 10)
            let second = PT603CollectionPerformanceFixture.identities(rowCount: count, sectionCount: 10)
            XCTAssertEqual(first, second)
            XCTAssertEqual(first.count, count)
            XCTAssertEqual(Set(first).count, count)
        }
    }

    func testFixtureCoversBoundaryAndUnicodeRows() {
        let sections = PT603CollectionPerformanceFixture.sections(rowCount: 10,
                                                                   sectionCount: 3)
        let rows = sections.flatMap { $0.rows ?? [] }
        XCTAssertEqual(rows.count, 10)
        XCTAssertTrue(rows.contains { $0.title.contains("中文") || $0.title.contains("🚲") })
        XCTAssertEqual(sections.first?.identifier, "pt603-section-0")
        XCTAssertEqual(rows.last?.diffId, "pt603-s2-r2")
    }

    func testFixtureSupportsEmptyDatasetWithoutNetworkOrRandomUUIDs() {
        let sections = PT603CollectionPerformanceFixture.sections(rowCount: 0,
                                                                   sectionCount: 1)
        XCTAssertEqual(sections.count, 1)
        XCTAssertTrue(sections[0].rows?.isEmpty == true)
        XCTAssertEqual(sections[0].identifier, "pt603-section-0")
    }
}
