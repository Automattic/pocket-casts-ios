import AVFoundation
@testable import podcasts
import PocketCastsUtils
import XCTest

final class StreamingCellularTrackerTests: XCTestCase {
    // MARK: - StreamingUsage

    func testConnectionChangeAttributesBytesToThePreviousConnection() {
        var usage = StreamingUsage()

        XCTAssertEqual(usage.switchConnection(to: .wifi, bytesTransferred: 10), .init(report: .init(bytes: 10, connectionType: .unknown), startingBytes: 10))
        usage.update(bytesTransferred: 60)
        XCTAssertEqual(usage.switchConnection(to: .cellular, bytesTransferred: 100), .init(report: .init(bytes: 90, connectionType: .wifi), startingBytes: 100))
        XCTAssertNil(usage.switchConnection(to: .cellular, bytesTransferred: 120))
        XCTAssertEqual(usage.switchConnection(to: .wifi, bytesTransferred: 150), .init(report: .init(bytes: 50, connectionType: .cellular), startingBytes: 150))
        XCTAssertEqual(usage.finish(bytesTransferred: 175), .init(bytes: 25, connectionType: .wifi))
    }

    func testMissingAndOutOfOrderReadingsKeepTheTotal() {
        var usage = StreamingUsage()
        _ = usage.switchConnection(to: .wifi, bytesTransferred: nil)

        usage.update(bytesTransferred: 100)
        usage.update(bytesTransferred: 40)

        XCTAssertEqual(usage.switchConnection(to: .cellular, bytesTransferred: 80), .init(report: .init(bytes: 100, connectionType: .wifi), startingBytes: 100))
        XCTAssertNil(usage.finish(bytesTransferred: nil))
    }

    func testNothingIsReportedAfterFinishing() {
        var usage = StreamingUsage()

        XCTAssertEqual(usage.finish(bytesTransferred: 100), .init(bytes: 100, connectionType: .unknown))

        usage.update(bytesTransferred: 200)
        XCTAssertNil(usage.switchConnection(to: .cellular, bytesTransferred: 200))
        XCTAssertNil(usage.finish(bytesTransferred: 200))
    }

    // MARK: - StreamingCellularTracker

    func testStopRestartAndDeinitReportEachItemOnce() {
        let recorder = Recorder()
        let items = makeItems(3)
        var tracker: StreamingCellularTracker? = recorder.makeTracker()

        tracker?.startTracking(playerItem: items[0], episodeUuid: "0", podcastUuid: nil)
        recorder.setBytes(100, for: items[0])
        tracker?.startTracking(playerItem: items[1], episodeUuid: "1", podcastUuid: nil)
        recorder.setBytes(150, for: items[0])
        recorder.setBytes(20, for: items[1])
        tracker?.stopTracking()
        tracker?.stopTracking()
        tracker?.startTracking(playerItem: items[2], episodeUuid: "2", podcastUuid: nil)
        recorder.setBytes(7, for: items[2])
        tracker = nil

        XCTAssertEqual(recorder.reportedBytes, ["0": 100, "1": 20, "2": 7])
    }

    func testReportHandlerCanStopTracking() {
        let recorder = Recorder()
        let item = makeItems(1)[0]
        let trackerBox = Mutex<StreamingCellularTracker?>(nil)
        let tracker = recorder.makeTracker { trackerBox.value?.stopTracking() }
        trackerBox.value = tracker

        tracker.startTracking(playerItem: item, episodeUuid: "0", podcastUuid: nil)
        recorder.setBytes(100, for: item)
        tracker.stopTracking()
        trackerBox.value = nil

        XCTAssertEqual(recorder.reportedBytes, ["0": 100])
    }

    func testStartingAndStoppingWhileCallbacksArrive() {
        let tracker = StreamingCellularTracker()
        let items = makeItems(4)
        let finished = expectation(description: "Posted all notifications")

        DispatchQueue.global().async {
            for index in 0..<2_000 {
                NotificationCenter.default.post(name: .AVPlayerItemNewAccessLogEntry, object: items[index % items.count])
            }
            finished.fulfill()
        }
        for index in 0..<200 {
            tracker.startTracking(playerItem: items[index % items.count], episodeUuid: "episode-\(index)", podcastUuid: nil)
            if index.isMultiple(of: 3) {
                tracker.stopTracking()
            }
        }

        wait(for: [finished], timeout: 30)
        tracker.stopTracking()
    }

    func testConcurrentStartsStopsAndCallbacksReportEveryByteOnce() {
        let recorder = Recorder()
        let items = makeItems(200)
        let tracker = recorder.makeTracker()

        DispatchQueue.concurrentPerform(iterations: items.count) { index in
            let item = items[index]
            recorder.setBytes(Int64(index + 1), for: item)
            tracker.startTracking(playerItem: item, episodeUuid: "\(index)", podcastUuid: nil)
            for other in items[max(0, index - 5)...index] {
                NotificationCenter.default.post(name: .AVPlayerItemNewAccessLogEntry, object: other)
            }
            if index.isMultiple(of: 3) {
                tracker.stopTracking()
            }
        }
        tracker.stopTracking()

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

    func makeTracker(onReport: @escaping @Sendable () -> Void = {}) -> StreamingCellularTracker {
        StreamingCellularTracker(
            bytesProvider: { item in self.bytes.withLock { $0[ObjectIdentifier(item)] } },
            reportHandler: { usage, episodeUuid, _ in
                self.reports.withLock { $0[episodeUuid ?? "", default: 0] += usage.bytes }
                onReport()
            }
        )
    }
}
