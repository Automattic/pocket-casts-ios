import XCTest
@testable import podcasts
@testable import PocketCastsDataModel
@testable import PocketCastsUtils

final class PlaybackQueueTests: XCTestCase {

    let featureFlagMock = FeatureFlagMock()

    func testOverrideAllEpisodesWith_shouldNotIncludeStaleEpisodesInReplace() {
        FeatureFlagMock().set(.replaceSpecificEpisode, value: true)

        let mockDataManager = MockDataManager()
        let playbackQueue = PlaybackQueue(dataManager: mockDataManager)

        let staleEpisode = UpNextEpisode()
        staleEpisode.episodeUuid = "stale-uuid"
        staleEpisode.title = "Stale Episode"
        mockDataManager.upNextEpisodes = [staleEpisode]
        mockDataManager.delayCacheClearUntilManuallyCalled()

        let newEpisode = UserEpisode()
        newEpisode.uuid = "current-uuid"
        newEpisode.title = "Current Episode"

        playbackQueue.overrideAllEpisodesWith(episode: newEpisode)

        // Simulate delayed clearing of the cache
        mockDataManager.manuallyClearCache()

        // The replacement list should only contain the current episode (added later), not the stale one
        XCTAssertFalse(mockDataManager.savedReplaceEpisodes.contains("stale-uuid"),
                       "Should not include stale episode UUID in replacement list")
    }

    func testReorderUpNextPersistsNewOrderAndKeepsMissingEntriesAtBottom() {
        let mockDataManager = MockDataManager()
        let playbackQueue = PlaybackQueue(dataManager: mockDataManager)

        // Position 0 is the now playing episode, which stays pinned and isn't reordered.
        mockDataManager.upNextEpisodes = [
            upNextEpisode(uuid: "now-playing", position: 0),
            upNextEpisode(uuid: "a", position: 1),
            upNextEpisode(uuid: "b", position: 2),
            upNextEpisode(uuid: "missing", position: 3) // no matching episode in sortedEpisodes
        ]

        // Desired new order for the known episodes.
        playbackQueue.reorderUpNext(sortedEpisodes: [episode("b"), episode("a")])

        let savedUuids = mockDataManager.savedUpNextEpisodes.map { $0.episodeUuid }
        let savedPositions = mockDataManager.savedUpNextEpisodes.map { $0.episodePosition }

        // The known episodes follow the sorted order, the missing entry sinks to the bottom...
        XCTAssertEqual(savedUuids, ["b", "a", "missing"])
        // ...and positions start at 1 since position 0 is reserved for the now playing episode.
        XCTAssertEqual(savedPositions, [1, 2, 3])
    }

    func testReorderUpNextDoesNothingWithFewerThanTwoSortedEpisodes() {
        let mockDataManager = MockDataManager()
        let playbackQueue = PlaybackQueue(dataManager: mockDataManager)

        mockDataManager.upNextEpisodes = [
            upNextEpisode(uuid: "now-playing", position: 0),
            upNextEpisode(uuid: "a", position: 1)
        ]

        playbackQueue.reorderUpNext(sortedEpisodes: [episode("a")])

        XCTAssertTrue(mockDataManager.savedUpNextEpisodes.isEmpty, "Reordering one episode should be a no-op")
    }

    private func upNextEpisode(uuid: String, position: Int32) -> UpNextEpisode {
        let upNextEpisode = UpNextEpisode()
        upNextEpisode.episodeUuid = uuid
        upNextEpisode.episodePosition = position
        return upNextEpisode
    }

    private func episode(_ uuid: String, autoDownloadStatus: AutoDownloadStatus = .notSpecified) -> Episode {
        let episode = Episode()
        episode.uuid = uuid
        episode.autoDownloadStatus = autoDownloadStatus.rawValue
        return episode
    }

    func testAddingAnEpisodeToUpNextMakesItEligibleForAutoDownloadAgain() {
        let mockDataManager = MockDataManager()
        let playbackQueue = PlaybackQueue(dataManager: mockDataManager)
        let removedDownload = episode("a", autoDownloadStatus: .userDeletedFile)
        let cancelledDownload = episode("b", autoDownloadStatus: .userCancelledDownload)

        playbackQueue.bulkAdd([removedDownload, cancelledDownload])

        XCTAssertFalse(removedDownload.exemptFromAutoDownload())
        XCTAssertFalse(cancelledDownload.exemptFromAutoDownload())
    }

