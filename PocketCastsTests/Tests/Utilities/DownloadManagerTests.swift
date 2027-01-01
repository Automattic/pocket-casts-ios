import AVFoundation
import XCTest
@testable import podcasts
import PocketCastsDataModel

final class DownloadManagerTests: DBTestCase {
    func testStuckSingleDownload() async throws {
        let (_, task) = try await setUpQueuedDownload()

        // Create an expectation to check when task state is completed
        let publishExpectation = XCTKVOExpectation(
            keyPath: #keyPath(URLSessionTask.state),
            object: task,
            expectedValue: URLSessionTask.State.completed.rawValue
        )

        // This should delete the podcast given the mock data
        dataManager.delete(episodeUuid: episode.uuid)

        // Verify the episode has been removed from the data manager
        XCTAssertNil(dataManager.findEpisode(uuid: episode.uuid))

        await DownloadManager.shared.clearStuckDownloads()

        // Wait for the task to fulfill the completion expectation: that it is completed
        await fulfillment(of: [publishExpectation])

        // Check that the download task has been cancelled as a result of deleting the episode
        let error = task.error as? NSError
        XCTAssertEqual(error?.domain, NSURLErrorDomain, "Task should be cancelled")
        XCTAssertEqual(error?.code, NSURLErrorCancelled, "Task should be cancelled")
    }

    func testDownloadLeavesStreamAndCacheFileUntouched() async throws {
        // Given: stream-and-cache is writing the playing episode to its temp path
        let tempPath = downloadManager.tempPath(for: episode)
        let streamedData = Data(repeating: 7, count: 10 * 1024)
        FileManager.default.createFile(atPath: tempPath, contents: streamedData)
        defer { try? FileManager.default.removeItem(atPath: tempPath) }

        // When: a regular download starts and is then cancelled
        let (_, task) = try await setUpQueuedDownload()
        let cancelled = XCTKVOExpectation(
            keyPath: #keyPath(URLSessionTask.state),
            object: task,
            expectedValue: URLSessionTask.State.completed.rawValue
        )
        downloadManager.removeFromQueue(episodeUuid: episode.uuid, fireNotification: false, userInitiated: false)
        await fulfillment(of: [cancelled])

        // Then: the streamed file was neither deleted nor replaced with resume data
        XCTAssertEqual(FileManager.default.contents(atPath: tempPath), streamedData)
    }

    func testProcessEpisodeRemovesTempFileWhenMoveSucceeds() {
        // Given: A successfully downloaded episode
        let testEpisode = Episode()
        testEpisode.uuid = "test-move-\(UUID().uuidString)"
        testEpisode.podcastUuid = podcast.uuid
        testEpisode.podcast_id = podcast.id
        testEpisode.autoDownloadStatus = AutoDownloadStatus.notSpecified.rawValue
        dataManager.save(episode: testEpisode)

        let fileManager = FileManager.default
        let tempFilePath = downloadManager.tempPath(for: testEpisode)
        let destinationPath = downloadManager.path(for: testEpisode)

        // Create a temp file with test data (must be at least 10KB to pass validation)
        let testData = Data(repeating: 0, count: 10 * 1024)
        fileManager.createFile(atPath: tempFilePath, contents: testData)

        // Verify temp file exists
        XCTAssertTrue(fileManager.fileExists(atPath: tempFilePath), "Temp file should exist before processing")

        // When: Processing the episode with copyFile: false (move operation)
        let tempFileURL = URL(fileURLWithPath: tempFilePath)
        downloadManager.processEpisode(testEpisode, downloadedFile: tempFileURL, reportedContentType: "audio/mpeg", copyFile: false)

        // Then: Temp file should be removed (moved to destination)
        XCTAssertFalse(fileManager.fileExists(atPath: tempFilePath), "Temp file should be removed after move")
        XCTAssertTrue(fileManager.fileExists(atPath: destinationPath), "Destination file should exist")

        // Cleanup
        try? fileManager.removeItem(atPath: destinationPath)
        dataManager.delete(episodeUuid: testEpisode.uuid)
    }

