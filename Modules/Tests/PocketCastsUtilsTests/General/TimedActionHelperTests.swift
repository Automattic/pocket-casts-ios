import PocketCastsUtils
import XCTest

@MainActor
final class TimedActionHelperTests: XCTestCase {
    private let helper = TimedActionHelper()
    private let recorder = Recorder()

    func testStartFromBackgroundDoesNotWaitForMainThread() async throws {
        XCTAssertTrue(finishesWhileMainThreadIsBlocked { [helper, recorder] in
            helper.startTimer(for: 0.1) { [recorder] in recorder.fired.append("a") }
        })
        XCTAssertTrue(helper.isTimerValid())

        try await Task.sleep(for: .seconds(1))
        XCTAssertEqual(recorder.fired, ["a"])
        XCTAssertFalse(helper.isTimerValid())
    }

    func testCancelFromBackgroundDoesNotWaitForMainThread() async throws {
        helper.startTimer(for: 0.1) { [recorder] in recorder.fired.append("a") }

        XCTAssertTrue(finishesWhileMainThreadIsBlocked { [helper] in
            helper.cancelTimer()
        })
        XCTAssertFalse(helper.isTimerValid())

        try await Task.sleep(for: .seconds(1))
        XCTAssertEqual(recorder.fired, [])
    }

    func testStartFromMainReplacesPendingStartFromBackground() async throws {
        XCTAssertTrue(finishesWhileMainThreadIsBlocked { [helper, recorder] in
            helper.startTimer(for: 0.1) { [recorder] in recorder.fired.append("background") }
        })
        helper.startTimer(for: 0.1) { [recorder] in recorder.fired.append("main") }

        try await Task.sleep(for: .seconds(1))
        XCTAssertEqual(recorder.fired, ["main"])
    }

    func testStartAfterCancelFires() async throws {
        helper.startTimer(for: 0.1) { [recorder] in recorder.fired.append("a") }
        helper.cancelTimer()
        helper.startTimer(for: 0.1) { [recorder] in recorder.fired.append("b") }
        XCTAssertTrue(helper.isTimerValid())

        try await Task.sleep(for: .seconds(1))
        XCTAssertEqual(recorder.fired, ["b"])
    }

    func testActionCanRestartTheTimer() async throws {
        helper.startTimer(for: 0.1) { [helper, recorder] in
            recorder.fired.append("a")
            helper.startTimer(for: 0.5) { [recorder] in recorder.fired.append("b") }
        }

        try await Task.sleep(for: .milliseconds(300))
        XCTAssertEqual(recorder.fired, ["a"])
        XCTAssertTrue(helper.isTimerValid())

        try await Task.sleep(for: .seconds(1))
        XCTAssertEqual(recorder.fired, ["a", "b"])
    }

    func testStartsFromManyThreadsFireOnce() async throws {
        await withCheckedContinuation { continuation in
            DispatchQueue.global().async { [helper, recorder] in
                DispatchQueue.concurrentPerform(iterations: 500) { _ in
                    helper.startTimer(for: 0.5) { [recorder] in recorder.fired.append("a") }
                    _ = helper.isTimerValid()
                }
                continuation.resume()
            }
        }

        try await Task.sleep(for: .seconds(2))
        XCTAssertEqual(recorder.fired, ["a"])
    }

    private func finishesWhileMainThreadIsBlocked(_ work: @escaping @Sendable () -> Void) -> Bool {
        let semaphore = DispatchSemaphore(value: 0)
        DispatchQueue.global().async {
            work()
            semaphore.signal()
        }
        return semaphore.wait(timeout: .now() + 2) == .success
    }
}

@MainActor
private final class Recorder {
    var fired: [String] = []
}
