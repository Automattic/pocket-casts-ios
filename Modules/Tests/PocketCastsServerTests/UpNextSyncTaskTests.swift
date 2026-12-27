import GRDB
@testable import PocketCastsDataModel
@testable import PocketCastsServer
import PocketCastsUtils
import XCTest

final class UpNextSyncTaskTests: XCTestCase {
    private var dbPool: DatabasePool!
    private var dataManager: DataManager!
    private var podcast: Podcast!
    private var delegate: QueueDelegate!

    override func setUpWithError() throws {
        dbPool = try DatabasePool(path: NSTemporaryDirectory().appending("\(UUID().uuidString).sqlite"))
        dataManager = DataManager(dbQueue: GRDBQueue(dbPool: dbPool))
        delegate = QueueDelegate(dataManager: dataManager)
        ServerConfig.shared.playbackDelegate = delegate
        SyncManager.syncReason = nil
        setEfficientSaves(FeatureFlag.efficientUpNextSaves.default)

        podcast = Podcast()
        podcast.uuid = "podcast"
        podcast.addedDate = Date()
        dataManager.save(podcast: podcast)
    }

    override func tearDown() {
        setEfficientSaves(FeatureFlag.efficientUpNextSaves.default)
        ServerConfig.shared.playbackDelegate = nil
    }

    func testFetchedEpisodeDoesNotJumpToTopOfEmptyQueue() throws {
        for isEnabled in [true, false] {
            setEfficientSaves(isEnabled)
            dataManager.deleteAllUpNextEpisodes()
            let first = saveEpisode("first-\(isEnabled)")
            let missing = "missing-\(isEnabled)"
            let last = saveEpisode("last-\(isEnabled)")

            let observer = observeQueue()
            try process([first, missing, last])

            XCTAssertEqual(queue(), [first, missing, last], "flag \(isEnabled)")
            XCTAssertEqual(Set(observer.history.compactMap(\.first)), [first], "flag \(isEnabled)")
        }
    }

    func testMovesAreSavedBeforeFetchingAMissingEpisode() throws {
        for isEnabled in [true, false] {
            setEfficientSaves(isEnabled)
            dataManager.deleteAllUpNextEpisodes()
            let first = saveEpisode("first-\(isEnabled)")
            let second = saveEpisode("second-\(isEnabled)")
            let missing = "missing-\(isEnabled)"
            saveQueue([first, second])

            let observer = observeQueue()
            try process([second, missing, first])

            XCTAssertEqual(queue(), [second, missing, first], "flag \(isEnabled)")
            XCTAssertEqual(observer.history.first { $0.contains(missing) }, [second, missing, first], "flag \(isEnabled)")
        }
    }

    func testReplaceKeepsFilesThatAreOnlyAvailableOnAnotherDevice() throws {
        let local = saveEpisode("local")
        saveQueue([local])
        let file = PlaylistEpisode()
        file.episodeUuid = "remote-file"
        file.title = "Interview"
        file.podcastUuid = DataConstants.userEpisodeFakePodcastId
        file.episodePosition = 1
        dataManager.save(playlistEpisode: file)

        dataManager.saveReplace(episodeList: [file.episodeUuid, local])

        let task = UpNextSyncTask(dataManager: dataManager, serverPodcastManager: ServerPodcastManager(dataManager: dataManager))
        let body = try XCTUnwrap(task.createUpNextUrlRequest(token: "test")?.urlRequest.httpBody)
        let request = try Api_UpNextSyncRequest(serializedBytes: body)
        let change = try XCTUnwrap(request.upNext.changes.first)
        XCTAssertEqual(change.episodes.map(\.uuid), [file.episodeUuid, local])
        XCTAssertEqual(change.episodes.first?.title, file.title)
        XCTAssertEqual(change.episodes.first?.podcast, file.podcastUuid)
    }

    private func setEfficientSaves(_ value: Bool) {
        try? FeatureFlagOverrideStore().override(FeatureFlag.efficientUpNextSaves, withValue: value)
    }

    private func saveEpisode(_ uuid: String) -> String {
        let episode = Episode()
        episode.uuid = uuid
        episode.podcastUuid = podcast.uuid
        episode.podcast_id = podcast.id
        episode.addedDate = Date()
        dataManager.save(episode: episode)
        return uuid
    }

    private func saveQueue(_ uuids: [String]) {
        dataManager.save(playlistEpisodes: uuids.enumerated().map { index, uuid in
            let item = PlaylistEpisode()
            item.episodeUuid = uuid
            item.podcastUuid = podcast.uuid
            item.episodePosition = Int32(index)
            return item
        })
    }

    private func observeQueue() -> QueueObserver {
        let observer = QueueObserver()
        dbPool.add(transactionObserver: observer, extent: .observerLifetime)
        return observer
    }

    private func process(_ uuids: [String]) throws {
        var response = Api_UpNextResponse()
        response.episodes = uuids.map { uuid in
            var episode = Api_UpNextResponse.EpisodeResponse()
            episode.uuid = uuid
            episode.podcast = podcast.uuid
            return episode
        }
        try UpNextSyncTask(dataManager: dataManager, serverPodcastManager: ServerPodcastManager(dataManager: dataManager)).process(serverData: response.serializedData(), latestActionTime: 0)
    }

    private func queue() -> [String] {
        dataManager.allUpNextPlaylistEpisodes().map(\.episodeUuid)
    }
}

/// Records the queue after every committed write.
private final class QueueObserver: TransactionObserver {
    private(set) var history = [[String]]()

    func observes(eventsOfKind eventKind: DatabaseEventKind) -> Bool {
        eventKind.tableName == DataManager.playlistEpisodeTableName
    }

    func databaseDidChange(with event: DatabaseEvent) {}
    func databaseDidRollback(_ db: Database) {}

    func databaseDidCommit(_ db: Database) {
        let queue = try? String.fetchAll(db, sql: "SELECT episodeUuid FROM \(DataManager.playlistEpisodeTableName) ORDER BY episodePosition")
        history.append(queue ?? [])
    }
}

private final class QueueDelegate: ServerPlaybackDelegate {
    private let dataManager: DataManager

    init(dataManager: DataManager) {
        self.dataManager = dataManager
    }

    var isPlaying: Bool { false }
    var currentEpisode: BaseEpisode? { dataManager.episodeInUpNextAt(index: 0) }
    var upNextQueueCount: Int { dataManager.playlistEpisodeCount() }

    func allEpisodesInQueue(includeNowPlaying: Bool) -> [BaseEpisode] { dataManager.allUpNextEpisodes() }
    func isCurrentEpisode(uuid: String) -> Bool { currentEpisode?.uuid == uuid }
    func isActivelyPlaying(episodeUuid: String) -> Bool { false }
    func inUpNext(episode: BaseEpisode?) -> Bool { false }
    func addToUpNext(episode: BaseEpisode, ignoringQueueLimit: Bool, toTop: Bool) {}
    func removeLastEpisodeFromUpNext() {}
    func queuePersistLocalCopyAsReplace() {}
    func queueRefreshList(checkForAutoDownload: Bool) {}
    func playingEpisodeChangedExternally() {}
    func upNextQueueChanged() {}
    func seekToFromSync(time: TimeInterval, syncChanges: Bool, startPlaybackAfterSeek: Bool) {}
}
