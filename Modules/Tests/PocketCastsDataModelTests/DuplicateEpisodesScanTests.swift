import GRDB
import XCTest
@testable import PocketCastsDataModel
@testable import PocketCastsUtils

final class DuplicateEpisodesScanTests: DataManagerTestCase {
    private var dataManager: DataManager!

    override func setUpWithError() throws {
        try super.setUpWithError()
        FeatureFlagOverrideStore().resetOverrides()
        dataManager = DataManager.newTestDataManager()
        try dataManager.dbQueue.dbPool.write { db in
            try db.execute(sql: "INSERT INTO SJPodcast (id, uuid, addedDate) VALUES (1, 'podcast', 0)")
        }
    }

    override func tearDownWithError() throws {
        FeatureFlagOverrideStore().resetOverrides()
        try super.tearDownWithError()
    }

    // MARK: - Scan

    func testScanFindsNoDuplicatesWhenEveryEpisodeIsSavedOnce() throws {
        try insertEpisode(id: 10, uuid: "a")
        try insertEpisode(id: 11, uuid: "b")

        let scan = try XCTUnwrap(dataManager.scanForDuplicateEpisodes())

        XCTAssertEqual(scan.episodes, 2)
        XCTAssertEqual(scan.duplicatedEpisodes, 0)
        XCTAssertEqual(scan.duplicateRows, 0)
        XCTAssertEqual(scan.conflictingEpisodes, 0)
    }

    func testScanCountsDuplicatesByKind() throws {
        try insertEpisode(id: 10, uuid: "a")
        try insertEpisode(id: 11, uuid: "a", playingStatus: .inProgress)
        try insertEpisode(id: 12, uuid: "a", podcastId: 999)
        try insertEpisode(id: 20, uuid: "b")
        try insertEpisode(id: 21, uuid: "b", podcastId: 0, wasDeleted: true)
        try insertEpisode(id: 30, uuid: "c")
        try insertEpisode(id: 40, uuid: "d", playingStatus: .completed)
        try insertEpisode(id: 41, uuid: "d", playingStatus: .inProgress)

        let scan = try XCTUnwrap(dataManager.scanForDuplicateEpisodes())

        XCTAssertEqual(scan.episodes, 8)
        XCTAssertEqual(scan.duplicatedEpisodes, 3)
        XCTAssertEqual(scan.duplicateRows, 4)
        XCTAssertEqual(scan.orphanedRows, 2)
        XCTAssertEqual(scan.placeholderRows, 1)
        XCTAssertEqual(scan.conflictingEpisodes, 1)
    }

    func testScanChangesNothing() throws {
        try insertEpisode(id: 10, uuid: "a")
        try insertEpisode(id: 11, uuid: "a")

        _ = dataManager.scanForDuplicateEpisodes()

        XCTAssertEqual(dataManager.findEpisodesWhere(customWhere: "uuid = ?", arguments: ["a"]).count, 2)
    }

    // MARK: - Saves

    func testSavingEpisodesAlreadySavedPostsThemAndStillInsertsThem() throws {
        try insertEpisode(id: 10, uuid: "a")
        try insertEpisode(id: 20, uuid: "b", podcastId: 0, wasDeleted: true)

        let expectation = expectation(forNotification: .duplicateEpisodeSavesDetected, object: nil) { notification in
            notification.object as? DuplicateEpisodeSaves == DuplicateEpisodeSaves(episodes: 2, placeholders: 1)
        }
        dataManager.bulkSave(episodes: ["a", "b", "c"].map(newEpisode))

        wait(for: [expectation], timeout: 1)
        XCTAssertEqual(dataManager.findEpisodesWhere(customWhere: "uuid IN ('a', 'b', 'c')", arguments: nil).count, 5)
    }

    func testSavingAnEpisodeSavedOnceDoesNotPost() throws {
        let expectation = expectation(forNotification: .duplicateEpisodeSavesDetected, object: nil)
        expectation.isInverted = true

        dataManager.save(episode: newEpisode(uuid: "a"))

        wait(for: [expectation], timeout: 0.2)
    }

    func testSavingEpisodesAlreadySavedDoesNotPostWhenTheFlagIsOff() throws {
        try FeatureFlagOverrideStore().override(FeatureFlag.episodeDuplicatesDryRun, withValue: false)
        try insertEpisode(id: 10, uuid: "a")
        let expectation = expectation(forNotification: .duplicateEpisodeSavesDetected, object: nil)
        expectation.isInverted = true

        dataManager.save(episode: newEpisode(uuid: "a"))

        wait(for: [expectation], timeout: 0.2)
        XCTAssertEqual(dataManager.findEpisodesWhere(customWhere: "uuid = ?", arguments: ["a"]).count, 2)
    }

    // MARK: - Helpers

    private func insertEpisode(id: Int64, uuid: String, podcastId: Int64 = 1, playingStatus: PlayingStatus = .notPlayed, wasDeleted: Bool = false) throws {
        try dataManager.dbQueue.dbPool.write { db in
            try db.execute(sql: """
                INSERT INTO SJEpisode (id, uuid, podcastUuid, podcast_id, addedDate, playingStatus, episodeStatus, wasDeleted)
                VALUES (?, ?, 'podcast', ?, 0, ?, ?, ?)
                """, arguments: [id, uuid, podcastId, playingStatus.rawValue, DownloadStatus.notDownloaded.rawValue, wasDeleted])
        }
    }

    private func newEpisode(uuid: String) -> Episode {
        let episode = Episode()
        episode.uuid = uuid
        episode.podcastUuid = "podcast"
        episode.podcast_id = 1
        episode.playingStatus = PlayingStatus.notPlayed.rawValue
        episode.episodeStatus = DownloadStatus.notDownloaded.rawValue
        return episode
    }
}
