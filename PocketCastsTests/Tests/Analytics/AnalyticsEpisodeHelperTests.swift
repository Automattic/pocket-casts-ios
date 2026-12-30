import PocketCastsDataModel
import PocketCastsServer
import PocketCastsUtils
import XCTest

@testable import podcasts

@MainActor
final class AnalyticsEpisodeHelperTests: XCTestCase {
    private let helper = AnalyticsEpisodeHelper()
    private let recorder = EventRecorder()
    private let uuid = UUID().uuidString

    override func setUp() async throws {
        try await super.setUp()
        Analytics.register(adapters: [recorder])
    }

    override func tearDown() async throws {
        Analytics.unregister()
        DataManager.shared.delete(episodeUuid: uuid)
        DataManager.shared.delete(userEpisodeUuid: uuid)
        try await super.tearDown()
    }

    // MARK: - Downloads

    func testFinishedDownloadIsTrackedOnceWithItsOriginalSource() async {
        saveEpisode(status: .downloaded)
        helper.currentSource = .podcastScreen
        helper.downloaded(episodeUUID: uuid)

        postDownloaded()
        postDownloaded()

        await assertEvents([
            .init(.episodeDownloadQueued, uuid: uuid, source: .podcastScreen),
            .init(.episodeDownloadFinished, uuid: uuid, source: .podcastScreen)
        ])
    }

    func testDownloadStaysTrackedUntilTheEpisodeIsDownloaded() async {
        saveEpisode(status: .downloading)
        helper.currentSource = .downloads
        helper.downloaded(episodeUUID: uuid)
        postDownloaded()

        saveEpisode(status: .downloaded)
        postDownloaded()

        await assertEvents([
            .init(.episodeDownloadQueued, uuid: uuid, source: .downloads),
            .init(.episodeDownloadFinished, uuid: uuid, source: .downloads)
        ])
    }

    func testFailedDownloadIsNotTrackedAsFinished() async {
        saveEpisode(status: .downloaded)
        helper.currentSource = .podcastScreen
        helper.downloaded(episodeUUID: uuid)

        helper.downloadFailed(episodeUUID: uuid, podcastUUID: "podcast", extraProperties: [:])
        postDownloaded()

        await assertEvents([
            .init(.episodeDownloadQueued, uuid: uuid, source: .podcastScreen),
            .init(.episodeDownloadFailed, uuid: uuid, source: .podcastScreen)
        ])
    }

    func testDownloadRetriedRightAfterAFailureIsTrackedAsFinished() async {
        saveEpisode(status: .downloaded)
        helper.currentSource = .podcastScreen
        helper.downloaded(episodeUUID: uuid)
        helper.downloadFailed(episodeUUID: uuid, podcastUUID: "podcast", extraProperties: [:])
        helper.currentSource = .downloads
        helper.downloaded(episodeUUID: uuid)

        try? await Task.sleep(for: .milliseconds(50))
        postDownloaded()

        await assertEvents([
            .init(.episodeDownloadQueued, uuid: uuid, source: .podcastScreen),
            .init(.episodeDownloadFailed, uuid: uuid, source: .podcastScreen),
            .init(.episodeDownloadQueued, uuid: uuid, source: .downloads),
            .init(.episodeDownloadFinished, uuid: uuid, source: .downloads)
        ])
    }

    func testCancelledDownloadIsNotTrackedAsFinished() async {
        saveEpisode(status: .downloaded)
        helper.currentSource = .podcastScreen
        helper.downloaded(episodeUUID: uuid)

        helper.currentSource = .downloads
        helper.downloadCancelled(episodeUUID: uuid)
        postDownloaded()

        await assertEvents([
            .init(.episodeDownloadQueued, uuid: uuid, source: .podcastScreen),
            .init(.episodeDownloadCancelled, uuid: uuid, source: .downloads)
        ])
    }

    func testBulkDownloadQueuedInTheBackgroundIsTrackedAsFinished() async {
        nonisolated(unsafe) let episode = saveEpisode(status: .downloaded)
        nonisolated(unsafe) let helper = helper
        await withCheckedContinuation { continuation in
            DispatchQueue.global().async {
                helper.currentSource = .podcastScreen
                helper.bulkDownloadEpisodes(episodes: [episode])
                DispatchQueue.main.async { continuation.resume() }
            }
        }

        postDownloaded()

        await assertEvents([
            .init(.episodeBulkDownloadQueued, uuid: nil, source: .podcastScreen),
            .init(.episodeDownloadFinished, uuid: uuid, source: .podcastScreen)
        ])
    }

    // MARK: - Uploads

    func testFinishedUploadIsTrackedOnce() async {
        await assertUpload(status: .uploaded, isTrackedAs: .episodeUploadFinished)
    }

    func testFailedUploadIsTrackedOnce() async {
        await assertUpload(status: .uploadFailed, isTrackedAs: .episodeUploadFailed)
    }

