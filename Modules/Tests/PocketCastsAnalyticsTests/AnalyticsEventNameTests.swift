@testable import PocketCastsAnalytics
import XCTest

final class AnalyticsEventNameTests: XCTestCase {
    func testEventNameIsSnakeCased() {
        XCTAssertEqual(AnalyticsEvent.episodeAddedToList.eventName, "episode_added_to_list")
        XCTAssertEqual(AnalyticsEvent.episodeBulkAddToUpNext.eventName, "episode_bulk_add_to_up_next")
    }

    func testEventNameIsStableAcrossCalls() {
        let first = AnalyticsEvent.applicationOpened.eventName
        let second = AnalyticsEvent.applicationOpened.eventName

        XCTAssertEqual(first, "application_opened")
        XCTAssertEqual(second, first)
    }

    func testEventNameMatchesSnakeCaseConversion() {
        for event in [AnalyticsEvent.userSignedIn, .settingsImportShown, .discoverListShowAllTapped, .purchaseSuccessful] {
            XCTAssertEqual(event.eventName, event.rawValue.toSnakeCaseFromCamelCase())
        }
    }
}
