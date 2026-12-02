@testable import PocketCastsDataModel
@testable import PocketCastsServer
import GRDB
import XCTest

final class UpNextSyncTaskPlayingEpisodeTests: XCTestCase {
    private let modifiedKey = ServerConstants.UserDefaults.upNextServerLastModified

    private var originalDataManager: DataManager!
    private var originalPlaybackDelegate: ServerPlaybackDelegate?
    private var originalSyncReason: SyncManager.SyncingReason?
    private var originalServerModified: String?
    private var playback: PlaybackDelegateStub!

    override func setUpWithError() throws {
        try super.setUpWithError()

        originalDataManager = DataManager.shared
        let dbPath = NSTemporaryDirectory().appending("\(UUID().uuidString).sqlite")
        DataManager.shared = DataManager(dbQueue: GRDBQueue(dbPool: try DatabasePool(path: dbPath)))

        originalPlaybackDelegate = ServerConfig.shared.playbackDelegate
        playback = PlaybackDelegateStub()
        ServerConfig.shared.playbackDelegate = playback

        originalSyncReason = SyncManager.syncReason
        SyncManager.syncReason = nil

        originalServerModified = UserDefaults.standard.string(forKey: modifiedKey)
        UserDefaults.standard.set("100", forKey: modifiedKey)
    }

    override func tearDownWithError() throws {
        UserDefaults.standard.set(originalServerModified, forKey: modifiedKey)
        SyncManager.syncReason = originalSyncReason
        ServerConfig.shared.playbackDelegate = originalPlaybackDelegate
        DataManager.shared = originalDataManager
        playback = nil
        originalDataManager = nil

        try super.tearDownWithError()
    }

    func testServerQueueIsAppliedAfterThePlayingEpisodeWasKeptOnTop() throws {
        addToUpNext(["finished-elsewhere", "next"])
        playback.isPlaying = true

        try sync(serverQueue: ["next"], serverModified: 200)

        XCTAssertEqual(upNextUuids(), ["finished-elsewhere", "next"])
        XCTAssertEqual(UserDefaults.standard.string(forKey: modifiedKey), "100")

        playback.isPlaying = false

        try sync(serverQueue: ["next"], serverModified: 300)

        XCTAssertEqual(upNextUuids(), ["next"])
        XCTAssertEqual(UserDefaults.standard.string(forKey: modifiedKey), "300")
    }

    func testServerModifiedIsNotSavedWhileThePlayingEpisodeStaysAheadOfTheServerQueue() throws {
        addToUpNext(["playing", "first"])
        playback.isPlaying = true

        try sync(serverQueue: ["first", "playing"], serverModified: 200)
        try sync(serverQueue: ["first", "playing", "second"], serverModified: 300)

        XCTAssertEqual(upNextUuids(), ["playing", "first", "second"])
        XCTAssertEqual(UserDefaults.standard.string(forKey: modifiedKey), "100")
    }

    func testServerModifiedIsSavedWhenThePlayingEpisodeIsOnTopOfTheServerQueue() throws {
        addToUpNext(["playing"])
        playback.isPlaying = true

        try sync(serverQueue: ["playing", "added"], serverModified: 200)

        XCTAssertEqual(upNextUuids(), ["playing", "added"])
        XCTAssertEqual(UserDefaults.standard.string(forKey: modifiedKey), "200")
    }

    func testServerModifiedIsSavedWhenSigningInWhilePlaying() throws {
        addToUpNext(["local"])
        playback.isPlaying = true
        SyncManager.syncReason = .login

        try sync(serverQueue: ["remote"], serverModified: 200)

        XCTAssertEqual(upNextUuids(), ["local", "remote"])
        XCTAssertEqual(UserDefaults.standard.string(forKey: modifiedKey), "200")
    }

    private func sync(serverQueue: [String], serverModified: Int64) throws {
        serverQueue.forEach(addEpisode)

        var response = Api_UpNextResponse()
        response.serverModified = serverModified
        response.episodes = serverQueue.map { uuid in
            var episode = Api_UpNextResponse.EpisodeResponse()
            episode.uuid = uuid
            return episode
        }

        UpNextSyncTask().process(serverData: try response.serializedData(), latestActionTime: 0)
    }

    private func addEpisode(_ uuid: String) {
        guard DataManager.shared.findEpisode(uuid: uuid) == nil else { return }

        let episode = Episode()
        episode.uuid = uuid
        episode.podcastUuid = "podcast"
        episode.podcast_id = 0
        episode.addedDate = Date()
        episode.playingStatus = PlayingStatus.notPlayed.rawValue
        episode.episodeStatus = DownloadStatus.notDownloaded.rawValue
        DataManager.shared.save(episode: episode)
    }

    private func addToUpNext(_ uuids: [String]) {
        for (index, uuid) in uuids.enumerated() {
            addEpisode(uuid)

            let playlistEpisode = PlaylistEpisode()
            playlistEpisode.episodeUuid = uuid
            playlistEpisode.episodePosition = Int32(index)
            playlistEpisode.podcastUuid = "podcast"
            DataManager.shared.save(playlistEpisode: playlistEpisode)
        }
    }

    private func upNextUuids() -> [String] {
        DataManager.shared.allUpNextEpisodes().map(\.uuid)
    }
}

private final class PlaybackDelegateStub: ServerPlaybackDelegate {
    var isPlaying = false

    var currentEpisode: BaseEpisode? { DataManager.shared.allUpNextEpisodes().first }
    var upNextQueueCount: Int { max(0, DataManager.shared.allUpNextEpisodes().count - 1) }

    func isCurrentEpisode(uuid: String) -> Bool { currentEpisode?.uuid == uuid }
    func isActivelyPlaying(episodeUuid: String) -> Bool { isPlaying && isCurrentEpisode(uuid: episodeUuid) }
    func allEpisodesInQueue(includeNowPlaying: Bool) -> [BaseEpisode] { DataManager.shared.allUpNextEpisodes() }
    func inUpNext(episode: BaseEpisode?) -> Bool { false }
    func addToUpNext(episode: BaseEpisode, ignoringQueueLimit: Bool, toTop: Bool) {}
    func removeLastEpisodeFromUpNext() {}
    func queuePersistLocalCopyAsReplace() {}
    func queueRefreshList(checkForAutoDownload: Bool) {}
    func playingEpisodeChangedExternally() {}
    func upNextQueueChanged() {}
    func seekToFromSync(time: TimeInterval, syncChanges: Bool, startPlaybackAfterSeek: Bool) {}
}