    func testMovingAnEpisodeAlreadyInUpNextKeepsItExemptFromAutoDownload() {
        let mockDataManager = MockDataManager()
        let playbackQueue = PlaybackQueue(dataManager: mockDataManager)
        mockDataManager.upNextEpisodes = [upNextEpisode(uuid: "a", position: 1)]
        let removedDownload = episode("a", autoDownloadStatus: .userDeletedFile)

        playbackQueue.bulkAdd([removedDownload], toTop: true)

        XCTAssertTrue(removedDownload.exemptFromAutoDownload())
    }

    func testRecentUserInteractionReturnsFalseWhenNoPreviousInteraction() {
        let playbackQueue = PlaybackQueue()

        XCTAssertFalse(playbackQueue.recentUserInteraction(now: Date(timeIntervalSince1970: 15)))
    }

    func testRecentUserInteractionReturnsTrueWithinGracePeriod() {
        let playbackQueue = PlaybackQueue()
        let interactionTime = Date(timeIntervalSince1970: 1_000)
        playbackQueue.recordUpNextUserInteraction(at: interactionTime)

        XCTAssertTrue(playbackQueue.recentUserInteraction(now: interactionTime.addingTimeInterval(3)))
    }

    func testRecentUserInteractionReturnsFalseAtGracePeriodBoundary() {
        let playbackQueue = PlaybackQueue()
        let interactionTime = Date(timeIntervalSince1970: 1_000)
        playbackQueue.recordUpNextUserInteraction(at: interactionTime)

        XCTAssertFalse(playbackQueue.recentUserInteraction(now: interactionTime.addingTimeInterval(10)))
    }

    func testRecentUserInteractionReturnsFalseOutsideGracePeriod() {
        let playbackQueue = PlaybackQueue()
        let interactionTime = Date(timeIntervalSince1970: 1_000)
        playbackQueue.recordUpNextUserInteraction(at: interactionTime)

        XCTAssertFalse(playbackQueue.recentUserInteraction(now: interactionTime.addingTimeInterval(11)))
    }

    func testChangingTheQueueDoesNotWaitForTheMainThread() {
        let playbackQueue = PlaybackQueue(dataManager: MockDataManager())
        let finished = DispatchSemaphore(value: 0)

        DispatchQueue.global().async {
            playbackQueue.persistLocalCopyAsReplace()
            finished.signal()
        }

        XCTAssertEqual(finished.wait(timeout: .now() + 5), .success)
    }

    override func tearDown() {
        featureFlagMock.reset()
    }
}

fileprivate class MockDataManager: DataManager {
    var savedReplaceEpisodes: [String] = []
    var savedUpNextEpisodes: [UpNextEpisode] = []
    var upNextEpisodes: [UpNextEpisode] = []
    var deleteCalled = false
    var cacheManuallyDelayed = false

    override func allUpNextPlaylistEpisodes() -> [UpNextEpisode] {
        return upNextEpisodes
    }

    override func findUpNextEpisode(uuid: String) -> UpNextEpisode? {
        upNextEpisodes.first { $0.episodeUuid == uuid }
    }

    override func saveEpisode(autoDownloadStatus: AutoDownloadStatus, episode: BaseEpisode) {
        (episode as? Episode)?.autoDownloadStatus = autoDownloadStatus.rawValue
    }

    override func save(upNextEpisodes: [UpNextEpisode]) {
        savedUpNextEpisodes = upNextEpisodes
    }

    override func deleteAllUpNextEpisodes() {
        deleteCalled = true
        if !cacheManuallyDelayed {
            upNextEpisodes.removeAll()
        }
    }

    override func saveReplace(episodeList: [String]) {
        savedReplaceEpisodes = episodeList
    }

    // Allows simulating delay in cache clearing
    func delayCacheClearUntilManuallyCalled() {
        cacheManuallyDelayed = true
    }

    func manuallyClearCache() {
        upNextEpisodes.removeAll()
    }
}
