import GRDB
import XCTest
@testable import PocketCastsDataModel

final class DuplicateEpisodesTests: DataManagerTestCase {

    // MARK: - Migration

    func testMigrationKeepsTheRowTheUserPlayed() throws {
        let dbPool = try makeDatabaseBeforeMigration80()
        let podcast = try insertPodcast(id: 1, uuid: "podcast", in: dbPool)
        try insertEpisode(id: 10, uuid: "episode", podcast: podcast, in: dbPool)
        try insertEpisode(id: 11, uuid: "episode", podcast: podcast, playingStatus: .inProgress, playedUpTo: 300, in: dbPool)

        let dataManager = DataManager(dbQueue: GRDBQueue(dbPool: dbPool))

        XCTAssertNil(dataManager.migrationError)
        let rows = dataManager.findEpisodesWhere(customWhere: "uuid = ?", arguments: ["episode"])
        XCTAssertEqual(rows.map(\.id), [11])
        XCTAssertEqual(rows.first?.playedUpTo, 300)
    }

    func testMigrationRepointsAPlayedOrphanAtItsPodcast() throws {
        let dbPool = try makeDatabaseBeforeMigration80()
        let podcast = try insertPodcast(id: 1, uuid: "podcast", in: dbPool)
        try insertEpisode(id: 10, uuid: "episode", podcast: podcast, in: dbPool)
        try insertEpisode(id: 11, uuid: "episode", podcastUuid: "podcast", podcastId: 999, playingStatus: .completed, lastPlaybackInteraction: 1_700_000_000, in: dbPool)

        let dataManager = DataManager(dbQueue: GRDBQueue(dbPool: dbPool))

        let rows = dataManager.findEpisodesWhere(customWhere: "uuid = ?", arguments: ["episode"])
        XCTAssertEqual(rows.map(\.id), [11])
        XCTAssertEqual(rows.first?.podcast_id, 1)
        XCTAssertEqual(rows.first?.playingStatus, PlayingStatus.completed.rawValue)
    }

    func testMigrationKeepsTheVisibleRowOverAnUntouchedPlaceholder() throws {
        let dbPool = try makeDatabaseBeforeMigration80()
        let podcast = try insertPodcast(id: 1, uuid: "podcast", in: dbPool)
        try insertPlaceholder(id: 10, uuid: "episode", podcastUuid: "podcast", in: dbPool)
        try insertEpisode(id: 11, uuid: "episode", podcast: podcast, in: dbPool)

        let dataManager = DataManager(dbQueue: GRDBQueue(dbPool: dbPool))

        XCTAssertEqual(dataManager.findEpisodesWhere(customWhere: "uuid = ?", arguments: ["episode"]).map(\.id), [11])
    }

    func testMigrationRevivesAPlayedPlaceholder() throws {
        let dbPool = try makeDatabaseBeforeMigration80()
        let podcast = try insertPodcast(id: 1, uuid: "podcast", in: dbPool)
        try insertPlaceholder(id: 10, uuid: "episode", podcastUuid: "podcast", playingStatus: .inProgress, playedUpTo: 60, in: dbPool)
        try insertEpisode(id: 11, uuid: "episode", podcast: podcast, in: dbPool)

        let dataManager = DataManager(dbQueue: GRDBQueue(dbPool: dbPool))

        let rows = dataManager.findEpisodesWhere(customWhere: "uuid = ?", arguments: ["episode"])
        XCTAssertEqual(rows.map(\.id), [10])
        let survivor = try XCTUnwrap(rows.first)
        XCTAssertFalse(survivor.wasDeleted)
        XCTAssertEqual(survivor.podcast_id, 1)
        XCTAssertEqual(survivor.episodeStatus, DownloadStatus.notDownloaded.rawValue)
        XCTAssertEqual(survivor.playedUpTo, 60)
    }

