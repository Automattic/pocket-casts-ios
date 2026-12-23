import PocketCastsServer
import XCTest
@testable import podcasts

@MainActor
final class SharedItemImporterTests: XCTestCase {
    private var podcastUuids: [String?] = []
    private var originalSyncDelegate: ServerSyncDelegate?

    override func setUp() {
        super.setUp()
        originalSyncDelegate = ServerConfig.shared.syncDelegate
        ServerConfig.shared.syncDelegate = ServerSyncManager.shared
        URLProtocol.registerClass(ShareLinkURLProtocol.self)
    }

    override func tearDown() {
        URLProtocol.unregisterClass(ShareLinkURLProtocol.self)
        ServerConfig.shared.syncDelegate = originalSyncDelegate
        super.tearDown()
    }

    func testImportFinishesWhileMainThreadIsBlocked() async throws {
        XCTAssertTrue(importFinishesWhileMainThreadIsBlocked(path: ShareLinkURLProtocol.validPath))
        XCTAssertEqual(podcastUuids, [])

        try await Task.sleep(for: .milliseconds(500))
        XCTAssertEqual(podcastUuids, ["podcast-uuid"])
    }

    func testFailedImportFinishesWhileMainThreadIsBlocked() async throws {
        XCTAssertTrue(importFinishesWhileMainThreadIsBlocked(path: ShareLinkURLProtocol.invalidPath))
        XCTAssertEqual(podcastUuids, [])

        try await Task.sleep(for: .milliseconds(500))
        XCTAssertEqual(podcastUuids, [nil])
    }

    private func importFinishesWhileMainThreadIsBlocked(path: String) -> Bool {
        let semaphore = DispatchSemaphore(value: 0)
        let queue = OperationQueue()
        queue.addOperation(SharedItemImporter(strippedUrl: path) { [weak self] item in
            self?.podcastUuids.append(item?.podcastHeader?.uuid)
        })
        queue.addBarrierBlock { semaphore.signal() }
        return semaphore.wait(timeout: .now() + 5) == .success
    }
}

private final class ShareLinkURLProtocol: URLProtocol {
    static let validPath = "/shared-item-importer-tests/valid"
    static let invalidPath = "/shared-item-importer-tests/invalid"

    override class func canInit(with request: URLRequest) -> Bool {
        request.url?.path.contains("shared-item-importer-tests") == true
    }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let url = request.url, url.path.hasSuffix(Self.validPath),
              let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil) else {
            client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
            return
        }
        let body = #"{"status": "ok", "result": {"podcast": {"title": "Podcast", "uuid": "podcast-uuid"}}}"#
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}
