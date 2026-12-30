@testable import PocketCastsAnalytics
import PocketCastsUtils
import XCTest

final class AnalyticsAdapterRegistrationTests: XCTestCase {
    override func setUp() {
        super.setUp()
        Analytics.unregister()
    }

    override func tearDown() {
        Analytics.unregister()
        super.tearDown()
    }

    func testEventReachesEveryRegisteredAdapter() {
        let first = RecordingAdapter(expectation: expectation(description: "first adapter"))
        let second = RecordingAdapter(expectation: expectation(description: "second adapter"))
        Analytics.register(adapters: [first, second])
        XCTAssertTrue(Analytics.shared.adaptersRegistered)

        Analytics.track(.applicationOpened)

        waitForExpectations(timeout: 5)
        XCTAssertEqual(first.names.value, ["application_opened"])
        XCTAssertEqual(second.names.value, ["application_opened"])
    }

    func testNoEventsAfterUnregister() {
        let removed = RecordingAdapter()
        Analytics.register(adapters: [removed])
        Analytics.unregister()
        XCTAssertFalse(Analytics.shared.adaptersRegistered)
        Analytics.track(.applicationOpened)

        let current = RecordingAdapter(expectation: expectation(description: "current adapter"))
        Analytics.register(adapters: [current])
        Analytics.track(.applicationClosed)

        waitForExpectations(timeout: 5)
        XCTAssertEqual(removed.names.value, [])
        XCTAssertEqual(current.names.value, ["application_closed"])
    }

    func testTrackingWhileAdaptersChange() {
        let adapter = RecordingAdapter()

        DispatchQueue.concurrentPerform(iterations: 2_000) { index in
            switch index % 10 {
            case 0:
                Analytics.register(adapters: [adapter])
            case 5:
                Analytics.unregister()
            default:
                Analytics.track(.applicationOpened)
                _ = Analytics.shared.adaptersRegistered
            }
        }

        let last = RecordingAdapter(expectation: expectation(description: "last adapter"))
        Analytics.register(adapters: [last])
        Analytics.track(.applicationClosed)

        waitForExpectations(timeout: 5)
        XCTAssertEqual(last.names.value, ["application_closed"])
    }
}

private final class RecordingAdapter: AnalyticsAdapter {
    let names = Mutex([String]())
    private let expectation: XCTestExpectation?

    init(expectation: XCTestExpectation? = nil) {
        self.expectation = expectation
    }

    func track(name: String, properties: [String: Sendable]) async {
        names.withLock { $0.append(name) }
        expectation?.fulfill()
    }
}
