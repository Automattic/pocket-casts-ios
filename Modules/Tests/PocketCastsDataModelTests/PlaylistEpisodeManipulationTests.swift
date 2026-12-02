@testable import PocketCastsDataModel
@testable import PocketCastsUtils
import XCTest

/// Ensures playlist episode manipulation keeps manual playlists consistent.
final class PlaylistEpisodeManipulationTests: DataManagerTestCase {

    func testMoveAndDeleteEpisodesInManualPlaylist() throws {
        try runWithDataManager { dataManager in
            let playlist = makeManualPlaylist(uuid: "pl-1", name: "Test")
            dataManager.save(playlist: playlist)

            let e1 = makeEpisode(uuid: "e1")
            let e2 = makeEpisode(uuid: "e2")
            let e3 = makeEpisode(uuid: "e3")

            XCTAssertTrue(dataManager.add(episodes: [e1, e2, e3], to: playlist), "should add episodes")

            dataManager.moveEpisode("e3", in: playlist, to: 0)
            try assertPlaylistOrder(dataManager: dataManager, playlistUuid: playlist.uuid, expected: ["e3", "e1", "e2"])

            dataManager.deleteEpisodes(["e1"], from: playlist)
            try assertPlaylistOrder(dataManager: dataManager, playlistUuid: playlist.uuid, expected: ["e3", "e2"])

            dataManager.delete(playlist: playlist)
            XCTAssertEqual(countPlaylistEntries(dataManager: dataManager, playlistUuid: playlist.uuid), 0, "playlist entries should be removed")
        }
    }

    func testAddingEpisodesAlreadyInPlaylistKeepsTheirPosition() throws {
        try runWithDataManager { dataManager in
            let playlist = makeManualPlaylist(uuid: "pl-add", name: "Manual")
            dataManager.save(playlist: playlist)

            let e1 = makeEpisode(uuid: "a1")
            let e2 = makeEpisode(uuid: "a2")
            let e3 = makeEpisode(uuid: "a3")
            let e4 = makeEpisode(uuid: "a4")
            XCTAssertTrue(dataManager.add(episodes: [e1], to: playlist), "should add episodes")
            XCTAssertTrue(dataManager.add(episodes: [e2, e3], to: playlist), "should add episodes")

            XCTAssertTrue(dataManager.add(episodes: [e1, e4, e4], to: playlist), "should add episodes")

            try assertPlaylistOrder(dataManager: dataManager, playlistUuid: playlist.uuid, expected: ["a1", "a2", "a3", "a4"])
        }
    }

    func testMoveEpisodeMarksPlaylistDirty() throws {
        try runWithDataManager { dataManager in
            let playlist = makeManualPlaylist(uuid: "pl-move", name: "Manual")
            playlist.syncStatus = SyncStatus.synced.rawValue
            dataManager.save(playlist: playlist)

            let e1 = makeEpisode(uuid: "m1")
            let e2 = makeEpisode(uuid: "m2")
            XCTAssertTrue(dataManager.add(episodes: [e1, e2], to: playlist), "should add episodes")

            dataManager.moveEpisode(e1.uuid, in: playlist, to: 1)

            XCTAssertEqual(playlist.syncStatus, SyncStatus.notSynced.rawValue, "playlist should be marked dirty")
            let reloaded = try XCTUnwrap(dataManager.findPlaylist(uuid: playlist.uuid), "playlist should reload")
            XCTAssertEqual(reloaded.syncStatus, SyncStatus.notSynced.rawValue, "persisted playlist should be dirty")
        }
    }

    func testDeleteEpisodesMarksPlaylistDirty() throws {
        try runWithDataManager { dataManager in
            let playlist = makeManualPlaylist(uuid: "pl-delete", name: "Manual")
            playlist.syncStatus = SyncStatus.synced.rawValue
            dataManager.save(playlist: playlist)

            let e1 = makeEpisode(uuid: "d1")
            let e2 = makeEpisode(uuid: "d2")
            XCTAssertTrue(dataManager.add(episodes: [e1, e2], to: playlist), "should add episodes")

            dataManager.deleteEpisodes([e1.uuid], from: playlist)

            XCTAssertEqual(playlist.syncStatus, SyncStatus.notSynced.rawValue, "playlist should be marked dirty")
            let reloaded = try XCTUnwrap(dataManager.findPlaylist(uuid: playlist.uuid), "playlist should reload")
            XCTAssertEqual(reloaded.syncStatus, SyncStatus.notSynced.rawValue, "persisted playlist should be dirty")
        }
    }

    func testDeleteEpisodesKeepsEpisodesWhenMarkingPlaylistDirtyFails() throws {
        try runWithDataManager { dataManager in
            let playlist = makeManualPlaylist(uuid: "pl-rollback", name: "Manual")
            dataManager.save(playlist: playlist)

            let e1 = makeEpisode(uuid: "r1")
            let e2 = makeEpisode(uuid: "r2")
            XCTAssertTrue(dataManager.add(episodes: [e1, e2], to: playlist), "should add episodes")

            try dataManager.dbQueue.dbPool.write { db in
                try db.execute(sql: """
                    CREATE TRIGGER fail_playlist_update BEFORE UPDATE ON \(DataManager.playlistsTableName)
                    BEGIN SELECT RAISE(ABORT, 'forced failure'); END
                    """)
            }

            dataManager.deleteEpisodes([e1.uuid], from: playlist)

            try assertPlaylistOrder(dataManager: dataManager, playlistUuid: playlist.uuid, expected: ["r1", "r2"])
        }
    }

    // MARK: - Helpers

    private func makeEpisode(uuid: String) -> Episode {
        let episode = Episode()
        episode.uuid = uuid
        episode.podcastUuid = "p1"
        episode.title = uuid
        return episode
    }

    private func makeManualPlaylist(uuid: String, name: String) -> EpisodeFilter {
        let playlist = EpisodeFilter()
        playlist.manual = true
        playlist.uuid = uuid
        playlist.playlistName = name
        return playlist
    }

    private func assertPlaylistOrder(dataManager: DataManager, playlistUuid: String, expected: [String]) throws {
        let sql = """
        SELECT episodeUuid FROM \(DataManager.playlistEpisodeTableName)
        WHERE playlist_uuid = ?
        ORDER BY episodePosition ASC
        """
        var actual = [String]()
        dataManager.dbQueue.read { db in
            do {
                let rs = try db.executeQuery(sql, values: [playlistUuid])
                while rs.next() {
                    actual.append(DBUtils.nonNilStringFromColumn(resultSet: rs, columnName: "episodeUuid"))
                }
            } catch {
                XCTFail("query failed \(error)")
            }
        }
        XCTAssertEqual(actual, expected, "playlist order should match")
    }

    private func countPlaylistEntries(dataManager: DataManager, playlistUuid: String) -> Int {
        var count = 0
        dataManager.dbQueue.read { db in
            do {
                let rs = try db.executeQuery(
                    "SELECT COUNT(*) c FROM \(DataManager.playlistEpisodeTableName) WHERE playlist_uuid = ?",
                    values: [playlistUuid]
                )
                if rs.next() { count = rs.long(forColumn: "c") }
            } catch {
                count = -1
            }
        }
        return count
    }
}
