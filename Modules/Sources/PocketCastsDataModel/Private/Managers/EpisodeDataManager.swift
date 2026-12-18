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

        var episodes = [String]()
        dbQueue.read { db in
            do {
                let resultSet = try db.executeQuery(query, values: [PlayingStatus.completed.rawValue])

                while resultSet.next() {
                    let uuid = DBUtils.nonNilStringFromColumn(resultSet: resultSet, columnName: "uuid")
                    episodes.append(uuid)
                }
            } catch {
                FileLog.shared.addMessage("EpisodeDataManager.loadMultiple Episode error: \(error)")
            }
        }
        return episodes
    }

    func findMatchingEpisodes(uuids: [String], dbQueue: GRDBQueue) -> [String] {
        let list = uuids.map { "'\($0)'" }.joined(separator: ",")

        let query = """
        SELECT uuid from \(DataManager.episodeTableName)
        WHERE uuid IN (\(list))
        LIMIT \(uuids.count)
        """

        var episodes = [String]()
        dbQueue.read { db in
            do {
                let resultSet = try db.executeQuery(query, values: nil)

                while resultSet.next() {
                    let uuid = DBUtils.nonNilStringFromColumn(resultSet: resultSet, columnName: "uuid")
                    episodes.append(uuid)
                }
            } catch {
                FileLog.shared.addMessage("EpisodeDataManager.findMissingEpisodes error: \(error)")
            }
        }

        return episodes
    }

    func findPlayedEpisodesCount(podcastId: Int64, dbQueue: GRDBQueue) async -> Int {
        return await withCheckedContinuation { continuation in
            var count = 0
            let query = "SELECT COUNT(*) as Count from \(DataManager.episodeTableName) WHERE podcast_id = ? AND playedUpTo > (duration / 2)"
            dbQueue.read { db in
                do {
                    let resultSet = try db.executeQuery(query, values: [podcastId])

                    if resultSet.next() {
                        count = Int(resultSet.int(forColumn: "Count"))
                    }
                    continuation.resume(returning: count)
                } catch {
                    FileLog.shared.addMessage("EpisodeDataManager.findPlayedEpisodesCount error: \(error)")
                    continuation.resume(returning: 0)
                }
            }
        }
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
        ORDER BY episode.publishedDate DESC, episode.addedDate DESC
        LIMIT ?
        """
        return loadMultiple(query: query, values: [twoWeeksAgo, limit], dbQueue: dbQueue)
    }

    func findNewVideoReleaseEpisodes(limit: Int, dbQueue: GRDBQueue) -> [Episode] {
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
        AND (episode.fileType = ? OR (episode.hlsUrl IS NOT NULL))
        ORDER BY episode.publishedDate DESC, episode.addedDate DESC
        LIMIT ?
        """
        return loadMultiple(query: query, values: [twoWeeksAgo, "video/mp4", limit], dbQueue: dbQueue)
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
        var count = 0
        let query = "SELECT COUNT(*) as Count from \(DataManager.episodeTableName) WHERE episodeStatus = \(DownloadStatus.downloaded.rawValue)"
        dbQueue.read { db in
            do {
                let resultSet = try db.executeQuery(query, values: nil)

                if resultSet.next() {
                    count = Int(resultSet.int(forColumn: "Count"))
                }
            } catch {
                FileLog.shared.addMessage("EpisodeDataManager.downloadedEpisodeCount error: \(error)")
            }
        }

        return count
    }

    func failedDownloadEpisodeCount(dbQueue: GRDBQueue) -> Int {
        var count = 0
        let query = "SELECT COUNT(*) as Count from \(DataManager.episodeTableName) WHERE episodeStatus = \(DownloadStatus.downloadFailed.rawValue)"
        dbQueue.read { db in
            do {
                let resultSet = try db.executeQuery(query, values: nil)

                if resultSet.next() {
                    count = Int(resultSet.int(forColumn: "Count"))
                }
            } catch {
                FileLog.shared.addMessage("EpisodeDataManager.downloadedEpisodeCount error: \(error)")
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
            let duplicates = try dbQueue.dbPool.write { db in
                var duplicates = DuplicateSaves()
                try insertOrSave(episode, duplicates: &duplicates, in: db)
                return duplicates
            }
            duplicates.post()
        } catch {
            FileLog.shared.addMessage("EpisodeDataManager.save Episode error: \(error)")
        }
    }

    func bulkSave(episodes: [Episode], dbQueue: GRDBQueue) {
        do {
            let duplicates = try dbQueue.dbPool.write { db in
                var duplicates = DuplicateSaves()
                for episode in episodes {
                    try insertOrSave(episode, duplicates: &duplicates, in: db)
                }
                return duplicates
            }
            duplicates.post()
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

    /// Updates the episode's row, or inserts one if it has none. An episode whose uuid is already saved
    /// under another row takes that row's values instead, after the row gets what it was missing from it.
    private func insertOrSave(_ episode: Episode, duplicates: inout DuplicateSaves, in db: Database) throws {
        if episode.id != 0 {
            do {
                try episode.update(db)
                return
            } catch RecordError.recordNotFound {}
        }

        if let stored = try storedEpisode(uuid: episode.uuid, in: db) {
            let wasPlaceholder = stored.wasDeleted
            let repaired = try repair(stored, from: episode, in: db)
            if repaired {
                try stored.update(db)
            }
            episode.copyStoredFields(from: stored)
            duplicates.add(placeholder: wasPlaceholder, repaired: repaired)
            return
        }

        if episode.id == 0 {
            episode.id = try newEpisodeId(in: db)
        }
        try episode.insert(db)
    }

    private func storedEpisode(uuid: String, in db: Database) throws -> Episode? {
        let resultSet = try GRDBDatabase(database: db).executeQuery("SELECT * FROM \(DataManager.episodeTableName) WHERE uuid = ? LIMIT 1", values: [uuid])
        let episode = resultSet.next() ? Episode.from(resultSet: resultSet) : nil
        while resultSet.next() {}
        return episode
    }

    /// Gives a placeholder or an episode of a deleted podcast the podcast, visibility and statuses of an episode about to be saved as new.
    private func repair(_ stored: Episode, from episode: Episode, in db: Database) throws -> Bool {
        var repaired = false
        if stored.wasDeleted, !episode.wasDeleted {
            stored.wasDeleted = false
            repaired = true
        }
        if episode.podcast_id != 0, stored.podcast_id != episode.podcast_id,
           try Bool.fetchOne(db, sql: "SELECT EXISTS(SELECT 1 FROM \(DataManager.podcastTableName) WHERE id = ?)", arguments: [stored.podcast_id]) == false {
            stored.podcast_id = episode.podcast_id
            repaired = true
        }
        if stored.playingStatus == 0, episode.playingStatus != 0 {
            stored.playingStatus = episode.playingStatus
            repaired = true
        }
        if stored.episodeStatus == 0, episode.episodeStatus != 0 {
            stored.episodeStatus = episode.episodeStatus
            repaired = true
        }
        return repaired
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
            do {
                let firstModified = DBUtils.currentUTCTimeInMillis() + Int64(episodes.count) - 1
                for (index, episode) in episodes.enumerated() {
                    if episode.keepEpisode == starred { continue }

                    var fields = [String]()
                    var values = [Any]()

                    fields.append("keepEpisode")
                    values.append(starred)
                    if updateSyncFlag {
                        fields.append("keepEpisodeModified")
                        values.append(firstModified - Int64(index))
                    }

                    let starredModifiedValue = starred ? (firstModified - Int64(index)) : 0
                    fields.append("starredModified")
                    values.append(starredModifiedValue)

                    values.append(episode.uuid)

                    let setStatement = "SET \(fields.joined(separator: " = ?, ")) = ?"
                    try db.executeUpdate("UPDATE \(DataManager.episodeTableName) \(setStatement) WHERE uuid = ?", values: values)
                }
            } catch {
                FileLog.shared.addMessage("EpisodeDataManager.bulkSetStarred error: \(error)")
            }
        }
    }

    func bulkUserFileDelete(episodes: [Episode], dbQueue: GRDBQueue) {
        if episodes.isEmpty { return }

        dbQueue.write { db in
            do {
                for episode in episodes {
                    var fields = [String]()
                    var values = [Any]()

                    fields.append("episodeStatus")
                    values.append(DownloadStatus.notDownloaded.rawValue)
                    fields.append("autoDownloadStatus")
                    values.append(AutoDownloadStatus.userDeletedFile.rawValue)
                    fields.append("cachedFrameCount")
                    values.append(0)
                    values.append(episode.uuid)

                    let setStatement = "SET \(fields.joined(separator: " = ?, ")) = ?"
                    try db.executeUpdate("UPDATE \(DataManager.episodeTableName) \(setStatement) WHERE uuid = ?", values: values)
                }
            } catch {
                FileLog.shared.addMessage("EpisodeDataManager.bulkUserFileDelete error: \(error)")
            }
        }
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
            do {
                for episode in episodes {
                    guard let uuid = episode.uuid else { continue }

                    var fields = [String]()
                    var values = [Any]()
                    if let duration = episode.duration, duration > 0 {
                        fields.append("duration")
                        values.append(duration)
                    }

                    if let playingStatus = episode.playingStatus {
                        let actualStatus = PlayingStatus(rawValue: Int32(playingStatus))?.rawValue ?? PlayingStatus.notPlayed.rawValue
                        fields.append("playingStatus")
                        values.append(actualStatus)
                    }

                    if let playedUpTo = episode.playedUpTo, playedUpTo > 0 {
                        fields.append("playedUpTo")
                        values.append(playedUpTo)
                    }
                    if let isArchived = episode.isArchived {
                        fields.append("archived")
                        values.append(isArchived)

                        fields.append("lastArchiveInteractionDate")
                        values.append(Date())
                    }
                    if let starred = episode.starred {
                        fields.append("keepEpisode")
                        values.append(starred)
                    }
                    if let deselectedChapters = episode.deselectedChapters {
                        fields.append("deselectedChapters")
                        values.append(deselectedChapters)
                    }
                    values.append(uuid)

                    let setStatement = "SET \(fields.joined(separator: " = ?, ")) = ?"
                    try db.executeUpdate("UPDATE \(DataManager.episodeTableName) \(setStatement) WHERE uuid = ?", values: values)
                }
            } catch {
                FileLog.shared.addMessage("EpisodeDataManager.saveBulkEpisodeSyncInfo error: \(error)")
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
            do {
                try db.executeUpdate("UPDATE \(DataManager.episodeTableName) SET lastPlaybackInteractionSyncStatus = ? WHERE lastPlaybackInteractionSyncStatus IS NOT ?", values: [SyncStatus.synced.rawValue, SyncStatus.synced.rawValue])
            } catch {
                FileLog.shared.addMessage("EpisodeDataManager.markAllEpisodePlaybackHistorySynced error: \(error)")
            }
        }
    }

    func clearEpisodePlaybackInteractionDatesBefore(date: Date, dbQueue: GRDBQueue) {
        dbQueue.write { db in
            do {
                try db.executeUpdate("UPDATE \(DataManager.episodeTableName) SET lastPlaybackInteractionDate = NULL WHERE lastPlaybackInteractionDate <= ?", values: [date])
            } catch {
                FileLog.shared.addMessage("EpisodeDataManager.clearEpisodePlaybackInteractionDatesBefore error: \(error)")
            }
        }
    }

    func clearAllEpisodePlaybackInteractions(dbQueue: GRDBQueue) {
        dbQueue.write { db in
            do {
                try db.executeUpdate("UPDATE \(DataManager.episodeTableName) SET lastPlaybackInteractionDate = NULL WHERE lastPlaybackInteractionDate > 0", values: [])
            } catch {
                FileLog.shared.addMessage("EpisodeDataManager.clearAllEpisodePlaybackInteractions error: \(error)")
            }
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
            do {
                try db.executeUpdate("DELETE FROM \(DataManager.episodeTableName) WHERE uuid = ?", values: [episodeUuid])
            } catch {
                FileLog.shared.addMessage("EpisodeDataManager.delete error: \(error)")
            }
        }
    }

    func deleteAllEpisodesInPodcast(podcastId: Int64, dbQueue: GRDBQueue) {
        dbQueue.write { db in
            do {
                try db.executeUpdate("DELETE FROM \(DataManager.episodeTableName) WHERE podcast_id = ?", values: [podcastId])
            } catch {
                FileLog.shared.addMessage("EpisodeDataManager.deleteAllEpisodesInPodcast error: \(error)")
            }
        }
    }

    func markAllSynced(episodeIDs ids: [String], dbQueue: GRDBQueue) {
        if ids.isEmpty {
            return
        }

        dbQueue.write { db in
            do {
                try db.executeUpdate("UPDATE \(DataManager.episodeTableName) SET playingStatusModified = 0, playedUpToModified = 0, durationModified = 0, keepEpisodeModified = 0, archivedModified = 0 WHERE uuid IN (\(ids.map { "'\($0)'"}.joined(separator: ",")))", values: nil)
            } catch {
                FileLog.shared.addMessage("EpisodeDataManager.markAllSynced error: \(error)")
            }
        }
    }

    func markAllUnarchived(forPodcastId id: Int64, dbQueue: GRDBQueue) {
        updateAll(fields: ["archived"], values: [false, id], whereClause: "podcast_id = ?", dbQueue: dbQueue)
    }

    func bulkMarkAsPlayed(episodes: [Episode], updateSyncFlag: Bool, dbQueue: GRDBQueue) {
        if episodes.isEmpty { return }

        dbQueue.write { db in
            do {
                for episode in episodes {
                    if episode.playingStatus == PlayingStatus.completed.rawValue { continue }

                    var fields = [String]()
                    var values = [Any]()

                    fields.append("playingStatus")
                    values.append(PlayingStatus.completed.rawValue)

                    if updateSyncFlag {
                        fields.append("playingStatusModified")
                        values.append(DBUtils.currentUTCTimeInMillis())
                    }

                    values.append(episode.uuid)
                    let setStatement = "SET \(fields.joined(separator: " = ?, ")) = ?"
                    try db.executeUpdate("UPDATE \(DataManager.episodeTableName) \(setStatement) WHERE uuid = ?", values: values)
                }
            } catch {
                FileLog.shared.addMessage("EpisodeDataManager.bulkMarkAsPlayed error: \(error)")
            }
        }
    }

    func bulkMarkAsUnPlayed(episodes: [Episode], updateSyncFlag: Bool, dbQueue: GRDBQueue) {
        if episodes.isEmpty { return }

        dbQueue.write { db in
            do {
                for episode in episodes {
                    if episode.playingStatus == PlayingStatus.notPlayed.rawValue { continue }

                    var fields = [String]()
                    var values = [Any]()

                    fields.append("playingStatus")
                    values.append(PlayingStatus.notPlayed.rawValue)
                    fields.append("playedUpTo")
                    values.append(0)
                    if updateSyncFlag {
                        fields.append("playingStatusModified")
                        values.append(DBUtils.currentUTCTimeInMillis())
                    }

                    values.append(episode.uuid)
                    let setStatement = "SET \(fields.joined(separator: " = ?, ")) = ?"
                    try db.executeUpdate("UPDATE \(DataManager.episodeTableName) \(setStatement) WHERE uuid = ?", values: values)
                }
            } catch {
                FileLog.shared.addMessage("EpisodeDataManager.bulkMarkAsUnPlayed error: \(error)")
            }
        }
    }

    func bulkArchive(episodes: [Episode], markAsNotDownloaded: Bool, markAsPlayed: Bool, updateSyncFlag: Bool, dbQueue: GRDBQueue) {
        if episodes.isEmpty { return }

        dbQueue.write { db in
            do {
                for episode in episodes {
                    var fields = [String]()
                    var values = [Any]()
                    if !episode.archived {
                        fields.append("archived")
                        values.append(true)

                        if updateSyncFlag {
                            fields.append("archivedModified")
                            values.append(DBUtils.currentUTCTimeInMillis())
                        }
                    }
                    if markAsNotDownloaded, episode.episodeStatus != DownloadStatus.notDownloaded.rawValue {
                        fields.append("episodeStatus")
                        values.append(DownloadStatus.notDownloaded.rawValue)
                        fields.append("autoDownloadStatus")
                        values.append(AutoDownloadStatus.userDeletedFile.rawValue)
                        fields.append("cachedFrameCount")
                        values.append(0)
                    }
                    if markAsPlayed, episode.playingStatus != PlayingStatus.completed.rawValue {
                        fields.append("playingStatus")
                        values.append(PlayingStatus.completed.rawValue)

                        if updateSyncFlag {
                            fields.append("playingStatusModified")
                            values.append(DBUtils.currentUTCTimeInMillis())
                        }
                    }
                    if fields.isEmpty { continue }

                    values.append(episode.uuid)

                    let setStatement = "SET \(fields.joined(separator: " = ?, ")) = ?"
                    try db.executeUpdate("UPDATE \(DataManager.episodeTableName) \(setStatement) WHERE uuid = ?", values: values)
                }
            } catch {
                FileLog.shared.addMessage("EpisodeDataManager.bulkArchive error: \(error)")
            }
        }
    }

    func bulkUnarchive(episodes: [Episode], updateSyncFlag: Bool, dbQueue: GRDBQueue) {
        if episodes.isEmpty { return }

        dbQueue.write { db in
            do {
                for episode in episodes {
                    if !episode.archived { continue }

                    var fields = [String]()
                    var values = [Any]()

                    fields.append("archived")
                    values.append(false)

                    if updateSyncFlag {
                        fields.append("archivedModified")
                        values.append(DBUtils.currentUTCTimeInMillis())
                    }

                    if let podcastAutoArchiveLimit = episode.parentPodcast()?.autoArchiveEpisodeLimit, podcastAutoArchiveLimit > 0 {
                        fields.append("excludeFromEpisodeLimit")
                        values.append(true)
                    }
                    values.append(episode.uuid)
                    let setStatement = "SET \(fields.joined(separator: " = ?, ")) = ?"
                    try db.executeUpdate("UPDATE \(DataManager.episodeTableName) \(setStatement) WHERE uuid = ?", values: values)
                }
            } catch {
                FileLog.shared.addMessage("EpisodeDataManager.bulkUnarchive error: \(error)")
            }
        }
    }

    private func save(fields: [String], values: [Any], useId: Bool = true, dbQueue: GRDBQueue) {
        dbQueue.write { db in
            do {
                let setStatement = "SET \(fields.joined(separator: " = ?, ")) = ?"
                let idColumn = useId ? "id" : "uuid"
                try db.executeUpdate("UPDATE \(DataManager.episodeTableName) \(setStatement) WHERE \(idColumn) = ?", values: values)
                FileLog.shared.console("[Episode Save] \(idColumn) - \(setStatement) with values: \(values)")
            } catch {
                FileLog.shared.addMessage("EpisodeDataManager.save fields error: \(error)")
            }
        }
    }

    private func save(fieldName: String, value: Any, episodeId: Int64, dbQueue: GRDBQueue) {
        dbQueue.write { db in
            do {
                try db.executeUpdate("UPDATE \(DataManager.episodeTableName) SET \(fieldName) = ? WHERE id = ?", values: [value, episodeId])
            } catch {
                FileLog.shared.addMessage("EpisodeDataManager.save field by id error: \(error)")
            }
        }
    }

    private func save(fieldName: String, value: Any, episodeUuid: String, dbQueue: GRDBQueue) {
        dbQueue.write { db in
            do {
                try db.executeUpdate("UPDATE \(DataManager.episodeTableName) SET \(fieldName) = ? WHERE uuid = ?", values: [value, episodeUuid])
            } catch {
                FileLog.shared.addMessage("EpisodeDataManager.save field by uuid error: \(error)")
            }
        }
    }

    private func saveFieldIfNotModified(fieldName: String, modifiedFieldName: String, value: Any, episodeUuid: String, dbQueue: GRDBQueue) -> Bool {
        var saved = false
        dbQueue.write { db in
            do {
                try db.executeUpdate(Self.saveFieldIfNotModifiedQuery(fieldName: fieldName, modifiedFieldName: modifiedFieldName), values: [value, episodeUuid])
                saved = (db.changes > 0)
            } catch {
                FileLog.shared.addMessage("EpisodeDataManager.saveFieldIfNotModified error: \(error)")
            }
        }

        return saved
    }

    static func saveFieldIfNotModifiedQuery(fieldName: String, modifiedFieldName: String) -> String {
        "UPDATE \(DataManager.episodeTableName) SET \(fieldName) = ? WHERE uuid = ? AND +\(modifiedFieldName) = 0"
    }

    private func saveFieldIfNotModified(fieldName: String, modifiedFieldName: String, value: Any, remoteModified: Int64, episodeUuid: String, dbQueue: GRDBQueue) -> Bool {
        var saved = false
        dbQueue.write { db in
            do {
                try db.executeUpdate("UPDATE \(DataManager.episodeTableName) SET \(fieldName) = ? WHERE uuid = ? AND \(modifiedFieldName) < ?", values: [value, episodeUuid, remoteModified])
                saved = (db.changes > 0)
            } catch {
                FileLog.shared.addMessage("EpisodeDataManager.saveFieldIfNotModified error: \(error)")
            }
        }

        return saved
    }

    private func updateAll(fields: [String], values: [Any], whereClause: String?, dbQueue: GRDBQueue) {
        dbQueue.write { db in
            do {
                var query = "UPDATE \(DataManager.episodeTableName) SET \(fields.joined(separator: " = ?, ")) = ?"
                if let whereClause {
                    query += " WHERE \(whereClause)"
                }
                try db.executeUpdate(query, values: values)
            } catch {
                FileLog.shared.addMessage("EpisodeDataManager.updateAll error: \(error)")
            }
        }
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
            do {
                try db.executeUpdate("UPDATE \(DataManager.episodeTableName) SET podcast_id = ? WHERE id = ?", values: [realPodcastId, survivorId])

                if !idsToDelete.isEmpty {
                    let query = "DELETE FROM \(DataManager.episodeTableName) WHERE id IN (\(idsToDelete.map(String.init).joined(separator: ",")))"
                    try db.executeUpdate(query, values: nil)
                }
            } catch {
                FileLog.shared.addMessage("EpisodeDataManager.reconcileOrphanedEpisode error: \(error)")
            }
        }
    }
}

