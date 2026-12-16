import GRDB
import Foundation
import OSLog
import PocketCastsUtils
import SQLite3

public class DataManager {
    public static let podcastTableName = "SJPodcast"
    public static let episodeTableName = "SJEpisode"
    public static let userEpisodeTableName = "SJUserEpisode"
    public static let playlistsTableName = "SJFilteredPlaylist"
    public static let playlistEpisodeTableName = "SJPlaylistEpisode"
    public static let upNextChangesTableName = "UpNextChanges"
    public static let folderTableName = "Folder"

    private let podcastManager = PodcastDataManager()
    private let upNextManager = UpNextDataManager()
    private let upNextChangesManager = UpNextChangesDataManager()
    private let playlistManager = PlaylistDataManager()
    private let episodeManager: EpisodeDataManager
    private let userEpisodeManager = UserEpisodeDataManager()
    private let folderManager = FolderDataManager()
    private lazy var endOfYearManager = EndOfYearDataManager()
    private lazy var playbackStatsManager = PlaybackStatsDataManager()
    private lazy var upNextHistoryManager = UpNextHistoryManager()
    private lazy var folderHistoryManager = FolderHistoryManager()

    public let autoAddCandidates: AutoAddCandidatesDataManager
    public let bookmarks: BookmarkDataManager
    public let ratings: RatingsDataManager
    public let networkDataUsageManager: NetworkDataUsageManager

    let dbQueue: GRDBQueue

    /// `true` if the database was created from scratch during init (no tables existed).
    /// On tvOS, where the database lives in the purgeable Caches directory, a logged-in
    /// user seeing this means their data was wiped and a full resync is required.
    public let databaseWasCreated: Bool

    /// The migration that failed during init, if any. The app continues after a failed migration.
    public let migrationError: DatabaseMigrationError?

    public static let shared = DataManager()

    public static var logger: ErrorLogger?

    public static var loginAgain = false

    /// Creates a DataManager using a queue that is persisted to a local SQLIte file
    public convenience init() {
        let dbPath = DataManager.pathToDb()
        DataManager.ensureFolderExists(forDatabaseAt: dbPath)

        let errorLogger = Self.logger
        let dbPool = try! DatabasePool(path: dbPath, configuration: .pocketCasts)
        let dbQueue = GRDBQueue(dbPool: dbPool, logger: errorLogger)
        DataManager.setDatabaseFileProtectionToNone(at: dbPath)

        self.init(dbQueue: dbQueue, logger: errorLogger)
    }

    /// Creates a DataManager using the given `GRDBQueue`.
    /// - Parameter logger: Receives the migration that failed during init, if any.
    public init(dbQueue: GRDBQueue, logger: ErrorLogger? = nil, userDefaults: UserDefaults = .standard) {
        self.dbQueue = dbQueue

        let setup = DatabaseHelper.setup(queue: dbQueue)
        self.databaseWasCreated = setup.databaseWasCreated
        self.migrationError = setup.migrationError
        if let migrationError = setup.migrationError {
            logger?.log(error: migrationError, context: [
                "step": "\(migrationError.step)",
                "code": "\(migrationError.code)",
                "message": migrationError.message
            ])
        }
        episodeManager = EpisodeDataManager(databaseWasCreated: databaseWasCreated, userDefaults: userDefaults)

        autoAddCandidates = AutoAddCandidatesDataManager(dbQueue: dbQueue)
        bookmarks = BookmarkDataManager(dbQueue: dbQueue)
        ratings = RatingsDataManager()
        networkDataUsageManager = NetworkDataUsageManager(dbQueue: dbQueue)

        setupInMemoryCaches()
    }

    /// (Re)loads the in-memory caches that mirror database tables. Keep in sync when adding a
    /// new cached manager.
    private func setupInMemoryCaches() {
        podcastManager.setup(dbQueue: dbQueue)
        folderManager.setup(dbQueue: dbQueue)
        upNextManager.setup(dbQueue: dbQueue)
        episodeManager.setup(dbQueue: dbQueue)
    }

    convenience init(endOfYearManager: EndOfYearDataManager) {
        self.init()
        self.endOfYearManager = endOfYearManager
    }

    /// The size of the database file and its WAL.
    private var databaseSize: Int64 {
        let path = dbQueue.dbPool.path
        return [path, path + "-wal"].reduce(0) { total, path in
            let size = (try? FileManager.default.attributesOfItem(atPath: path))?[.size] as? NSNumber
            return total + (size?.int64Value ?? 0)
        }
    }

    private var databaseSizeString: String {
        ByteCountFormatter.string(fromByteCount: databaseSize, countStyle: .file)
    }

    public func cleanUp() {
        //Do a vacuum before doing db changes
        vacuumDatabase()
        let duration = DBUtils.measureTime {
            dbQueue.write { db in
                do {

                    try? db.executeUpdate("ALTER TABLE SJPodcast DROP COLUMN settings;", values: nil)
                    try? db.executeUpdate("ALTER TABLE SJEpisode DROP COLUMN metadata", values: nil)
                    try db.executeUpdate("DROP INDEX IF EXISTS episode_archived;", values: nil)
                    try db.executeUpdate("CREATE INDEX IF NOT EXISTS episode_non_null_download_task_id ON SJEpisode(downloadTaskId) WHERE downloadTaskId IS NOT NULL;", values: nil)
                } catch {
                }
            }
        }
        FileLog.shared.addMessage("CleanUp Transaction duration: \(duration)")
        // Do another vacuum to reclaim any space free by the changes above
        vacuumDatabase()
    }

    /// Rebuilds the database to reclaim free pages, skipping it when less than
    /// `minimumFreePageRatio` of the file is free, since it rewrites the whole file.
    public func vacuumDatabase(minimumFreePageRatio: Double = 0.15) {
        if let reason = vacuumSkipReason(minimumFreePageRatio: minimumFreePageRatio) {
            FileLog.shared.addMessage("VACUUM -> Skipped, \(reason)")
            return
        }
        let startDate = willVacuum()
        do {
            try dbQueue.vacuum()
            didVacuum(startDate: startDate, error: nil)
        } catch {
            didVacuum(startDate: startDate, error: error)
        }
    }

    /// Like `vacuumDatabase(minimumFreePageRatio:)`, but cancelling the calling task stops `VACUUM`
    /// and rolls it back.
    /// - Returns: `false` if `VACUUM` failed or was cancelled.
    @discardableResult
    public func vacuumDatabase(minimumFreePageRatio: Double = 0.15) async -> Bool {
        if let reason = vacuumSkipReason(minimumFreePageRatio: minimumFreePageRatio) {
            FileLog.shared.addMessage("VACUUM -> Skipped, \(reason)")
            return true
        }
        let startDate = willVacuum()
        do {
            try await dbQueue.vacuum()
            didVacuum(startDate: startDate, error: nil)
            return true
        } catch {
            didVacuum(startDate: startDate, error: error)
            return false
        }
    }

    /// Whether `vacuumDatabase(minimumFreePageRatio:)` would rebuild the database rather than skip it.
    public func needsVacuum(minimumFreePageRatio: Double = 0.15) -> Bool {
        vacuumSkipReason(minimumFreePageRatio: minimumFreePageRatio) == nil
    }

    /// Why `vacuumDatabase` would skip: too few free pages, or too little disk space for the two
    /// copies of the database `VACUUM` writes, to a temporary file and to the WAL.
    private func vacuumSkipReason(minimumFreePageRatio: Double) -> String? {
        do {
            let freePageRatio = try dbQueue.freePageRatio()
            if freePageRatio < minimumFreePageRatio {
                return "free page ratio: \(freePageRatio)"
            }
        } catch {
            return "error: \(error)"
        }
        let directory = URL(fileURLWithPath: dbQueue.dbPool.path).deletingLastPathComponent()
        if let availableCapacity = try? directory.resourceValues(forKeys: [.volumeAvailableCapacityKey]).volumeAvailableCapacity,
           Int64(availableCapacity) < databaseSize * 2 {
            return "available disk space: \(ByteCountFormatter.string(fromByteCount: Int64(availableCapacity), countStyle: .file))"
        }
        return nil
    }

    private func willVacuum() -> Date {
        FileLog.shared.addMessage("VACUUM -> Database start size: \(databaseSizeString)")
        FileLog.shared.addMessage("VACUUM -> Start")
        return Date()
    }

    private func didVacuum(startDate: Date, error: Error?) {
        if let error {
            FileLog.shared.addMessage("VACUUM -> error: \(error)")
        }
        FileLog.shared.addMessage("VACUUM -> End")
        FileLog.shared.addMessage("VACUUM -> Duration: \(Date().timeIntervalSince(startDate))")
        FileLog.shared.addMessage("VACUUM -> Database end size: \(databaseSizeString)")
    }