    func testMigrationReportsWhatItRemoved() throws {
        let dbPool = try makeDatabaseBeforeMigration80()
        let podcast = try insertPodcast(id: 1, uuid: "podcast", in: dbPool)
        try insertEpisode(id: 10, uuid: "a", podcast: podcast, in: dbPool)
        try insertEpisode(id: 11, uuid: "a", podcast: podcast, in: dbPool)
        try insertEpisode(id: 12, uuid: "a", podcastUuid: "podcast", podcastId: 999, in: dbPool)
        try insertEpisode(id: 20, uuid: "b", podcast: podcast, in: dbPool)
        try insertPlaceholder(id: 21, uuid: "b", podcastUuid: "podcast", in: dbPool)
        try insertEpisode(id: 30, uuid: "c", podcast: podcast, in: dbPool)

        let dataManager = DataManager(dbQueue: GRDBQueue(dbPool: dbPool))

        let cleanup = try XCTUnwrap(dataManager.duplicateEpisodesCleanup)
        XCTAssertEqual(cleanup.episodes, 3)
        XCTAssertEqual(cleanup.duplicatedEpisodes, 2)
        XCTAssertEqual(cleanup.removedRows, 3)
        XCTAssertEqual(cleanup.orphanedRows, 2)
        XCTAssertEqual(cleanup.placeholderRows, 1)
    }

    func testMigrationReportsNothingRemovedWhenNoEpisodeIsSavedTwice() throws {
        let dbPool = try makeDatabaseBeforeMigration80()
        let podcast = try insertPodcast(id: 1, uuid: "podcast", in: dbPool)
        try insertEpisode(id: 10, uuid: "a", podcast: podcast, in: dbPool)

        let dataManager = DataManager(dbQueue: GRDBQueue(dbPool: dbPool))

        let cleanup = try XCTUnwrap(dataManager.duplicateEpisodesCleanup)
        XCTAssertEqual(cleanup.episodes, 1)
        XCTAssertEqual(cleanup.duplicatedEpisodes, 0)
        XCTAssertEqual(cleanup.removedRows, 0)
    }

    func testNewDatabaseReportsNoCleanup() {
        XCTAssertNil(DataManager.newTestDataManager().duplicateEpisodesCleanup)
    }

    func testMigrationMakesTheUuidIndexUnique() throws {
        let dbPool = try makeDatabaseBeforeMigration80()
        let podcast = try insertPodcast(id: 1, uuid: "podcast", in: dbPool)
        try insertEpisode(id: 10, uuid: "episode", podcast: podcast, in: dbPool)

        _ = DataManager(dbQueue: GRDBQueue(dbPool: dbPool))

        XCTAssertThrowsError(try insertEpisode(id: 11, uuid: "episode", podcast: podcast, in: dbPool))
    }

    // MARK: - Saving

    func testSavingAnEpisodeAsNewKeepsTheStoredRow() throws {
        try runWithDataManager { dataManager in
            let podcast = self.createTestPodcast(dataManager: dataManager)
            let stored = self.createTestEpisode(uuid: "episode", podcast: podcast, playingStatus: PlayingStatus.inProgress.rawValue, playedUpTo: 300, dataManager: dataManager)

            let fresh = Episode()
            fresh.uuid = "episode"
            fresh.podcastUuid = podcast.uuid
            fresh.podcast_id = podcast.id
            fresh.playingStatus = PlayingStatus.notPlayed.rawValue
            fresh.episodeStatus = DownloadStatus.notDownloaded.rawValue
            dataManager.save(episode: fresh)

            let rows = dataManager.findEpisodesWhere(customWhere: "uuid = ?", arguments: ["episode"])
            XCTAssertEqual(rows.map(\.id), [stored.id])
            XCTAssertEqual(rows.first?.playedUpTo, 300)
            XCTAssertEqual(rows.first?.playingStatus, PlayingStatus.inProgress.rawValue)
            XCTAssertEqual(fresh.id, stored.id)
            XCTAssertEqual(fresh.playedUpTo, 300)
        }
    }

    func testSavingAnEpisodeAsNewTakesEveryStoredColumn() throws {
        try runWithDataManager { dataManager in
            let podcast = self.createTestPodcast(dataManager: dataManager)
            let stored = self.fullyPopulatedEpisode(uuid: "episode", podcast: podcast)
            dataManager.save(episode: stored)

            let fresh = Episode()
            fresh.uuid = "episode"
            fresh.wasDeleted = true
            dataManager.save(episode: fresh)

            let reloaded = try XCTUnwrap(dataManager.findEpisode(uuid: "episode"))
            XCTAssertEqual(try fresh.databaseDictionary, try reloaded.databaseDictionary)
        }
    }

