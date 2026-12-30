import PocketCastsUtils

class UpNextChangesDataManager {
    private let columnNames = [
        "id",
        "type",
        "uuid",
        "uuids",
        "utcTime"
    ]

    // MARK: - Query

    func findReplaceAction(dbQueue: GRDBQueue) -> UpNextChanges? {
        var replaceAction: UpNextChanges?
        dbQueue.read { db in
            do {
                let resultSet = try db.executeQuery("SELECT * from \(DataManager.upNextChangesTableName) WHERE type = ?", values: [UpNextChanges.Actions.replace.rawValue])

                if resultSet.next() {
                    replaceAction = self.createFrom(resultSet: resultSet)
                }
            } catch {
                FileLog.shared.addMessage("UpNextChangesDataManager.findReplaceAction error: \(error)")
            }
        }

        return replaceAction
    }

    func findUpdateActions(dbQueue: GRDBQueue) -> [UpNextChanges] {
        var allUpdateActions = [UpNextChanges]()
        dbQueue.read { db in
            do {
                let resultSet = try db.executeQuery("SELECT * from \(DataManager.upNextChangesTableName) WHERE type != ?", values: [UpNextChanges.Actions.replace.rawValue])

                while resultSet.next() {
                    let action = self.createFrom(resultSet: resultSet)
                    allUpdateActions.append(action)
                }
            } catch {
                FileLog.shared.addMessage("UpNextChangesDataManager.findUpdateActions error: \(error)")
            }
        }

        return allUpdateActions
    }

    func hasChangesNewerThan(utcTime: Int64, dbQueue: GRDBQueue) -> Bool {
        var hasChanges = false
        dbQueue.read { db in
            do {
                let resultSet = try db.executeQuery("SELECT 1 from \(DataManager.upNextChangesTableName) WHERE utcTime > ? LIMIT 1", values: [utcTime])
                hasChanges = resultSet.next()
            } catch {
                FileLog.shared.addMessage("UpNextChangesDataManager.hasChangesNewerThan error: \(error)")
            }
        }

        return hasChanges
    }

    // MARK: - Update

    func saveUpNextRemove(episodeUuid: String, dbQueue: GRDBQueue) {
        saveUpdate(action: UpNextChanges.Actions.remove, episodeUuid: episodeUuid, dbQueue: dbQueue)
    }

    func saveUpNextAddToTop(episodeUuid: String, dbQueue: GRDBQueue) {
        saveUpdate(action: UpNextChanges.Actions.playNext, episodeUuid: episodeUuid, dbQueue: dbQueue)
    }

    func saveUpNextAddToBottom(episodeUuid: String, dbQueue: GRDBQueue) {
        saveUpdate(action: UpNextChanges.Actions.playLast, episodeUuid: episodeUuid, dbQueue: dbQueue)
    }

    func saveUpNextAddNowPlaying(episodeUuid: String, dbQueue: GRDBQueue) {
        saveUpdate(action: UpNextChanges.Actions.playNow, episodeUuid: episodeUuid, dbQueue: dbQueue)
    }

    func saveReplace(episodeList: [String], dbQueue: GRDBQueue) {
        dbQueue.write { db in
            // a replace literally replaces everything that came before it, so empty the table out
            try db.executeUpdate("DELETE FROM \(DataManager.upNextChangesTableName)", values: nil)
            try insert(action: .replace, uuids: episodeList.joined(separator: ","), in: db)
        }
    }

    private func saveUpdate(action: UpNextChanges.Actions, episodeUuid: String, dbQueue: GRDBQueue) {
        dbQueue.write { db in
            // an update replaces any other update that is for the same episode, so delete any that might exist
            try db.executeUpdate("DELETE FROM \(DataManager.upNextChangesTableName) WHERE uuid = ?", values: [episodeUuid])
            try insert(action: action, uuid: episodeUuid, in: db)
        }
    }

    private func insert(action: UpNextChanges.Actions, uuid: String? = nil, uuids: String? = nil, in db: PCDatabase) throws {
        let change = UpNextChanges()
        change.id = DBUtils.generateUniqueId()
        change.type = action.rawValue
        change.uuid = uuid
        change.uuids = uuids
        change.utcTime = DBUtils.currentUTCTimeInMillis()
        try db.executeUpdate("INSERT INTO \(DataManager.upNextChangesTableName) (\(columnNames.joined(separator: ","))) VALUES \(DBUtils.valuesQuestionMarks(amount: columnNames.count))", values: createValuesFrom(upNextChanges: change))
    }

    // MARK: - Delete

    func deleteChangesOlderThan(utcTime: Int64, dbQueue: GRDBQueue) {
        dbQueue.write { db in
            try db.executeUpdate("DELETE FROM \(DataManager.upNextChangesTableName) where utcTime <= ?", values: [utcTime])
        }
    }

    // MARK: - Conversion

    private func createFrom(resultSet rs: PCDBResultSet) -> UpNextChanges {
        let changes = UpNextChanges()

        changes.id = rs.longLongInt(forColumn: "id")
        changes.type = rs.int(forColumn: "type")
        changes.uuid = rs.string(forColumn: "uuid")
        changes.uuids = rs.string(forColumn: "uuids")
        changes.utcTime = rs.longLongInt(forColumn: "utcTime")

        return changes
    }

    private func createValuesFrom(upNextChanges: UpNextChanges) -> [Any] {
        var values = [Any]()
        values.append(upNextChanges.id)
        values.append(upNextChanges.type)
        values.append(DBUtils.replaceNilWithNull(value: upNextChanges.uuid))
        values.append(DBUtils.replaceNilWithNull(value: upNextChanges.uuids))
        values.append(upNextChanges.utcTime)

        return values
    }
}