    // MARK: - Up Next

    public func allUpNextPlaylistEpisodes() -> [PlaylistEpisode] {
        upNextManager.allUpNextPlaylistEpisodes(dbQueue: dbQueue)
    }

    public func upNextPlayListContains(episodeUuid: String) -> Bool {
        upNextManager.isEpisodePresent(uuid: episodeUuid, dbQueue: dbQueue)
    }

    public func allUpNextEpisodes(from uuids: [String]) -> [Episode] {
        episodeManager.allUpNextEpisodes(from: uuids, dbQueue: dbQueue)
    }

    public func allUpNextEpisodes() -> [BaseEpisode] {
        let allUpNextEpisodes = upNextManager.allUpNextPlaylistEpisodes(dbQueue: dbQueue)
        if allUpNextEpisodes.isEmpty { return [BaseEpisode]() }

        let episodes = episodeManager.allUpNextEpisodes(dbQueue: dbQueue)
        let userEpisodes = userEpisodeManager.allUpNextEpisodes(dbQueue: dbQueue)

        // this extra step is to make sure we return the episodes in the order they are in the up next list, which they won't be if there's both Episodes and UserEpisodes in Up Next
        if userEpisodes.isEmpty {
            return episodes
        }

        var convertedEpisodes = [BaseEpisode]()
        var episodeIndex = 0
        var userEpisodeIndex = 0
        for upNextEpisode in allUpNextEpisodes {
            if let episode = episodes[safe: episodeIndex],
               episode.uuid == upNextEpisode.episodeUuid {
                convertedEpisodes.append(episode)
                episodeIndex += 1
                continue
            }
            if let userEpisode = userEpisodes[safe: userEpisodeIndex], userEpisode.uuid == upNextEpisode.episodeUuid {
                convertedEpisodes.append(userEpisode)
                userEpisodeIndex += 1
            }
        }

        return convertedEpisodes
    }

    public func allUpNextEpisodeUuids() -> [BaseEpisode] {
        upNextManager.allUpNextPlaylistEpisodes(dbQueue: dbQueue).map {
            let episode = Episode()
            episode.uuid = $0.episodeUuid
            episode.hasOnlyUuid = true
            return episode
        }
    }

    public func findPlaylistEpisode(uuid: String) -> PlaylistEpisode? {
        upNextManager.findPlaylistEpisode(uuid: uuid, dbQueue: dbQueue)
    }

    public func positionForPlaylistEpisode(bottomOfList: Bool) -> Int32 {
        upNextManager.positionForPlaylistEpisode(bottomOfList: bottomOfList, dbQueue: dbQueue)
    }

    public func deleteAllUpNextEpisodes() {
        upNextManager.deleteAllUpNextEpisodes(dbQueue: dbQueue)
    }

    public func deleteAllUpNextEpisodesExcept(episodeUuid: String) {
        upNextManager.deleteAllUpNextEpisodesExcept(episodeUuid: episodeUuid, dbQueue: dbQueue)
    }

    public func deleteAllUpNextEpisodesNotIn(uuids: [String]) {
        upNextManager.deleteAllUpNextEpisodesNotIn(uuids: uuids, dbQueue: dbQueue)
    }

    public func deleteAllUpNextEpisodesIn(uuids: [String]) {
        upNextManager.deleteAllUpNextEpisodesIn(uuids: uuids, dbQueue: dbQueue)
    }

    public func save(playlistEpisode: PlaylistEpisode) {
        upNextManager.save(playlistEpisode: playlistEpisode, dbQueue: dbQueue)
    }

    public func save(playlistEpisodes: [PlaylistEpisode]) {
        upNextManager.save(playlistEpisodes: playlistEpisodes, dbQueue: dbQueue)
    }

    public func delete(playlistEpisode: PlaylistEpisode) {
        upNextManager.delete(playlistEpisode: playlistEpisode, dbQueue: dbQueue)
    }

    public func movePlaylistEpisode(from: Int, to: Int) {
        upNextManager.movePlaylistEpisode(from: from, to: to, dbQueue: dbQueue)
    }

    public func playlistEpisodeCount() -> Int {
        upNextManager.playlistEpisodeCount(dbQueue: dbQueue)
    }

    public func playlistEpisodeAt(index: Int) -> PlaylistEpisode? {
        upNextManager.playlistEpisodeAt(index: index, dbQueue: dbQueue)
    }

    public func episodeInUpNextAt(index: Int) -> BaseEpisode? {
        guard let playlistEpisode = playlistEpisodeAt(index: index) else { return nil }

        if let episode = userEpisodeManager.findBy(uuid: playlistEpisode.episodeUuid, dbQueue: dbQueue) {
            return episode
        }

        return episodeManager.findBy(uuid: playlistEpisode.episodeUuid, dbQueue: dbQueue)
    }

    // MARK: - Up Next Changes

    public func findReplaceAction() -> UpNextChanges? {
        upNextChangesManager.findReplaceAction(dbQueue: dbQueue)
    }

    public func findUpdateActions() -> [UpNextChanges] {
        upNextChangesManager.findUpdateActions(dbQueue: dbQueue)
    }

    public func saveUpNextRemove(episodeUuid: String) {
        upNextChangesManager.saveUpNextRemove(episodeUuid: episodeUuid, dbQueue: dbQueue)
    }

    public func saveUpNextAddToTop(episodeUuid: String) {
        upNextChangesManager.saveUpNextAddToTop(episodeUuid: episodeUuid, dbQueue: dbQueue)
    }

    public func saveUpNextAddToBottom(episodeUuid: String) {
        upNextChangesManager.saveUpNextAddToBottom(episodeUuid: episodeUuid, dbQueue: dbQueue)
    }

    public func saveUpNextAddNowPlaying(episodeUuid: String) {
        upNextChangesManager.saveUpNextAddNowPlaying(episodeUuid: episodeUuid, dbQueue: dbQueue)
    }

    public func saveReplace(episodeList: [String]) {
        upNextChangesManager.saveReplace(episodeList: episodeList, dbQueue: dbQueue)
    }

    public func deleteChangesOlderThan(utcTime: Int64) {
        upNextChangesManager.deleteChangesOlderThan(utcTime: utcTime, dbQueue: dbQueue)
    }

    // MARK: - Podcasts

    public func allPodcasts(includeUnsubscribed: Bool) -> [Podcast] {
        podcastManager.allPodcasts(includeUnsubscribed: includeUnsubscribed, dbQueue: dbQueue)
    }

    public func searchPodcasts(term: String) -> [Podcast] {
        podcastManager.searchPodcasts(term: term, dbQueue: dbQueue)
    }

    public func allPodcastsOrderedByTitle() -> [Podcast] {
        podcastManager.allPodcastsOrderedByTitle(dbQueue: dbQueue)
    }

    public func allPodcastsOrderedByNewestEpisodes() -> [Podcast] {
        podcastManager.allPodcastsOrderedByNewestEpisodes(dbQueue: dbQueue)
    }

    public func allPodcastsOrderedByLastPlayedEpisodes() -> [Podcast] {
        podcastManager.allPodcastsOrderedByLastPlayedEpisodes(dbQueue: dbQueue)
    }

    public func allPodcastsOrderedByAddedDate() -> [Podcast] {
        podcastManager.allPodcastsOrderedByAddedDate(dbQueue: dbQueue)
    }

    public func findPodcast(uuid: String, includeUnsubscribed: Bool = false) -> Podcast? {
        podcastManager.find(uuid: uuid, includeUnsubscribed: includeUnsubscribed, dbQueue: dbQueue)
    }

    public func allUnsubscribedPodcastUuids() -> [String] {
        podcastManager.allUnsubscribedPodcastUuids(dbQueue: dbQueue)
    }

    public func allUnsubscribedPodcasts() -> [Podcast] {
        podcastManager.allUnsubscribedPodcasts(dbQueue: dbQueue)
    }

    public func allPaidPodcasts() -> [Podcast] {
        podcastManager.allPaidPodcasts(dbQueue: dbQueue)
    }

    public func allOverrideGlobalArchivePodcasts() -> [Podcast] {
        podcastManager.allOverrideGlobalArchivePodcasts(dbQueue: dbQueue)
    }

    public func podcastCount() -> Int {
        podcastManager.count(dbQueue: dbQueue)
    }

    public func podcastUnfinishedCounts() -> [String: Int32] {
        podcastManager.unfinishedCounts(dbQueue: dbQueue)
    }

    /// Subscribed podcasts with at least one completed episode and no unarchived unplayed or in-progress episodes.
    public func playedPodcastUuids() -> Set<String> {
        podcastManager.playedPodcastUuids(dbQueue: dbQueue)
    }

    public func markAllPodcastsSynced() {
        podcastManager.markAllSynced(dbQueue: dbQueue)
    }

