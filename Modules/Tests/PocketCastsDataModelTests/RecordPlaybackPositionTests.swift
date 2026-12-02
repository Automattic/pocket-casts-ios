import XCTest
@testable import PocketCastsDataModel

final class RecordPlaybackPositionTests: DataManagerTestCase {

    func testRecordingTheStoredPositionIsNotALocalChange() throws {
        try runWithDataManager { dataManager in
            let podcast = self.createTestPodcast(dataManager: dataManager)
            let episode = self.createTestEpisode(podcast: podcast, playedUpTo: 56.929977324263035, dataManager: dataManager)

            dataManager.recordPlaybackPosition(56.929977324263035, episode: episode, updateSyncFlag: true)

            XCTAssertEqual(dataManager.findEpisode(uuid: episode.uuid)?.playedUpToModified, 0)
        }
    }

    func testRecordingWithinTheSyncedSecondIsNotALocalChange() throws {
        try runWithDataManager { dataManager in
            let podcast = self.createTestPodcast(dataManager: dataManager)
            let episode = self.createTestEpisode(podcast: podcast, playedUpTo: 72, dataManager: dataManager)

            dataManager.recordPlaybackPosition(72.4, episode: episode, updateSyncFlag: true)

            let saved = dataManager.findEpisode(uuid: episode.uuid)
            XCTAssertEqual(saved?.playedUpTo, 72.4)
            XCTAssertEqual(saved?.playedUpToModified, 0)
        }
    }

    func testRecordingTheStoredPositionKeepsAPendingChange() throws {
        try runWithDataManager { dataManager in
            let podcast = self.createTestPodcast(dataManager: dataManager)
            let episode = self.createTestEpisode(podcast: podcast, dataManager: dataManager)
            dataManager.saveEpisode(playedUpTo: 120, episode: episode, updateSyncFlag: true)
            let pausedAt = episode.playedUpToModified

            Thread.sleep(forTimeInterval: 0.01)
            dataManager.recordPlaybackPosition(120, episode: episode, updateSyncFlag: true)

            XCTAssertEqual(dataManager.findEpisode(uuid: episode.uuid)?.playedUpToModified, pausedAt)
        }
    }

    func testRecordingANewPositionIsALocalChange() throws {
        try runWithDataManager { dataManager in
            let podcast = self.createTestPodcast(dataManager: dataManager)
            let episode = self.createTestEpisode(podcast: podcast, playedUpTo: 72, dataManager: dataManager)
            episode.playedUpTo = 120.4

            dataManager.recordPlaybackPosition(120.4, episode: episode, updateSyncFlag: true)

            let saved = dataManager.findEpisode(uuid: episode.uuid)
            XCTAssertEqual(saved?.playedUpTo, 120.4)
            XCTAssertGreaterThan(saved?.playedUpToModified ?? 0, 0)
        }
    }

    func testRecordingAUserEpisodePosition() throws {
        try runWithDataManager { dataManager in
            let episode = self.createTestUserEpisode(dataManager: dataManager)

            dataManager.recordPlaybackPosition(0.5, episode: episode, updateSyncFlag: true)
            XCTAssertEqual(dataManager.findUserEpisode(uuid: episode.uuid)?.playedUpToModified, 0)

            dataManager.recordPlaybackPosition(30, episode: episode, updateSyncFlag: true)
            XCTAssertGreaterThan(dataManager.findUserEpisode(uuid: episode.uuid)?.playedUpToModified ?? 0, 0)
        }
    }
}
