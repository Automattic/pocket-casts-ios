import XCTest
@testable import podcasts

final class UploadedStorageUsageTests: XCTestCase {
    func testPercentageStyleChangesAtNinetyAndNinetyNinePercent() {
        let cases: [(Int, ThemeStyle)] = [
            (89, .primaryText01),
            (90, .support08),
            (98, .support08),
            (99, .support05),
            (105, .support05)
        ]
        for (used, style) in cases {
            let usage = UploadedStorageHeaderView.Usage(fileCount: 1, usedBytes: used, limitBytes: 100)
            XCTAssertEqual(usage.percentageStyle, style, "Used \(used) of 100 bytes")
        }
    }

    func testUnknownStorageLimitUsesZeroPercent() {
        let usage = UploadedStorageHeaderView.Usage(fileCount: 1, usedBytes: 10, limitBytes: 0)
        XCTAssertEqual(usage.fractionUsed, 0)
        XCTAssertEqual(usage.percentageStyle, .primaryText01)
    }
}
