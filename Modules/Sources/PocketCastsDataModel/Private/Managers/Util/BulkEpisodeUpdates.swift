import Foundation

typealias ColumnChange = (column: String, value: Any)

extension GRDBQueue {
    /// Saves the changes returned for each episode in a single transaction. Episodes without changes are skipped.
    func bulkUpdate<T: BaseEpisode>(_ episodes: [T], in tableName: String, fileID: String = #fileID, function: String = #function, changes: (T) -> [ColumnChange]) {
        if episodes.isEmpty { return }

        write(fileID: fileID, function: function) { db in
            for episode in episodes {
                try db.update(tableName, uuid: episode.uuid, changes: changes(episode))
            }
        }
    }
}

extension PCDatabase {
    func update(_ tableName: String, uuid: String, changes: [ColumnChange]) throws {
        if changes.isEmpty { return }

        let setStatement = changes.map { "\($0.column) = ?" }.joined(separator: ", ")
        try executeUpdate("UPDATE \(tableName) SET \(setStatement) WHERE uuid = ?", values: changes.map(\.value) + [uuid])
    }
}

extension BaseEpisode {
    func changesToMarkAsPlayed(updateSyncFlag: Bool) -> [ColumnChange] {
        if playingStatus == PlayingStatus.completed.rawValue { return [] }

        var changes: [ColumnChange] = [("playingStatus", PlayingStatus.completed.rawValue)]
        if updateSyncFlag {
            changes.append(("playingStatusModified", DBUtils.currentUTCTimeInMillis()))
        }
        return changes
    }

    func changesToMarkAsUnplayed(updateSyncFlag: Bool) -> [ColumnChange] {
        if playingStatus == PlayingStatus.notPlayed.rawValue { return [] }

        var changes: [ColumnChange] = [("playingStatus", PlayingStatus.notPlayed.rawValue), ("playedUpTo", 0)]
        if updateSyncFlag {
            changes.append(("playingStatusModified", DBUtils.currentUTCTimeInMillis()))
        }
        return changes
    }

    func changesToDeleteFile() -> [ColumnChange] {
        [
            ("episodeStatus", DownloadStatus.notDownloaded.rawValue),
            ("autoDownloadStatus", AutoDownloadStatus.userDeletedFile.rawValue),
            ("cachedFrameCount", 0)
        ]
    }
}
