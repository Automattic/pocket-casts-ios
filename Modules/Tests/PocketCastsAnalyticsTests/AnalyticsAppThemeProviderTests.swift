@testable import PocketCastsAnalytics
@testable import PocketCastsUtils
import XCTest

class AnalyticsAppThemeProviderTests: XCTestCase {
    private let featureFlagMock = FeatureFlagMock()

    override func setUp() {
        super.setUp()
        featureFlagMock.set(.appThemePropertiesLogging, value: true)
        Analytics.add(analyticsAppThemeProvider: MockAnalyticsAppThemeProvider())
    }

    override func tearDown() {
        Analytics.unregister()
        Analytics.shared.analyticsAppThemeProvider = nil
        featureFlagMock.reset()
        super.tearDown()
    }

    func testThemeProviderProperties() {
        let didTrack = expectation(description: "adapter receives tracked event")
        Analytics.register(adapters: [ClosureAdapter { properties in
            XCTAssertEqual(properties["theme"] as? String, "dark")
            XCTAssertEqual(properties["source"] as? String, "test")
            didTrack.fulfill()
        }])

        Analytics.track(.settingsAppearanceThemeChanged, properties: ["source": "test"])

        waitForExpectations(timeout: 5)
    }
}

private struct ClosureAdapter: AnalyticsAdapter {
    let onTrack: @Sendable ([String: Sendable]) -> Void

    func track(name: String, properties: [String: Sendable]) async {
        onTrack(properties)
    }
}

private struct MockAnalyticsAppThemeProvider: AnalyticsAppThemeProviding {
    var appThemeProperties: [String: Sendable] {
        ["theme": "dark"]
    }
}
