import XCTest
import GRDB
@testable import PocketCastsDataModel

final class DataManagerVacuumTests: DataManagerTestCase {

    func testVacuumDatabaseReclaimsFreePages() throws {
        try runWithDataManager { dataManager in
            try self.createFreePages(dataManager: dataManager)
            XCTAssertGreaterThan(try self.freelistCount(dataManager: dataManager), 0, "deleting rows should leave free pages")

            dataManager.vacuumDatabase()

            XCTAssertEqual(try self.freelistCount(dataManager: dataManager), 0, "vacuum should reclaim every free page")
        }
    }

    func testCleanUpReclaimsFreePages() throws {
        try runWithDataManager { dataManager in
            try self.createFreePages(dataManager: dataManager)
            XCTAssertGreaterThan(try self.freelistCount(dataManager: dataManager), 0, "deleting rows should leave free pages")

            dataManager.cleanUp()

            XCTAssertEqual(try self.freelistCount(dataManager: dataManager), 0, "cleanUp should end with a vacuum that reclaims every free page")
        }
    }

    func testVacuumDatabaseKeepsData() throws {
        try runWithDataManager { dataManager in
            let podcast = self.createTestPodcast(uuid: "podcast-1", dataManager: dataManager)
            self.createTestEpisode(uuid: "episode-1", podcast: podcast, dataManager: dataManager)

            dataManager.vacuumDatabase(minimumFreePageRatio: 0)

            XCTAssertNotNil(dataManager.findPodcast(uuid: "podcast-1", includeUnsubscribed: true), "podcast should survive vacuum")
            XCTAssertNotNil(dataManager.findEpisode(uuid: "episode-1"), "episode should survive vacuum")
        }
    }

    func testVacuumDatabaseSkipsWhenFewPagesAreFree() throws {
        try runWithDataManager { dataManager in
            try self.createFreePages(dataManager: dataManager)
            let freePageRatio = try dataManager.dbQueue.freePageRatio()
            XCTAssertGreaterThan(freePageRatio, 0, "deleting rows should leave free pages")
            let freelistCount = try self.freelistCount(dataManager: dataManager)

            dataManager.vacuumDatabase(minimumFreePageRatio: freePageRatio + 0.01)

            XCTAssertEqual(try self.freelistCount(dataManager: dataManager), freelistCount, "vacuum should be skipped below the threshold")
        }
    }

    func testVacuumDatabaseTruncatesWAL() throws {
        try runWithDataManager { dataManager in
            try self.createFreePages(dataManager: dataManager)

            dataManager.vacuumDatabase()

            XCTAssertEqual(try self.walSize(dataManager: dataManager), 0, "vacuum should not leave a copy of the database in the WAL")
        }
    }

    func testAsyncVacuumDatabaseReclaimsFreePages() async throws {
        try await runWithDataManager { dataManager in
            try self.createFreePages(dataManager: dataManager)

            let succeeded = await dataManager.vacuumDatabase()

            XCTAssertTrue(succeeded)
            XCTAssertEqual(try self.freelistCount(dataManager: dataManager), 0, "vacuum should reclaim every free page")
            XCTAssertEqual(try self.walSize(dataManager: dataManager), 0, "vacuum should not leave a copy of the database in the WAL")
        }
    }

    func testCancelledAsyncVacuumDatabaseKeepsFreePages() async throws {
        try await runWithDataManager { dataManager in
            try self.createFreePages(dataManager: dataManager)
            let freelistCount = try self.freelistCount(dataManager: dataManager)

            let vacuum = Task {
                withUnsafeCurrentTask { $0?.cancel() }
                return await dataManager.vacuumDatabase()
            }

            let succeeded = await vacuum.value
            XCTAssertFalse(succeeded)
            XCTAssertEqual(try self.freelistCount(dataManager: dataManager), freelistCount, "a cancelled vacuum should leave the database as it was")
        }
    }

    func testNeedsVacuum() throws {
        try runWithDataManager { dataManager in
            XCTAssertFalse(dataManager.needsVacuum(), "a new database has no free pages")

            try self.createFreePages(dataManager: dataManager)

            XCTAssertTrue(dataManager.needsVacuum())
        }
    }

    // MARK: - Helpers

    private func walSize(dataManager: DataManager) throws -> Int {
        let attributes = try FileManager.default.attributesOfItem(atPath: dataManager.dbQueue.dbPool.path + "-wal")
        return (attributes[.size] as? NSNumber)?.intValue ?? 0
    }

    private func createFreePages(dataManager: DataManager) throws {
        let podcast = createTestPodcast(dataManager: dataManager)
        for index in 0..<200 {
            createTestEpisode(podcast: podcast, title: String(repeating: "Episode \(index) ", count: 50), dataManager: dataManager)
        }
        try dataManager.dbQueue.dbPool.write { db in
            try db.execute(sql: "DELETE FROM SJEpisode")
        }
    }

    private func freelistCount(dataManager: DataManager) throws -> Int {
        try dataManager.dbQueue.dbPool.read { db in
            try Int.fetchOne(db, sql: "PRAGMA freelist_count") ?? 0
        }
    }
}
