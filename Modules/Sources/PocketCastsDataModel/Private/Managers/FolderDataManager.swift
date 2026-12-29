import PocketCastsUtils
import Foundation
import GRDB

class FolderDataManager {
    private let cachedFolders = Mutex([Folder]())

    func setup(dbQueue: GRDBQueue) {
        cacheFolders(dbQueue: dbQueue)
    }

    func findFolder(uuid: String, dbQueue: GRDBQueue) -> Folder? {
        cachedFolders.withLock { cachedFolders in
            cachedFolders.first { $0.uuid == uuid }
        }
    }

    func allFolders(includeDeleted: Bool, dbQueue: GRDBQueue) -> [Folder] {
        cachedFolders.withLock { cachedFolders in
            if includeDeleted { return cachedFolders }

            return cachedFolders.filter { $0.wasDeleted == false }
        }
    }

    func save(folder: Folder, dbQueue: GRDBQueue) {
        if folder.uuid.isEmpty {
            folder.uuid = UUID().uuidString.lowercased()
        }

        do {
            try dbQueue.dbPool.write { db in
                try folder.save(db)
            }
        } catch {
            FileLog.shared.addMessage("FolderDataManager.save error: \(error)")
        }
        cacheFolders(dbQueue: dbQueue)
    }

    func delete(folderUuid: String, dbQueue: GRDBQueue) {
        update(query: "DELETE FROM \(DataManager.folderTableName) WHERE uuid = ?", values: [folderUuid], dbQueue: dbQueue)
    }

    func deleteAllFolders(dbQueue: GRDBQueue) {
        update(query: "DELETE FROM \(DataManager.folderTableName)", values: nil, dbQueue: dbQueue)
    }

    func saveSortOrders(folders: [Folder], syncModified: Int64, dbQueue: GRDBQueue) {
        dbQueue.write { db in
            for folders in folders {
                try db.executeUpdate("UPDATE \(DataManager.folderTableName) SET sortOrder = ?, syncModified = ? WHERE uuid = ?", values: [folders.sortOrder, syncModified, folders.uuid])
            }
        }
        cacheFolders(dbQueue: dbQueue)
    }

    func updateFolderColor(folderUuid: String, color: Int32, syncModified: Int64, dbQueue: GRDBQueue) {
        update(query: "UPDATE \(DataManager.folderTableName) SET color = ?, syncModified = ? WHERE uuid = ?", values: [color, syncModified, folderUuid], dbQueue: dbQueue)
    }

    func updateFolderSyncModified(folderUuid: String, syncModified: Int64, dbQueue: GRDBQueue) {
        update(query: "UPDATE \(DataManager.folderTableName) SET syncModified = ? WHERE uuid = ?", values: [syncModified, folderUuid], dbQueue: dbQueue)
    }

    func bulkSetSyncModified(_ syncModified: Int64, onFolders folderUuids: [String], dbQueue: GRDBQueue) {
        update(query: "UPDATE \(DataManager.folderTableName) SET syncModified = ? WHERE uuid IN (\(DBUtils.convertArrayToInString(folderUuids)))", values: [syncModified], dbQueue: dbQueue)
    }

    func allUnsyncedFolders(dbQueue: GRDBQueue) -> [Folder] {
        cachedFolders.withLock { cachedFolders in
            cachedFolders.filter { $0.syncModified > 0 }
        }
    }

    func markAllFoldersSynced(dbQueue: GRDBQueue) {
        update(query: "UPDATE \(DataManager.folderTableName) SET syncModified = 0", values: nil, dbQueue: dbQueue)
    }

    func markFolderAsDeleted(folderUuid: String, syncModified: Int64, dbQueue: GRDBQueue) {
        update(query: "UPDATE \(DataManager.folderTableName) SET syncModified = ?, wasDeleted = 1 WHERE uuid = ?", values: [syncModified, folderUuid], dbQueue: dbQueue)
    }

    func markAllFolderAsDeleted(syncModified: Int64, dbQueue: GRDBQueue) {
        update(query: "UPDATE \(DataManager.folderTableName) SET syncModified = ?, wasDeleted = 1", values: [syncModified], dbQueue: dbQueue)
    }

    private func update(query: String, values: [Any]?, dbQueue: GRDBQueue, function: String = #function) {
        dbQueue.write(function: function) { db in
            try db.executeUpdate(query, values: values)
        }
        cacheFolders(dbQueue: dbQueue)
    }

    private func cacheFolders(dbQueue: GRDBQueue) {
        dbQueue.read { db in
            do {
                let resultSet = try db.executeQuery("SELECT * from \(DataManager.folderTableName)", values: nil)

                var newFolders = [Folder]()
                while resultSet.next() {
                    let folder = self.createFrom(resultSet: resultSet)
                    newFolders.append(folder)
                }
                cachedFolders.withLock { cachedFolders in
                    cachedFolders = newFolders
                }
            } catch {
                FileLog.shared.addMessage("FolderDataManager.cacheFolders error: \(error)")
            }
        }
    }

    // MARK: - Conversion

    private func createFrom(resultSet rs: PCDBResultSet) -> Folder {
        let folder = Folder()

        folder.uuid = DBUtils.nonNilStringFromColumn(resultSet: rs, columnName: "uuid")
        folder.name = DBUtils.nonNilStringFromColumn(resultSet: rs, columnName: "name")
        folder.color = rs.int(forColumn: "color")
        folder.addedDate = DBUtils.convertDate(value: rs.double(forColumn: "addedDate"))
        folder.sortOrder = rs.int(forColumn: "sortOrder")
        folder.sortType = rs.int(forColumn: "sortType")
        folder.wasDeleted = rs.bool(forColumn: "wasDeleted")
        folder.syncModified = rs.longLongInt(forColumn: "syncModified")

        return folder
    }
}
