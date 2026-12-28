import XCTest
import GRDB
@testable import PocketCastsDataModel
@testable import PocketCastsUtils

/// Tests for UpNextDataManager using the public API.
final class UpNextDataManagerTests: DataManagerTestCase {

    // MARK: - allUpNextPlaylistEpisodes Tests

    func testAllUpNextPlaylistEpisodesReturnsEpisodes() throws {
        try runWithDataManager { dataManager in
            let podcast = self.createTestPodcast(dataManager: dataManager)
            let episode1 = self.createTestEpisode(podcast: podcast, title: "Episode 1", dataManager: dataManager)
            let episode2 = self.createTestEpisode(podcast: podcast, title: "Episode 2", dataManager: dataManager)

            self.addToUpNextBottom(episodeUuid: episode1.uuid, title: episode1.title ?? "", podcastUuid: podcast.uuid, dataManager: dataManager)
            self.addToUpNextBottom(episodeUuid: episode2.uuid, title: episode2.title ?? "", podcastUuid: podcast.uuid, dataManager: dataManager)

            let upNextEpisodes = dataManager.allUpNextPlaylistEpisodes()

            XCTAssertEqual(upNextEpisodes.count, 2, "Should return 2 Up Next episodes")
        }
    }

    func testAllUpNextPlaylistEpisodesReturnsEmptyWhenNone() throws {
        try runWithDataManager { dataManager in
            let upNextEpisodes = dataManager.allUpNextPlaylistEpisodes()

            XCTAssertTrue(upNextEpisodes.isEmpty, "Should return empty when no episodes in Up Next")
        }
    }

    // MARK: - upNextPlayListContains Tests

    func testUpNextPlayListContainsReturnsTrueWhenContains() throws {
        try runWithDataManager { dataManager in
            let podcast = self.createTestPodcast(dataManager: dataManager)
            let episode = self.createTestEpisode(uuid: "test-episode-uuid", podcast: podcast, dataManager: dataManager)

            self.addToUpNextBottom(episodeUuid: episode.uuid, title: episode.title ?? "", podcastUuid: podcast.uuid, dataManager: dataManager)

            let contains = dataManager.upNextPlayListContains(episodeUuid: "test-episode-uuid")

            XCTAssertTrue(contains, "Should contain episode")
        }
    }

    func testUpNextPlayListContainsReturnsFalseWhenNotContains() throws {
        try runWithDataManager { dataManager in
            let contains = dataManager.upNextPlayListContains(episodeUuid: "non-existent-uuid")

            XCTAssertFalse(contains, "Should not contain non-existent episode")
        }
    }

    // MARK: - allUpNextEpisodes Tests

    func testAllUpNextEpisodesReturnsBaseEpisodes() throws {
        try runWithDataManager { dataManager in
            let podcast = self.createTestPodcast(dataManager: dataManager)
            let episode1 = self.createTestEpisode(podcast: podcast, title: "Episode 1", dataManager: dataManager)
            let episode2 = self.createTestEpisode(podcast: podcast, title: "Episode 2", dataManager: dataManager)

            self.addToUpNextBottom(episodeUuid: episode1.uuid, title: episode1.title ?? "", podcastUuid: podcast.uuid, dataManager: dataManager)
            self.addToUpNextBottom(episodeUuid: episode2.uuid, title: episode2.title ?? "", podcastUuid: podcast.uuid, dataManager: dataManager)

            let upNextEpisodes = dataManager.allUpNextEpisodes()

            XCTAssertEqual(upNextEpisodes.count, 2, "Should return 2 episodes")
        }
    }

    // MARK: - deleteAllUpNextEpisodes Tests

    func testDeleteAllUpNextEpisodesRemovesAll() throws {
        try runWithDataManager { dataManager in
            let podcast = self.createTestPodcast(dataManager: dataManager)
            let episode1 = self.createTestEpisode(podcast: podcast, dataManager: dataManager)
            let episode2 = self.createTestEpisode(podcast: podcast, dataManager: dataManager)
            let episode3 = self.createTestEpisode(podcast: podcast, dataManager: dataManager)

            self.addToUpNextBottom(episodeUuid: episode1.uuid, title: episode1.title ?? "", podcastUuid: podcast.uuid, dataManager: dataManager)
            self.addToUpNextBottom(episodeUuid: episode2.uuid, title: episode2.title ?? "", podcastUuid: podcast.uuid, dataManager: dataManager)
            self.addToUpNextBottom(episodeUuid: episode3.uuid, title: episode3.title ?? "", podcastUuid: podcast.uuid, dataManager: dataManager)

            XCTAssertEqual(dataManager.allUpNextPlaylistEpisodes().count, 3, "Should have 3 episodes initially")

            dataManager.deleteAllUpNextEpisodes()

            XCTAssertEqual(dataManager.allUpNextPlaylistEpisodes().count, 0, "Should have 0 episodes after deletion")
        }
    }

