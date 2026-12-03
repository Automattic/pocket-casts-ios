import XCTest
@testable import PocketCastsDataModel
@testable import PocketCastsServer
@testable import podcasts

/// When the server says the episode loaded in the player was archived or played on another device, and nothing is
/// queued behind it, playback ends and Up Next is emptied on this device. That must not be sent as a replace with an
/// empty list: the replace would also delete the episodes other devices have queued since this device last synced.
final class EndPlaybackFromSyncTests: DBTestCase {
    private var previousEmail: String?

    override func setUp() async throws {
        try await super.setUp()

        // Up Next changes are only recorded for a signed-in user
        previousEmail = ServerSettings.syncingEmail()
        ServerSettings.setSyncingEmail(email: "test@test.com")

        // No list to autoplay from, so removing the current episode ends playback
        AutoplayHelper.shared.playedFrom(playlist: nil)

        clearUpNext()

        // The episode is loaded in the player with nothing queued behind it
        let playlistEpisode = PlaylistEpisode()
        playlistEpisode.episodeUuid = episode.uuid
        playlistEpisode.episodePosition = 0
        playlistEpisode.title = episode.displayableTitle()
        playlistEpisode.podcastUuid = episode.podcastUuid
        dataManager.save(playlistEpisode: playlistEpisode)
        PlaybackManager.shared.queue.loadPersistedQueue()
    }

    override func tearDown() async throws {
        clearUpNext()
        PlaybackManager.shared.queue.loadPersistedQueue()
        ServerSettings.setSyncingEmail(email: previousEmail)

        try await super.tearDown()
    }

    func testArchiveFromSyncRemovesTheEpisodeInsteadOfReplacingUpNext() throws {
        XCTAssertTrue(PlaybackManager.shared.isCurrentEpisode(uuid: episode.uuid))

        EpisodeManager.archiveEpisodeExternal(episode)

        XCTAssertNil(PlaybackManager.shared.currentEpisode)
        XCTAssertEqual(dataManager.playlistEpisodeCount(), 0)
        XCTAssertNil(dataManager.findReplaceAction(), "A change from the server must not replace Up Next on the server")
        try assertOnlyChangeIsRemoveOfEpisode()
    }

    func testMarkAsPlayedFromSyncRemovesTheEpisodeInsteadOfReplacingUpNext() throws {
        XCTAssertTrue(PlaybackManager.shared.isCurrentEpisode(uuid: episode.uuid))

        EpisodeManager.markEpisodeAsPlayedExternal(episode)

        XCTAssertNil(PlaybackManager.shared.currentEpisode)
        XCTAssertEqual(dataManager.playlistEpisodeCount(), 0)
        XCTAssertNil(dataManager.findReplaceAction(), "A change from the server must not replace Up Next on the server")
        try assertOnlyChangeIsRemoveOfEpisode()
    }

    func testEndingPlaybackOnThisDeviceStillReplacesUpNext() throws {
        XCTAssertTrue(PlaybackManager.shared.isCurrentEpisode(uuid: episode.uuid))

        PlaybackManager.shared.endPlayback()

        XCTAssertNil(PlaybackManager.shared.currentEpisode)
        XCTAssertEqual(dataManager.playlistEpisodeCount(), 0)
        let replace = try XCTUnwrap(dataManager.findReplaceAction())
        XCTAssertEqual(replace.uuids, "")
        XCTAssertTrue(dataManager.findUpdateActions().isEmpty)
    }

    private func assertOnlyChangeIsRemoveOfEpisode(file: StaticString = #filePath, line: UInt = #line) throws {
        let changes = dataManager.findUpdateActions()
        XCTAssertEqual(changes.count, 1, file: file, line: line)
        let change = try XCTUnwrap(changes.first, file: file, line: line)
        XCTAssertEqual(change.type, UpNextChanges.Actions.remove.rawValue, file: file, line: line)
        XCTAssertEqual(change.uuid, episode.uuid, file: file, line: line)
    }

    private func clearUpNext() {
        dataManager.deleteAllUpNextEpisodes()
        dataManager.deleteChangesOlderThan(utcTime: Int64.max)
    }
}
