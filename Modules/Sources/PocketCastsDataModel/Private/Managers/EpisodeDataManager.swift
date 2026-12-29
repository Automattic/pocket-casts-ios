import PocketCastsUtils
import Foundation
import GRDB

class EpisodeDataManager {
    enum Constants {
        enum Limits {
            static let maxPlaylistItems = 1000
            /// How many episodes `insertMissing` saves in one write
            static let insertMissingChunkSize = 100
        }
    }

    private static let sequentialEpisodeIdsKey = "SequentialEpisodeIds"

    /// `true` if the database was created by a version that gives new episodes sequential IDs and the flag is on
    private let givesSequentialIds: Bool
    private var largestEpisodeId: Int64 = 0

    init(databaseWasCreated: Bool, userDefaults: UserDefaults) {
        if databaseWasCreated {
            userDefaults.set(true, forKey: Self.sequentialEpisodeIdsKey)
        }
        givesSequentialIds = userDefaults.bool(forKey: Self.sequentialEpisodeIdsKey) && FeatureFlag.sequentialEpisodeIds.enabled
    }

    func setup(dbQueue: GRDBQueue) {
        guard givesSequentialIds else { return }

        do {
            try dbQueue.dbPool.writeWithoutTransaction { db in
                try rememberLargestEpisodeId(in: db)
            }
        } catch {
            FileLog.shared.addMessage("EpisodeDataManager.setup error: \(error)")
        }
    }

    // MARK: - Query

    func findBy(uuid: String, dbQueue: GRDBQueue) -> Episode? {
        loadSingle(query: "SELECT * from \(DataManager.episodeTableName) WHERE uuid = ?", values: [uuid], dbQueue: dbQueue)
    }

    func findWhere(customWhere: String, arguments: [Any]?, dbQueue: GRDBQueue) -> Episode? {
        loadSingle(query: "SELECT * from \(DataManager.episodeTableName) WHERE \(customWhere)", values: arguments, dbQueue: dbQueue)
    }

    func findPlayedEpisodes(uuids: [String], dbQueue: GRDBQueue) -> [String] {
        let list = uuids.map { "'\($0)'" }.joined(separator: ",")

        let query = """
        SELECT * from \(DataManager.episodeTableName)
        WHERE uuid IN (\(list))
        AND playingStatus = ?
        LIMIT \(uuids.count)
        """

        return loadUuids(query: query, values: [PlayingStatus.completed.rawValue], dbQueue: dbQueue)
    }

    func findMatchingEpisodes(uuids: [String], dbQueue: GRDBQueue) -> [String] {
        let list = uuids.map { "'\($0)'" }.joined(separator: ",")

        let query = """
        SELECT uuid from \(DataManager.episodeTableName)
        WHERE uuid IN (\(list))
        LIMIT \(uuids.count)
        """

        return loadUuids(query: query, values: nil, dbQueue: dbQueue)
    }

    private func loadUuids(query: String, values: [Any]?, dbQueue: GRDBQueue, function: String = #function) -> [String] {
        var uuids = [String]()
        dbQueue.read { db in
            do {
                let resultSet = try db.executeQuery(query, values: values)

                while resultSet.next() {
                    uuids.append(DBUtils.nonNilStringFromColumn(resultSet: resultSet, columnName: "uuid"))
                }
            } catch {
                FileLog.shared.addMessage("EpisodeDataManager.\(function) error: \(error)")
            }
        }

        return uuids
    }

    func findPlayedEpisodesCount(podcastId: Int64, dbQueue: GRDBQueue) async -> Int {
        count(where: "podcast_id = ? AND playedUpTo > (duration / 2)", values: [podcastId], dbQueue: dbQueue)
    }

    func downloadedEpisodeExists(uuid: String, dbQueue: GRDBQueue) -> Bool {
        var found = false
        dbQueue.read { db in
            do {
                let resultSet = try db.executeQuery("SELECT id from \(DataManager.episodeTableName) WHERE episodeStatus = ? AND uuid = ?", values: [DownloadStatus.downloaded.rawValue, uuid])

                if resultSet.next() {
                    found = true
                }
            } catch {
                FileLog.shared.addMessage("EpisodeDataManager.downloadedEpisodeExists error: \(error)")
            }
        }

        return found
    }

    func findBy(downloadTaskId: String, dbQueue: GRDBQueue) -> Episode? {
        loadSingle(query: "SELECT * from \(DataManager.episodeTableName) WHERE downloadTaskId = ?", values: [downloadTaskId], dbQueue: dbQueue)
    }

    func findWhereNotNull(columnName: String, dbQueue: GRDBQueue) -> [Episode] {
        loadMultiple(query: "SELECT * from \(DataManager.episodeTableName) WHERE \(columnName) IS NOT NULL", values: nil, dbQueue: dbQueue)
    }

    func findEpisodesAndPodcastsWhere(customWhere: String, listenedTo: Bool, dbQueue: GRDBQueue) -> [Episode] {
        let listenedToQuery: String = """
        lastPlaybackInteractionDate IS NOT NULL
        AND lastPlaybackInteractionDate > 0
        AND
        """
        let query = """
        SELECT episode.* FROM \(DataManager.episodeTableName) episode
        LEFT JOIN \(DataManager.podcastTableName) podcast ON episode.podcast_id = podcast.id
        WHERE
        \(listenedTo ? listenedToQuery : "")
        (UPPER(episode.title) LIKE '%' || UPPER(?) || '%'  ESCAPE '\\'
         OR UPPER(podcast.title) LIKE '%' || UPPER(?) || '%'  ESCAPE '\\')
        ORDER BY lastPlaybackInteractionDate DESC LIMIT 1000
        """
        return loadMultiple(query: query, values: [customWhere, customWhere], dbQueue: dbQueue)
    }