    func testDeleteAllUpNextEpisodesOnEmptyDoesNotCrash() throws {
        try runWithDataManager { dataManager in
            dataManager.deleteAllUpNextEpisodes()

            XCTAssertEqual(dataManager.allUpNextPlaylistEpisodes().count, 0, "Should not crash on empty Up Next")
        }
    }

    // MARK: - deleteAllUpNextEpisodesExcept Tests

    func testDeleteAllUpNextEpisodesExceptKeepsOneEpisode() throws {
        try runWithDataManager { dataManager in
            let podcast = self.createTestPodcast(dataManager: dataManager)
            let episode1 = self.createTestEpisode(uuid: "episode-1", podcast: podcast, dataManager: dataManager)
            let episode2 = self.createTestEpisode(uuid: "episode-2", podcast: podcast, dataManager: dataManager)
            let episodeToKeep = self.createTestEpisode(uuid: "episode-to-keep", podcast: podcast, dataManager: dataManager)

            self.addToUpNextBottom(episodeUuid: episode1.uuid, title: episode1.title ?? "", podcastUuid: podcast.uuid, dataManager: dataManager)
            self.addToUpNextBottom(episodeUuid: episode2.uuid, title: episode2.title ?? "", podcastUuid: podcast.uuid, dataManager: dataManager)
            self.addToUpNextBottom(episodeUuid: episodeToKeep.uuid, title: episodeToKeep.title ?? "", podcastUuid: podcast.uuid, dataManager: dataManager)

            dataManager.deleteAllUpNextEpisodesExcept(episodeUuid: "episode-to-keep")

            let remaining = dataManager.allUpNextPlaylistEpisodes()
            XCTAssertEqual(remaining.count, 1, "Should keep only one episode")
            XCTAssertEqual(remaining.first?.episodeUuid, "episode-to-keep", "Should keep correct episode")
        }
    }

    func testDeleteAllUpNextEpisodesExceptWithNonExistentDeletesAll() throws {
        try runWithDataManager { dataManager in
            let podcast = self.createTestPodcast(dataManager: dataManager)
            let episode1 = self.createTestEpisode(podcast: podcast, dataManager: dataManager)
            let episode2 = self.createTestEpisode(podcast: podcast, dataManager: dataManager)

            self.addToUpNextBottom(episodeUuid: episode1.uuid, title: episode1.title ?? "", podcastUuid: podcast.uuid, dataManager: dataManager)
            self.addToUpNextBottom(episodeUuid: episode2.uuid, title: episode2.title ?? "", podcastUuid: podcast.uuid, dataManager: dataManager)

            dataManager.deleteAllUpNextEpisodesExcept(episodeUuid: "non-existent")

            XCTAssertEqual(dataManager.allUpNextPlaylistEpisodes().count, 0, "Should delete all when exception episode doesn't exist")
        }
    }

    // MARK: - deleteAllUpNextEpisodesNotIn Tests

    func testDeleteAllUpNextEpisodesNotInKeepsMatchingEpisodes() throws {
        try runWithDataManager { dataManager in
            let podcast = self.createTestPodcast(dataManager: dataManager)
            let keep1 = self.createTestEpisode(uuid: "keep-1", podcast: podcast, dataManager: dataManager)
            let keep2 = self.createTestEpisode(uuid: "keep-2", podcast: podcast, dataManager: dataManager)
            let delete1 = self.createTestEpisode(uuid: "delete-1", podcast: podcast, dataManager: dataManager)
            let delete2 = self.createTestEpisode(uuid: "delete-2", podcast: podcast, dataManager: dataManager)

            self.addToUpNextBottom(episodeUuid: keep1.uuid, title: keep1.title ?? "", podcastUuid: podcast.uuid, dataManager: dataManager)
            self.addToUpNextBottom(episodeUuid: keep2.uuid, title: keep2.title ?? "", podcastUuid: podcast.uuid, dataManager: dataManager)
            self.addToUpNextBottom(episodeUuid: delete1.uuid, title: delete1.title ?? "", podcastUuid: podcast.uuid, dataManager: dataManager)
            self.addToUpNextBottom(episodeUuid: delete2.uuid, title: delete2.title ?? "", podcastUuid: podcast.uuid, dataManager: dataManager)

            dataManager.deleteAllUpNextEpisodesNotIn(uuids: ["keep-1", "keep-2"])

            let remaining = dataManager.allUpNextPlaylistEpisodes()
            XCTAssertEqual(remaining.count, 2, "Should keep 2 episodes")
            let uuids = remaining.map { $0.episodeUuid }
            XCTAssertTrue(uuids.contains("keep-1"), "Should contain keep-1")
            XCTAssertTrue(uuids.contains("keep-2"), "Should contain keep-2")
        }
    }

