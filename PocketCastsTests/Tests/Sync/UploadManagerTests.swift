import XCTest
@testable import podcasts
@testable import PocketCastsDataModel
@testable import PocketCastsServer

final class UploadManagerTests: XCTestCase {
    private var episode: UserEpisode!
    private var filePath: String!
    private var previousSyncDelegate: ServerSyncDelegate?

    override func setUpWithError() throws {
        try super.setUpWithError()

        previousSyncDelegate = ServerConfig.shared.syncDelegate
        ServerConfig.shared.syncDelegate = ServerSyncManager.shared

        episode = UserEpisode()
        episode.uuid = UUID().uuidString
        episode.title = "Test File"
        episode.fileType = "audio/mp3"
        episode.addedDate = Date()
        episode.episodeStatus = DownloadStatus.downloaded.rawValue

        filePath = DownloadManager.shared.path(for: episode)
        try Data([0]).write(to: URL(fileURLWithPath: filePath))
    }

    override func tearDownWithError() throws {
        DataManager.shared.delete(userEpisodeUuid: episode.uuid)
        try FileManager.default.removeItem(atPath: filePath)
        ServerConfig.shared.syncDelegate = previousSyncDelegate

        try super.tearDownWithError()
    }

    func testRetriesFailedUploadWithLeftoverTaskId() {
        XCTAssertTrue(shouldAddUpload(status: .uploadFailed))
    }

    func testUploadsAgainAfterDeletingFromCloudWithLeftoverTaskId() {
        XCTAssertTrue(shouldAddUpload(status: .notUploaded))
    }

    func testStartsUploadWaitingForWifiWithLeftoverTaskId() {
        XCTAssertTrue(shouldAddUpload(status: .waitingForWifi))
    }

    func testIgnoresUploadsInProgress() {
        XCTAssertFalse(shouldAddUpload(status: .queued))
        XCTAssertFalse(shouldAddUpload(status: .uploading))
    }

    private func shouldAddUpload(status: UploadStatus) -> Bool {
        episode.uploadStatus = status.rawValue
        episode.uploadTaskId = episode.uuid
        DataManager.shared.save(episode: episode)

        return UploadManager.shared.shouldAddUpload(episode.uuid)
    }
}