    func findEpisodesWhere(customWhere: String, arguments: [Any]?, dbQueue: GRDBQueue) -> [Episode] {
        loadMultiple(query: "SELECT * from \(DataManager.episodeTableName) WHERE \(customWhere)", values: arguments, dbQueue: dbQueue)
    }

    func findEpisodes(with term: String, podcastUUID: String, dbQueue: GRDBQueue) -> [Episode] {
        let escapedSearch = term.escapeLike(escapeChar: "\\")
        let query = """
        (UPPER(title) LIKE '%' || UPPER(?) || '%'  ESCAPE '\\' AND
        podcastUuid = ? AND wasDeleted = 0)
        ORDER BY publishedDate DESC, addedDate DESC
        """

        return findEpisodesWhere(customWhere: query, arguments: [escapedSearch, podcastUUID], dbQueue: dbQueue)
    }

    func findPlaylistEpisodesWhere(query: String, arguments: [Any]?, dbQueue: GRDBQueue) -> [Episode] {
        loadMultiple(query: query, values: arguments, dbQueue: dbQueue)
    }

    func unsyncedEpisodes(limit: Int, dbQueue: GRDBQueue) -> [Episode] {
        loadMultiple(query: Self.unsyncedEpisodesQuery(limit: limit), values: nil, dbQueue: dbQueue)
    }

    static func unsyncedEpisodesQuery(limit: Int) -> String {
        let unsyncedIds = "SELECT id FROM \(DataManager.episodeTableName) WHERE playingStatusModified > 0 OR playedUpToModified > 0 OR durationModified > 0 OR keepEpisodeModified > 0 OR archivedModified > 0"
        return "SELECT * FROM \(DataManager.episodeTableName) WHERE id IN (\(unsyncedIds)) ORDER BY publishedDate DESC, addedDate DESC LIMIT \(limit)"
    }

    func allEpisodes(forPodcastId id: Int64, dbQueue: GRDBQueue) -> [Episode] {
        loadMultiple(query: "SELECT * from \(DataManager.episodeTableName) WHERE podcast_id = ? AND wasDeleted = 0", values: [id], dbQueue: dbQueue)
    }

    func episodesWithListenHistory(limit: Int, dbQueue: GRDBQueue) -> [Episode] {
        loadMultiple(query: "SELECT * from \(DataManager.episodeTableName) WHERE lastPlaybackInteractionDate IS NOT NULL AND lastPlaybackInteractionDate > 0 ORDER BY lastPlaybackInteractionDate DESC LIMIT \(limit)", values: nil, dbQueue: dbQueue)
    }

    /// Returns daily listening totals as `[dateString: totalSeconds]` for the past N days.
    /// Date strings are formatted as "yyyy-MM-dd" in the device's local timezone.
    func dailyListeningTime(forLast days: Int, dbQueue: GRDBQueue) -> [String: Double] {
        var result: [String: Double] = [:]

        dbQueue.read { db in
            do {
                let query = """
                    SELECT date(lastPlaybackInteractionDate, 'unixepoch', 'localtime') as listenDate,
                           SUM(playedUpTo) as totalTime
                    FROM \(DataManager.episodeTableName)
                    WHERE lastPlaybackInteractionDate IS NOT NULL
                      AND lastPlaybackInteractionDate >= strftime('%s', 'now', '-\(days) days')
                    GROUP BY listenDate
                    ORDER BY listenDate ASC
                    """
                let resultSet = try db.executeQuery(query, values: nil)

                while resultSet.next() {
                    if let day = resultSet.string(forColumn: "listenDate") {
                        result[day] = resultSet.double(forColumn: "totalTime")
                    }
                }
            } catch {
                FileLog.shared.addMessage("EpisodeDataManager.dailyListeningTime error: \(error)")
            }
        }

        return result
    }

    func findLatestEpisode(podcast: Podcast, dbQueue: GRDBQueue) -> Episode? {
        loadSingle(query: "SELECT * from \(DataManager.episodeTableName) WHERE podcast_id = ? AND wasDeleted = 0 ORDER BY publishedDate DESC, addedDate DESC LIMIT 1", values: [podcast.id], dbQueue: dbQueue)
    }

    func findLatestEpisodes(podcast: Podcast, limit: Int, dbQueue: GRDBQueue) -> [Episode] {
        loadMultiple(query: "SELECT * from \(DataManager.episodeTableName) WHERE podcast_id = ? AND wasDeleted = 0 ORDER BY publishedDate DESC, addedDate DESC LIMIT ?", values: [podcast.id, limit], dbQueue: dbQueue)
    }

    func findNewReleaseEpisodes(limit: Int, dbQueue: GRDBQueue) -> [Episode] {
        findNewReleaseEpisodes(where: "1", values: [], limit: limit, dbQueue: dbQueue)
    }

    func findNewVideoReleaseEpisodes(limit: Int, dbQueue: GRDBQueue) -> [Episode] {
        findNewReleaseEpisodes(where: "(episode.fileType = ? OR (episode.hlsUrl IS NOT NULL))", values: ["video/mp4"], limit: limit, dbQueue: dbQueue)
    }

