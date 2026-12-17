import XCTest
@testable import PocketCastsDataModel

final class PlaylistSearchQueryTests: DataManagerTestCase {
    func testSearchMatchesEpisodeAndPodcastTitlesWithBothSortStrategies() throws {
        try runWithDataManager { dataManager in
            let techPodcast = self.createTestPodcast(title: "Daily Tech", dataManager: dataManager)
            let cookingPodcast = self.createTestPodcast(title: "Cooking", dataManager: dataManager)
            let now = Date()
            self.createTestEpisode(uuid: "tech-new", podcast: techPodcast, title: "Alpha", publishedDate: now, playingStatus: PlayingStatus.notPlayed.rawValue, dataManager: dataManager)
            self.createTestEpisode(uuid: "cooking-tech", podcast: cookingPodcast, title: "Kitchen tech", publishedDate: now.addingTimeInterval(-60), playingStatus: PlayingStatus.notPlayed.rawValue, dataManager: dataManager)
            self.createTestEpisode(uuid: "tech-old", podcast: techPodcast, title: "Beta", publishedDate: now.addingTimeInterval(-120), playingStatus: PlayingStatus.notPlayed.rawValue, dataManager: dataManager)
            self.createTestEpisode(uuid: "cooking-other", podcast: cookingPodcast, title: "Bread", publishedDate: now, playingStatus: PlayingStatus.notPlayed.rawValue, dataManager: dataManager)

            for usesDateIndexForSorting in [true, false] {
                let query = PlaylistQueryBuilder.query(
                    clause: .episode,
                    for: EpisodeFilter.makeDefault(),
                    searchTerm: "tech",
                    limit: 10,
                    shouldShowArchived: true,
                    usesDateIndexForSorting: usesDateIndexForSorting,
                    dataManager: dataManager
                )
                let episodes = dataManager.findPlaylistEpisodesWhere(query: query, arguments: nil)

                XCTAssertEqual(episodes.map(\.uuid), ["tech-new", "cooking-tech", "tech-old"], "usesDateIndexForSorting: \(usesDateIndexForSorting)")
            }
        }
    }

    func testInterruptedSearchReturnsNilAndLeavesTheDatabaseUsable() throws {
        try runWithDataManager { dataManager in
            let podcast = self.createTestPodcast(title: "Podcast", dataManager: dataManager)
            let now = Date()
            let episodes = (0..<500).map { index in
                let episode = Episode()
                episode.uuid = UUID().uuidString
                episode.podcastUuid = podcast.uuid
                episode.podcast_id = podcast.id
                episode.title = "Episode \(index)"
                episode.addedDate = now
                episode.publishedDate = now.addingTimeInterval(-Double(index))
                episode.playingStatus = PlayingStatus.notPlayed.rawValue
                return episode
            }
            dataManager.bulkSave(episodes: episodes)
            let query = PlaylistQueryBuilder.query(
                clause: .episode,
                for: EpisodeFilter.makeDefault(),
                searchTerm: "zzqx",
                shouldShowArchived: true,
                dataManager: dataManager
            )

            XCTAssertNil(dataManager.findPlaylistEpisodesWhere(query: query, arguments: nil, interruptingWhen: { true }))
            XCTAssertEqual(dataManager.findPlaylistEpisodesWhere(query: query, arguments: nil, interruptingWhen: { false })?.count, 0)
            XCTAssertEqual(dataManager.findPlaylistEpisodesWhere(query: query.replacingOccurrences(of: "ZZQX", with: "EPISODE"), arguments: nil).count, 500)
        }
    }
}
