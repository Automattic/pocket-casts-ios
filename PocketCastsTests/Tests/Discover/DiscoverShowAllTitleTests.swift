import XCTest
@testable import podcasts
@testable import PocketCastsServer

final class DiscoverShowAllTitleTests: XCTestCase {
    func testRecommendationListIsTitledWithItsPodcast() {
        let item = DiscoverItem(title: "Loved by listeners of", type: "podcast_list", summaryStyle: "large_list_with_podcast", expandedStyle: "plain_list", regions: [])

        let title = showAllTitle(item: item, podcastCollection: collection(title: "Stuff You Should Know"))

        XCTAssertEqual(title, "Loved by listeners of Stuff You Should Know")
    }

    func testCollectionListKeepsItsTitle() {
        let item = DiscoverItem(title: "Sounds for sleeping", type: "podcast_list", summaryStyle: "collection", expandedStyle: "plain_list", regions: [])

        let title = showAllTitle(item: item, podcastCollection: collection(title: "Sounds for sleeping"))

        XCTAssertEqual(title, "Sounds for sleeping")
    }

    private func showAllTitle(item: DiscoverItem, podcastCollection: PodcastCollection?) -> String? {
        let discover = DiscoverCollectionViewController()
        let navigationController = UINavigationController(rootViewController: discover)
        discover.showExpanded(item: item, podcasts: [], podcastCollection: podcastCollection, datetime: nil)
        return navigationController.topViewController?.title
    }

    private func collection(title: String) -> PodcastCollection {
        let json = """
        {"list_id": "collection", "title": "\(title)", "podcasts": []}
        """
        return try! JSONDecoder().decode(PodcastCollection.self, from: Data(json.utf8))
    }
}