    private func findNewReleaseEpisodes(where condition: String, values: [Any], limit: Int, dbQueue: GRDBQueue) -> [Episode] {
        let twoWeeksInSeconds: TimeInterval = 14 * 24 * 60 * 60
        let twoWeeksAgo = Date(timeIntervalSinceNow: -twoWeeksInSeconds).timeIntervalSince1970
        let query = """
        SELECT episode.* FROM \(DataManager.episodeTableName) episode
        JOIN \(DataManager.podcastTableName) podcast ON episode.podcast_id = podcast.id
        WHERE podcast.subscribed = 1
        AND episode.playingStatus = \(PlayingStatus.notPlayed.rawValue)
        AND episode.wasDeleted = 0
        AND episode.archived = 0
        AND episode.publishedDate > ?
        AND \(condition)
        ORDER BY episode.publishedDate DESC, episode.addedDate DESC
        LIMIT ?
        """
        return loadMultiple(query: query, values: [twoWeeksAgo] + values + [limit], dbQueue: dbQueue)
    }

    func allUpNextEpisodes(dbQueue: GRDBQueue) -> [Episode] {
        let upNextTableName = DataManager.playlistEpisodeTableName
        let episodeTableName = DataManager.episodeTableName

        return loadMultiple(
            query: """
            SELECT \(episodeTableName).*
            FROM \(upNextTableName)
            JOIN \(episodeTableName)
            ON \(episodeTableName).uuid = \(upNextTableName).episodeUuid
            WHERE \(upNextTableName).playlist_id = ?
            ORDER BY \(upNextTableName).episodePosition ASC
            """,
            values: [UpNextDataManager.upNextPlaylistId],
            dbQueue: dbQueue
        )
    }

    func allUpNextEpisodes(from uuids: [String], dbQueue: GRDBQueue) -> [Episode] {
        let placeholders = uuids.map { "'\($0)'" }.joined(separator: ", ")
        let upNextTableName = DataManager.playlistEpisodeTableName
        let episodeTableName = DataManager.episodeTableName
        return loadMultiple(
            query: """
            SELECT DISTINCT \(episodeTableName).*
            FROM \(upNextTableName)
            JOIN \(episodeTableName)
            ON \(episodeTableName).uuid = \(upNextTableName).episodeUuid
            WHERE \(episodeTableName).uuid IN (\(placeholders))
            ORDER BY \(upNextTableName).episodePosition ASC
            """,
            values: nil,
            dbQueue: dbQueue
        )
    }

    private func loadSingle(query: String, values: [Any]?, dbQueue: GRDBQueue) -> Episode? {
        var episode: Episode?
        dbQueue.read { db in
            do {
                let resultSet = try db.executeQuery(query, values: values)

                if resultSet.next() {
                    episode = self.createEpisodeFrom(resultSet: resultSet)
                }
            } catch {
                FileLog.shared.addMessage("EpisodeDataManager.loadSingle error: \(error)")
            }
        }

        return episode
    }

    private func loadMultiple(query: String, values: [Any]?, dbQueue: GRDBQueue) -> [Episode] {
        var episodes = [Episode]()
        dbQueue.read { db in
            do {
                let resultSet = try db.executeQuery(query, values: values)

                while resultSet.next() {
                    if let episode = self.createEpisodeFrom(resultSet: resultSet) {
                        episodes.append(episode)
                    }
                }
            } catch {
                FileLog.shared.addMessage("EpisodeDataManager.loadMultiple Episode error: \(error)")
            }
        }

        return episodes
    }

    func downloadedEpisodeCount(dbQueue: GRDBQueue) -> Int {
        count(where: "episodeStatus = \(DownloadStatus.downloaded.rawValue)", dbQueue: dbQueue)
    }

    func failedDownloadEpisodeCount(dbQueue: GRDBQueue) -> Int {
        count(where: "episodeStatus = \(DownloadStatus.downloadFailed.rawValue)", dbQueue: dbQueue)
    }

    private func count(where condition: String, values: [Any]? = nil, dbQueue: GRDBQueue, function: String = #function) -> Int {
        var count = 0
        dbQueue.read { db in
            do {
                let resultSet = try db.executeQuery("SELECT COUNT(*) as Count from \(DataManager.episodeTableName) WHERE \(condition)", values: values)

                if resultSet.next() {
                    count = Int(resultSet.int(forColumn: "Count"))
                }
            } catch {
                FileLog.shared.addMessage("EpisodeDataManager.\(function) error: \(error)")
            }
        }

        return count
    }

    func failedDownloadFirstDate(dbQueue: GRDBQueue, sortOrder: SortOrder) -> Date? {
        let orderDirection = sortOrder == .forward ? "DESC" : "ASC"
        var date: Date?
        let query = "SELECT * from \(DataManager.episodeTableName) WHERE episodeStatus = \(DownloadStatus.downloadFailed.rawValue) AND lastDownloadAttemptDate IS NOT NULL ORDER BY lastDownloadAttemptDate \(orderDirection) LIMIT 1"
        dbQueue.read { db in
            do {
                let resultSet = try db.executeQuery(query, values: nil)

                if resultSet.next() {
                    date = resultSet.date(forColumn: "lastDownloadAttemptDate")
                }
            } catch {
                logError(error: error)
            }
        }

        return date
    }

    func logError(error: Error, callingFile: String = #file, callingFunction: String = #function) {
        FileLog.shared.addMessage("\((callingFile.components(separatedBy: "/").last ?? "").components(separatedBy: ".").first ?? "").\(callingFunction) error: \(error)")
    }

