import GRDB
import XCTest
@testable import PocketCastsDataModel
@testable import PocketCastsUtils

final class FindPlaylistEpisodesTests: DataManagerTestCase {
    func testTrunkQueryWalksThePublishedDateIndex() throws {
        try runWithDataManager { dataManager in
            let playlist = makeLibrary(dataManager: dataManager, unarchived: 15, sort: .oldestToNewest)
            let query = PlaylistQueryBuilder.query(clause: .episode, for: playlist, limit: 10)

            let plan = try dataManager.dbQueue.dbPool.read { db in
                try Row.fetchAll(db, sql: "EXPLAIN QUERY PLAN \(query)").map { $0["detail"] as String }
            }

            XCTAssertTrue(plan.contains { $0.hasPrefix("SCAN episode USING INDEX episode_pub_date") }, "\(plan)")
        }
    }

    func testMatchesAtTheEndOfTheIndexWhenSortingOldestFirst() throws {
        try runWithDataManager { dataManager in
            let playlist = makeLibrary(dataManager: dataManager, unarchived: 15, sort: .oldestToNewest)

            assertSameEpisodes(dataManager: dataManager, playlist: playlist, limit: 10, expectedCount: 10)
        }
    }

    func testMatchesAtTheStartOfTheIndexWhenSortingNewestFirst() throws {
        try runWithDataManager { dataManager in
            let playlist = makeLibrary(dataManager: dataManager, unarchived: 15, sort: .newestToOldest)

            assertSameEpisodes(dataManager: dataManager, playlist: playlist, limit: 10, expectedCount: 10)
        }
    }

    func testFewerMatchesThanTheLimit() throws {
        try runWithDataManager { dataManager in
            let playlist = makeLibrary(dataManager: dataManager, unarchived: 4, sort: .newestToOldest)

            assertSameEpisodes(dataManager: dataManager, playlist: playlist, limit: 10, expectedCount: 4)
        }
    }

    func testEpisodesWithoutAReleaseDateComeFirstWhenSortingOldestFirst() throws {
        try runWithDataManager { dataManager in
            let playlist = makeLibrary(dataManager: dataManager, unarchived: 40, sort: .oldestToNewest)
            let podcast = createTestPodcast(dataManager: dataManager)
            let undated = createTestEpisode(podcast: podcast, publishedDate: nil, playingStatus: PlayingStatus.notPlayed.rawValue, dataManager: dataManager)

            let episodes = assertSameEpisodes(dataManager: dataManager, playlist: playlist, limit: 10, expectedCount: 10)

            XCTAssertEqual(episodes.first?.uuid, undated.uuid)
        }
    }

    func testNoLimit() throws {
        try runWithDataManager { dataManager in
            let playlist = makeLibrary(dataManager: dataManager, unarchived: 15, sort: .oldestToNewest)

            assertSameEpisodes(dataManager: dataManager, playlist: playlist, limit: 0, expectedCount: 15)
        }
    }

    func testFirstDistinctEpisodes() throws {
        try runWithDataManager { dataManager in
            let playlist = makeLibrary(dataManager: dataManager, unarchived: 15, sort: .oldestToNewest, podcasts: 4)

            assertSameEpisodes(dataManager: dataManager, playlist: playlist, clause: .firstDistinctEpisodes, limit: 2, expectedCount: 2)
        }
    }

    func testRunsSQLitesPlanWhenTheFlagIsOff() throws {
        try FeatureFlagOverrideStore().override(FeatureFlag.boundedPlaylistDateWalk, withValue: false)
        defer { FeatureFlagOverrideStore().resetOverrides() }

        try runWithDataManager { dataManager in
            let playlist = makeLibrary(dataManager: dataManager, unarchived: 15, sort: .oldestToNewest)
            var dateOrders: [PlaylistQueryBuilder.DateOrder] = []
            let episodes = dataManager.findPlaylistEpisodes(limit: 10, boundedRows: 1) { dateOrder in
                dateOrders.append(dateOrder)
                return PlaylistQueryBuilder.query(clause: .episode, for: playlist, limit: 10, dateOrder: dateOrder)
            }

            let expected = dataManager.findPlaylistEpisodesWhere(query: PlaylistQueryBuilder.query(clause: .episode, for: playlist, limit: 10), arguments: nil)
            XCTAssertEqual(dateOrders, [.automatic])
            XCTAssertEqual(episodes.map(\.uuid), expected.map(\.uuid))
        }
    }

    // MARK: - Helpers

    /// Saves 40 unplayed episodes released a day apart, archiving all but the newest `unarchived`, and returns a smart
    /// playlist of unplayed episodes.
    private func makeLibrary(dataManager: DataManager, unarchived: Int, sort: PlaylistSort, podcasts: Int = 1) -> EpisodeFilter {
        let podcasts = (0..<podcasts).map { _ in createTestPodcast(dataManager: dataManager) }
        let start = Date(timeIntervalSince1970: 1_700_000_000)
        let count = 40
        for index in 0..<count {
            createTestEpisode(
                podcast: podcasts[index % podcasts.count],
                publishedDate: start.addingTimeInterval(Double(index) * 86_400),
                playingStatus: PlayingStatus.notPlayed.rawValue,
                archived: index < count - unarchived,
                dataManager: dataManager
            )
        }

        let playlist = createTestPlaylist(dataManager: dataManager)
        playlist.filterUnplayed = true
        playlist.filterPartiallyPlayed = false
        playlist.filterFinished = false
        playlist.filterAllPodcasts = true
        playlist.filterDownloaded = true
        playlist.filterNotDownloaded = true
        playlist.sortType = sort.rawValue
        dataManager.save(playlist: playlist)
        return playlist
    }

    @discardableResult
    private func assertSameEpisodes(
        dataManager: DataManager,
        playlist: EpisodeFilter,
        clause: PlaylistQueryBuilder.SelectClause = .episode,
        limit: Int,
        expectedCount: Int,
        file: StaticString = #filePath,
        line: UInt = #line
    ) -> [Episode] {
        func query(_ dateOrder: PlaylistQueryBuilder.DateOrder) -> String {
            PlaylistQueryBuilder.query(clause: clause, for: playlist, limit: limit, dateOrder: dateOrder)
        }
        let expected = dataManager.findPlaylistEpisodesWhere(query: query(.automatic), arguments: nil).map(\.uuid)
        XCTAssertEqual(expected.count, expectedCount, file: file, line: line)

        var episodes: [Episode] = []
        for boundedRows in [1, 3, 10, 35, 100] {
            episodes = dataManager.findPlaylistEpisodes(limit: limit, boundedRows: boundedRows, query: query)
            XCTAssertEqual(episodes.map(\.uuid), expected, "boundedRows: \(boundedRows)", file: file, line: line)
        }
        return episodes
    }
}
