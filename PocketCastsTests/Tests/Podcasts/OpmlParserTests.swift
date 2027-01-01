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

    // MARK: - Unescaped Ampersands

    func testFeedUrlsFromAppleShortcutExportWithUnescapedAmpersand() throws {
        let opml = """
        <?xml version="1.0" encoding="utf-8" standalone="no"?>
        <opml version="1.0">
            <body>
                <outline text="feeds">
        <outline xmlUrl="https://podcasts.apple.com/us/podcast/example-show/id1000000001?uo=4" type="link" />
        <outline xmlUrl="https://www.example.com/feed/mp3/" type="link" />
        <outline xmlUrl="http://learningenglish.voanews.com/podcast/video.aspx?count=50&zoneId=4716" type="link" />
        <outline xmlUrl="https://podcasts.apple.com/us/podcast/%D0%BF%D1%80%D0%B8%D0%BC%D0%B5%D1%80/id1000000002?uo=4" type="link" />
        <outline xmlUrl="https://feeds.example.com/podcast.xml" type="link" />
                </outline>
            </body>
        </opml>
        """

        let feedUrls = try OpmlParser.feedUrls(in: Data(opml.utf8))

        XCTAssertEqual(feedUrls, [
            "https://podcasts.apple.com/us/podcast/example-show/id1000000001?uo=4",
            "https://www.example.com/feed/mp3/",
            "http://learningenglish.voanews.com/podcast/video.aspx?count=50&zoneId=4716",
            "https://podcasts.apple.com/us/podcast/%D0%BF%D1%80%D0%B8%D0%BC%D0%B5%D1%80/id1000000002?uo=4",
            "https://feeds.example.com/podcast.xml",
        ])
    }

    func testFeedUrlsWithUnescapedAmpersandInTitle() throws {
        let opml = """
        <opml version="1.0">
            <body>
                <outline text="Science & Tech" xmlUrl="https://feeds.example.com/science.xml" type="rss" />
            </body>
        </opml>
        """

        let feedUrls = try OpmlParser.feedUrls(in: Data(opml.utf8))

        XCTAssertEqual(feedUrls, ["https://feeds.example.com/science.xml"])
    }

    func testFeedUrlsWithHtmlEntitiesInTitle() throws {
        let opml = """
        <opml version="1.0">
            <body>
                <outline text="Caf&eacute;&nbsp;Talk" xmlUrl="https://feeds.example.com/cafe.xml" type="rss" />
            </body>
        </opml>
        """

        let feedUrls = try OpmlParser.feedUrls(in: Data(opml.utf8))

        XCTAssertEqual(feedUrls, ["https://feeds.example.com/cafe.xml"])
    }

    func testFeedUrlsKeepsValidReferencesNextToUnescapedAmpersands() throws {
        let opml = """
        <opml version="1.0">
            <body>
                <outline xmlUrl="https://feeds.example.com/rss?a=1&amp;b=2&c=3&#38;d=4&#x26;e=5" type="rss" />
            </body>
        </opml>
        """

        let feedUrls = try OpmlParser.feedUrls(in: Data(opml.utf8))

        XCTAssertEqual(feedUrls, ["https://feeds.example.com/rss?a=1&b=2&c=3&d=4&e=5"])
    }

    func testFeedUrlsWithUnescapedAmpersandsThatLookLikeReferences() throws {
        let opml = """
        <opml version="1.0">
            <body>
                <outline xmlUrl="https://feeds.example.com/rss?amp=1&amp=2&lt=3&&x=4&" type="rss" />
            </body>
        </opml>
        """

        let feedUrls = try OpmlParser.feedUrls(in: Data(opml.utf8))

        XCTAssertEqual(feedUrls, ["https://feeds.example.com/rss?amp=1&amp=2&lt=3&&x=4&"])
    }

    func testFeedUrlsWithUnescapedAmpersandInUtf8FileWithNonAsciiCharacters() throws {
        let opml = """
        <?xml version="1.0" encoding="utf-8"?>
        <opml version="1.0">
            <body>
                <outline text="Подкаст" xmlUrl="https://feeds.example.com/подкаст?a=1&b=2" type="rss" />
            </body>
        </opml>
        """

        let feedUrls = try OpmlParser.feedUrls(in: Data(opml.utf8))

        XCTAssertEqual(feedUrls, ["https://feeds.example.com/подкаст?a=1&b=2"])
    }

    func testFeedUrlsWithUnescapedAmpersandInLatin1File() throws {
        let opml = """
        <?xml version="1.0" encoding="ISO-8859-1"?>
        <opml version="1.0">
            <body>
                <outline text="Café" xmlUrl="https://feeds.example.com/café?a=1&b=2" type="rss" />
            </body>
        </opml>
        """

        let feedUrls = try OpmlParser.feedUrls(in: XCTUnwrap(opml.data(using: .isoLatin1)))

        XCTAssertEqual(feedUrls, ["https://feeds.example.com/café?a=1&b=2"])
    }

    func testFeedUrlsThrowsForTruncatedFileWithUnescapedAmpersand() {
        let opml = """
        <opml version="1.0">
            <body>
                <outline xmlUrl="https://feeds.example.com/rss?a=1&b=2" type="rss" />
        """

        XCTAssertThrowsError(try OpmlParser.feedUrls(in: Data(opml.utf8)))
    }
}