    // MARK: - Updates

    func saveIfNotModified(starred: Bool, episodeUuid: String, dbQueue: GRDBQueue) -> Bool {
        if !starred {
            saveEpisode(starredModified: 0, episodeUuid: episodeUuid, dbQueue: dbQueue)
        }
        return saveFieldIfNotModified(fieldName: "keepEpisode", modifiedFieldName: "keepEpisodeModified", value: starred, episodeUuid: episodeUuid, dbQueue: dbQueue)
    }

    func saveIfNotModified(archived: Bool, episodeUuid: String, dbQueue: GRDBQueue) -> Bool {
        saveFieldIfNotModified(fieldName: "archived", modifiedFieldName: "archivedModified", value: archived, episodeUuid: episodeUuid, dbQueue: dbQueue)
    }

    func saveIfNotModified(playingStatus: PlayingStatus, episodeUuid: String, dbQueue: GRDBQueue) -> Bool {
        saveFieldIfNotModified(fieldName: "playingStatus", modifiedFieldName: "playingStatusModified", value: playingStatus.rawValue, episodeUuid: episodeUuid, dbQueue: dbQueue)
    }

    func saveIfNotModified(chapters: String, remoteModified: Int64, episodeUuid: String, dbQueue: GRDBQueue) -> Bool {
        saveFieldIfNotModified(fieldName: "deselectedChapters", modifiedFieldName: "deselectedChaptersModified", value: chapters, remoteModified: remoteModified, episodeUuid: episodeUuid, dbQueue: dbQueue)
    }

    func save(episode: Episode, dbQueue: GRDBQueue) {
        do {
            try dbQueue.dbPool.write { db in
                try insertOrSave(episode, in: db)
            }
        } catch {
            FileLog.shared.addMessage("EpisodeDataManager.save Episode error: \(error)")
        }
    }

    func bulkSave(episodes: [Episode], dbQueue: GRDBQueue) {
        do {
            try dbQueue.dbPool.write { db in
                for episode in episodes {
                    try insertOrSave(episode, in: db)
                }
            }
        } catch {
            FileLog.shared.addMessage("EpisodeDataManager.bulkSave error: \(error)")
        }
    }

    func insertMissing(episodes: [Episode], dbQueue: GRDBQueue) {
        // One write per chunk, so other writes wait for one chunk at most instead of the whole list
        for chunk in episodes.chunked(into: Constants.Limits.insertMissingChunkSize) {
            do {
                try dbQueue.dbPool.write { db in
                    let exists = try db.cachedStatement(sql: "SELECT EXISTS(SELECT 1 FROM \(DataManager.episodeTableName) WHERE uuid = ?)")
                    for episode in chunk {
                        if try Bool.fetchOne(exists, arguments: [episode.uuid]) == true { continue }
                        do {
                            episode.id = try newEpisodeId(in: db)
                            try episode.insert(db)
                        } catch {
                            episode.id = 0
                            FileLog.shared.addMessage("EpisodeDataManager.insertMissing error for \(episode.uuid): \(error)")
                        }
                    }
                }
            } catch {
                FileLog.shared.addMessage("EpisodeDataManager.insertMissing error: \(error)")
            }
        }
    }

    private func insertOrSave(_ episode: Episode, in db: Database) throws {
        if episode.id == 0 {
            episode.id = try newEpisodeId(in: db)
            try episode.insert(db)
        } else {
            try episode.save(db)
        }
    }

    private func newEpisodeId(in db: Database) throws -> Int64 {
        guard givesSequentialIds else {
            return DBUtils.generateUniqueId()
        }

        try rememberLargestEpisodeId(in: db)
        guard largestEpisodeId < Int64.max else {
            return DBUtils.generateUniqueId()
        }

        largestEpisodeId += 1
        return largestEpisodeId
    }

    private func rememberLargestEpisodeId(in db: Database) throws {
        let maxId = try Int64.fetchOne(db.cachedStatement(sql: "SELECT MAX(id) FROM \(DataManager.episodeTableName)")) ?? 0
        largestEpisodeId = max(largestEpisodeId, maxId)
    }

    func bulkSetStarred(starred: Bool, episodes: [Episode], updateSyncFlag: Bool, dbQueue: GRDBQueue) {
        if episodes.isEmpty { return }

        dbQueue.write { db in
            let firstModified = DBUtils.currentUTCTimeInMillis() + Int64(episodes.count) - 1
            for (index, episode) in episodes.enumerated() {
                if episode.keepEpisode == starred { continue }

                let modified = firstModified - Int64(index)
                var changes: [ColumnChange] = [("keepEpisode", starred), ("starredModified", starred ? modified : 0)]
                if updateSyncFlag {
                    changes.append(("keepEpisodeModified", modified))
                }
                try db.update(DataManager.episodeTableName, uuid: episode.uuid, changes: changes)
            }
        }
    }

    func bulkUserFileDelete(episodes: [Episode], dbQueue: GRDBQueue) {
        dbQueue.bulkUpdate(episodes, in: DataManager.episodeTableName) { $0.changesToDeleteFile() }
    }

    func saveFileType(episode: Episode, fileType: String, dbQueue: GRDBQueue) {
        episode.fileType = fileType
        save(fieldName: "fileType", value: fileType, episodeId: episode.id, dbQueue: dbQueue)
    }

