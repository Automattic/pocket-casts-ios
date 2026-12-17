import XCTest
@testable import podcasts
@testable import PocketCastsServer

final class DiscoverShowAllTitleTests: XCTestCase {
    func testRecommendationListIsSubtitledWithItsPodcast() throws {
        guard #available(iOS 26.0, *) else { throw XCTSkip("Navigation subtitles need iOS 26") }

        let item = DiscoverItem(title: "Loved by listeners of", type: "podcast_list", summaryStyle: "large_list_with_podcast", expandedStyle: "plain_list", regions: [])

        let list = showAll(item: item, podcastCollection: collection(title: "Stuff You Should Know"))

        XCTAssertEqual(list?.title, "Loved by listeners of")
        XCTAssertEqual(list?.navigationItem.subtitle, "Stuff You Should Know")
    }

    func testCollectionListKeepsItsTitle() throws {
        guard #available(iOS 26.0, *) else { throw XCTSkip("Navigation subtitles need iOS 26") }

        let item = DiscoverItem(title: "Sounds for sleeping", type: "podcast_list", summaryStyle: "collection", expandedStyle: "plain_list", regions: [])

        let list = showAll(item: item, podcastCollection: collection(title: "Sounds for sleeping"))

        XCTAssertEqual(list?.title, "Sounds for sleeping")
        XCTAssertNil(list?.navigationItem.subtitle)
    }

    private func showAll(item: DiscoverItem, podcastCollection: PodcastCollection?) -> UIViewController? {
        let discover = DiscoverCollectionViewController()
        let navigationController = UINavigationController(rootViewController: discover)
        discover.showExpanded(item: item, podcasts: [], podcastCollection: podcastCollection, datetime: nil)
        return navigationController.topViewController
    }

    private func collection(title: String) -> PodcastCollection {
        let json = """
        {"list_id": "collection", "title": "\(title)", "podcasts": []}
        """
        return try! JSONDecoder().decode(PodcastCollection.self, from: Data(json.utf8))
    }
}