    public func markAllPodcastsUnsynced() {
        podcastManager.markAllUnsynced(dbQueue: dbQueue)
    }

    public func markAllPodcastsUnsyncedWhereLastSyncAtNot(_ lastSyncAt: String) {
        podcastManager.markAllUnsyncedWhereLastSyncAtNot(lastSyncAt, dbQueue: dbQueue)
    }

    public func setPushForAllPodcasts(pushEnabled: Bool) {
        podcastManager.setPushForAllPodcasts(pushEnabled: pushEnabled, dbQueue: dbQueue)
    }

    public func saveAutoAddToUpNextForAllPodcasts(autoAddToUpNext: Int32) {
        podcastManager.saveAutoAddToUpNextForAllPodcasts(autoAddToUpNext: autoAddToUpNext, dbQueue: dbQueue)
    }

    public func updateAutoAddToUpNext(to value: AutoAddToUpNextSetting, for podcasts: [Podcast]) {
        podcastManager.updateAutoAddToUpNext(to: value, for: podcasts, in: dbQueue)
    }

    public func setDownloadSettingForAllPodcasts(setting: AutoDownloadSetting) {
        podcastManager.setDownloadSettingForAllPodcasts(setting: setting, dbQueue: dbQueue)
    }

    public func allUnsyncedPodcasts() -> [Podcast] {
        podcastManager.allUnsynced(dbQueue: dbQueue)
    }

    public func delete(podcast: Podcast) {
        podcastManager.delete(podcast: podcast, dbQueue: dbQueue)
    }

    public func save(podcast: Podcast) {
        podcastManager.save(podcast: podcast, dbQueue: dbQueue)
    }

    public func savePushSetting(podcast: Podcast, pushEnabled: Bool) {
        podcastManager.savePushSetting(podcast: podcast, pushEnabled: pushEnabled, dbQueue: dbQueue)
    }

    public func savePushSetting(podcastUuid: String, pushEnabled: Bool) {
        podcastManager.savePushSetting(podcastUuid: podcastUuid, pushEnabled: pushEnabled, dbQueue: dbQueue)
    }

    public func saveAutoAddToUpNext(podcastUuid: String, autoAddToUpNext: Int32) {
        podcastManager.saveAutoAddToUpNext(podcastUuid: podcastUuid, autoAddToUpNext: autoAddToUpNext, dbQueue: dbQueue)
    }

    public func savePodcastDownloadSetting(_ setting: AutoDownloadSetting, podcastUuid: String) {
        podcastManager.savePodcastDownloadSetting(setting, podcastUuid: podcastUuid, dbQueue: dbQueue)
    }

    public func saveAutoArchiveLimit(podcast: Podcast, limit: Int32) {
        podcastManager.saveAutoArchiveLimit(podcast: podcast, limit: limit, dbQueue: dbQueue)
    }

    public func saveSortOrders(podcasts: [Podcast]) {
        podcastManager.saveSortOrders(podcasts: podcasts, dbQueue: dbQueue)
    }

    public func markAllUnarchived(forPodcastId id: Int64) {
        episodeManager.markAllUnarchived(forPodcastId: id, dbQueue: dbQueue)
    }

    public func updateAllPodcastGrouping(to grouping: PodcastGrouping) {
        podcastManager.updateAllPodcastGrouping(to: grouping, dbQueue: dbQueue)
    }

    public func updateAllShowArchived(to showArchived: Bool) {
        podcastManager.updateAllShowArchived(to: showArchived, dbQueue: dbQueue)
    }

    public func setPodcastImageVersion(podcastUuid: String, version: Int) {
        podcastManager.setPodcastImageVersion(podcastUuid: podcastUuid, version: version, dbQueue: dbQueue)
    }

    public func setAllPodcastImageVersions(to version: Int) {
        podcastManager.setAllPodcastImageVersions(to: version, dbQueue: dbQueue)
    }

    /// Clears the `If-Modified-Since` token used when refreshing podcasts from the cache server, so
    /// the next refresh of each subscribed podcast returns the full metadata instead of a 304.
    public func clearLastUpdatedAtForAllPodcasts() {
        podcastManager.clearLastUpdatedAtForAllPodcasts(dbQueue: dbQueue)
    }

    public func bulkSetFolderUuid(folderUuid: String, podcastUuids: [String]) {
        podcastManager.bulkSetFolderUuid(folderUuid: folderUuid, podcastUuids: podcastUuids, dbQueue: dbQueue)
    }

    public func updatePodcastFolder(podcastUuid: String, to folderUuid: String?, sortOrder: Int32) {
        podcastManager.updatePodcastFolder(podcastUuid: podcastUuid, sortOrder: sortOrder, folderUuid: folderUuid, dbQueue: dbQueue)
    }

    // MARK: - Episodes

    public func findEpisode(uuid: String) -> Episode? {
        episodeManager.findBy(uuid: uuid, dbQueue: dbQueue)
    }

    public func findBaseEpisode(uuid: String) -> BaseEpisode? {
        if let episode = userEpisodeManager.findBy(uuid: uuid, dbQueue: dbQueue) {
            return episode
        }

        return episodeManager.findBy(uuid: uuid, dbQueue: dbQueue)
    }

    public func findEpisodeCount(podcastId: Int64) -> Int {
        count(query: "SELECT COUNT(*) FROM \(DataManager.episodeTableName) WHERE podcast_id == ?", values: [podcastId])
    }

    public func findPlayedEpisodes(uuids: [String]) -> [String] {
        episodeManager.findPlayedEpisodes(uuids: uuids, dbQueue: dbQueue)
    }

    public func findMatchingEpisodes(uuids: [String]) -> [String] {
        episodeManager.findMatchingEpisodes(uuids: uuids, dbQueue: dbQueue)
    }

    public func findPlayedEpisodesCount(podcastId: Int64) async -> Int {
        await episodeManager.findPlayedEpisodesCount(podcastId: podcastId, dbQueue: dbQueue)
    }

    public func markAllEpisodePlaybackHistorySynced() {
        episodeManager.markAllEpisodePlaybackHistorySynced(dbQueue: dbQueue)
    }

    public func downloadedEpisodeExists(uuid: String) -> Bool {
        episodeManager.downloadedEpisodeExists(uuid: uuid, dbQueue: dbQueue)
    }

    public func findBaseEpisode(downloadTaskId: String) -> BaseEpisode? {
        if let episode = userEpisodeManager.findBy(downloadTaskId: downloadTaskId, dbQueue: dbQueue) {
            return episode
        }

        return episodeManager.findBy(downloadTaskId: downloadTaskId, dbQueue: dbQueue)
    }

    public func findEpisodeWhere(customWhere: String, arguments: [Any]?) -> Episode? {
        episodeManager.findWhere(customWhere: customWhere, arguments: arguments, dbQueue: dbQueue)
    }

    public func findEpisodesWhereNotNull(propertyName: String) -> [BaseEpisode] {
        var episodes = episodeManager.findWhereNotNull(columnName: propertyName, dbQueue: dbQueue) as [BaseEpisode]
        let userEpisodes = userEpisodeManager.findWhereNotNull(columnName: propertyName, dbQueue: dbQueue) as [BaseEpisode]
        episodes.append(contentsOf: userEpisodes)
        return episodes
    }

    public func findEpisodesWhere(customWhere: String, arguments: [Any]?) -> [Episode] {
        episodeManager.findEpisodesWhere(customWhere: customWhere, arguments: arguments, dbQueue: dbQueue)
    }

    public func findEpisodes(with term: String, podcastUUID: String) -> [Episode] {
        episodeManager.findEpisodes(with: term, podcastUUID: podcastUUID, dbQueue: dbQueue)
    }

    public func findPlaylistEpisodesWhere(query: String, arguments: [Any]?) -> [Episode] {
        episodeManager.findPlaylistEpisodesWhere(query: query, arguments: arguments, dbQueue: dbQueue)
    }

    public func findEpisodesAndPodcastsWhere(customWhere: String, listenedTo: Bool) -> [Episode] {
        episodeManager.findEpisodesAndPodcastsWhere(customWhere: customWhere, listenedTo: listenedTo, dbQueue: dbQueue)
    }

    public func findLatestEpisode(podcast: Podcast) -> Episode? {
        episodeManager.findLatestEpisode(podcast: podcast, dbQueue: dbQueue)
    }

    public func findLatestEpisodes(podcast: Podcast, limit: Int) -> [Episode] {
        episodeManager.findLatestEpisodes(podcast: podcast, limit: limit, dbQueue: dbQueue)
    }

    /// Unplayed episodes from subscribed podcasts, most recently published first.
    public func findNewReleaseEpisodes(limit: Int) -> [Episode] {
        episodeManager.findNewReleaseEpisodes(limit: limit, dbQueue: dbQueue)
    }