private struct DuplicateSaves {
    private var episodes = 0
    private var placeholders = 0
    private var repaired = 0

    mutating func add(placeholder: Bool, repaired: Bool) {
        episodes += 1
        placeholders += placeholder ? 1 : 0
        self.repaired += repaired ? 1 : 0
    }

    func post() {
        guard episodes > 0 else { return }
        FileLog.shared.addMessage("EpisodeDataManager: kept \(episodes) episodes from being saved twice (\(placeholders) placeholders, \(repaired) repaired)")
        let saves = DuplicateEpisodeSaves(episodes: episodes, placeholders: placeholders, repaired: repaired)
        NotificationCenter.default.post(name: .duplicateEpisodeSavesPrevented, object: saves)
    }
}

private extension Episode {
    func copyStoredFields(from stored: Episode) {
        id = stored.id
        addedDate = stored.addedDate
        lastDownloadAttemptDate = stored.lastDownloadAttemptDate
        detailedDescription = stored.detailedDescription
        downloadErrorDetails = stored.downloadErrorDetails
        downloadTaskId = stored.downloadTaskId
        downloadUrl = stored.downloadUrl
        hlsUrl = stored.hlsUrl
        episodeDescription = stored.episodeDescription
        episodeStatus = stored.episodeStatus
        fileType = stored.fileType
        contentType = stored.contentType
        keepEpisode = stored.keepEpisode
        playedUpTo = stored.playedUpTo
        duration = stored.duration
        playingStatus = stored.playingStatus
        autoDownloadStatus = stored.autoDownloadStatus
        publishedDate = stored.publishedDate
        sizeInBytes = stored.sizeInBytes
        playingStatusModified = stored.playingStatusModified
        playedUpToModified = stored.playedUpToModified
        durationModified = stored.durationModified
        keepEpisodeModified = stored.keepEpisodeModified
        starredModified = stored.starredModified
        lastPlaybackInteractionDate = stored.lastPlaybackInteractionDate
        lastPlaybackInteractionSyncStatus = stored.lastPlaybackInteractionSyncStatus
        title = stored.title
        uuid = stored.uuid
        podcastUuid = stored.podcastUuid
        playbackErrorDetails = stored.playbackErrorDetails
        cachedFrameCount = stored.cachedFrameCount
        podcast_id = stored.podcast_id
        episodeNumber = stored.episodeNumber
        seasonNumber = stored.seasonNumber
        episodeType = stored.episodeType
        archived = stored.archived
        archivedModified = stored.archivedModified
        lastArchiveInteractionDate = stored.lastArchiveInteractionDate
        excludeFromEpisodeLimit = stored.excludeFromEpisodeLimit
        deselectedChapters = stored.deselectedChapters
        deselectedChaptersModified = stored.deselectedChaptersModified
        wasDeleted = stored.wasDeleted
        hasGeneratedTranscript = stored.hasGeneratedTranscript
    }
}
