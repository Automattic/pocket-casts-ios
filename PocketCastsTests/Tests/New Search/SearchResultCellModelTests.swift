import Combine
import XCTest
import PocketCastsDataModel
import PocketCastsServer

@testable import podcasts

@MainActor
final class SearchResultCellModelTests: DBTestCase {
    private var cancellables = Set<AnyCancellable>()

    private func makeModel() -> SearchResultCellModel {
        let result = EpisodeSearchResult(uuid: episode.uuid, title: "Title", publishedDate: Date(), podcastUuid: podcast.uuid, podcastTitle: "Podcast")
        return SearchResultCellModel(episode: result, podcastFolder: nil)
    }

    func testNewEpisodeIsNotPlayedOrArchived() {
        let model = makeModel()

        XCTAssertFalse(model.isPlayed)
        XCTAssertFalse(model.isArchived)
    }

    func testPlayedAndArchivedEpisodeReportsBoth() {
        episode.playingStatus = PlayingStatus.completed.rawValue
        episode.archived = true
        dataManager.save(episode: episode)

        let model = makeModel()

        XCTAssertTrue(model.isPlayed)
        XCTAssertTrue(model.isArchived)
    }

    func testEpisodeNotInDatabaseIsNotPlayedOrArchived() {
        let result = EpisodeSearchResult(uuid: UUID().uuidString, title: "Title", publishedDate: Date(), podcastUuid: podcast.uuid, podcastTitle: "Podcast")

        let model = SearchResultCellModel(episode: result, podcastFolder: nil)

        XCTAssertFalse(model.isPlayed)
        XCTAssertFalse(model.isArchived)
    }

    func testUpdatesWhenPlayStatusChanges() {
        let model = makeModel()
        let refreshed = expectation(description: "refresh")
        model.$refreshTrigger.dropFirst().sink { _ in refreshed.fulfill() }.store(in: &cancellables)

        episode.playingStatus = PlayingStatus.completed.rawValue
        dataManager.save(episode: episode)
        NotificationCenter.default.post(name: Constants.Notifications.episodePlayStatusChanged, object: episode.uuid)

        wait(for: [refreshed], timeout: 2)
        XCTAssertTrue(model.isPlayed)
    }

    func testUpdatesWhenArchiveStatusChanges() {
        let model = makeModel()
        let refreshed = expectation(description: "refresh")
        model.$refreshTrigger.dropFirst().sink { _ in refreshed.fulfill() }.store(in: &cancellables)

        episode.archived = true
        dataManager.save(episode: episode)
        NotificationCenter.default.post(name: Constants.Notifications.episodeArchiveStatusChanged, object: episode.uuid)

        wait(for: [refreshed], timeout: 2)
        XCTAssertTrue(model.isArchived)
    }

    func testIgnoresStatusChangeForAnotherEpisode() {
        let model = makeModel()
        let refreshed = expectation(description: "no refresh")
        refreshed.isInverted = true
        model.$refreshTrigger.dropFirst().sink { _ in refreshed.fulfill() }.store(in: &cancellables)

        NotificationCenter.default.post(name: Constants.Notifications.episodePlayStatusChanged, object: UUID().uuidString)

        wait(for: [refreshed], timeout: 0.5)
    }

    func testUpdatesWhenManyEpisodesChange() {
        let model = makeModel()
        let refreshed = expectation(description: "refresh")
        model.$refreshTrigger.dropFirst().sink { _ in refreshed.fulfill() }.store(in: &cancellables)

        episode.playingStatus = PlayingStatus.completed.rawValue
        dataManager.save(episode: episode)
        NotificationCenter.default.post(name: Constants.Notifications.manyEpisodesChanged, object: nil)

        wait(for: [refreshed], timeout: 2)
        XCTAssertTrue(model.isPlayed)
    }
}