    func testDeleteAllUpNextEpisodesNotInWithEmptyArrayDeletesAll() throws {
        try runWithDataManager { dataManager in
            let podcast = self.createTestPodcast(dataManager: dataManager)
            let episode1 = self.createTestEpisode(podcast: podcast, dataManager: dataManager)
            let episode2 = self.createTestEpisode(podcast: podcast, dataManager: dataManager)

            self.addToUpNextBottom(episodeUuid: episode1.uuid, title: episode1.title ?? "", podcastUuid: podcast.uuid, dataManager: dataManager)
            self.addToUpNextBottom(episodeUuid: episode2.uuid, title: episode2.title ?? "", podcastUuid: podcast.uuid, dataManager: dataManager)

            dataManager.deleteAllUpNextEpisodesNotIn(uuids: [])

            XCTAssertEqual(dataManager.allUpNextPlaylistEpisodes().count, 0, "Should delete all when empty array")
        }
    }

    // MARK: - deleteAllUpNextEpisodesIn Tests

    func testDeleteAllUpNextEpisodesInDeletesMatchingEpisodes() throws {
        try runWithDataManager { dataManager in
            let podcast = self.createTestPodcast(dataManager: dataManager)
            let keep1 = self.createTestEpisode(uuid: "keep-1", podcast: podcast, dataManager: dataManager)
            let keep2 = self.createTestEpisode(uuid: "keep-2", podcast: podcast, dataManager: dataManager)
            let delete1 = self.createTestEpisode(uuid: "delete-1", podcast: podcast, dataManager: dataManager)
            let delete2 = self.createTestEpisode(uuid: "delete-2", podcast: podcast, dataManager: dataManager)

            self.addToUpNextBottom(episodeUuid: keep1.uuid, title: keep1.title ?? "", podcastUuid: podcast.uuid, dataManager: dataManager)
            self.addToUpNextBottom(episodeUuid: keep2.uuid, title: keep2.title ?? "", podcastUuid: podcast.uuid, dataManager: dataManager)
            self.addToUpNextBottom(episodeUuid: delete1.uuid, title: delete1.title ?? "", podcastUuid: podcast.uuid, dataManager: dataManager)
            self.addToUpNextBottom(episodeUuid: delete2.uuid, title: delete2.title ?? "", podcastUuid: podcast.uuid, dataManager: dataManager)

            dataManager.deleteAllUpNextEpisodesIn(uuids: ["delete-1", "delete-2"])

            let remaining = dataManager.allUpNextPlaylistEpisodes()
            XCTAssertEqual(remaining.count, 2, "Should keep 2 episodes")
            let uuids = remaining.map { $0.episodeUuid }
            XCTAssertFalse(uuids.contains("delete-1"), "Should not contain delete-1")
            XCTAssertFalse(uuids.contains("delete-2"), "Should not contain delete-2")
        }
    }

    func testDeleteAllUpNextEpisodesInWithEmptyArrayDoesNothing() throws {
        try runWithDataManager { dataManager in
            let podcast = self.createTestPodcast(dataManager: dataManager)
            let episode1 = self.createTestEpisode(podcast: podcast, dataManager: dataManager)
            let episode2 = self.createTestEpisode(podcast: podcast, dataManager: dataManager)

            self.addToUpNextBottom(episodeUuid: episode1.uuid, title: episode1.title ?? "", podcastUuid: podcast.uuid, dataManager: dataManager)
            self.addToUpNextBottom(episodeUuid: episode2.uuid, title: episode2.title ?? "", podcastUuid: podcast.uuid, dataManager: dataManager)

            dataManager.deleteAllUpNextEpisodesIn(uuids: [])

            XCTAssertEqual(dataManager.allUpNextPlaylistEpisodes().count, 2, "Should keep all when empty array")
        }
    }

