import GRDB
import PocketCastsUtils
import Foundation
import SQLite3

public final class GRDBQueue {
    public let dbPool: DatabasePool
    let logger: ErrorLogger?

    public init(dbPool: DatabasePool, logger: ErrorLogger? = nil) {
        self.dbPool = dbPool
        self.logger = logger
    }

    func read(_ block: (any PCDatabase) -> Void) {
        do {
            try dbPool.read { db in
                let dbWrapper = GRDBDatabase(database: db)
                block(dbWrapper)
            }
        } catch {
            logger?.log(error: error, context: [:])
        }
    }

    /// Runs `block` like `read`, and stops its statements with `SQLITE_INTERRUPT` once
    /// `shouldInterrupt` returns `true`. SQLite checks it while a statement runs, including
    /// before the statement finds its first row.
    ///
    /// - Returns: `false` if the read was interrupted.
    func read(interruptingWhen shouldInterrupt: @escaping () -> Bool, _ block: (any PCDatabase) -> Void) -> Bool {
        let monitor = InterruptMonitor(shouldInterrupt: shouldInterrupt)
        do {
            try dbPool.read { db in
                let connection = db.sqliteConnection
                sqlite3_progress_handler(connection, 1000, { context in
                    guard let context else { return 0 }
                    let monitor = Unmanaged<InterruptMonitor>.fromOpaque(context).takeUnretainedValue()
                    guard monitor.shouldInterrupt() else { return 0 }
                    monitor.didInterrupt = true
                    return 1
                }, Unmanaged.passUnretained(monitor).toOpaque())
                defer { sqlite3_progress_handler(connection, 0, nil, nil) }
                block(GRDBDatabase(database: db))
            }
        } catch {
            logger?.log(error: error, context: [:])
        }
        return !monitor.didInterrupt
    }

    /// Runs `block` in a transaction. If it throws, the transaction rolls back and
    /// the error is logged.
    func write(fileID: String = #fileID, function: String = #function, _ block: (any PCDatabase) throws -> Void) {
        do {
            try dbPool.write { db in
                let dbWrapper = GRDBDatabase(database: db)
                try block(dbWrapper)
            }
        } catch {
            FileLog.shared.addMessage("\(fileID) \(function) error: \(error)")
            logger?.log(error: error, context: [:])
        }
    }

    /// Runs `VACUUM`, which SQLite rejects inside a transaction, so it can't go through `write`.
    func vacuum() throws {
        try dbPool.vacuum()
    }

    /// The fraction of the database file taken up by free pages that `VACUUM` would reclaim.
    func freePageRatio() throws -> Double {
        try dbPool.read { db in
            let pageCount = try Int.fetchOne(db, sql: "PRAGMA page_count") ?? 0
            let freelistCount = try Int.fetchOne(db, sql: "PRAGMA freelist_count") ?? 0
            return pageCount > 0 ? Double(freelistCount) / Double(pageCount) : 0
        }
    }
}

private final class InterruptMonitor {
    let shouldInterrupt: () -> Bool
    var didInterrupt = false

    init(shouldInterrupt: @escaping () -> Bool) {
        self.shouldInterrupt = shouldInterrupt
    }
}
