import XCTest
@testable import podcasts
import PocketCastsDataModel
import PocketCastsUtils

final class DownloadManagerRetryTests: DBTestCase {

    override func tearDown() {
        super.tearDown()
        cleanupDownloadManager()
    }

    // MARK: - Retry Without User-Agent Tests

    func testRetryDownloadWithoutUserAgent_CallsPerformDownloadWithCorrectParameters() async throws {
        // Create a mock episode with download URL
        let mockEpisode = Episode()
        mockEpisode.uuid = UUID().uuidString
        mockEpisode.podcastUuid = podcast.uuid
        mockEpisode.podcast_id = podcast.id
        mockEpisode.downloadUrl = "https://example.com/episode.mp3"
        mockEpisode.autoDownloadStatus = AutoDownloadStatus.autoDownloaded.rawValue
        mockEpisode.addedDate = Date()
        dataManager.save(episode: mockEpisode)

        // Test the retry method
        await downloadManager.retryDownloadWithoutUserAgent(episode: mockEpisode)

        // Verify that a task was created
        let tasks = await downloadManager.tasks(for: [mockEpisode])
        XCTAssertEqual(tasks.count, 1, "Should create a retry task")

        // Verify the retry state is tracked in the downloadAttempts dictionary
        let task = try XCTUnwrap(tasks.first)
        XCTAssertEqual(task.taskDescription, mockEpisode.uuid, "Task description should be clean (just episode UUID)")

        // Check the new tracking system
        if let attempt = downloadManager.getDownloadAttempt(for: task) {
            XCTAssertTrue(attempt.hasRetriedWithoutUserAgent, "Should indicate retry without User-Agent in tracking system")
            XCTAssertEqual(attempt.episodeUuid, mockEpisode.uuid, "Should track correct episode UUID")
        } else {
            XCTFail("Should have download attempt tracking data")
        }
    }

    func testRetryDownloadWithoutUserAgent_DoesNothingWhenNoDownloadUrl() async throws {
        // Create a mock episode without download URL
        let mockEpisode = Episode()
        mockEpisode.uuid = UUID().uuidString
        mockEpisode.podcastUuid = podcast.uuid
        mockEpisode.podcast_id = podcast.id
        mockEpisode.downloadUrl = nil
        mockEpisode.addedDate = Date()
        dataManager.save(episode: mockEpisode)

        // Test the retry method
        await downloadManager.retryDownloadWithoutUserAgent(episode: mockEpisode)

        // Verify that no task was created
        let tasks = await downloadManager.tasks(for: [mockEpisode])
        XCTAssertEqual(tasks.count, 0, "Should not create a task when there's no download URL")
    }

    // MARK: - Integration Tests

    func testPerformDownload_WithRetryFlag_CreatesTaskWithRetryDescription() async throws {
        await downloadManager.performDownload(
            episode: episode,
            url: episode.downloadUrl ?? "",
            previousDownloadFailed: true,
            fireNotification: false,
            autoDownloadStatus: .notSpecified,
            retryWithoutUserAgent: true
        )

        let tasks = await downloadManager.tasks(for: [episode])
        let task = try XCTUnwrap(tasks.first)

        // Check the new tracking system for retry state
        if let attempt = downloadManager.getDownloadAttempt(for: task) {
            XCTAssertTrue(attempt.hasRetriedWithoutUserAgent, "Should indicate retry without User-Agent in tracking system")
        } else {
            XCTFail("Should have download attempt tracking data")
        }
    }

    func testPerformDownload_WithoutRetryFlag_CreatesNormalTaskDescription() async throws {
        await downloadManager.performDownload(
            episode: episode,
            url: episode.downloadUrl ?? "",
            previousDownloadFailed: false,
            fireNotification: false,
            autoDownloadStatus: .notSpecified,
            retryWithoutUserAgent: false
        )

        let tasks = await downloadManager.tasks(for: [episode])
        let task = try XCTUnwrap(tasks.first)

        // Check the new tracking system for non-retry state
        if let attempt = downloadManager.getDownloadAttempt(for: task) {
            XCTAssertFalse(attempt.hasRetriedWithoutUserAgent, "Should not indicate retry for normal download in tracking system")
        } else {
            XCTFail("Should have download attempt tracking data")
        }
    }