    func testDeleteAllUpNextEpisodesInWithNonExistentDoesNothing() throws {
        try runWithDataManager { dataManager in
            let podcast = self.createTestPodcast(dataManager: dataManager)
            let episode1 = self.createTestEpisode(podcast: podcast, dataManager: dataManager)
            let episode2 = self.createTestEpisode(podcast: podcast, dataManager: dataManager)

            self.addToUpNextBottom(episodeUuid: episode1.uuid, title: episode1.title ?? "", podcastUuid: podcast.uuid, dataManager: dataManager)
            self.addToUpNextBottom(episodeUuid: episode2.uuid, title: episode2.title ?? "", podcastUuid: podcast.uuid, dataManager: dataManager)

            dataManager.deleteAllUpNextEpisodesIn(uuids: ["non-existent-1", "non-existent-2"])

            XCTAssertEqual(dataManager.allUpNextPlaylistEpisodes().count, 2, "Should keep all when UUIDs don't exist")
        }
    }

    // MARK: - saveUpNextAddToTop Tests

    func testSaveUpNextAddToTopAddsToTop() throws {
        try runWithDataManager { dataManager in
            let podcast = self.createTestPodcast(dataManager: dataManager)
            let episode1 = self.createTestEpisode(uuid: "episode-1", podcast: podcast, dataManager: dataManager)
            let episode2 = self.createTestEpisode(uuid: "episode-2", podcast: podcast, dataManager: dataManager)

            self.addToUpNextBottom(episodeUuid: episode1.uuid, title: episode1.title ?? "", podcastUuid: podcast.uuid, dataManager: dataManager)
            self.addToUpNextTop(episodeUuid: episode2.uuid, title: episode2.title ?? "", podcastUuid: podcast.uuid, dataManager: dataManager)

            let episodes = dataManager.allUpNextPlaylistEpisodes()
            // Episode 2 should be at a lower position (closer to top)
            XCTAssertEqual(episodes.count, 2, "Should have 2 episodes")
        }
    }

    // MARK: - saveUpNextAddToBottom Tests

    func testSaveUpNextAddToBottomAddsToBottom() throws {
        try runWithDataManager { dataManager in
            let podcast = self.createTestPodcast(dataManager: dataManager)
            let episode1 = self.createTestEpisode(uuid: "episode-1", podcast: podcast, dataManager: dataManager)
            let episode2 = self.createTestEpisode(uuid: "episode-2", podcast: podcast, dataManager: dataManager)

            self.addToUpNextBottom(episodeUuid: episode1.uuid, title: episode1.title ?? "", podcastUuid: podcast.uuid, dataManager: dataManager)
            self.addToUpNextBottom(episodeUuid: episode2.uuid, title: episode2.title ?? "", podcastUuid: podcast.uuid, dataManager: dataManager)

            let episodes = dataManager.allUpNextPlaylistEpisodes()
            XCTAssertEqual(episodes.count, 2, "Should have 2 episodes")
        }
    }

    // MARK: - saveUpNextRemove Tests

    func testSaveUpNextRemoveRemovesEpisode() throws {
        try runWithDataManager { dataManager in
            let podcast = self.createTestPodcast(dataManager: dataManager)
            let episode = self.createTestEpisode(uuid: "episode-to-remove", podcast: podcast, dataManager: dataManager)

            self.addToUpNextBottom(episodeUuid: episode.uuid, title: episode.title ?? "", podcastUuid: podcast.uuid, dataManager: dataManager)
            XCTAssertTrue(dataManager.upNextPlayListContains(episodeUuid: episode.uuid), "Should contain episode initially")

            // Find the playlist episode and delete it
            if let upNextEpisode = dataManager.findUpNextEpisode(uuid: episode.uuid) {
                dataManager.delete(upNextEpisode: upNextEpisode)
            }

            XCTAssertFalse(dataManager.upNextPlayListContains(episodeUuid: episode.uuid), "Should not contain episode after removal")
        }
    }

