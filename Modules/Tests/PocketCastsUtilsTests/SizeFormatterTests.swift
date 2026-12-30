@testable import PocketCastsUtils
import XCTest

final class SizeFormatterTests: XCTestCase {
    private let formatter = SizeFormatter.shared

    func testDefaultFormat() {
        XCTAssertEqual(formatter.defaultFormat(bytes: 512), "1 KB")
        XCTAssertEqual(formatter.defaultFormat(bytes: 45_600_000), "45.6 MB")
        XCTAssertEqual(formatter.defaultFormat(bytes: 1_230_000_000), "1.23 GB")
        XCTAssertEqual(formatter.placeholder, "0 KB")
    }

    func testNoDecimalFormat() {
        XCTAssertEqual(formatter.noDecimalFormat(bytes: 0), "0 bytes")
        XCTAssertEqual(formatter.noDecimalFormat(bytes: 512), "512 bytes")
        XCTAssertEqual(formatter.noDecimalFormat(bytes: 45_600_000), "45.6 MB")
        XCTAssertEqual(formatter.noDecimalFormat(bytes: 1_230_000_000), "1.23 GB")
    }

    func testFirstUseFromManyThreads() {
        let formatter = SizeFormatter()
        let failures = Mutex(0)

        DispatchQueue.concurrentPerform(iterations: 200) { _ in
            let isCorrect = formatter.defaultFormat(bytes: 45_600_000) == "45.6 MB"
                && formatter.noDecimalFormat(bytes: 1_230_000_000) == "1.23 GB"
            if !isCorrect {
                failures.withLock { $0 += 1 }
            }
        }

        XCTAssertEqual(failures.value, 0)
    }
}