    func testTransferToBackgroundKeepsTheRetryRecord() async throws {
        let downloadManager = CompletionObservingDownloadManager(dataManager: dataManager)
        let episodeUuid: String = episode.uuid
        let url = try XCTUnwrap(URL(string: "https://example.com/episode.mp3"))
        let foregroundTask = downloadManager.cellularForegroundSession.downloadTask(with: url)
        foregroundTask.taskDescription = episodeUuid
        downloadManager.recordDownloadAttempt(episodeUuid: episodeUuid, originalUrl: url, hasRetriedWithoutUserAgent: true, for: foregroundTask)
        foregroundTask.resume()

        let foregroundTaskCompleted = expectation(description: "Foreground task completed")
        downloadManager.onTaskCompleted.value = { task in
            if task === foregroundTask {
                foregroundTaskCompleted.fulfill()
            }
        }
        let backgroundTaskRecorded = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            downloadManager.downloadAttempts(forEpisodeUuid: episodeUuid).contains { $0.task !== foregroundTask }
        }, object: nil)

        downloadManager.transferForegroundDownloadsToBackground()
        await fulfillment(of: [foregroundTaskCompleted, backgroundTaskRecorded], timeout: 10)

        let attempts = downloadManager.downloadAttempts(forEpisodeUuid: episodeUuid)
        XCTAssertEqual(attempts.count, 1)
        let backgroundTask = try XCTUnwrap(attempts.first?.task)
        XCTAssertFalse(backgroundTask === foregroundTask)
        XCTAssertEqual(backgroundTask.taskDescription, episodeUuid)
        XCTAssertEqual(attempts.first?.hasRetriedWithoutUserAgent, true, "The background task must keep the record that the download already retried without a User-Agent")

        backgroundTask.cancel()
    }

    private func cleanupDownloadManager() {
        // Use runBlocking to wait for async cleanup to complete
        let semaphore = DispatchSemaphore(value: 0)

        Task {
            await downloadManager.cancelAllTasks()
            downloadManager.clearDownloadAttempts()
            downloadManager.clearEpisodeCache()

            semaphore.signal()
        }

        // Wait for cleanup to complete
        _ = semaphore.wait(timeout: .now() + 5)
    }
}

private final class CompletionObservingDownloadManager: DownloadManager {
    let onTaskCompleted = Mutex<(@Sendable (URLSessionTask) -> Void)?>(nil)

    override func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        super.urlSession(session, task: task, didCompleteWithError: error)
        onTaskCompleted.value?(task)
    }
}

// MARK: - Extensions to expose private methods for testing

extension DownloadManager {
    func retryDownloadWithoutUserAgent(episode: BaseEpisode) async {
        guard let downloadUrl = episode.downloadUrl else {
            return
        }

        let autoDownloadStatus = AutoDownloadStatus(rawValue: episode.autoDownloadStatus) ?? .notSpecified
        await performDownload(episode: episode, url: downloadUrl, previousDownloadFailed: true, fireNotification: true, autoDownloadStatus: autoDownloadStatus, retryWithoutUserAgent: true)
    }

    // Test helper to access download attempts tracking
    func getDownloadAttempt(for task: URLSessionTask) -> (episodeUuid: String, originalUrl: URL, hasRetriedWithoutUserAgent: Bool)? {
        guard let attempt = tracking.withLock({ $0.downloadAttempts[task] }) else { return nil }
        return (attempt.episodeUuid, attempt.originalUrl, attempt.hasRetriedWithoutUserAgent)
    }

    func recordDownloadAttempt(episodeUuid: String, originalUrl: URL, hasRetriedWithoutUserAgent: Bool, for task: URLSessionTask) {
        let attempt = DownloadAttempt(episodeUuid: episodeUuid, originalUrl: originalUrl, hasRetriedWithoutUserAgent: hasRetriedWithoutUserAgent)
        tracking.withLock { $0.downloadAttempts[task] = attempt }
    }

    func downloadAttempts(forEpisodeUuid episodeUuid: String) -> [(task: URLSessionTask, hasRetriedWithoutUserAgent: Bool)] {
        tracking.withLock { state in
            state.downloadAttempts
                .filter { $0.value.episodeUuid == episodeUuid }
                .map { (task: $0.key, hasRetriedWithoutUserAgent: $0.value.hasRetriedWithoutUserAgent) }
        }
    }

    // Test cleanup methods
    func cancelAllTasks() async {
        let tasks = await allTasks()
        for task in tasks {
            tracking.withLock { $0.downloadAttempts[task] = nil }
            task.cancel()
        }
    }

    func clearDownloadAttempts() {
        tracking.withLock { $0.downloadAttempts.removeAll() }
    }

    func clearEpisodeCache() {
        tracking.withLock { $0.downloadingEpisodesCache.removeAll() }
    }
}
