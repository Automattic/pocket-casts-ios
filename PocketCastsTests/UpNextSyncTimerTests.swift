import XCTest
@testable import podcasts

@MainActor
final class UpNextSyncTimerTests: XCTestCase {
    private var syncCount = 0

    func testBurstOfChangesSyncsOnce() async throws {
        let timer = makeTimer(delay: 0.3)

        for _ in 0..<5 {
            timer.start()
            try await Task.sleep(for: .milliseconds(20))
        }
        XCTAssertEqual(syncCount, 0)

        try await Task.sleep(for: .seconds(1))
        XCTAssertEqual(syncCount, 1)
    }

    func testChangesFromManyThreadsSyncOnce() async throws {
        let timer = makeTimer(delay: 0.5)

        await withCheckedContinuation { continuation in
            DispatchQueue.global().async {
                DispatchQueue.concurrentPerform(iterations: 500) { index in
                    timer.start()
                    if index.isMultiple(of: 10) {
                        timer.recordUserInteraction(at: .distantPast)
                    }
                    _ = timer.remainingInteractionDelay()
                }
                continuation.resume()
            }
        }

        try await Task.sleep(for: .seconds(2))
        XCTAssertEqual(syncCount, 1)
    }

    func testRecentInteractionPostponesTheSync() async throws {
        let timer = makeTimer(delay: 0.1, interactionGracePeriod: 1.5)
        timer.recordUserInteraction(at: Date())
        timer.start()

        try await Task.sleep(for: .milliseconds(600))
        XCTAssertEqual(syncCount, 0)

        try await Task.sleep(for: .seconds(2))
        XCTAssertEqual(syncCount, 1)
    }

    func testChangeWhileTheSyncIsPostponedSyncsOnce() async throws {
        let timer = makeTimer(delay: 0.1, interactionGracePeriod: 1)
        timer.recordUserInteraction(at: Date())
        timer.start()

        try await Task.sleep(for: .milliseconds(400))
        timer.start()

        try await Task.sleep(for: .seconds(2))
        XCTAssertEqual(syncCount, 1)
    }

    func testRestartAfterTheDelayElapsedSyncsOnce() async throws {
        let timer = makeTimer(delay: 0.2)
        timer.start()
        try await Task.sleep(for: .milliseconds(50))

        blockMainThread(for: 0.6)
        timer.start()

        try await Task.sleep(for: .seconds(1))
        XCTAssertEqual(syncCount, 1)
    }

    func testSyncRunsAfterTheOwnerReleasesTheTimer() async throws {
        makeTimer(delay: 0.1).start()

        try await Task.sleep(for: .seconds(1))
        XCTAssertEqual(syncCount, 1)
    }

    private func makeTimer(delay: TimeInterval, interactionGracePeriod: TimeInterval = 10) -> UpNextSyncTimer {
        UpNextSyncTimer(delay: delay, interactionGracePeriod: interactionGracePeriod) { [weak self] in
            self?.syncCount += 1
        }
    }

    private func blockMainThread(for duration: TimeInterval) {
        Thread.sleep(forTimeInterval: duration)
    }
}
