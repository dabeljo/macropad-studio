import XCTest
@testable import MacroPadKit

final class ConsumerReportTests: XCTestCase {
    func testDecodesCapturedKnobReports() {
        XCTAssertEqual(HIDInputReader.consumerUsage(reportID: 2, bytes: [0x02, 0xE2, 0x00]), 0xE2)
        XCTAssertEqual(HIDInputReader.consumerUsage(reportID: 2, bytes: [0x02, 0xEA, 0x00]), 0xEA)
        XCTAssertEqual(HIDInputReader.consumerUsage(reportID: 2, bytes: [0x02, 0xE9, 0x00]), 0xE9)
        XCTAssertEqual(HIDInputReader.consumerUsage(reportID: 2, bytes: [0x02, 0x00, 0x00]), 0)
    }

    func testRejectsUnrelatedAndIncompleteReports() {
        XCTAssertNil(HIDInputReader.consumerUsage(reportID: 1, bytes: [0x02, 0xE9, 0x00]))
        XCTAssertNil(HIDInputReader.consumerUsage(reportID: 2, bytes: [0x01, 0xE9, 0x00]))
        XCTAssertNil(HIDInputReader.consumerUsage(reportID: 2, bytes: [0x02, 0xE9]))
    }

    func testKeepsBothUsageBytes() {
        XCTAssertEqual(HIDInputReader.consumerUsage(reportID: 2, bytes: [0x02, 0xE9, 0x01]), 0x01E9)
    }
}