    func testSavingAnEpisodeAsNewRepairsAPlaceholder() throws {
        try runWithDataManager { dataManager in
            let podcast = self.createTestPodcast(dataManager: dataManager)
            let placeholder = Episode()
            placeholder.uuid = "episode"
            placeholder.podcastUuid = podcast.uuid
            placeholder.wasDeleted = true
            dataManager.save(episode: placeholder)

            let fresh = Episode()
            fresh.uuid = "episode"
            fresh.podcastUuid = podcast.uuid
            fresh.podcast_id = podcast.id
            fresh.playingStatus = PlayingStatus.notPlayed.rawValue
            fresh.episodeStatus = DownloadStatus.notDownloaded.rawValue
            dataManager.bulkSave(episodes: [fresh])

            let rows = dataManager.findEpisodesWhere(customWhere: "uuid = ?", arguments: ["episode"])
            XCTAssertEqual(rows.map(\.id), [placeholder.id])
            let row = try XCTUnwrap(rows.first)
            XCTAssertFalse(row.wasDeleted)
            XCTAssertEqual(row.podcast_id, podcast.id)
            XCTAssertEqual(row.playingStatus, PlayingStatus.notPlayed.rawValue)
            XCTAssertEqual(row.episodeStatus, DownloadStatus.notDownloaded.rawValue)
        }
    }

    func testSavingAnEpisodeWhoseRowWasReplacedKeepsTheOtherRow() throws {
        try runWithDataManager { dataManager in
            let podcast = self.createTestPodcast(dataManager: dataManager)
            let deleted = self.createTestEpisode(uuid: "episode", podcast: podcast, dataManager: dataManager)
            try dataManager.dbQueue.dbPool.write { try $0.execute(sql: "DELETE FROM SJEpisode WHERE id = ?", arguments: [deleted.id]) }
            let replacement = self.createTestEpisode(uuid: "episode", podcast: podcast, playingStatus: PlayingStatus.completed.rawValue, dataManager: dataManager)

            dataManager.save(episode: deleted)

            XCTAssertEqual(dataManager.findEpisodesWhere(customWhere: "uuid = ?", arguments: ["episode"]).map(\.id), [replacement.id])
            XCTAssertEqual(deleted.id, replacement.id)
        }
    }

    func testSavingEpisodesAsNewPostsTheDuplicatesItPrevented() throws {
        try runWithDataManager { dataManager in
            let podcast = self.createTestPodcast(dataManager: dataManager)
            _ = self.createTestEpisode(uuid: "a", podcast: podcast, dataManager: dataManager)
            let placeholder = Episode()
            placeholder.uuid = "b"
            placeholder.podcastUuid = podcast.uuid
            placeholder.wasDeleted = true
            dataManager.save(episode: placeholder)

            let expectation = self.expectation(forNotification: .duplicateEpisodeSavesPrevented, object: nil) { notification in
                notification.object as? DuplicateEpisodeSaves == DuplicateEpisodeSaves(episodes: 2, placeholders: 1, repaired: 1)
            }
            let episodes = ["a", "b", "c"].map { uuid in
                let episode = Episode()
                episode.uuid = uuid
                episode.podcastUuid = podcast.uuid
                episode.podcast_id = podcast.id
                return episode
            }
            dataManager.bulkSave(episodes: episodes)

            self.wait(for: [expectation], timeout: 1)
            XCTAssertEqual(dataManager.findEpisodesWhere(customWhere: "podcastUuid = ?", arguments: [podcast.uuid]).count, 3)
        }
    }

    // MARK: - Helpers

    /// A migrated database put back to schema 79, with the plain uuid index it had then.
    private func makeDatabaseBeforeMigration80() throws -> DatabasePool {
        let dbPool = try XCTUnwrap(DatabasePool.newTestDatabase())
        _ = DataManager(dbQueue: GRDBQueue(dbPool: dbPool))
        try dbPool.write { db in
            try db.allowDuplicateEpisodeUuids()
            try db.execute(sql: "PRAGMA user_version = 79")
        }
        return dbPool
    }

    private struct PodcastRow {
        let id: Int64
        let uuid: String
    }

    private func insertPodcast(id: Int64, uuid: String, in dbPool: DatabasePool) throws -> PodcastRow {
        try dbPool.write { db in
            try db.execute(sql: "INSERT INTO SJPodcast (id, uuid, addedDate) VALUES (?, ?, 0)", arguments: [id, uuid])
        }
        return PodcastRow(id: id, uuid: uuid)
    }

