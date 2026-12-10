@testable import PocketCastsServer
import XCTest

final class RefreshCoalescerTests: XCTestCase {
    private var running: [RefreshCoalescer.Completion] = []
    private lazy var coalescer = RefreshCoalescer { [unowned self] in running.append($0) }

    func testRequestsMadeDuringARefreshShareOneFollowUp() {
        var results: [String] = []
        coalescer.refresh { _ in results.append("first") }
        coalescer.refresh { _ in results.append("second") }
        coalescer.refresh { _ in results.append("third") }

        XCTAssertEqual(running.count, 1)

        running[0](.newData)

        XCTAssertEqual(results, ["first"])
        XCTAssertEqual(running.count, 2)

        running[1](.noData)

        XCTAssertEqual(results, ["first", "second", "third"])
        XCTAssertEqual(running.count, 2)
    }

    func testRequestWithoutACompletionStillGetsAFollowUp() {
        coalescer.refresh(completion: nil)
        coalescer.refresh(completion: nil)

        running[0](.failed)

        XCTAssertEqual(running.count, 2)
    }

    func testNextRequestStartsRightAwayOnceIdle() {
        coalescer.refresh(completion: nil)
        running[0](.noData)

        coalescer.refresh(completion: nil)

        XCTAssertEqual(running.count, 2)
    }

    func testRequestThatIsNotNeededCompletesWithoutARefresh() {
        var result: RefreshFetchResult?
        coalescer.refresh(onlyIf: { false }) { result = $0 }

        XCTAssertEqual(result, .noData)
        XCTAssertTrue(running.isEmpty)

        coalescer.refresh(completion: nil)

        XCTAssertEqual(running.count, 1)
    }

    func testQueuedRequestThatIsNoLongerNeededGetsTheRunningRefreshResult() {
        var result: RefreshFetchResult?
        coalescer.refresh(completion: nil)
        coalescer.refresh(onlyIf: { false }) { result = $0 }

        running[0](.newData)

        XCTAssertEqual(result, .newData)
        XCTAssertEqual(running.count, 1)
    }
}
