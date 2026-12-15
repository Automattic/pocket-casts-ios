import XCTest

@testable import podcasts

final class SiriPodcastItemTests: XCTestCase {

    private let items = [
        "The Daily",
        "Daily Stoic",
        "Radiolab",
        "99% Invisible",
        "Hard Fork",
        "Freakonomics Radio"
    ].map { SiriPodcastItem(name: $0, uuid: $0) }

    private func match(_ utterance: String) -> String? {
        SiriPodcastItem.bestMatch(for: utterance, in: items)?.name
    }

    func testExactMatchIgnoresCase() {
        XCTAssertEqual(match("the daily"), "The Daily")
        XCTAssertEqual(match("HARD FORK"), "Hard Fork")
    }

    func testMatchesPartOfName() {
        XCTAssertEqual(match("invisible"), "99% Invisible")
        XCTAssertEqual(match("freakonomics"), "Freakonomics Radio")
    }

    func testPrefersMatchNearStartOfName() {
        XCTAssertEqual(match("daily"), "Daily Stoic")
    }

    func testToleratesMisheardCharacters() {
        XCTAssertEqual(match("radio lab"), "Radiolab")
        XCTAssertEqual(match("hard fok"), "Hard Fork")
        XCTAssertEqual(match("frekonomics"), "Freakonomics Radio")
        XCTAssertEqual(match("dayly"), "Daily Stoic")
    }

    func testReturnsNilWithoutCloseMatch() {
        XCTAssertNil(match("something else entirely"))
        XCTAssertNil(match(""))
        XCTAssertNil(SiriPodcastItem.bestMatch(for: "the daily", in: []))
    }
}