    public func findNewVideoReleaseEpisodes(limit: Int) -> [Episode] {
        episodeManager.findNewVideoReleaseEpisodes(limit: limit, dbQueue: dbQueue)
    }

    public func unsyncedEpisodes(limit: Int) -> [Episode] {
        episodeManager.unsyncedEpisodes(limit: limit, dbQueue: dbQueue)
    }

    public func unsyncedUserEpisodes() -> [UserEpisode] {
        userEpisodeManager.unsyncedEpisodes(dbQueue: dbQueue)
    }

    public func episodesWithListenHistory(limit: Int) -> [Episode] {
        episodeManager.episodesWithListenHistory(limit: limit, dbQueue: dbQueue)
    }

    public func dailyListeningTime(forLast days: Int = 365) -> [String: Double] {
        episodeManager.dailyListeningTime(forLast: days, dbQueue: dbQueue)
    }

    public func failedDownloadedEpisodesCount() -> Int {
        episodeManager.failedDownloadEpisodeCount(dbQueue: dbQueue)
    }

    public func oldestFailedEpisodeDownload() -> Date? {
        episodeManager.failedDownloadFirstDate(dbQueue: dbQueue, sortOrder: .reverse)
    }

    public func newestFailedEpisodeDownload() -> Date? {
        episodeManager.failedDownloadFirstDate(dbQueue: dbQueue, sortOrder: .forward)
    }

    public func findDownloadedEpisodes() -> [BaseEpisode] {
        let query = "episodeStatus = \(DownloadStatus.downloaded.rawValue)"
        let downloadedEpisodes = findEpisodesWhere(customWhere: query, arguments: nil)

        let downloadedUserEpisodes = userEpisodeManager.findAllDownloaded(sortedBy: .newestToOldest, dbQueue: dbQueue)
        var allEpisodes: [BaseEpisode] = downloadedEpisodes + downloadedUserEpisodes

        allEpisodes.sort(by: { $0.lastDownloadAttemptDate?.compare($1.lastDownloadAttemptDate ?? Date.distantPast) == .orderedDescending })
        return allEpisodes
    }

    public func downloadedEpisodeCount() -> Int {
        let episodeCount = episodeManager.downloadedEpisodeCount(dbQueue: dbQueue)
        let userEpisodeCount = userEpisodeManager.downloadedEpisodeCount(dbQueue: dbQueue)
        return episodeCount + userEpisodeCount
    }

    public func save(episode: BaseEpisode) {
        if let episode = episode as? Episode {
            episodeManager.save(episode: episode, dbQueue: dbQueue)
        } else if let episode = episode as? UserEpisode {
            userEpisodeManager.save(episode: episode, dbQueue: dbQueue)
        }
    }

    public func bulkSave(episodes: [Episode]) {
        episodeManager.bulkSave(episodes: episodes, dbQueue: dbQueue)
    }

    public func insertMissing(episodes: [Episode]) {
        episodeManager.insertMissing(episodes: episodes, dbQueue: dbQueue)
    }

    public func bulkSetStarred(starred: Bool, episodes: [Episode], updateSyncStatus: Bool) {
        episodeManager.bulkSetStarred(starred: starred, episodes: episodes, updateSyncFlag: updateSyncStatus, dbQueue: dbQueue)
    }

    public func bulkUserFileDelete(baseEpisodes: [BaseEpisode]) {
        let episodes = baseEpisodes.compactMap { $0 as? Episode }
        if !episodes.isEmpty {
            episodeManager.bulkUserFileDelete(episodes: episodes, dbQueue: dbQueue)
        }
        let userEpisodes = baseEpisodes.compactMap { $0 as? UserEpisode }
        if !userEpisodes.isEmpty {
            userEpisodeManager.bulkUserFileDelete(episodes: userEpisodes, dbQueue: dbQueue)
        }
    }

    // returns true if the save succeeded, false otherwise
    public func saveIfNotModified(starred: Bool, episodeUuid: String) -> Bool {
        episodeManager.saveIfNotModified(starred: starred, episodeUuid: episodeUuid, dbQueue: dbQueue)
    }

    // returns true if the save succeeded, false otherwise
    public func saveIfNotModified(archived: Bool, episodeUuid: String) -> Bool {
        episodeManager.saveIfNotModified(archived: archived, episodeUuid: episodeUuid, dbQueue: dbQueue)
    }

    // returns true if the save succeeded, false otherwise
    public func saveIfNotModified(playingStatus: PlayingStatus, episodeUuid: String) -> Bool {
        episodeManager.saveIfNotModified(playingStatus: playingStatus, episodeUuid: episodeUuid, dbQueue: dbQueue)
    }

    // returns true if the save succeeded, false otherwise
    @discardableResult
    public func saveIfNotModified(chapters: String, remoteModified: Int64, episodeUuid: String) -> Bool {
        episodeManager.saveIfNotModified(chapters: chapters, remoteModified: remoteModified, episodeUuid: episodeUuid, dbQueue: dbQueue)
    }

    public func saveEpisode(playedUpTo: Double, episode: BaseEpisode, updateSyncFlag: Bool) {
        if let episode = episode as? Episode {
            episodeManager.saveEpisode(playedUpTo: playedUpTo, episode: episode, updateSyncFlag: updateSyncFlag, dbQueue: dbQueue)
        } else if let episode = episode as? UserEpisode {
            userEpisodeManager.saveEpisode(playedUpTo: playedUpTo, episode: episode, updateSyncFlag: updateSyncFlag, dbQueue: dbQueue)
        }
    }

    public func saveEpisode(playingStatus: PlayingStatus, episode: BaseEpisode, updateSyncFlag: Bool) {
        if let episode = episode as? Episode {
            episodeManager.saveEpisode(playingStatus: playingStatus, episode: episode, updateSyncFlag: updateSyncFlag, dbQueue: dbQueue)
        } else if let episode = episode as? UserEpisode {
            userEpisodeManager.saveEpisode(playingStatus: playingStatus, episode: episode, updateSyncFlag: updateSyncFlag, dbQueue: dbQueue)
        }
    }

    public func saveEpisode(archived: Bool, episode: Episode, updateSyncFlag: Bool) {
        episodeManager.saveEpisode(archived: archived, episode: episode, updateSyncFlag: updateSyncFlag, dbQueue: dbQueue)
    }

    public func saveEpisode(excludeFromEpisodeLimit: Bool, episode: Episode) {
        episodeManager.saveEpisode(excludeFromEpisodeLimit: excludeFromEpisodeLimit, episode: episode, dbQueue: dbQueue)
    }

    public func saveEpisode(fileType: String, episode: Episode) {
        episodeManager.saveFileType(episode: episode, fileType: fileType, dbQueue: dbQueue)
    }

    public func saveEpisode(contentType: String, episode: BaseEpisode) {
        if let episode = episode as? Episode {
            episodeManager.saveContentType(episode: episode, contentType: contentType, dbQueue: dbQueue)
        } else if let episode = episode as? UserEpisode {
            userEpisodeManager.saveContentType(contentType: contentType, episode: episode, dbQueue: dbQueue)
        }
    }

    public func saveEpisode(fileSize: Int64, episode: Episode) {
        episodeManager.saveFileSize(episode: episode, fileSize: fileSize, dbQueue: dbQueue)
    }

    public func saveBulkEpisodeSyncInfo(episodes: [EpisodeBasicData]) {
        episodeManager.saveBulkEpisodeSyncInfo(episodes: episodes, dbQueue: dbQueue)
    }

    public func saveFrameCount(episode: BaseEpisode, frameCount: Int64) {
        if let episode = episode as? Episode {
            episodeManager.saveFrameCount(episodeId: episode.id, frameCount: frameCount, dbQueue: dbQueue)
        } else if let episode = episode as? UserEpisode {
            userEpisodeManager.saveFrameCount(episodeId: episode.id, frameCount: frameCount, dbQueue: dbQueue)
        }
    }

    public func findFrameCount(episode: BaseEpisode) -> Int64 {
        if let episode = episode as? Episode {
            return episodeManager.findFrameCount(episodeId: episode.id, dbQueue: dbQueue)
        }

        let userEpisode = episode as! UserEpisode
        return userEpisodeManager.findFrameCount(episodeId: userEpisode.id, dbQueue: dbQueue)
    }

    public func saveEpisode(starred: Bool, starredModified: Int64? = nil, episode: Episode, updateSyncFlag: Bool) {
        episodeManager.saveEpisode(starred: starred, starredModified: starredModified, episode: episode, updateSyncFlag: updateSyncFlag, dbQueue: dbQueue)
    }

