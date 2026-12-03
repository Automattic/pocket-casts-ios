import XCTest
@testable import podcasts

final class EffectsPlayerEngineStartTests: XCTestCase {
    private let startError = NSError(domain: "com.apple.coreaudio.avfaudio", code: 1852797029)

    func testStartsOnTheFirstAttempt() throws {
        let engine = FakeAudioEngine(attempts: [.runs])

        try EffectsPlayer.start(engine)

        XCTAssertEqual(engine.prepareCount, 1)
        XCTAssertEqual(engine.startCount, 1)
        XCTAssertTrue(engine.isRunning)
    }

    func testTriesOnceMoreWhenStartThrows() throws {
        let engine = FakeAudioEngine(attempts: [.throwsError(startError), .runs])

        try EffectsPlayer.start(engine)

        XCTAssertEqual(engine.prepareCount, 2)
        XCTAssertEqual(engine.startCount, 2)
        XCTAssertTrue(engine.isRunning)
    }

    func testTriesOnceMoreWhenTheEngineReportsNotRunning() throws {
        let engine = FakeAudioEngine(attempts: [.staysStopped, .runs])

        try EffectsPlayer.start(engine)

        XCTAssertEqual(engine.startCount, 2)
        XCTAssertTrue(engine.isRunning)
    }

    func testThrowsTheEngineErrorWhenBothAttemptsThrow() {
        let engine = FakeAudioEngine(attempts: [.throwsError(startError), .throwsError(startError), .runs])

        XCTAssertThrowsError(try EffectsPlayer.start(engine)) { error in
            XCTAssertEqual(error as NSError, startError)
            // Support matches customer logs on this text, so the fallback has to keep reporting it
            XCTAssertTrue(error.localizedDescription.contains("com.apple.coreaudio.avfaudio error 1852797029"), error.localizedDescription)
        }
        XCTAssertEqual(engine.startCount, 2, "The engine should not be started a third time")
        XCTAssertFalse(engine.isRunning)
    }

    func testThrowsNotRunningWhenTheEngineNeverRuns() {
        let engine = FakeAudioEngine(attempts: [.staysStopped, .staysStopped, .runs])

        XCTAssertThrowsError(try EffectsPlayer.start(engine)) { error in
            XCTAssertEqual(error as? EffectsPlayer.EngineStartError, .notRunning)
            XCTAssertEqual(error.localizedDescription, "AVAudioEngine reported not running")
        }
        XCTAssertEqual(engine.startCount, 2, "The engine should not be started a third time")
    }

    func testThrowsWhatTheLastAttemptFailedWith() {
        let engine = FakeAudioEngine(attempts: [.throwsError(startError), .staysStopped])

        XCTAssertThrowsError(try EffectsPlayer.start(engine)) { error in
            XCTAssertEqual(error as? EffectsPlayer.EngineStartError, .notRunning)
        }
    }
}

private final class FakeAudioEngine: AudioEngineStarting {
    enum Attempt {
        case runs
        case staysStopped
        case throwsError(Error)
    }

    private var attempts: [Attempt]

    private(set) var isRunning = false
    private(set) var prepareCount = 0
    private(set) var startCount = 0

    init(attempts: [Attempt]) {
        self.attempts = attempts
    }

    func prepare() {
        prepareCount += 1
    }

    func start() throws {
        startCount += 1

        switch attempts.isEmpty ? .staysStopped : attempts.removeFirst() {
        case .runs:
            isRunning = true
        case .staysStopped:
            isRunning = false
        case .throwsError(let error):
            isRunning = false
            throw error
        }
    }
}