    private func insertEpisode(id: Int64, uuid: String, podcast: PodcastRow, playingStatus: PlayingStatus = .notPlayed, playedUpTo: Double = 0, in dbPool: DatabasePool) throws {
        try insertEpisode(id: id, uuid: uuid, podcastUuid: podcast.uuid, podcastId: podcast.id, playingStatus: playingStatus, playedUpTo: playedUpTo, in: dbPool)
    }

    private func insertEpisode(id: Int64, uuid: String, podcastUuid: String, podcastId: Int64, playingStatus: PlayingStatus = .notPlayed, playedUpTo: Double = 0, lastPlaybackInteraction: Double? = nil, in dbPool: DatabasePool) throws {
        try dbPool.write { db in
            try db.execute(sql: """
                INSERT INTO SJEpisode (id, uuid, podcastUuid, podcast_id, addedDate, playingStatus, episodeStatus, playedUpTo, lastPlaybackInteractionDate)
                VALUES (?, ?, ?, ?, 0, ?, ?, ?, ?)
                """, arguments: [id, uuid, podcastUuid, podcastId, playingStatus.rawValue, DownloadStatus.notDownloaded.rawValue, playedUpTo, lastPlaybackInteraction])
        }
    }

    private func insertPlaceholder(id: Int64, uuid: String, podcastUuid: String, playingStatus: PlayingStatus? = nil, playedUpTo: Double = 0, in dbPool: DatabasePool) throws {
        try dbPool.write { db in
            try db.execute(sql: """
                INSERT INTO SJEpisode (id, uuid, podcastUuid, podcast_id, addedDate, playingStatus, episodeStatus, playedUpTo, wasDeleted)
                VALUES (?, ?, ?, 0, 0, ?, 0, ?, 1)
                """, arguments: [id, uuid, podcastUuid, playingStatus?.rawValue ?? 0, playedUpTo])
        }
    }

    private func fullyPopulatedEpisode(uuid: String, podcast: Podcast) -> Episode {
        let episode = Episode()
        episode.uuid = uuid
        episode.podcastUuid = podcast.uuid
        episode.podcast_id = podcast.id
        episode.title = "Title"
        episode.episodeDescription = "Description"
        episode.detailedDescription = "Detailed description"
        episode.addedDate = Date(timeIntervalSince1970: 1_700_000_000)
        episode.lastDownloadAttemptDate = Date(timeIntervalSince1970: 1_700_000_100)
        episode.downloadErrorDetails = "Download error"
        episode.downloadTaskId = "download-task"
        episode.downloadUrl = "https://example.com/episode.mp3"
        episode.hlsUrl = "https://example.com/episode.m3u8"
        episode.episodeStatus = DownloadStatus.downloaded.rawValue
        episode.fileType = "audio/mpeg"
        episode.contentType = "audio/mpeg"
        episode.keepEpisode = true
        episode.playedUpTo = 123.45
        episode.duration = 3600
        episode.playingStatus = PlayingStatus.inProgress.rawValue
        episode.autoDownloadStatus = AutoDownloadStatus.autoDownloaded.rawValue
        episode.publishedDate = Date(timeIntervalSince1970: 1_690_000_000)
        episode.sizeInBytes = 1_024_000
        episode.playingStatusModified = 111
        episode.playedUpToModified = 222
        episode.durationModified = 333
        episode.keepEpisodeModified = 444
        episode.starredModified = 555
        episode.lastPlaybackInteractionDate = Date(timeIntervalSince1970: 1_700_000_200)
        episode.lastPlaybackInteractionSyncStatus = SyncStatus.notSynced.rawValue
        episode.playbackErrorDetails = "Playback error"
        episode.cachedFrameCount = 100
        episode.episodeNumber = 5
        episode.seasonNumber = 2
        episode.episodeType = "full"
        episode.archived = true
        episode.archivedModified = 666
        episode.lastArchiveInteractionDate = Date(timeIntervalSince1970: 1_700_000_300)
        episode.excludeFromEpisodeLimit = true
        episode.deselectedChapters = "1,3"
        episode.deselectedChaptersModified = 777
        episode.wasDeleted = true
        episode.hasGeneratedTranscript = true
        return episode
    }
}