    public func saveEpisode(duration: Double, episode: BaseEpisode, updateSyncFlag: Bool) {
        if let episode = episode as? Episode {
            episodeManager.saveEpisode(duration: duration, episode: episode, updateSyncFlag: updateSyncFlag, dbQueue: dbQueue)
        } else if let episode = episode as? UserEpisode {
            userEpisodeManager.saveEpisode(duration: duration, episode: episode, dbQueue: dbQueue)
        }
    }

    public func saveEpisode(playbackError: String?, episode: BaseEpisode) {
        if let episode = episode as? Episode {
            episodeManager.saveEpisode(playbackError: playbackError, episode: episode, dbQueue: dbQueue)
        } else if let episode = episode as? UserEpisode {
            userEpisodeManager.saveEpisode(playbackError: playbackError, episode: episode, dbQueue: dbQueue)
        }
    }

    public func saveEpisode(downloadStatus: DownloadStatus, episode: Episode) {
        episodeManager.saveEpisode(downloadStatus: downloadStatus, episode: episode, dbQueue: dbQueue)
    }

    public func saveEpisode(downloadStatus: DownloadStatus, lastDownloadAttemptDate: Date, autoDownloadStatus: AutoDownloadStatus, episode: BaseEpisode) {
        if let episode = episode as? Episode {
            episodeManager.saveEpisode(downloadStatus: downloadStatus, lastDownloadAttemptDate: lastDownloadAttemptDate, autoDownloadStatus: autoDownloadStatus, episode: episode, dbQueue: dbQueue)
        } else if let episode = episode as? UserEpisode {
            userEpisodeManager.saveEpisode(downloadStatus: downloadStatus, lastDownloadAttemptDate: lastDownloadAttemptDate, autoDownloadStatus: autoDownloadStatus, episode: episode, dbQueue: dbQueue)
        }
    }

    public func saveEpisode(downloadStatus: DownloadStatus, downloadError: String?, downloadTaskId: String?, episode: BaseEpisode) {
        if let episode = episode as? Episode {
            episodeManager.saveEpisode(downloadStatus: downloadStatus, downloadError: downloadError, downloadTaskId: downloadTaskId, episode: episode, dbQueue: dbQueue)
        } else if let episode = episode as? UserEpisode {
            userEpisodeManager.saveEpisode(downloadStatus: downloadStatus, downloadError: downloadError, downloadTaskId: downloadTaskId, episode: episode, dbQueue: dbQueue)
        }
    }

    public func saveEpisode(autoDownloadStatus: AutoDownloadStatus, episode: BaseEpisode) {
        if let episode = episode as? Episode {
            episodeManager.saveEpisode(autoDownloadStatus: autoDownloadStatus, episode: episode, dbQueue: dbQueue)
        } else if let episode = episode as? UserEpisode {
            userEpisodeManager.saveEpisode(autoDownloadStatus: autoDownloadStatus, episode: episode, dbQueue: dbQueue)
        }
    }

    public func saveEpisode(downloadStatus: DownloadStatus, downloadTaskId: String?, episode: BaseEpisode) {
        if let episode = episode as? Episode {
            episodeManager.saveEpisode(downloadStatus: downloadStatus, downloadTaskId: downloadTaskId, episode: episode, dbQueue: dbQueue)
        } else if let episode = episode as? UserEpisode {
            userEpisodeManager.saveEpisode(downloadStatus: downloadStatus, downloadTaskId: downloadTaskId, episode: episode, dbQueue: dbQueue)
        }
    }

    public func saveEpisode(downloadStatus: DownloadStatus, sizeInBytes: Int64, downloadTaskId: String?, episode: BaseEpisode) {
        if let episode = episode as? Episode {
            episodeManager.saveEpisode(downloadStatus: downloadStatus, sizeInBytes: sizeInBytes, downloadTaskId: downloadTaskId, episode: episode, dbQueue: dbQueue)
        } else if let episode = episode as? UserEpisode {
            userEpisodeManager.saveEpisode(downloadStatus: downloadStatus, sizeInBytes: sizeInBytes, downloadTaskId: downloadTaskId, episode: episode, dbQueue: dbQueue)
        }
    }

    public func saveEpisode(downloadStatus: DownloadStatus, sizeInBytes: Int64, episode: BaseEpisode) {
        if let episode = episode as? Episode {
            episodeManager.saveEpisode(downloadStatus: downloadStatus, sizeInBytes: sizeInBytes, downloadTaskId: episode.uuid, episode: episode, dbQueue: dbQueue)
        } else if let episode = episode as? UserEpisode {
            userEpisodeManager.saveEpisode(downloadStatus: downloadStatus, sizeInBytes: sizeInBytes, episode: episode, dbQueue: dbQueue)
        }
    }

    public func updateEpisodePlaybackInteractionDate(episode: BaseEpisode) {
        // only Episodes have playback interaction dates, we don't have those for UserEpisodes
        if let episode = episode as? Episode {
            episodeManager.updateEpisodePlaybackInteractionDate(episode: episode, dbQueue: dbQueue)
        }
    }

    public func setEpisodePlaybackInteractionDate(interactionDate: Date, episodeUuid: String) {
        episodeManager.setEpisodePlaybackInteractionDate(interactionDate: interactionDate, episodeUuid: episodeUuid, dbQueue: dbQueue)
    }

    public func clearKeepEpisodeModified(episode: Episode) {
        episodeManager.clearKeepEpisodeModified(episode: episode, dbQueue: dbQueue)
    }

    public func clearEpisodePlaybackInteractionDate(episodeUuid: String) {
        episodeManager.clearEpisodePlaybackInteractionDate(episodeUuid: episodeUuid, dbQueue: dbQueue)
    }

    public func clearEpisodePlaybackInteractionDatesBefore(date: Date) {
        episodeManager.clearEpisodePlaybackInteractionDatesBefore(date: date, dbQueue: dbQueue)
    }

    public func clearAllEpisodePlayInteractions() {
        episodeManager.clearAllEpisodePlaybackInteractions(dbQueue: dbQueue)
    }

    public func clearDownloadTaskId(episode: BaseEpisode) {
        if let episode = episode as? Episode {
            episodeManager.clearDownloadTaskId(episode: episode, dbQueue: dbQueue)
        } else if let episode = episode as? UserEpisode {
            userEpisodeManager.clearDownloadTaskId(episode: episode, dbQueue: dbQueue)
        }
    }

    public func bulkMarkAsPlayed(episodes: [Episode], updateSyncFlag: Bool) {
        episodeManager.bulkMarkAsPlayed(episodes: episodes, updateSyncFlag: updateSyncFlag, dbQueue: dbQueue)
    }

    public func bulkMarkAsPlayed(episodes: [UserEpisode], updateSyncFlag: Bool) {
        userEpisodeManager.bulkMarkAsPlayed(episodes: episodes, updateSyncFlag: updateSyncFlag, dbQueue: dbQueue)
    }

    public func bulkMarkAsUnPlayed(baseEpisodes: [BaseEpisode], updateSyncFlag: Bool) {
        let episodes = baseEpisodes.compactMap { $0 as? Episode }
        if !episodes.isEmpty {
            episodeManager.bulkMarkAsUnPlayed(episodes: episodes, updateSyncFlag: updateSyncFlag, dbQueue: dbQueue)
        }

        let userEpisodes = baseEpisodes.compactMap { $0 as? UserEpisode }
        if !userEpisodes.isEmpty {
            userEpisodeManager.bulkMarkAsUnPlayed(episodes: userEpisodes, updateSyncFlag: updateSyncFlag, dbQueue: dbQueue)
        }
    }

    public func bulkArchive(episodes: [Episode], markAsNotDownloaded: Bool, markAsPlayed: Bool, updateSyncFlag: Bool) {
        episodeManager.bulkArchive(episodes: episodes, markAsNotDownloaded: markAsNotDownloaded, markAsPlayed: markAsPlayed, updateSyncFlag: updateSyncFlag, dbQueue: dbQueue)
    }

    public func bulkUnarchive(episodes: [Episode], updateSyncFlag: Bool) {
        episodeManager.bulkUnarchive(episodes: episodes, updateSyncFlag: updateSyncFlag, dbQueue: dbQueue)
    }

    public func markAllSynced(episodeIDs: [String]) {
        episodeManager.markAllSynced(episodeIDs: episodeIDs, dbQueue: dbQueue)
    }

    public func allEpisodes(forPodcastId id: Int64) -> [Episode] {
        episodeManager.allEpisodes(forPodcastId: id, dbQueue: dbQueue)
    }

    public func delete(episodeUuid: String) {
        episodeManager.delete(episodeUuid: episodeUuid, dbQueue: dbQueue)
    }

    public func deleteAllEpisodesInPodcast(podcastId: Int64) {
        episodeManager.deleteAllEpisodesInPodcast(podcastId: podcastId, dbQueue: dbQueue)
    }

