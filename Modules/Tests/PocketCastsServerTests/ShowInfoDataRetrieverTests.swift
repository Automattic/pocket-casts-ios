import Foundation
@testable import PocketCastsServer
import XCTest

final class ShowInfoDataRetrieverTests: XCTestCase {
    private var cacheDirectory: URL!
    private var retriever: ShowInfoDataRetriever!

    override func setUp() {
        super.setUp()
        StubURLProtocol.reset()
        cacheDirectory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let cache = URLCache(memoryCapacity: 0, diskCapacity: 100 * 1024 * 1024, directory: cacheDirectory)
        retriever = ShowInfoDataRetriever(session: StubURLProtocol.session(), cache: cache)
    }

    override func tearDown() {
        StubURLProtocol.reset()
        try? FileManager.default.removeItem(at: cacheDirectory)
        super.tearDown()
    }

    func testReturnsCachedEpisodeWhenOffline() async throws {
        StubURLProtocol.requestHandler = { request in
            (Self.response(for: request), Self.showNotesJSON)
        }
        let online = try await retriever.loadEpisodeDataFromCache(for: "podcast", episodeUuid: "episode")
        XCTAssertNotNil(online)

        StubURLProtocol.requestHandler = { _ in throw URLError(.notConnectedToInternet) }
        let offline = try await retriever.loadEpisodeDataFromCache(for: "podcast", episodeUuid: "episode")

        XCTAssertEqual(offline, online)
        XCTAssertTrue(offline?.contains("Episode notes") ?? false)
    }

    func testReturnsCachedEpisodeWhenHostCannotBeFound() async throws {
        StubURLProtocol.requestHandler = { request in
            (Self.response(for: request), Self.showNotesJSON)
        }
        _ = try await retriever.loadEpisodeDataFromCache(for: "podcast", episodeUuid: "episode")

        StubURLProtocol.requestHandler = { _ in throw URLError(.cannotFindHost) }
        let offline = try await retriever.loadEpisodeDataFromCache(for: "podcast", episodeUuid: "episode")

        XCTAssertTrue(offline?.contains("Episode notes") ?? false)
    }

    func testReturnsNilWhenOfflineWithoutCache() async throws {
        StubURLProtocol.requestHandler = { _ in throw URLError(.notConnectedToInternet) }

        let result = try await retriever.loadEpisodeDataFromCache(for: "podcast", episodeUuid: "episode")

        XCTAssertNil(result)
    }

    private static func response(for request: URLRequest) -> HTTPURLResponse {
        HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: ["Content-Type": "application/json"])!
    }

    private static let showNotesJSON = Data("""
    {"podcast": {"uuid": "podcast", "episodes": [{"uuid": "episode", "show_notes": "Episode notes"}]}}
    """.utf8)
}
