@testable import PocketCastsUtils
import XCTest

class TimeFormatterTests: XCTestCase {
    func testElapsedStringForCurrentDateIsNow() {
        XCTAssertEqual(TimeFormatter.shared.appleStyleElapsedString(date: Date()), "now")
    }

    func testElapsedStringForDateSlightlyInTheFutureIsNow() {
        XCTAssertEqual(TimeFormatter.shared.appleStyleElapsedString(date: Date().addingTimeInterval(0.5)), "now")
    }

    func testElapsedStringForDateSlightlyInThePastIsNow() {
        XCTAssertEqual(TimeFormatter.shared.appleStyleElapsedString(date: Date().addingTimeInterval(-0.5)), "now")
    }

    func testElapsedStringForPastDates() {
        XCTAssertEqual(TimeFormatter.shared.appleStyleElapsedString(date: Date().addingTimeInterval(-5)), "5 seconds ago")
        XCTAssertEqual(TimeFormatter.shared.appleStyleElapsedString(date: Date().addingTimeInterval(-2 * 60 * 60)), "2 hours ago")
    }

    func testPlayTimeFormat() {
        let formatter = TimeFormatter.shared

        XCTAssertEqual(formatter.playTimeFormat(time: 5), "00:05")
        XCTAssertEqual(formatter.playTimeFormat(time: 754), "12:34")
        XCTAssertEqual(formatter.playTimeFormat(time: 3723), "1:02:03")
        XCTAssertEqual(formatter.playTimeFormat(time: 754, showSeconds: false), "12m")
        XCTAssertEqual(formatter.playTimeFormat(time: 3723, showSeconds: false), "1h 2m")
        XCTAssertEqual(formatter.playTimeFormat(time: .nan), "0:00")
    }

    func testShortTimes() {
        let formatter = TimeFormatter.shared

        XCTAssertEqual(formatter.singleUnitFormattedShortestTime(time: 45), "45s")
        XCTAssertEqual(formatter.singleUnitFormattedShortestTime(time: 754), "12m")
        XCTAssertEqual(formatter.singleUnitFormattedShortestTime(time: 7200), "2h")
        XCTAssertEqual(formatter.multipleUnitFormattedShortTime(time: 45), "45s")
        XCTAssertEqual(formatter.multipleUnitFormattedShortTime(time: 3723), "1h 2m")
        XCTAssertEqual(formatter.multipleUnitFormattedShortTime(time: .infinity), "")
    }

    func testFullTimes() {
        let formatter = TimeFormatter.shared

        XCTAssertEqual(formatter.multipleUnitFormattedSpokenTime(time: 45), "45 seconds")
        XCTAssertEqual(formatter.multipleUnitFormattedSpokenTime(time: 3723), "1 hour, 2 minutes")
        XCTAssertEqual(formatter.minutesHoursFormatted(time: 5400), "1 hour, 30 minutes")
        XCTAssertEqual(formatter.minutesFormatted(time: 5400), "90 minutes")
    }

    func testTillStringUsesTheLargestUnit() {
        let formatter = TimeFormatter.shared

        XCTAssertEqual(formatter.appleStyleTillString(date: Date(timeIntervalSinceNow: 5.minutes + 30)), "5 minutes")
        XCTAssertEqual(formatter.appleStyleTillString(date: Date(timeIntervalSinceNow: 5.hours + 60)), "5 hours")
        XCTAssertEqual(formatter.appleStyleTillString(date: Date(timeIntervalSinceNow: 5.days + 60)), "5 days")
        XCTAssertEqual(formatter.appleStyleTillString(date: Date(timeIntervalSinceNow: 800.days)), "2 years")
    }

    func testFirstUseFromManyThreads() {
        let formatter = TimeFormatter()
        let failures = Mutex(0)

        DispatchQueue.concurrentPerform(iterations: 200) { _ in
            let isCorrect = formatter.playTimeFormat(time: 754) == "12:34"
                && formatter.multipleUnitFormattedShortTime(time: 3723) == "1h 2m"
                && formatter.appleStyleElapsedString(date: Date(timeIntervalSinceNow: -7200)) == "2 hours ago"
            if !isCorrect {
                failures.withLock { $0 += 1 }
            }
        }

        XCTAssertEqual(failures.value, 0)
    }
}