    public func randomPodcasts() -> [Podcast] {
        podcastManager.randomPodcasts(dbQueue: dbQueue)
    }

    // MARK: - User Episodes

    public func findUserEpisode(uuid: String) -> UserEpisode? {
        userEpisodeManager.findBy(uuid: uuid, dbQueue: dbQueue)
    }

    public func allUserEpisodes(sortedBy: UploadedSort, limit: Int? = nil) -> [UserEpisode] {
        userEpisodeManager.findAll(sortedBy: sortedBy, limit: limit, dbQueue: dbQueue)
    }

    public func allUserEpisodesDownloaded(sortedBy: UploadedSort, limit: Int? = nil) -> [UserEpisode] {
        userEpisodeManager.findAllDownloaded(sortedBy: sortedBy, limit: limit, dbQueue: dbQueue)
    }

    public func allUserEpisodesUploaded() -> [UserEpisode] {
        userEpisodeManager.findAllWithUploadStatus(.uploaded, dbQueue: dbQueue)
    }

    public func bulkSave(episodes: [UserEpisode]) {
        userEpisodeManager.bulkSave(episodes: episodes, dbQueue: dbQueue)
    }

    public func delete(userEpisodeUuid: String) {
        userEpisodeManager.delete(userEpisodeUuid: userEpisodeUuid, dbQueue: dbQueue)
    }

    public func deleteUserEpisodes(userEpisodeUuids: [String]) {
        userEpisodeManager.delete(userEpisodeUuids: userEpisodeUuids, dbQueue: dbQueue)
    }

    public func saveEpisode(uploadStatus: UploadStatus, episode: UserEpisode) {
        userEpisodeManager.saveEpisode(uploadStatus: uploadStatus, episode: episode, dbQueue: dbQueue)
    }

    public func saveEpisode(uploadStatus: UploadStatus, uploadTaskId: String?, episode: UserEpisode) {
        userEpisodeManager.saveEpisode(uploadStatus: uploadStatus, uploadTaskId: uploadTaskId, episode: episode, dbQueue: dbQueue)
    }

    public func saveEpisode(uploadStatus: UploadStatus, uploadError: String?, uploadTaskId: String?, episode: UserEpisode) {
        userEpisodeManager.saveEpisode(uploadStatus: uploadStatus, uploadError: uploadError, uploadTaskId: uploadTaskId, episode: episode, dbQueue: dbQueue)
    }

    public func clearUploadTaskId(episode: UserEpisode) {
        userEpisodeManager.clearUploadTaskId(episode: episode, dbQueue: dbQueue)
    }

    public func findUserEpisode(uploadTaskId: String) -> UserEpisode? {
        userEpisodeManager.findBy(uploadTaskId: uploadTaskId, dbQueue: dbQueue)
    }

    public func findUserEpisodesWithUploadStatus(_ status: UploadStatus) -> [UserEpisode] {
        userEpisodeManager.findAllWithUploadStatus(status, dbQueue: dbQueue)
    }

    public func findUserEpisodesWhereNotNull(propertyName: String) -> [UserEpisode] {
        userEpisodeManager.findWhereNotNull(columnName: propertyName, dbQueue: dbQueue)
    }

    public func markImageUploaded(episode: UserEpisode) {
        userEpisodeManager.markEpisodeImageUploaded(episode: episode, dbQueue: dbQueue)
    }

    public func removeOrphanedUserEpisodes() {
        userEpisodeManager.removeOrphaned(dbQueue: dbQueue)
    }

    // MARK: - Playlists

    public func allPlaylists(includeDeleted: Bool) -> [EpisodeFilter] {
        playlistManager.allPlaylists(includeDeleted: includeDeleted, dbQueue: dbQueue)
    }

    public func allSmartPlaylists(includeDeleted: Bool) -> [EpisodeFilter] {
        playlistManager.allSmartPlaylists(includeDeleted: includeDeleted, dbQueue: dbQueue)
    }

    public func allManualPlaylists(includeDeleted: Bool) -> [EpisodeFilter] {
        playlistManager.allManualPlaylists(includeDeleted: includeDeleted, dbQueue: dbQueue)
    }

    public func playlistsCount(includeDeleted: Bool) -> Int {
        playlistManager.count(includeDeleted: includeDeleted, dbQueue: dbQueue)
    }

    public func playlistContainsEpisode(episodeUuid: String, includeDeleted: Bool = false) -> Bool {
        playlistManager.playlistContainsEpisode(episodeUuid: episodeUuid, includeDeleted: includeDeleted, dbQueue: dbQueue)
    }

    public func manualPlaylistUUIDs(for episodeUUID: String) -> [String] {
        playlistManager.manualPlaylistUUIDs(for: episodeUUID, dbQueue: dbQueue)
    }

    public func playlistContainsPodcast(podcastUuid: String, includeDeleted: Bool = false) -> Bool {
        playlistManager.playlistContainsPodcast(podcastUuid: podcastUuid, includeDeleted: includeDeleted, dbQueue: dbQueue)
    }

    public func findPlaylist(uuid: String) -> EpisodeFilter? {
        playlistManager.findBy(uuid: uuid, dbQueue: dbQueue)
    }

    public func episodeCount(for playlist: EpisodeFilter, episodeUuidToAdd: String?) -> Int {
        playlistEpisodeCount(for: playlist, episodeUuidToAdd: episodeUuidToAdd)
    }

    public func playlistEpisodeCount(for playlist: EpisodeFilter, episodeUuidToAdd: String?) -> Int {
        playlistManager.playlistEpisodeCount(clause: .episodeCount, playlist: playlist, episodeUuidToAdd: episodeUuidToAdd, shouldShowArchived: false, dataManager: self, dbQueue: dbQueue)
    }

    public func playlistArchivedEpisodeCount(for playlist: EpisodeFilter, episodeUuidToAdd: String?) -> Int {
        playlistManager.playlistEpisodeCount(clause: .episodeCount, playlist: playlist, episodeUuidToAdd: episodeUuidToAdd, shouldShowArchived: true, dataManager: self, dbQueue: dbQueue)
    }

    public func allPlaylistEpisodeCount(for playlist: EpisodeFilter, episodeUuidToAdd: String?, includingArchivedEpisodes: Bool = false) -> Int {
        playlistManager.playlistEpisodeCount(clause: .allEpisodeCount, playlist: playlist, episodeUuidToAdd: episodeUuidToAdd, shouldShowArchived: includingArchivedEpisodes, dataManager: self, dbQueue: dbQueue)
    }

    public func playlistEpisodes(for playlist: EpisodeFilter, limit: Int? = nil, sortType: PlaylistSort? = nil) -> [Episode] {
        let limit = limit ?? EpisodeDataManager.Constants.Limits.maxPlaylistItems
        let query = PlaylistQueryBuilder.query(
            clause: .episode,
            for: playlist,
            episodeUuidToAdd: nil,
            limit: limit,
            sortType: sortType,
            dataManager: self
        )
        return episodeManager.findPlaylistEpisodesWhere(query: query, arguments: nil, dbQueue: dbQueue)
    }

    public func deleteDeletedPlaylists() {
        playlistManager.deleteDeletedPlaylists(dbQueue: dbQueue)
    }

    public func allUnsyncedPlaylists() -> [EpisodeFilter] {
        playlistManager.allUnsyncedPlaylists(dbQueue: dbQueue)
    }

    public func save(playlist: EpisodeFilter) {
        playlistManager.save(playlist: playlist, dbQueue: dbQueue)
    }

    public func updatePlaylistUpdateDate(for playlist: EpisodeFilter, to date: Date = .now) {
        playlistManager.updatePlaylistUpdateDate(for: playlist, to: date, dbQueue: dbQueue)
    }

    @discardableResult
    public func add(episodes: [Episode], to playlist: EpisodeFilter) -> Bool {
        playlistManager.add(episodes: episodes, to: playlist, dataManager: self, dbQueue: dbQueue)
    }

    public func delete(playlist: EpisodeFilter) {
        playlistManager.delete(playlist: playlist, dbQueue: dbQueue)
    }

    public func markAllPlaylistsSynced() {
        playlistManager.markAllSynced(dbQueue: dbQueue)
    }

    public func markAllPlaylistsUnsynced() {
        playlistManager.markAllUnsynced(dbQueue: dbQueue)
    }

    public func nextSortPositionForPlaylist() -> Int {
        playlistManager.nextSortPositionForPlaylist(dbQueue: dbQueue)
    }

    public func firstSortPositionForPlaylist() -> Int {
        playlistManager.firstSortPositionForPlaylist(dbQueue: dbQueue)
    }

    public func bumpSortPositionForAllPlaylists(adding value: Int = 1) {
        playlistManager.bumpSortPositionForAllPlaylists(adding: value, dbQueue: dbQueue)
    }