    func saveContentType(episode: Episode, contentType: String, dbQueue: GRDBQueue) {
        episode.contentType = contentType
        save(fieldName: "contentType", value: contentType, episodeId: episode.id, dbQueue: dbQueue)
    }

    func saveFileSize(episode: Episode, fileSize: Int64, dbQueue: GRDBQueue) {
        episode.sizeInBytes = fileSize
        save(fieldName: "sizeInBytes", value: fileSize, episodeId: episode.id, dbQueue: dbQueue)
    }

    func saveBulkEpisodeSyncInfo(episodes: [EpisodeBasicData], dbQueue: GRDBQueue) {
        if episodes.isEmpty { return }

        dbQueue.write { db in
            for episode in episodes {
                guard let uuid = episode.uuid else { continue }

                var changes = [ColumnChange]()
                if let duration = episode.duration, duration > 0 {
                    changes.append(("duration", duration))
                }

                // Only save a recognized status, so an unknown or zero value never overwrites the one stored locally
                if let playingStatus = episode.playingStatus, let status = PlayingStatus(rawValue: Int32(playingStatus)) {
                    changes.append(("playingStatus", status.rawValue))
                }

                if let playedUpTo = episode.playedUpTo, playedUpTo > 0 {
                    changes.append(("playedUpTo", playedUpTo))
                }
                if let isArchived = episode.isArchived {
                    changes.append(("archived", isArchived))

                    changes.append(("lastArchiveInteractionDate", Date()))
                }
                if let starred = episode.starred {
                    changes.append(("keepEpisode", starred))
                }
                if let deselectedChapters = episode.deselectedChapters {
                    changes.append(("deselectedChapters", deselectedChapters))
                }
                try db.update(DataManager.episodeTableName, uuid: uuid, changes: changes)
            }
        }
    }

    func saveFrameCount(episodeId: Int64, frameCount: Int64, dbQueue: GRDBQueue) {
        save(fieldName: "cachedFrameCount", value: frameCount, episodeId: episodeId, dbQueue: dbQueue)
    }

    func findFrameCount(episodeId: Int64, dbQueue: GRDBQueue) -> Int64 {
        var frameCount = 0 as Int64

        dbQueue.read { db in
            do {
                let resultSet = try db.executeQuery("SELECT cachedFrameCount from \(DataManager.episodeTableName) WHERE id = ?", values: [episodeId])

                if resultSet.next() {
                    frameCount = resultSet.longLongInt(forColumn: "cachedFrameCount")
                }
            } catch {
                FileLog.shared.addMessage("EpisodeDataManager.findFrameCount error: \(error)")
            }
        }

        return frameCount
    }

    func saveEpisode(playbackError: String?, episode: Episode, dbQueue: GRDBQueue) {
        episode.playbackErrorDetails = playbackError
        save(fieldName: "playbackErrorDetails", value: DBUtils.replaceNilWithNull(value: episode.playbackErrorDetails), episodeId: episode.id, dbQueue: dbQueue)
    }

    func saveEpisode(playedUpTo: Double, episode: Episode, updateSyncFlag: Bool, dbQueue: GRDBQueue) {
        episode.playedUpTo = playedUpTo
        var fields = ["playedUpTo"]
        var values = [episode.playedUpTo] as [Any]

        if updateSyncFlag {
            episode.playedUpToModified = DBUtils.currentUTCTimeInMillis()
            fields.append("playedUpToModified")
            values.append(episode.playedUpToModified)
        }
        values.append(episode.id)

        save(fields: fields, values: values, dbQueue: dbQueue)
    }

    func updateEpisodePlaybackInteractionDate(episode: Episode, dbQueue: GRDBQueue) {
        let now = Date()
        let syncStatus = SyncStatus.notSynced.rawValue
        episode.lastPlaybackInteractionDate = now
        episode.lastPlaybackInteractionSyncStatus = syncStatus
        let fields = ["lastPlaybackInteractionDate", "lastPlaybackInteractionSyncStatus"]
        let values = [now, syncStatus, episode.id] as [Any]
        FileLog.shared.console("[Episode Save] Episode id \(episode.id) - title: \(episode.title ?? "no title")")
        save(fields: fields, values: values, dbQueue: dbQueue)
    }

    func clearEpisodePlaybackInteractionDate(episodeUuid: String, dbQueue: GRDBQueue) {
        save(fieldName: "lastPlaybackInteractionDate", value: NSNull(), episodeUuid: episodeUuid, dbQueue: dbQueue)
    }

    func setEpisodePlaybackInteractionDate(interactionDate: Date, episodeUuid: String, dbQueue: GRDBQueue) {
        save(fieldName: "lastPlaybackInteractionDate", value: interactionDate, episodeUuid: episodeUuid, dbQueue: dbQueue)
    }

    func markAllEpisodePlaybackHistorySynced(dbQueue: GRDBQueue) {
        dbQueue.write { db in
            try db.executeUpdate("UPDATE \(DataManager.episodeTableName) SET lastPlaybackInteractionSyncStatus = ? WHERE lastPlaybackInteractionSyncStatus IS NOT ?", values: [SyncStatus.synced.rawValue, SyncStatus.synced.rawValue])
        }
    }

    func clearEpisodePlaybackInteractionDatesBefore(date: Date, dbQueue: GRDBQueue) {
        dbQueue.write { db in
            try db.executeUpdate("UPDATE \(DataManager.episodeTableName) SET lastPlaybackInteractionDate = NULL WHERE lastPlaybackInteractionDate <= ?", values: [date])
        }
    }