    func testCancelledUploadIsNotTrackedAsFinished() async {
        saveUserEpisode(status: .uploaded)
        helper.currentSource = .files
        helper.episodeUploaded(episodeUUID: uuid)
        helper.currentSource = .files
        helper.episodeUploadCancelled(episodeUUID: uuid)
        postUploadStatusChanged()

        await assertEvents([
            .init(.episodeUploadQueued, uuid: uuid, source: .files),
            .init(.episodeUploadCancelled, uuid: uuid, source: .files)
        ])
    }

    // MARK: - Concurrency

    func testQueuesCanChangeOnManyThreads() async {
        nonisolated(unsafe) let helper = helper
        let count = 1000

        await withCheckedContinuation { continuation in
            DispatchQueue.global().async {
                DispatchQueue.concurrentPerform(iterations: count) { index in
                    helper.episodeUploaded(episodeUUID: "\(index)")
                    helper.episodeUploadCancelled(episodeUUID: "\(index)")
                    helper.downloadCancelled(episodeUUID: "\(index)")
                    helper.downloadFailed(episodeUUID: "\(index)", podcastUUID: "podcast", extraProperties: [:])
                }
                continuation.resume()
            }
            for index in 0 ..< count {
                NotificationCenter.default.post(name: Constants.Notifications.episodeDownloaded, object: "\(index)")
                NotificationCenter.default.post(name: ServerNotifications.userEpisodeUploadStatusChanged, object: "\(index)")
            }
        }

        await waitForEvents(count: count * 4)
        let names = recorder.events.map(\.name)
        for event in [AnalyticsEvent.episodeUploadQueued, .episodeUploadCancelled, .episodeDownloadCancelled, .episodeDownloadFailed] {
            XCTAssertEqual(names.filter { $0 == event.eventName }.count, count)
        }
    }

    // MARK: - Helpers

    private func assertUpload(status: UploadStatus, isTrackedAs event: AnalyticsEvent) async {
        saveUserEpisode(status: status)
        helper.currentSource = .files
        helper.episodeUploaded(episodeUUID: uuid)

        helper.currentSource = .files
        postUploadStatusChanged()
        postUploadStatusChanged()

        await assertEvents([
            .init(.episodeUploadQueued, uuid: uuid, source: .files),
            .init(event, uuid: uuid, source: .files)
        ])
    }

    private func assertEvents(_ expected: [TrackedEvent], file: StaticString = #filePath, line: UInt = #line) async {
        await waitForEvents(count: expected.count)
        try? await Task.sleep(for: .milliseconds(100))
        XCTAssertEqual(recorder.events.map(\.description).sorted(), expected.map(\.description).sorted(), file: file, line: line)
    }

    private func waitForEvents(count: Int) async {
        let recorder = recorder
        let tracked = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in recorder.events.count >= count }, object: nil)
        await fulfillment(of: [tracked], timeout: 20)
    }

    private func postDownloaded() {
        NotificationCenter.default.post(name: Constants.Notifications.episodeDownloaded, object: uuid)
    }

    private func postUploadStatusChanged() {
        NotificationCenter.default.post(name: ServerNotifications.userEpisodeUploadStatusChanged, object: uuid)
    }

    @discardableResult
    private func saveEpisode(status: DownloadStatus) -> Episode {
        let episode = DataManager.shared.findEpisode(uuid: uuid) ?? Episode()
        episode.uuid = uuid
        episode.podcastUuid = "podcast"
        episode.addedDate = Date()
        episode.episodeStatus = status.rawValue
        DataManager.shared.save(episode: episode)
        return episode
    }

    private func saveUserEpisode(status: UploadStatus) {
        let episode = UserEpisode()
        episode.uuid = uuid
        episode.addedDate = Date()
        episode.uploadStatus = status.rawValue
        DataManager.shared.save(episode: episode)
    }
}

private struct TrackedEvent: CustomStringConvertible, Sendable {
    let name: String
    let uuid: String?
    let source: String?

    init(name: String, properties: [String: Sendable]) {
        self.name = name
        uuid = properties["episode_uuid"] as? String
        source = properties["source"] as? String
    }

    init(_ event: AnalyticsEvent, uuid: String?, source: AnalyticsSource) {
        name = event.eventName
        self.uuid = uuid
        self.source = source.rawValue
    }

    var description: String {
        "\(name) \(uuid ?? "-") \(source ?? "-")"
    }
}

private final class EventRecorder: AnalyticsAdapter, Sendable {
    private let trackedEvents = Mutex<[TrackedEvent]>([])

    var events: [TrackedEvent] {
        trackedEvents.value
    }

    func track(name: String, properties: [String: Sendable]) async {
        let event = TrackedEvent(name: name, properties: properties)
        trackedEvents.withLock { $0.append(event) }
    }
}