    public func updatePosition(playlist: EpisodeFilter, newPosition: Int32) {
        playlistManager.updatePosition(playlist: playlist, newPosition: newPosition, dbQueue: dbQueue)
    }

    // Manual Playlist episode management
    public func moveEpisode(_ episodeUuid: String, in playlist: EpisodeFilter, to index: Int) {
        playlistManager.moveEpisode(episodeUuid, in: playlist, to: index, dbQueue: dbQueue)
    }

    public func deleteEpisodes(_ episodeUuids: [String], from playlist: EpisodeFilter) {
        playlistManager.deleteEpisodes(episodeUuids, from: playlist, dbQueue: dbQueue)
    }

    public func rawDeleteEpisodes(_ episodeUuids: [String], from playlist: EpisodeFilter) {
        playlistManager.rawDeleteEpisodes(episodeUuids, from: playlist, dbQueue: dbQueue)
    }

    public func deleteAllEpisodes(in playlist: EpisodeFilter) {
        playlistManager.deleteAllEpisodes(in: playlist, dbQueue: dbQueue)
    }

    // MARK: - Folders

    public func save(folder: Folder) {
        folderManager.save(folder: folder, dbQueue: dbQueue)
    }

    public func allFolders(includeDeleted: Bool = false) -> [Folder] {
        folderManager.allFolders(includeDeleted: includeDeleted, dbQueue: dbQueue)
    }

    public func findFolder(uuid: String) -> Folder? {
        folderManager.findFolder(uuid: uuid, dbQueue: dbQueue)
    }

    public func topPodcastsUuidInFolder(folder: Folder) -> [String] {
        let topPodcasts = podcastManager.allPodcastsInFolder(folder: folder, dbQueue: dbQueue).map({$0.uuid})
        return topPodcasts
    }

    public func allPodcastsInFolder(folder: Folder) -> [Podcast] {
        podcastManager.allPodcastsInFolder(folder: folder, dbQueue: dbQueue)
    }

    public func countOfPodcastsInFolder(folder: Folder) -> Int {
        podcastManager.countOfPodcastsInFolder(folder: folder, dbQueue: dbQueue)
    }

    public func countOfPodcastsInRootFolder() -> Int {
        podcastManager.countOfPodcastsInFolder(folder: nil, dbQueue: dbQueue)
    }

    public func saveSortOrders(folders: [Folder], syncModified: Int64) {
        folderManager.saveSortOrders(folders: folders, syncModified: syncModified, dbQueue: dbQueue)
    }

    public func updateFolderColor(folderUuid: String, color: Int32, syncModified: Int64) {
        folderManager.updateFolderColor(folderUuid: folderUuid, color: color, syncModified: syncModified, dbQueue: dbQueue)
    }

    public func updateFolderSyncModified(folderUuid: String, syncModified: Int64) {
        folderManager.updateFolderSyncModified(folderUuid: folderUuid, syncModified: syncModified, dbQueue: dbQueue)
    }

    public func delete(folderUuid: String, markAsDeleted: Bool) {
        podcastManager.removeAllPodcastsFromFolder(folderUuid: folderUuid, dbQueue: dbQueue)

        if markAsDeleted {
            folderManager.markFolderAsDeleted(folderUuid: folderUuid, syncModified: TimeFormatter.currentUTCTimeInMillis(), dbQueue: dbQueue)
        } else {
            folderManager.delete(folderUuid: folderUuid, dbQueue: dbQueue)
        }
    }

    public func bulkSetSyncModified(_ syncModified: Int64, onFolders folderUuids: [String]) {
        folderManager.bulkSetSyncModified(syncModified, onFolders: folderUuids, dbQueue: dbQueue)
    }

    public func allUnsyncedFolders() -> [Folder] {
        folderManager.allUnsyncedFolders(dbQueue: dbQueue)
    }

    public func markAllFoldersSynced() {
        folderManager.markAllFoldersSynced(dbQueue: dbQueue)
    }

    public func clearAllFolderInformation() {
        podcastManager.removeAllPodcastsFromAllFolders(dbQueue: dbQueue)
        folderManager.deleteAllFolders(dbQueue: dbQueue)
    }

    public func deleteAllFoldersAndMarkSync() {
        folderManager.markAllFolderAsDeleted(syncModified: TimeFormatter.currentUTCTimeInMillis(), dbQueue: dbQueue)
    }

    // MARK: - Advanced

    public func count(query: String, values: [Any]?) -> Int {
        var count = 0
        dbQueue.read { db in
            do {
                let resultSet = try db.executeQuery(query, values: values)
                if resultSet.next() {
                    count = resultSet.long(forColumnIndex: 0)
                }
            } catch {
                FileLog.shared.addMessage("DataManager.count error: \(error)")
            }
        }

        return count
    }

    // MARK: - Path Related

    public static func pathToDb() -> String {
        let folderPath = pathToDbFolder() as NSString

        return folderPath.appendingPathComponent("podcast_newDB.sqlite3")
    }

    public static func pathToDbBackup() -> String {
        let folderPath = pathToDbFolder() as NSString

        return folderPath.appendingPathComponent("podcast_newDB_backup.sqlite3")
    }

    /// The database file plus its WAL/SHM sidecars — the full on-disk file set.
    public static func databaseFilePaths() -> [String] {
        let dbPath = pathToDb()
        return [dbPath, "\(dbPath)-wal", "\(dbPath)-shm"]
    }

    private static func pathToDbFolder() -> String {
        #if os(tvOS)
        //tvOS does not allow the use of the application support or documents directory on a real device so we need to use the caches directory.
        let typeOfDirectory: FileManager.SearchPathDirectory = .cachesDirectory
        #else
        let typeOfDirectory: FileManager.SearchPathDirectory = .applicationSupportDirectory
        #endif
        let documentsPath = NSSearchPathForDirectoriesInDomains(typeOfDirectory, .userDomainMask, true).last as NSString?
        let mainFolder = documentsPath?.appendingPathComponent("Pocket Casts")

        return mainFolder!
    }

    private static func ensureFolderExists(forDatabaseAt path: String) {
        do {
            let folderPath = (path as NSString).deletingLastPathComponent
            try FileManager.default.createDirectory(atPath: folderPath, withIntermediateDirectories: true, attributes: nil)
        } catch {
            FileLog.shared.addMessage("Unable to create database folder: \(error)")
        }
    }

    // MARK: - Push Notification

    public func setPushDefaultForNewPodcast(_ podcast: Podcast) {
        // if all the podcasts the user currently has are auto download, set this one to be as well
        let pushOnQuery = "SELECT COUNT(*) FROM \(DataManager.podcastTableName) WHERE subscribed = 1 AND pushEnabled = 1"
        let totalQuery = "SELECT COUNT(*) FROM \(DataManager.podcastTableName) WHERE subscribed = 1"

        let pushOnCount = count(query: pushOnQuery, values: nil)
        let totalCount = (count(query: totalQuery, values: nil) - 1) // -1 because the podcast we're currently adding could be returned by this query
        if totalCount > 0, pushOnCount >= totalCount {
            podcast.pushEnabled = true
        } else {
            podcast.pushEnabled = false
        }

        save(podcast: podcast)
    }

    public func pushEnabledPodcastsCount() -> Int {
        count(query: "SELECT COUNT(*) FROM \(DataManager.podcastTableName) WHERE pushEnabled = 1 AND subscribed = 1", values: nil)
    }

    // MARK: - Up Next History Manager

    public func snapshotUpNext() {
        upNextHistoryManager.snapshot(dbQueue: dbQueue)
    }

    public func upNextHistoryEntries() -> [UpNextHistoryManager.UpNextHistoryEntry] {
        upNextHistoryManager.entries(dbQueue: dbQueue)
    }

    public func upNextHistoryEpisodes(entry: Date) -> [String] {
        upNextHistoryManager.episodes(entry: entry, dbQueue: dbQueue)
    }

    // MARK: - Folders History

    public func snapshot(podcastsAndFolders: [String: String]) {
        folderHistoryManager.snapshot(podcastsAndFolders: podcastsAndFolders, dbQueue: dbQueue)
    }

    public func foldersHistoryEntries() -> [FolderHistoryManager.PodcastFoldersHistoryEntry] {
        folderHistoryManager.entries(dbQueue: dbQueue)
    }

    public func folderHistory(entry: Date) -> [String: String] {
        folderHistoryManager.podcastsAndFolders(entry: entry, dbQueue: dbQueue)
    }
}

// MARK: - Ghost Episode Cleanup

public extension DataManager {
    func findGhostEpisodes() -> [Episode] {
        episodeManager.findGhostEpisodes(dbQueue)
    }