    func clearAllEpisodePlaybackInteractions(dbQueue: GRDBQueue) {
        dbQueue.write { db in
            try db.executeUpdate("UPDATE \(DataManager.episodeTableName) SET lastPlaybackInteractionDate = NULL WHERE lastPlaybackInteractionDate > 0", values: [])
        }
    }

    func saveEpisode(playingStatus: PlayingStatus, episode: Episode, updateSyncFlag: Bool, dbQueue: GRDBQueue) {
        episode.playingStatus = playingStatus.rawValue
        var fields = ["playingStatus"]
        var values = [episode.playingStatus] as [Any]

        if updateSyncFlag {
            episode.playingStatusModified = DBUtils.currentUTCTimeInMillis()
            fields.append("playingStatusModified")
            values.append(episode.playingStatusModified)
        }
        values.append(episode.id)

        save(fields: fields, values: values, dbQueue: dbQueue)
    }

    func saveEpisode(archived: Bool, episode: Episode, updateSyncFlag: Bool, dbQueue: GRDBQueue) {
        let now = Date()
        episode.archived = archived
        episode.lastArchiveInteractionDate = now
        var fields = ["archived", "lastArchiveInteractionDate"]
        var values = [episode.archived, now] as [Any]

        if updateSyncFlag {
            episode.archivedModified = DBUtils.currentUTCTimeInMillis()
            fields.append("archivedModified")
            values.append(episode.archivedModified)
        }
        values.append(episode.id)

        save(fields: fields, values: values, dbQueue: dbQueue)
    }

    func saveEpisode(excludeFromEpisodeLimit: Bool, episode: Episode, dbQueue: GRDBQueue) {
        episode.excludeFromEpisodeLimit = excludeFromEpisodeLimit
        save(fieldName: "excludeFromEpisodeLimit", value: episode.excludeFromEpisodeLimit, episodeId: episode.id, dbQueue: dbQueue)
    }

    func saveEpisode(duration: Double, episode: Episode, updateSyncFlag: Bool, dbQueue: GRDBQueue) {
        episode.duration = duration
        var fields = ["duration"]
        var values = [episode.duration] as [Any]

        if updateSyncFlag {
            episode.durationModified = DBUtils.currentUTCTimeInMillis()
            fields.append("durationModified")
            values.append(episode.durationModified)
        }
        values.append(episode.id)

        save(fields: fields, values: values, dbQueue: dbQueue)
    }

    func saveEpisode(starred: Bool, starredModified: Int64?, episode: Episode, updateSyncFlag: Bool, dbQueue: GRDBQueue) {
        episode.keepEpisode = starred
        var fields = ["keepEpisode"]
        var values = [episode.keepEpisode] as [Any]

        fields.append("starredModified")
        if let starredModified {
            values.append(starredModified)
        } else {
            let starredModifiedValue = starred ? DBUtils.currentUTCTimeInMillis() : 0
            values.append(starredModifiedValue)
        }

        if updateSyncFlag {
            episode.keepEpisodeModified = DBUtils.currentUTCTimeInMillis()
            fields.append("keepEpisodeModified")
            values.append(episode.keepEpisodeModified)
        }
        values.append(episode.id)

        save(fields: fields, values: values, dbQueue: dbQueue)
    }

    func saveEpisode(downloadStatus: DownloadStatus, episode: Episode, dbQueue: GRDBQueue) {
        episode.episodeStatus = downloadStatus.rawValue
        save(fieldName: "episodeStatus", value: episode.episodeStatus, episodeId: episode.id, dbQueue: dbQueue)
    }

    func saveEpisode(downloadStatus: DownloadStatus, lastDownloadAttemptDate: Date, autoDownloadStatus: AutoDownloadStatus, episode: Episode, dbQueue: GRDBQueue) {
        episode.episodeStatus = downloadStatus.rawValue
        episode.lastDownloadAttemptDate = lastDownloadAttemptDate
        episode.autoDownloadStatus = autoDownloadStatus.rawValue

        let fields = ["episodeStatus", "lastDownloadAttemptDate", "autoDownloadStatus"]
        let values = [episode.episodeStatus, DBUtils.replaceNilWithNull(value: episode.lastDownloadAttemptDate), episode.autoDownloadStatus, episode.id] as [Any]

        save(fields: fields, values: values, dbQueue: dbQueue)
    }

    func saveEpisode(autoDownloadStatus: AutoDownloadStatus, episode: Episode, dbQueue: GRDBQueue) {
        episode.autoDownloadStatus = autoDownloadStatus.rawValue
        save(fieldName: "autoDownloadStatus", value: episode.autoDownloadStatus, episodeId: episode.id, dbQueue: dbQueue)
    }

    func saveEpisode(downloadStatus: DownloadStatus, downloadError: String?, downloadTaskId: String?, episode: Episode, dbQueue: GRDBQueue) {
        episode.episodeStatus = downloadStatus.rawValue
        episode.downloadErrorDetails = downloadError
        episode.downloadTaskId = downloadTaskId

        let fields = ["episodeStatus", "downloadErrorDetails", "downloadTaskId"]
        let values = [episode.episodeStatus, DBUtils.replaceNilWithNull(value: episode.downloadErrorDetails), DBUtils.replaceNilWithNull(value: episode.downloadTaskId), episode.id] as [Any]

        save(fields: fields, values: values, dbQueue: dbQueue)
    }