    func testDownloadFailedWithNetworkErrorLeavesNoBookkeepingBehind() throws {
        episode.downloadTaskId = episode.uuid
        episode.episodeStatus = DownloadStatus.downloading.rawValue
        dataManager.save(episode: episode)

        let url = try XCTUnwrap(URL(string: "https://example.com/episode.mp3"))
        let task = URLSession.shared.downloadTask(with: url)
        task.taskDescription = episode.uuid

        downloadManager.urlSession(.shared, task: task, didCompleteWithError: NSError(domain: NSURLErrorDomain, code: NSURLErrorTimedOut))

        XCTAssertEqual(dataManager.findEpisode(uuid: episode.uuid)?.episodeStatus, DownloadStatus.downloadFailed.rawValue)
        XCTAssertFalse(downloadManager.isEpisodeDownloading(episode))
        XCTAssertNil(downloadManager.tracking.withLock { $0.taskFailure[episode.uuid] })
    }

    func testDownloadCancelledBySystemIsNotReportedAsDownloading() throws {
        episode.downloadTaskId = episode.uuid
        episode.episodeStatus = DownloadStatus.downloading.rawValue
        dataManager.save(episode: episode)

        let url = try XCTUnwrap(URL(string: "https://example.com/episode.mp3"))
        let task = URLSession.shared.downloadTask(with: url)
        task.taskDescription = episode.uuid

        let error = NSError(domain: NSURLErrorDomain, code: NSURLErrorCancelled, userInfo: [
            NSURLErrorBackgroundTaskCancelledReasonKey: NSURLErrorCancelledReasonInsufficientSystemResources
        ])
        downloadManager.urlSession(.shared, task: task, didCompleteWithError: error)

        XCTAssertEqual(dataManager.findEpisode(uuid: episode.uuid)?.episodeStatus, DownloadStatus.queued.rawValue)
        XCTAssertFalse(downloadManager.isEpisodeDownloading(episode), "A finished task must not leave its episode in the downloading cache")
        XCTAssertNil(downloadManager.getDownloadAttempt(for: task))
    }

    func testForceQuitKeepsWifiOnlyDownloadWaitingForWifi() throws {
        try simulateForceQuit(in: downloadManager.wifiOnlyBackgroundSession, autoDownloadStatus: .autoDownloaded)

        let saved = try XCTUnwrap(dataManager.findEpisode(uuid: episode.uuid))
        XCTAssertEqual(saved.episodeStatus, DownloadStatus.waitingForWifi.rawValue)
        XCTAssertEqual(saved.autoDownloadStatus, AutoDownloadStatus.autoDownloaded.rawValue)
        XCTAssertNil(saved.downloadTaskId)
    }

    func testForceQuitQueuesCellularDownload() throws {
        try simulateForceQuit(in: downloadManager.cellularBackgroundSession, autoDownloadStatus: .notSpecified)

        XCTAssertEqual(dataManager.findEpisode(uuid: episode.uuid)?.episodeStatus, DownloadStatus.queued.rawValue)
    }

