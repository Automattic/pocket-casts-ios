import Kingfisher
import PocketCastsServer
import XCTest
@testable import podcasts

final class ImageManagerUserAgentTests: XCTestCase {
    func testArtworkRequestsSendThePocketCastsUserAgent() throws {
        let request = URLRequest(url: try XCTUnwrap(URL(string: "https://example.com/artwork.jpg")))

        let modified = ImageManager.userAgentModifier.modified(for: request)

        XCTAssertEqual(modified?.value(forHTTPHeaderField: "User-Agent"), ServerConstants.Values.appUserAgent)
    }
}
