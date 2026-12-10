@testable import PocketCastsServer
@testable import PocketCastsUtils
import XCTest

final class PushRefreshPolicyTests: XCTestCase {
    private let suiteName = "PushRefreshPolicyTests"
    private let featureFlags = FeatureFlagMock()
    private var date = Date(timeIntervalSinceReferenceDate: 0)
    private var savedEpisodes: Set<String> = []
    private var policy: PushRefreshPolicy!

    override func setUp() {
        super.setUp()
        featureFlags.set(.skipPushRefreshForSavedEpisodes, value: true)
        featureFlags.set(.throttlePushRefreshes, value: true)

        let defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)
        policy = PushRefreshPolicy(defaults: defaults, now: { [unowned self] in date }, hasEpisode: { [unowned self] in savedEpisodes.contains($0) })
    }

    override func tearDown() {
        UserDefaults().removePersistentDomain(forName: suiteName)
        featureFlags.reset()
        super.tearDown()
    }

    func testSavedEpisodeNeedsNoRefresh() {
        savedEpisodes = ["saved"]

        XCTAssertFalse(policy.isRefreshNeeded(forEpisode: "saved"))
        XCTAssertTrue(policy.isRefreshNeeded(forEpisode: "new"))
        XCTAssertTrue(policy.isRefreshNeeded(forEpisode: nil))
    }

    func testGapIsFifteenTimesTheLastRefresh() {
        recordRefresh(lasting: 20)

        date += 299
        XCTAssertFalse(policy.isRefreshNeeded(forEpisode: "new"))

        date += 1
        XCTAssertTrue(policy.isRefreshNeeded(forEpisode: "new"))
    }

    func testGapIsCappedAtTenMinutes() {
        recordRefresh(lasting: 3600)

        date += 10.minutes
        XCTAssertTrue(policy.isRefreshNeeded(forEpisode: "new"))
    }

    func testDisabledFlagsAlwaysRefresh() {
        featureFlags.set(.skipPushRefreshForSavedEpisodes, value: false)
        featureFlags.set(.throttlePushRefreshes, value: false)
        savedEpisodes = ["saved"]
        recordRefresh(lasting: 20)

        XCTAssertTrue(policy.isRefreshNeeded(forEpisode: "saved"))
    }

    private func recordRefresh(lasting duration: TimeInterval) {
        let startDate = date
        date += duration
        policy.recordRefresh(startedAt: startDate)
    }
}