    func saveEpisode(downloadStatus: DownloadStatus, downloadTaskId: String?, episode: Episode, dbQueue: GRDBQueue) {
        episode.episodeStatus = downloadStatus.rawValue
        episode.downloadTaskId = downloadTaskId

        let fields = ["episodeStatus", "downloadTaskId"]
        let values = [episode.episodeStatus, DBUtils.replaceNilWithNull(value: episode.downloadTaskId), episode.id] as [Any]

        save(fields: fields, values: values, dbQueue: dbQueue)
    }

    func saveEpisode(downloadStatus: DownloadStatus, sizeInBytes: Int64, downloadTaskId: String?, episode: Episode, dbQueue: GRDBQueue) {
        episode.episodeStatus = downloadStatus.rawValue
        episode.sizeInBytes = sizeInBytes
        episode.downloadTaskId = downloadTaskId

        let fields = ["episodeStatus", "sizeInBytes", "downloadTaskId"]
        let values = [episode.episodeStatus, episode.sizeInBytes, DBUtils.replaceNilWithNull(value: episode.downloadTaskId), episode.id] as [Any]

        save(fields: fields, values: values, dbQueue: dbQueue)
    }

    func saveEpisode(starredModified: Int64, episodeUuid: String, dbQueue: GRDBQueue) {
        save(fieldName: "starredModified", value: starredModified, episodeUuid: episodeUuid, dbQueue: dbQueue)
    }

    func clearKeepEpisodeModified(episode: Episode, dbQueue: GRDBQueue) {
        let fields = ["keepEpisodeModified"]
        var values = [episode.keepEpisodeModified] as [Any]
        values.append(episode.id)

        save(fields: fields, values: values, dbQueue: dbQueue)
    }

    func clearDownloadTaskId(episode: Episode, dbQueue: GRDBQueue) {
        save(fieldName: "downloadTaskId", value: NSNull(), episodeId: episode.id, dbQueue: dbQueue)
    }

    func delete(episodeUuid: String, dbQueue: GRDBQueue) {
        dbQueue.write { db in
            try db.executeUpdate("DELETE FROM \(DataManager.episodeTableName) WHERE uuid = ?", values: [episodeUuid])
        }
    }

    func deleteAllEpisodesInPodcast(podcastId: Int64, dbQueue: GRDBQueue) {
        dbQueue.write { db in
            try db.executeUpdate("DELETE FROM \(DataManager.episodeTableName) WHERE podcast_id = ?", values: [podcastId])
        }
    }

    func markAllSynced(episodeIDs ids: [String], dbQueue: GRDBQueue) {
        if ids.isEmpty {
            return
        }

        dbQueue.write { db in
            try db.executeUpdate("UPDATE \(DataManager.episodeTableName) SET playingStatusModified = 0, playedUpToModified = 0, durationModified = 0, keepEpisodeModified = 0, archivedModified = 0 WHERE uuid IN (\(ids.map { "'\($0)'"}.joined(separator: ",")))", values: nil)
        }
    }

    func markAllUnarchived(forPodcastId id: Int64, dbQueue: GRDBQueue) {
        dbQueue.write { db in
            try db.executeUpdate("UPDATE \(DataManager.episodeTableName) SET archived = ? WHERE podcast_id = ?", values: [false, id])
        }
    }

    func bulkMarkAsPlayed(episodes: [Episode], updateSyncFlag: Bool, dbQueue: GRDBQueue) {
        dbQueue.bulkUpdate(episodes, in: DataManager.episodeTableName) { $0.changesToMarkAsPlayed(updateSyncFlag: updateSyncFlag) }
    }

    func bulkMarkAsUnPlayed(episodes: [Episode], updateSyncFlag: Bool, dbQueue: GRDBQueue) {
        dbQueue.bulkUpdate(episodes, in: DataManager.episodeTableName) { $0.changesToMarkAsUnplayed(updateSyncFlag: updateSyncFlag) }
    }

    func bulkArchive(episodes: [Episode], markAsNotDownloaded: Bool, markAsPlayed: Bool, updateSyncFlag: Bool, dbQueue: GRDBQueue) {
        dbQueue.bulkUpdate(episodes, in: DataManager.episodeTableName) { episode in
            var changes = [ColumnChange]()
            if !episode.archived {
                changes.append(("archived", true))
                if updateSyncFlag {
                    changes.append(("archivedModified", DBUtils.currentUTCTimeInMillis()))
                }
            }
            if markAsNotDownloaded, episode.episodeStatus != DownloadStatus.notDownloaded.rawValue {
                changes += episode.changesToDeleteFile()
            }
            if markAsPlayed {
                changes += episode.changesToMarkAsPlayed(updateSyncFlag: updateSyncFlag)
            }
            return changes
        }
    }

    func bulkUnarchive(episodes: [Episode], updateSyncFlag: Bool, dbQueue: GRDBQueue) {
        dbQueue.bulkUpdate(episodes, in: DataManager.episodeTableName) { episode in
            if !episode.archived { return [] }

            var changes: [ColumnChange] = [("archived", false)]
            if updateSyncFlag {
                changes.append(("archivedModified", DBUtils.currentUTCTimeInMillis()))
            }
            if let podcastAutoArchiveLimit = episode.parentPodcast()?.autoArchiveEpisodeLimit, podcastAutoArchiveLimit > 0 {
                changes.append(("excludeFromEpisodeLimit", true))
            }
            return changes
        }
    }

