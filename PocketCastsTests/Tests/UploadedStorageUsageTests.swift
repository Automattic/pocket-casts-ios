import XCTest
@testable import podcasts

final class UploadedStorageUsageTests: XCTestCase {
    func testStorageWarningThresholds() {
        let cases: [(Double, ThemeStyle)] = [
            (0, .primaryText01),
            (0.899, .primaryText01),
            (0.90, .support08),
            (0.989, .support08),
            (0.99, .support05),
            (1.05, .support05)
        ]

        for (fraction, style) in cases {
            XCTAssertEqual(UploadedStorageHeaderView.percentageStyle(for: fraction), style, "Fraction used: \(fraction)")
        }
    }
}
