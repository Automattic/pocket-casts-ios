import XCTest
@testable import podcasts

final class OpmlParserTests: XCTestCase {
    func testFeedUrlsDecodesEscapedAmpersand() throws {
        let opml = """
        <opml version="1.0">
            <body>
                <outline xmlUrl="http://learningenglish.voanews.com/podcast/video.aspx?count=50&amp;zoneId=4716" type="link" />
            </body>
        </opml>
        """

        let feedUrls = try OpmlParser.feedUrls(in: Data(opml.utf8))

        XCTAssertEqual(feedUrls, ["http://learningenglish.voanews.com/podcast/video.aspx?count=50&zoneId=4716"])
    }

    func testFeedUrlsSkipsOutlinesWithoutFeedUrl() throws {
        let opml = """
        <opml version="1.0">
            <body>
                <outline text="feeds">
                    <outline xmlUrl="  https://feeds.example.com/one.xml  " type="rss" />
                    <outline xmlUrl=" " type="rss" />
                    <outline text="No feed" type="link" />
                </outline>
            </body>
        </opml>
        """

        let feedUrls = try OpmlParser.feedUrls(in: Data(opml.utf8))

        XCTAssertEqual(feedUrls, ["https://feeds.example.com/one.xml"])
    }

    func testFeedUrlsThrowsForInvalidXml() {
        XCTAssertThrowsError(try OpmlParser.feedUrls(in: Data("Not an OPML file".utf8)))
    }
}