    func testStartAllQueuedKeepsAutoDownloadStatus() async throws {
        episode.episodeStatus = DownloadStatus.queued.rawValue
        episode.autoDownloadStatus = AutoDownloadStatus.autoDownloaded.rawValue
        dataManager.save(episode: episode)

        downloadManager.startAllQueued()

        let uuid = episode.uuid
        let dataManager = try XCTUnwrap(dataManager)
        let restarted = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            dataManager.findEpisode(uuid: uuid)?.downloadTaskId != nil
        }, object: nil)
        await fulfillment(of: [restarted], timeout: 10)

        XCTAssertEqual(dataManager.findEpisode(uuid: uuid)?.autoDownloadStatus, AutoDownloadStatus.autoDownloaded.rawValue)
        downloadManager.removeFromQueue(episodeUuid: uuid, fireNotification: false, userInitiated: false)
    }

    private func simulateForceQuit(in session: URLSession, autoDownloadStatus: AutoDownloadStatus) throws {
        episode.downloadTaskId = episode.uuid
        episode.episodeStatus = DownloadStatus.downloading.rawValue
        episode.autoDownloadStatus = autoDownloadStatus.rawValue
        dataManager.save(episode: episode)

        let url = try XCTUnwrap(URL(string: "https://example.com/episode.mp3"))
        let task = URLSession.shared.downloadTask(with: url)
        task.taskDescription = episode.uuid

        let error = NSError(domain: NSURLErrorDomain, code: NSURLErrorCancelled, userInfo: [
            NSURLErrorBackgroundTaskCancelledReasonKey: NSURLErrorCancelledReasonUserForceQuitApplication
        ])
        downloadManager.urlSession(session, task: task, didCompleteWithError: error)
    }

    func testStreamKeepsReportingProgressAfterTheDownloadItTookOverIsCancelled() throws {
        episode.downloadTaskId = episode.uuid
        episode.episodeStatus = DownloadStatus.downloading.rawValue
        dataManager.save(episode: episode)

        // Given: a queued download that has started reporting progress
        let url = try XCTUnwrap(URL(string: "https://example.com/episode.mp3"))
        let task = URLSession.shared.downloadTask(with: url)
        task.taskDescription = episode.uuid
        downloadManager.urlSession(.shared, downloadTask: task, didWriteData: 10, totalBytesWritten: 10, totalBytesExpectedToWrite: 100)

        // When: stream-and-cache takes the episode over, as `downloadParallelToStream` does, and the download's cancellation lands
        let streamDelegate = StubResourceLoaderDelegate()
        downloadManager.tracking.withLock {
            $0.downloadAndStreamEpisodes[episode.uuid] = streamDelegate
            $0.downloadingEpisodesCache[episode.uuid] = episode
        }
        task.cancel()
        downloadManager.urlSession(.shared, task: task, didCompleteWithError: NSError(domain: NSURLErrorDomain, code: NSURLErrorCancelled))
        downloadManager.reportProgress(episodeUUID: episode.uuid, totalBytesWritten: 50, totalBytesExpectedToWrite: 100)

        // Then: the stream's entry is still there, so its progress comes through
        XCTAssertTrue(downloadManager.isEpisodeDownloading(episode))
        XCTAssertEqual(downloadManager.progressManager.progress(forEpisodeUuid: episode.uuid)?.downloadedSoFar, 50)
        XCTAssertNil(downloadManager.getDownloadAttempt(for: task))

        downloadManager.tracking.withLock {
            $0.downloadAndStreamEpisodes[episode.uuid] = nil
            $0.downloadingEpisodesCache[episode.uuid] = nil
        }
    }

    func testProcessEpisodeRejectsWebPage() throws {
        let tempURL = URL(fileURLWithPath: downloadManager.tempPath(for: episode))
        let page = "<html><body>" + String(repeating: "Sign in to continue. ", count: 1000) + "</body></html>"
        try Data(page.utf8).write(to: tempURL)

        downloadManager.processEpisode(episode, downloadedFile: tempURL, reportedContentType: "audio/mpeg", copyFile: false)

        XCTAssertEqual(dataManager.findEpisode(uuid: episode.uuid)?.episodeStatus, DownloadStatus.downloadFailed.rawValue)
        guard case .suspiciousContent = downloadManager.tracking.withLock({ $0.taskFailure[episode.uuid] }) else {
            XCTFail("Expected the download to fail as suspicious content")
            return
        }
        XCTAssertFalse(FileManager.default.fileExists(atPath: tempURL.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: downloadManager.path(for: episode)))
    }

    func testProcessEpisodeKeepsContentTypeWhenFileFormatIsUnknown() {
        episode.contentType = "audio/mp4"
        let tempPath = downloadManager.tempPath(for: episode)
        FileManager.default.createFile(atPath: tempPath, contents: Data(repeating: 0, count: 10 * 1024))

        downloadManager.processEpisode(episode, downloadedFile: URL(fileURLWithPath: tempPath), reportedContentType: "audio/mp4", copyFile: false)

        XCTAssertEqual(episode.contentType, "audio/mp4")
        let destinationPath = downloadManager.path(for: episode)
        XCTAssertEqual((destinationPath as NSString).pathExtension, "mp4")
        XCTAssertTrue(FileManager.default.fileExists(atPath: destinationPath))
        try? FileManager.default.removeItem(atPath: destinationPath)
    }
}

private final class StubResourceLoaderDelegate: NSObject, AVAssetResourceLoaderDelegate {}
