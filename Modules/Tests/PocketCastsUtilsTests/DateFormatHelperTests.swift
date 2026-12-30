@testable import PocketCastsUtils
import XCTest

final class DateFormatHelperTests: XCTestCase {
    private let helper = DateFormatHelper.shared

    func testElapsedTimes() {
        XCTAssertEqual(helper.longElapsedTime(90061), "1 day, 1 hour, 1 minute, 1 second")
        XCTAssertEqual(helper.shortTimeRemaining(2.days), "2 days")
        XCTAssertEqual(helper.shortTimeRemaining(3.hours), "3 hours")
    }

    func testLocalizedDates() throws {
        let date = try localDate(year: 2020, month: 3, day: 5)

        XCTAssertEqual(helper.longLocalizedFormat(date), "March 5, 2020")
        XCTAssertEqual(helper.shortLocalizedFormat(date), "March 05")
        XCTAssertEqual(helper.justDayFormatter.string(from: date), "Thursday")
        XCTAssertEqual(helper.monthYearFormatter.string(from: date), "March 2020")
        XCTAssertEqual(helper.tinyLocalizedFormatter.string(from: date), "5 Mar")
        XCTAssertEqual(helper.longLocalizedFormat(nil), "")
        XCTAssertEqual(helper.shortLocalizedFormat(nil), "")
    }

    func testTinyLocalizedFormatDependsOnTheAgeOfTheDate() throws {
        let now = Date()

        XCTAssertEqual(helper.tinyLocalizedFormat(try localDate(year: 2020, month: 3, day: 5)), "March 5, 2020")
        XCTAssertEqual(helper.tinyLocalizedFormat(now), helper.justDayFormatter.string(from: now))
        XCTAssertEqual(helper.tinyLocalizedFormat(nil), "")
    }

    func testJSONDates() throws {
        let date = Date(timeIntervalSince1970: 1_583_411_696)

        XCTAssertEqual(helper.jsonFormat(date), "2020-03-05 12:34:56")
        XCTAssertEqual(helper.jsonDate("2020-03-05 12:34:56"), date)
        XCTAssertEqual(helper.jsonFormat(nil), "")
        XCTAssertNil(helper.jsonDate(nil))
        XCTAssertNil(helper.jsonDate("not a date"))
        XCTAssertEqual(helper.localTimeJsonDateFormatter.string(from: try localDate(year: 2020, month: 3, day: 5)), "2020-03-05 12:00:00")
    }

    func testHTTPDates() {
        XCTAssertEqual(helper.httpDate("Thu, 05 Mar 2020 12:34:56 GMT"), Date(timeIntervalSince1970: 1_583_411_696))
        XCTAssertNil(helper.httpDate(nil))
        XCTAssertNil(helper.httpDate("not a date"))
    }

    func testFirstUseFromManyThreads() {
        let helper = DateFormatHelper()
        let date = Date(timeIntervalSince1970: 1_583_411_696)
        let failures = Mutex(0)

        DispatchQueue.concurrentPerform(iterations: 200) { _ in
            let isCorrect = helper.jsonDate("2020-03-05 12:34:56") == date
                && helper.jsonFormat(date) == "2020-03-05 12:34:56"
                && helper.httpDate("Thu, 05 Mar 2020 12:34:56 GMT") == date
                && !helper.localTimeJsonDateFormatter.string(from: date).isEmpty
                && !helper.tinyLocalizedFormat(date).isEmpty
            if !isCorrect {
                failures.withLock { $0 += 1 }
            }
        }

        XCTAssertEqual(failures.value, 0)
    }

    private func localDate(year: Int, month: Int, day: Int) throws -> Date {
        let components = DateComponents(year: year, month: month, day: day, hour: 12)
        return try XCTUnwrap(Calendar(identifier: .gregorian).date(from: components))
    }
}
