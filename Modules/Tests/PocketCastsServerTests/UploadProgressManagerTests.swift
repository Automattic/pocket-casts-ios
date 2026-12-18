import Foundation
import PocketCastsDataModel
@testable import PocketCastsServer
import PocketCastsUtils
import XCTest

final class UploadProgressManagerTests: XCTestCase {
    private var observer: NSObjectProtocol?

    override func tearDown() {
        if let observer {
            NotificationCenter.default.removeObserver(observer)
        }
        observer = nil
        super.tearDown()
    }

    func testUpdateStatusThenProgressKeepsBoth() throws {
        let manager = UploadProgressManager()

        manager.updateStatus(forEpisodeUuid: "episode", status: .uploading)
        manager.updateProgress(forEpisodeUuid: "episode", totalBytesSent: 25, totalBytesExpected: 100)

        let progress = try XCTUnwrap(manager.progress(forEpisodeUuid: "episode"))
        XCTAssertEqual(progress.status, .uploading)
        XCTAssertEqual(progress.uploadedSoFar, 25)
        XCTAssertEqual(progress.totalToUpload, 100)
        XCTAssertTrue(manager.hasProgress(forUserEpisodeUuid: "episode"))

        manager.removeProgress(forEpisodeUuid: "episode")

        XCTAssertNil(manager.progress(forEpisodeUuid: "episode"))
        XCTAssertFalse(manager.hasProgress(forUserEpisodeUuid: "episode"))
    }

    func testProgressNotificationIsThrottled() {
        let manager = UploadProgressManager()
        let notificationCount = Mutex(0)
        observer = NotificationCenter.default.addObserver(forName: ServerNotifications.userEpisodeUploadProgress, object: nil, queue: nil) { _ in
            notificationCount.withLock { $0 += 1 }
        }

        manager.updateProgress(forEpisodeUuid: "episode", totalBytesSent: 1, totalBytesExpected: 100)
        manager.updateProgress(forEpisodeUuid: "episode", totalBytesSent: 2, totalBytesExpected: 100)
        manager.updateProgress(forEpisodeUuid: "other", totalBytesSent: 3, totalBytesExpected: 100)

        XCTAssertEqual(notificationCount.value, 1)
    }

    func testConcurrentAccessFromManyThreads() throws {
        let manager = UploadProgressManager()
        let episodeCount = 50
        let iterations = 5_000
        let uuids = (0..<episodeCount).map { "episode-\($0)" }
        let notificationCount = Mutex(0)
        observer = NotificationCenter.default.addObserver(forName: ServerNotifications.userEpisodeUploadProgress, object: nil, queue: nil) { _ in
            notificationCount.withLock { $0 += 1 }
            _ = manager.progress(forEpisodeUuid: uuids[0])
        }

        let start = Date()
        DispatchQueue.concurrentPerform(iterations: iterations) { index in
            let uuid = uuids[index % episodeCount]
            manager.updateStatus(forEpisodeUuid: uuid, status: .uploading)
            manager.updateProgress(forEpisodeUuid: uuid, totalBytesSent: Int64(index), totalBytesExpected: Int64(iterations))
            _ = manager.progress(forEpisodeUuid: uuid)
            _ = manager.hasProgress(forUserEpisodeUuid: uuid)
        }
        let elapsed = Date().timeIntervalSince(start)

        for (episodeIndex, uuid) in uuids.enumerated() {
            let progress = try XCTUnwrap(manager.progress(forEpisodeUuid: uuid))
            XCTAssertEqual(progress.status, .uploading)
            XCTAssertEqual(progress.totalToUpload, Int64(iterations))
            XCTAssertEqual(Int(progress.uploadedSoFar) % episodeCount, episodeIndex)
        }

        let posted = notificationCount.value
        XCTAssertGreaterThanOrEqual(posted, 1)
        XCTAssertLessThanOrEqual(posted, Int(elapsed) + 1)

        DispatchQueue.concurrentPerform(iterations: episodeCount) { index in
            manager.removeProgress(forEpisodeUuid: uuids[index])
        }

        for uuid in uuids {
            XCTAssertFalse(manager.hasProgress(forUserEpisodeUuid: uuid))
        }
    }
}
