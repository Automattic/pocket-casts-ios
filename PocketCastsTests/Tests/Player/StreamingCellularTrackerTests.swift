import AVFoundation
@testable import podcasts
import PocketCastsUtils
import XCTest

final class StreamingCellularTrackerTests: XCTestCase {
    // MARK: - StreamingUsage

    func testConnectionChangeAttributesBytesToThePreviousConnection() {
        var usage = StreamingUsage()

        XCTAssertEqual(usage.switchConnection(to: .wifi, bytesTransferred: 10), .init(bytes: 10, connectionType: .unknown))
        usage.update(bytesTransferred: 60)
        XCTAssertEqual(usage.switchConnection(to: .cellular, bytesTransferred: 100), .init(bytes: 90, connectionType: .wifi))
        XCTAssertNil(usage.switchConnection(to: .cellular, bytesTransferred: 120))
        XCTAssertEqual(usage.switchConnection(to: .wifi, bytesTransferred: 150), .init(bytes: 50, connectionType: .cellular))
        XCTAssertEqual(usage.takeReport(bytesTransferred: 175), .init(bytes: 25, connectionType: .wifi))
    }

    func testMissingAndOutOfOrderReadingsKeepTheTotal() {
        var usage = StreamingUsage()
        _ = usage.switchConnection(to: .wifi, bytesTransferred: nil)

        usage.update(bytesTransferred: 100)
        usage.update(bytesTransferred: 40)

        XCTAssertEqual(usage.switchConnection(to: .cellular, bytesTransferred: 80), .init(bytes: 100, connectionType: .wifi))
        XCTAssertNil(usage.takeReport(bytesTransferred: nil))
    }

    func testBytesAreReportedOnce() {
        var usage = StreamingUsage()

        XCTAssertEqual(usage.takeReport(bytesTransferred: 100), .init(bytes: 100, connectionType: .unknown))
        XCTAssertNil(usage.takeReport(bytesTransferred: 100))
        XCTAssertNil(usage.switchConnection(to: .cellular, bytesTransferred: 100))
    }

    // MARK: - StreamingCellularTracker

    func testStopAndDeinitReportEachItemOnce() {
        let recorder = Recorder()
        let items = makeItems(2)

        var tracker: StreamingCellularTracker? = recorder.makeTracker(for: items[0], episodeUuid: "0")
        recorder.setBytes(100, for: items[0])
        tracker?.stop()
        tracker?.stop()
        tracker = recorder.makeTracker(for: items[1], episodeUuid: "1")
        recorder.setBytes(20, for: items[1])
        tracker = nil

        XCTAssertEqual(recorder.reportedBytes, ["0": 100, "1": 20])
    }

    func testReportHandlerCanStopTracking() {
        let recorder = Recorder()
        let item = makeItems(1)[0]
        let trackerBox = Mutex<StreamingCellularTracker?>(nil)
        let tracker = recorder.makeTracker(for: item, episodeUuid: "0") { trackerBox.value?.stop() }
        trackerBox.value = tracker

        recorder.setBytes(100, for: item)
        tracker.stop()
        trackerBox.value = nil

        XCTAssertEqual(recorder.reportedBytes, ["0": 100])
    }

    func testStoppingWhileCallbacksArriveReportsEveryByteOnce() {
        let recorder = Recorder()
        let items = makeItems(200)

        DispatchQueue.concurrentPerform(iterations: items.count) { index in
            let item = items[index]
            let tracker = recorder.makeTracker(for: item, episodeUuid: "\(index)")
            DispatchQueue.concurrentPerform(iterations: 10) { step in
                recorder.setBytes(Int64(index + 1), for: item)
                NotificationCenter.default.post(name: .AVPlayerItemNewAccessLogEntry, object: item)
                if step.isMultiple(of: 3) {
                    tracker.stop()
                }
            }
        }

        let expected = Dictionary(uniqueKeysWithValues: items.indices.map { ("\($0)", Int64($0 + 1)) })
        let allReported = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in recorder.reportedBytes == expected }, object: nil)
        wait(for: [allReported], timeout: 10)
    }

    // MARK: - Helpers

    private func makeItems(_ count: Int) -> [AVPlayerItem] {
        (0..<count).map { AVPlayerItem(url: URL(string: "https://example.com/\($0).mp3")!) }
    }
}

private final class Recorder: Sendable {
    private let bytes = Mutex<[ObjectIdentifier: Int64]>([:])
    private let reports = Mutex<[String: Int64]>([:])

    var reportedBytes: [String: Int64] {
        reports.value
    }

    func setBytes(_ value: Int64, for item: AVPlayerItem) {
        bytes.withLock { $0[ObjectIdentifier(item)] = value }
    }

    func makeTracker(for item: AVPlayerItem, episodeUuid: String, onReport: @escaping @Sendable () -> Void = {}) -> StreamingCellularTracker {
        StreamingCellularTracker(
            playerItem: item,
            episodeUuid: episodeUuid,
            podcastUuid: nil,
            bytesProvider: { item in self.bytes.withLock { $0[ObjectIdentifier(item)] } },
            reportHandler: { usage, episodeUuid, _ in
                self.reports.withLock { $0[episodeUuid ?? "", default: 0] += usage.bytes }
                onReport()
            }
        )
    }
}
