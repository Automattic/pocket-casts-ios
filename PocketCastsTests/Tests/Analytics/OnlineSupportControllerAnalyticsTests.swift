@testable import podcasts
import XCTest

final class OnlineSupportControllerAnalyticsTests: XCTestCase {
    private let blankPage = URL(string: "about:blank")!

    override func tearDown() {
        Analytics.unregister()
        super.tearDown()
    }

    @MainActor
    func testHelpTracksHelpShown() {
        let helpShown = expectation(description: "settings_help_shown should be tracked")
        Analytics.register(adapters: [HelpShownAdapter(helpShown)])

        OnlineSupportController(url: blankPage, source: .settings).loadViewIfNeeded()

        waitForExpectations(timeout: 1)
    }

    @MainActor
    func testLegalPageDoesNotTrackHelpShown() {
        let helpShown = expectation(description: "settings_help_shown should not be tracked")
        helpShown.isInverted = true
        Analytics.register(adapters: [HelpShownAdapter(helpShown)])

        OnlineSupportController(url: blankPage, source: .about).loadViewIfNeeded()

        waitForExpectations(timeout: 1)
    }
}

private final class HelpShownAdapter: AnalyticsAdapter {
    private let helpShown: XCTestExpectation

    init(_ helpShown: XCTestExpectation) {
        self.helpShown = helpShown
    }

    func track(name: String, properties: [String: Sendable]) async {
        if name == AnalyticsEvent.settingsHelpShown.eventName {
            helpShown.fulfill()
        }
    }
}
