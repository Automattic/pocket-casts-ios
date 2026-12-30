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
    private var savedServerModified: String?

    override func setUpWithError() throws {
        dbPool = try DatabasePool(path: NSTemporaryDirectory().appending("\(UUID().uuidString).sqlite"))
        dataManager = DataManager(dbQueue: GRDBQueue(dbPool: dbPool))
        delegate = QueueDelegate(dataManager: dataManager)
        ServerConfig.shared.playbackDelegate = delegate
        SyncManager.syncReason = nil
        savedServerModified = serverModified
        serverModified = "1"
        setEfficientSaves(FeatureFlag.efficientUpNextSaves.default)

        podcast = Podcast()
        podcast.uuid = "podcast"
        podcast.addedDate = Date()
        dataManager.save(podcast: podcast)
    }

    override func tearDown() {
        setEfficientSaves(FeatureFlag.efficientUpNextSaves.default)
        ServerConfig.shared.playbackDelegate = nil
        UserDefaults.standard.set(savedServerModified, forKey: ServerConstants.UserDefaults.upNextServerLastModified)
        SyncManager.syncReason = nil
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

    func testServerCopyIsIgnoredWhenTheQueueChangedDuringTheSync() throws {
        for isEnabled in [true, false] {
            setEfficientSaves(isEnabled)
            serverModified = "1"
            dataManager.deleteAllUpNextEpisodes()
            saveQueue(["a", "b", "c"].map(saveEpisode))
            dataManager.saveUpNextAddToTop(episodeUuid: "b")
            let latestActionTime = try XCTUnwrap(dataManager.findUpdateActions().first?.utcTime)
            Thread.sleep(forTimeInterval: 0.01)
            saveQueue(["c", "a", "b"])
            dataManager.saveUpNextAddToTop(episodeUuid: "c")

            try process(["b", "a"], latestActionTime: latestActionTime)

            XCTAssertEqual(queue(), ["c", "a", "b"], "flag \(isEnabled)")
            XCTAssertEqual(serverModified, "1", "flag \(isEnabled)")
            XCTAssertEqual(dataManager.findUpdateActions().map(\.uuid), ["c"], "flag \(isEnabled)")

            let nextActionTime = try XCTUnwrap(dataManager.findUpdateActions().first?.utcTime)
            try process(["c", "b", "a"], latestActionTime: nextActionTime)

            XCTAssertEqual(queue(), ["c", "b", "a"], "flag \(isEnabled)")
            XCTAssertEqual(serverModified, "2", "flag \(isEnabled)")
            XCTAssertTrue(dataManager.findUpdateActions().isEmpty, "flag \(isEnabled)")
        }
    }

    func testChangeMadeWhileTheServerCopyIsAppliedIsKept() throws {
        for isEnabled in [true, false] {
            setEfficientSaves(isEnabled)
            serverModified = "1"
            dataManager.deleteAllUpNextEpisodes()
            dataManager.deleteChangesOlderThan(utcTime: .max)
            let uuids = ["a", "b", "c"].map { saveEpisode("\($0)-\(isEnabled)") }
            let edited = [uuids[2], uuids[0], uuids[1]]
            saveQueue(uuids)

            // The delegate is asked for the current episode after the first check for local changes
            delegate.onNextCurrentEpisode = { [self] in
                saveQueue(edited)
                dataManager.saveReplace(episodeList: edited)
            }
            try process([uuids[1], uuids[0]])

            XCTAssertNil(delegate.onNextCurrentEpisode, "flag \(isEnabled)")
            XCTAssertEqual(queue(), edited, "flag \(isEnabled)")
            XCTAssertEqual(serverModified, "1", "flag \(isEnabled)")
            XCTAssertNotNil(dataManager.findReplaceAction(), "flag \(isEnabled)")
        }
    }

    func testFirstSyncAppliesTheServerCopyDespiteLocalChanges() throws {
        for reason in [SyncManager.SyncingReason.login, nil] {
            serverModified = reason == nil ? nil : "1"
            SyncManager.syncReason = reason
            dataManager.deleteAllUpNextEpisodes()
            saveQueue(["a", "b"].map(saveEpisode))
            dataManager.saveReplace(episodeList: ["a", "b"])

            try process(["b", "a"])

            XCTAssertEqual(queue(), ["b", "a"])
            XCTAssertEqual(serverModified, "2")
        }
    }

    private var serverModified: String? {
        get { UserDefaults.standard.string(forKey: ServerConstants.UserDefaults.upNextServerLastModified) }
        set { UserDefaults.standard.set(newValue, forKey: ServerConstants.UserDefaults.upNextServerLastModified) }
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
        let queued = Dictionary(uniqueKeysWithValues: dataManager.allUpNextPlaylistEpisodes().map { ($0.episodeUuid, $0) })
        dataManager.save(upNextEpisodes: uuids.enumerated().map { index, uuid in
            var item = queued[uuid] ?? UpNextEpisode()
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

    private func process(_ uuids: [String], latestActionTime: Int64 = 0) throws {
        var response = Api_UpNextResponse()
        response.serverModified = 2
        response.episodes = uuids.map { uuid in
            var episode = Api_UpNextResponse.EpisodeResponse()
            episode.uuid = uuid
            episode.podcast = podcast.uuid
            return episode
        }
        try UpNextSyncTask(dataManager: dataManager, serverPodcastManager: ServerPodcastManager(dataManager: dataManager)).process(serverData: response.serializedData(), latestActionTime: latestActionTime)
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
    var onNextCurrentEpisode: (() -> Void)?
    var currentEpisode: BaseEpisode? {
        let onNextCurrentEpisode = onNextCurrentEpisode
        self.onNextCurrentEpisode = nil
        onNextCurrentEpisode?()
        return dataManager.episodeInUpNextAt(index: 0)
    }
    var upNextQueueCount: Int { dataManager.upNextEpisodeCount }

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
