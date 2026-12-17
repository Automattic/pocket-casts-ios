import XCTest
@testable import podcasts
@testable import PocketCastsServer

final class DiscoverRegionSortTests: XCTestCase {
    func testSortsNamesWithTheLocaleCollation() {
        let names = ["Österreich", "Weltweit", "Polen", "Deutschland", "Norwegen", "Dänemark", "Australien"]
        let regions = names.map { DiscoverRegion(name: $0, code: $0, flag: "") }

        let sorted = regions.sortedByLocalizedName(locale: Locale(identifier: "de_DE"))

        XCTAssertEqual(
            sorted.map(\.name),
            ["Australien", "Dänemark", "Deutschland", "Norwegen", "Österreich", "Polen", "Weltweit"]
        )
    }
}