    func deleteGhostsEpisodes(uuids: [String]) {
        dbQueue.write { db in
            let query = "DELETE FROM \(Self.episodeTableName) WHERE uuid IN (\(uuids.joined(separator: ",")))"

            try? db.executeUpdate(query, values: nil)
        }
    }
}

// MARK: - Orphaned Episode Cleanup

public extension DataManager {
    func findOrphanedEpisodes() -> [Episode] {
        episodeManager.findOrphanedEpisodes(dbQueue)
    }

    /// Deletes episode rows by internal id (not uuid), so a duplicate "live" row sharing the same uuid is left untouched.
    func deleteOrphanedEpisodes(ids: [Int64]) {
        episodeManager.deleteOrphanedEpisodes(ids: ids, dbQueue: dbQueue)
    }

    func reconcileOrphanedEpisode(survivorId: Int64, realPodcastId: Int64, idsToDelete: [Int64]) {
        episodeManager.reconcileOrphanedEpisode(survivorId: survivorId, realPodcastId: realPodcastId, idsToDelete: idsToDelete, dbQueue: dbQueue)
    }
}

// MARK: - Playback stats

public extension DataManager {
    func playbackPodcastStats(in year: Int) -> [PlaybackPodcastStats] {
        playbackStatsManager.podcastStats(in: year, dbQueue: dbQueue)
    }

    func playbackMonthlySeconds(in year: Int) -> [Double] {
        playbackStatsManager.monthlySeconds(in: year, dbQueue: dbQueue)
    }

    func playbackEpisodesStartedAndCompleted(in year: Int) -> (started: Int, completed: Int) {
        playbackStatsManager.episodesStartedAndCompleted(in: year, dbQueue: dbQueue)
    }
}

// MARK: - End of Year stats

public extension DataManager {
    func isEligibleForEndOfYearStories(in year: Int) -> Bool {
        endOfYearManager.isEligible(in: year, dbQueue: dbQueue)
    }

    func isFullListeningHistory(in year: Int) -> Bool {
        endOfYearManager.isFullListeningHistory(in: year, dbQueue: dbQueue)
    }

    func numberOfEpisodes(year: Int) -> Int {
        endOfYearManager.numberOfEpisodes(year: year, dbQueue: dbQueue)
    }

    func listeningTime(in year: Int) -> Double? {
        endOfYearManager.listeningTime(in: year, dbQueue: dbQueue)
    }

    func listenedCategories(in year: Int) -> [ListenedCategory] {
        endOfYearManager.listenedCategories(in: year, dbQueue: dbQueue)
    }

    func listenedNumbers(in year: Int) -> ListenedNumbers {
        endOfYearManager.listenedNumbers(in: year, dbQueue: dbQueue)
    }

    func topPodcasts(in year: Int, limit: Int = 5) -> [TopPodcast] {
        endOfYearManager.topPodcasts(in: year, dbQueue: dbQueue, limit: limit)
    }

    func longestEpisode(in year: Int) -> Episode? {
        endOfYearManager.longestEpisode(in: year, dbQueue: dbQueue)
    }

    func episodesThatExist(year: Int, uuids: [String]) -> [String] {
        endOfYearManager.episodesThatExist(year: year, dbQueue: dbQueue, uuids: uuids)
    }

    func yearOverYearListeningTime(in year: Int) -> YearOverYearListeningTime {
        endOfYearManager.yearOverYearListeningTime(in: year, dbQueue: dbQueue)
    }

    func episodesStartedAndCompleted(in year: Int) -> EpisodesStartedAndCompleted {
        endOfYearManager.episodesStartedAndCompleted(in: year, dbQueue: dbQueue)
    }

    func summarizedRatings(in year: Int) -> [UInt32: Int]? {
        endOfYearManager.summarizedRatings(in: year)
    }
}

// MARK: - GRDB: Opening the database

extension DataManager {
    /// Opens the database at `path` and creates a DataManager for it.
    /// - Throws: The error GRDB returns when the database can't be opened.
    public static func open(path: String = pathToDb(), logger: ErrorLogger?) throws -> DataManager {
        ensureFolderExists(forDatabaseAt: path)
        let pool = try DatabasePool(path: path, configuration: .pocketCasts)
        setDatabaseFileProtectionToNone(at: path)
        return DataManager(dbQueue: GRDBQueue(dbPool: pool, logger: logger), logger: logger)
    }
}

extension Configuration {
    /// The configuration of the app's database: a 10-second busy timeout and, in debug builds, optional SQL tracing.
    static var pocketCasts: Configuration {
        var config = Configuration()
        config.busyMode = .timeout(10)
#if DEBUG
        // Launch with `-PCSQLTracing` (Edit Scheme ▸ Run ▸ Arguments, off by default) to log
        // every SQL statement with its arguments to the unified logging system.
        // Filter with `subsystem:<bundle id> category:SQL`.
        if ProcessInfo.processInfo.arguments.contains("-PCSQLTracing") {
            let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "PocketCasts", category: "SQL")
            config.publicStatementArguments = true
            config.prepareDatabase { db in
                db.trace(options: .statement) { event in
                    logger.debug("\(event, privacy: .public)")
                }
            }
        }
#endif
        return config
    }
}

// MARK: - GRDB: Database protection

extension DataManager {
    // This is the implementation of SQLITE_OPEN_FILEPROTECTION_NONE
    // for GRDB, which we need to handle manually.
    static func setDatabaseFileProtectionToNone(at dbPath: String) {
        let fileManager = FileManager.default
        if fileManager.fileExists(atPath: dbPath) {
            if let attributes = try? fileManager.attributesOfItem(atPath: dbPath),
               let currentProtection = attributes[.protectionKey] as? FileProtectionType,
               currentProtection != .none {
                // Only set the attribute if it's not already .none
                try? fileManager.setAttributes([.protectionKey: FileProtectionType.none], ofItemAtPath: dbPath)
            }
        }
    }
}

// MARK: - GRDB: Database corruption

extension DataManager {
    public func copyAllData() {
        guard let sourceDbQueue = try? DatabaseQueue(path: DataManager.pathToDbBackup()) else {
            return
        }

        let destinationDbQueue = dbQueue.dbPool

        // Fetch all table names (excluding SQLite internal tables and SJEpisode)
        let tableNames: [String]? = try? sourceDbQueue.read { db in
            try? String.fetchAll(db,
                sql: """
                SELECT name FROM sqlite_master
                WHERE type = 'table' AND name NOT LIKE 'sqlite_%' AND name NOT LIKE 'SJEpisode'
                """)
        }

        for tableName in tableNames ?? [] {
            try? sourceDbQueue.read { sourceDb in
                // Fetch first row to get column names
                let previewCursor = try Row.fetchCursor(sourceDb, sql: "SELECT * FROM \(tableName.quotedDatabaseIdentifier)")
                guard let firstRow = try previewCursor.next() else { return }
                let columnNames = firstRow.columnNames

                // Re-create the cursor to read all rows again
                let rowCursor = try Row.fetchCursor(sourceDb, sql: "SELECT * FROM \(tableName.quotedDatabaseIdentifier)")

                // Prepare insert SQL
                let columnsList = columnNames.map { $0.quotedDatabaseIdentifier }.joined(separator: ", ")
                let placeholders = Array(repeating: "?", count: columnNames.count).joined(separator: ", ")
                let insertSQL = "INSERT OR REPLACE INTO \(tableName.quotedDatabaseIdentifier) (\(columnsList)) VALUES (\(placeholders))"

                try? destinationDbQueue.write { destDb in
                    while let row = try rowCursor.next() {
                        // Any podcast we copy we set lastUpdateddAt to nil so all episodes are fetch
                        let values: [DatabaseValueConvertible?] = columnNames.map { columnName in
                            if tableName == "SJPodcast" && columnName == "lastUpdatedAt" {
                                return nil
                            } else {
                                return row[columnName]
                            }
                        }

                        try? destDb.execute(sql: insertSQL, arguments: StatementArguments(values))
                    }
                }
            }
        }

        try? sourceDbQueue.close()
    }
}

// MARK: - Full data wipe

extension DataManager {
    /// Deletes every row from every table, leaving the schema and the live database connection
    /// intact so objects already holding a `DataManager` reference keep working. Used by tvOS
    /// logout; a later login repopulates the database via a full sync.
    public func deleteAllData() {
        do {
            try dbQueue.dbPool.write { db in
                let tableNames = try String.fetchAll(db, sql: "SELECT name FROM sqlite_master WHERE type = 'table' AND name NOT LIKE 'sqlite_%'")
                for tableName in tableNames {
                    try db.execute(sql: "DELETE FROM \(tableName.quotedDatabaseIdentifier)")
                }
            }
        } catch {
            FileLog.shared.addMessage("DataManager.deleteAllData failed: \(error)")
        }

        setupInMemoryCaches()
    }
}
