@testable import PocketCastsServer
import XCTest

final class StatsManagerTests: XCTestCase {
    private let keys = [
        ServerConstants.UserDefaults.statsListenedTo,
        ServerConstants.UserDefaults.statsSyncStatus
    ]
    private var savedValues = [String: Any]()

    override func setUp() {
        super.setUp()
        for key in keys {
            savedValues[key] = UserDefaults.standard.object(forKey: key)
            UserDefaults.standard.removeObject(forKey: key)
        }
    }

    override func tearDown() {
        for key in keys {
            UserDefaults.standard.set(savedValues[key], forKey: key)
        }
        super.tearDown()
    }

    func testSyncedStatsStaySyncedWhenPersistedWithoutChanges() {
        let manager = StatsManager()
        manager.addTotalListeningTime(10)
        manager.persistTimes()
        XCTAssertEqual(manager.syncStatus(), .notSynced)

        manager.setSyncStatus(.synced)
        manager.persistTimes()

        XCTAssertEqual(manager.syncStatus(), .synced)
        XCTAssertEqual(StatsManager().syncStatus(), .synced)
    }

    func testListeningAfterSyncMarksStatsUnsynced() {
        let manager = StatsManager()
        manager.setSyncStatus(.synced)

        manager.addTotalListeningTime(10)
        manager.persistTimes()

        XCTAssertEqual(manager.syncStatus(), .notSynced)
    }

    func testUnsyncedStatsStayUnsyncedAfterRelaunch() {
        let manager = StatsManager()
        manager.addTotalListeningTime(10)
        manager.persistTimes()

        let relaunched = StatsManager()
        relaunched.persistTimes()

        XCTAssertEqual(relaunched.syncStatus(), .notSynced)
        XCTAssertEqual(relaunched.totalListeningTime(), 10)
    }
}