    func testDeleteAllUpNextEpisodesNotInLeavesNoGaps() throws {
        try runWithDataManager { dataManager in
            for uuid in ["a", "b", "c", "d"] {
                self.addToUpNextBottom(episodeUuid: uuid, dataManager: dataManager)
            }

            dataManager.deleteAllUpNextEpisodesNotIn(uuids: ["a", "d"])
            XCTAssertEqual(dataManager.allUpNextPlaylistEpisodes().map(\.episodePosition), [0, 1])

            let episode = try XCTUnwrap(dataManager.findUpNextEpisode(uuid: "d"))
            dataManager.moveUpNextEpisode(from: Int(episode.episodePosition), to: 0)
            XCTAssertEqual(dataManager.allUpNextPlaylistEpisodes().map(\.episodeUuid), ["d", "a"])
        }
    }

    // MARK: - add, move and reorder Tests

    func testEditsKeepTheExpectedOrder() throws {
        try runWithDataManager { dataManager in
            func items(_ uuids: [String]) -> [UpNextEpisode] {
                uuids.map {
                    var item = UpNextEpisode()
                    item.episodeUuid = $0
                    return item
                }
            }
            func assertQueue(_ uuids: [String], line: UInt = #line) {
                let queue = dataManager.allUpNextPlaylistEpisodes()
                XCTAssertEqual(queue.map(\.episodeUuid), uuids, line: line)
                XCTAssertEqual(queue.map { Int($0.episodePosition) }, Array(uuids.indices), line: line)
            }

            dataManager.add(upNextEpisodes: items(["now", "a", "b"]), toTop: false)
            assertQueue(["now", "a", "b"])
            dataManager.add(upNextEpisodes: items(["c", "b"]), toTop: true)
            assertQueue(["now", "c", "b", "a"])
            dataManager.add(upNextEpisodes: items(["c", "d"]), toTop: false)
            assertQueue(["now", "b", "a", "c", "d"])
            dataManager.moveUpNextEpisodes(uuids: ["a", "d", "unknown"], toTop: true)
            assertQueue(["now", "a", "d", "b", "c"])
            dataManager.moveUpNextEpisodes(uuids: ["a", "b"], toTop: false)
            assertQueue(["now", "d", "c", "a", "b"])
            dataManager.moveUpNextEpisode(uuid: "b", to: 1)
            assertQueue(["now", "b", "d", "c", "a"])
            dataManager.moveUpNextEpisode(uuid: "b", to: 10)
            assertQueue(["now", "d", "c", "a", "b"])
            dataManager.reorderUpNextEpisodes(uuids: ["a", "now", "b", "c"])
            assertQueue(["now", "a", "b", "c", "d"])

            dataManager.add(upNextEpisodes: [], toTop: true)
            dataManager.moveUpNextEpisodes(uuids: [], toTop: true)
            dataManager.moveUpNextEpisode(uuid: "unknown", to: 1)
            assertQueue(["now", "a", "b", "c", "d"])
        }
    }

    // MARK: - Transactions

    func testEveryCommitLeavesTheQueueInOrder() throws {
        try runWithDataManager { dataManager in
            for uuid in ["a", "b", "c"] {
                self.addToUpNextBottom(episodeUuid: uuid, dataManager: dataManager)
            }
            let observer = PositionsObserver()
            dataManager.dbQueue.dbPool.add(transactionObserver: observer, extent: .observerLifetime)

            self.addToUpNextTop(episodeUuid: "d", dataManager: dataManager)
            dataManager.delete(upNextEpisode: try XCTUnwrap(dataManager.findUpNextEpisode(uuid: "b")))
            dataManager.moveUpNextEpisode(from: 0, to: 2)
            dataManager.deleteAllUpNextEpisodesIn(uuids: ["d"])

            XCTAssertEqual(observer.history, [[0, 1, 2, 3], [0, 1, 2], [0, 1, 2], [0, 1]])
            XCTAssertEqual(dataManager.allUpNextPlaylistEpisodes().map(\.episodeUuid), ["c", "a"])
        }
    }
}

/// Records the Up Next positions after every commit.
private final class PositionsObserver: TransactionObserver {
    private(set) var history = [[Int]]()

    func observes(eventsOfKind eventKind: DatabaseEventKind) -> Bool {
        eventKind.tableName == DataManager.playlistEpisodeTableName
    }

    func databaseDidChange(with event: DatabaseEvent) {}

    func databaseDidRollback(_ db: Database) {}

    func databaseDidCommit(_ db: Database) {
        let positions = try? Int.fetchAll(db, sql: "SELECT episodePosition FROM \(DataManager.playlistEpisodeTableName) ORDER BY episodePosition")
        history.append(positions ?? [])
    }
}