    private func save(fields: [String], values: [Any], dbQueue: GRDBQueue, function: String = #function) {
        dbQueue.write(function: function) { db in
            let setStatement = "SET \(fields.joined(separator: " = ?, ")) = ?"
            try db.executeUpdate("UPDATE \(DataManager.episodeTableName) \(setStatement) WHERE id = ?", values: values)
            FileLog.shared.console("[Episode Save] id - \(setStatement) with values: \(values)")
        }
    }

    private func save(fieldName: String, value: Any, episodeId: Int64, dbQueue: GRDBQueue, function: String = #function) {
        dbQueue.write(function: function) { db in
            try db.executeUpdate("UPDATE \(DataManager.episodeTableName) SET \(fieldName) = ? WHERE id = ?", values: [value, episodeId])
        }
    }

    private func save(fieldName: String, value: Any, episodeUuid: String, dbQueue: GRDBQueue, function: String = #function) {
        dbQueue.write(function: function) { db in
            try db.executeUpdate("UPDATE \(DataManager.episodeTableName) SET \(fieldName) = ? WHERE uuid = ?", values: [value, episodeUuid])
        }
    }

    private func saveFieldIfNotModified(fieldName: String, modifiedFieldName: String, value: Any, episodeUuid: String, dbQueue: GRDBQueue) -> Bool {
        var saved = false
        dbQueue.write { db in
            try db.executeUpdate(Self.saveFieldIfNotModifiedQuery(fieldName: fieldName, modifiedFieldName: modifiedFieldName), values: [value, episodeUuid])
            saved = (db.changes > 0)
        }

        return saved
    }

    static func saveFieldIfNotModifiedQuery(fieldName: String, modifiedFieldName: String) -> String {
        "UPDATE \(DataManager.episodeTableName) SET \(fieldName) = ? WHERE uuid = ? AND +\(modifiedFieldName) = 0"
    }

    private func saveFieldIfNotModified(fieldName: String, modifiedFieldName: String, value: Any, remoteModified: Int64, episodeUuid: String, dbQueue: GRDBQueue) -> Bool {
        var saved = false
        dbQueue.write { db in
            try db.executeUpdate("UPDATE \(DataManager.episodeTableName) SET \(fieldName) = ? WHERE uuid = ? AND \(modifiedFieldName) < ?", values: [value, episodeUuid, remoteModified])
            saved = (db.changes > 0)
        }

        return saved
    }

    // MARK: - Conversion

    private func createEpisodeFrom(resultSet rs: PCDBResultSet) -> Episode? {
        Episode.from(resultSet: rs)
    }
}

#if os(watchOS)
// Only here to support watchOS 8
public enum SortOrder {
    case forward
    case reverse
}
#endif


// MARK: - 👻 Ghost Episodes 👻

extension EpisodeDataManager {
    func findGhostEpisodes(_ dbQueue: GRDBQueue) -> [Episode] {
        let playlistTable = DataManager.playlistEpisodeTableName
        let query = """
        SELECT SJEpisode.*
        FROM SJEpisode
        LEFT JOIN SJPodcast ON SJEpisode.podcastUuid = SJPodcast.uuid
        LEFT JOIN \(playlistTable) ON \(playlistTable).episodeUuid = SJEpisode.uuid AND \(playlistTable).wasDeleted = 0 AND \(playlistTable).playlist_uuid IS NOT NULL
        WHERE SJPodcast.uuid IS NULL AND \(playlistTable).episodeUuid IS NULL
        """

        return loadMultiple(query: query, values: nil, dbQueue: dbQueue)
    }
}

// MARK: - Orphaned Episodes (duplicate uuid, phantom podcast_id)

extension EpisodeDataManager {
    // Distinct from findGhostEpisodes: that join is keyed on podcastUuid, so it misses rows whose
    // podcastUuid still resolves to a real podcast but whose internal podcast_id does not.
    func findOrphanedEpisodes(_ dbQueue: GRDBQueue) -> [Episode] {
        let query = """
        SELECT SJEpisode.*
        FROM SJEpisode
        LEFT JOIN SJPodcast ON SJEpisode.podcast_id = SJPodcast.id
        WHERE SJPodcast.id IS NULL
        """

        return loadMultiple(query: query, values: nil, dbQueue: dbQueue)
    }

    func deleteOrphanedEpisodes(ids: [Int64], dbQueue: GRDBQueue) {
        guard !ids.isEmpty else { return }

        dbQueue.write { db in
            let query = "DELETE FROM \(DataManager.episodeTableName) WHERE id IN (\(ids.map(String.init).joined(separator: ",")))"

            try? db.executeUpdate(query, values: nil)
        }
    }

    /// Repoints `survivorId` at `realPodcastId` and deletes `idsToDelete` in the same write, so a crash
    /// mid-migration can't commit the repoint without also removing the now-redundant duplicate row(s)
    /// (which would otherwise become permanently invisible to `findOrphanedEpisodes`).
    func reconcileOrphanedEpisode(survivorId: Int64, realPodcastId: Int64, idsToDelete: [Int64], dbQueue: GRDBQueue) {
        dbQueue.write { db in
            try db.executeUpdate("UPDATE \(DataManager.episodeTableName) SET podcast_id = ? WHERE id = ?", values: [realPodcastId, survivorId])

            if !idsToDelete.isEmpty {
                let query = "DELETE FROM \(DataManager.episodeTableName) WHERE id IN (\(idsToDelete.map(String.init).joined(separator: ",")))"
                try db.executeUpdate(query, values: nil)
            }
        }
    }
}
