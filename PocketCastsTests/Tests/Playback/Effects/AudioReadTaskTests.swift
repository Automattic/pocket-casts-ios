import AVFoundation
import PocketCastsDataModel
import XCTest
@testable import podcasts

final class AudioReadTaskTests: XCTestCase {
    func testSeekToNegativeTimeSeeksToStart() throws {
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "no-metadata", withExtension: "m4a"))
        let audioFile = try AVAudioFile(forReading: url, commonFormat: .pcmFormatFloat32, interleaved: false)
        audioFile.framePosition = audioFile.length / 2
        let task = try AudioReadTask(trimSilence: .off, audioFile: audioFile, outputFormat: audioFile.processingFormat, bufferManager: PlayBufferManager(), playPositionHint: 0, frameCount: audioFile.length)

        let seeked = expectation(description: "seek finished")
        task.seekTo(-5) { seekedToEnd in
            XCTAssertFalse(seekedToEnd)
            seeked.fulfill()
        }
        wait(for: [seeked], timeout: 5)

        XCTAssertEqual(audioFile.framePosition, 0)
    }
}
