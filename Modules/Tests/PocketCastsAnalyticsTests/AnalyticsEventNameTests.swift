@testable import PocketCastsAnalytics
import XCTest

final class AnalyticsEventNameTests: XCTestCase {
    func testEveryEventNameIsTheSnakeCasedCaseName() {
        for event in AnalyticsEvent.allCases {
            XCTAssertEqual(event.eventName, snakeCased(String(describing: event)))
        }
    }

    func testAcronymIsSnakeCasedAsOneWord() {
        XCTAssertEqual(AnalyticsEvent.accountDetailsShowTOS.eventName, "account_details_show_tos")
    }

    private func snakeCased(_ name: String) -> String {
        ["([A-Z0-9]+)([A-Z0-9][a-z]|[0-9])", "([a-z0-9])([A-Z])"]
            .reduce(name) { $0.replacingOccurrences(of: $1, with: "$1_$2", options: .regularExpression) }
            .lowercased()
    }
}
