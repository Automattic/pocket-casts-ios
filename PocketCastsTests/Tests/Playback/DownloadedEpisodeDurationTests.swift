import AVFoundation
import XCTest

@testable import podcasts
import PocketCastsDataModel

final class DownloadedEpisodeDurationTests: XCTestCase {
    private var episode: Episode!
    private var fileURL: URL!

    override func setUpWithError() throws {
        episode = Episode()
        episode.uuid = "downloaded-episode-duration-tests-\(UUID().uuidString)"
        episode.podcastUuid = "downloaded-episode-duration-tests-podcast"
        episode.fileType = "audio/mpeg"
        episode.episodeStatus = DownloadStatus.downloaded.rawValue
        episode.duration = 30

        fileURL = URL(fileURLWithPath: DownloadManager.shared.path(for: episode))
        try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Self.makeVariableBitrateMP3WithoutXingHeader().write(to: fileURL)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: fileURL)
    }

    func testPlayerItemOfDownloadedFileReportsFullDuration() async throws {
        let item = try XCTUnwrap(PlaybackItem(episode: episode).createPlayerItem())

        let duration = try await item.asset.load(.duration)

        XCTAssertEqual(CMTimeGetSeconds(duration), 64.8, accuracy: 0.1)
    }

    func testDurationUpdaterSavesFullDurationOfDownloadedFile() async throws {
        let uuid = episode.uuid
        let notification = expectation(forNotification: Constants.Notifications.episodeDurationChanged, object: nil) {
            $0.object as? String == uuid
        }

        EpisodeFileSizeUpdater.updateEpisodeDuration(episode: episode)

        await fulfillment(of: [notification], timeout: 5)
        XCTAssertEqual(episode.duration, 64.8, accuracy: 0.1)
    }

    /// 7.2 s of 320 kbps frames followed by 57.6 s of 32 kbps frames (silent MPEG-1 Layer III,
    /// 48 kHz mono), so an estimate from the first frames' bitrate comes out at about 13 s.
    private static func makeVariableBitrateMP3WithoutXingHeader() -> Data {
        func frames(bitrateIndex: UInt8, kbps: Int, count: Int) -> Data {
            let frameLength = 144 * kbps * 1000 / 48000
            var frame = Data([0xFF, 0xFB, bitrateIndex << 4 | 0x04, 0xC0])
            frame.append(Data(count: frameLength - frame.count))
            return Data((0..<count).flatMap { _ in frame })
        }
        return frames(bitrateIndex: 14, kbps: 320, count: 300) + frames(bitrateIndex: 1, kbps: 32, count: 2400)
    }
}
