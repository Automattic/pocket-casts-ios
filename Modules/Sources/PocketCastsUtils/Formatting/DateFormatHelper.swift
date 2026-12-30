import UIKit

public final class DateFormatHelper: NSObject, Sendable {
    public static let shared = DateFormatHelper()

    private static let shortLocalizedFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.setLocalizedDateFormatFromTemplate("dd MMMM")

        return formatter
    }()

    public var justDayFormatter: DateFormatter { Self.justDayFormatter }

    private static let justDayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.setLocalizedDateFormatFromTemplate("EEEE")

        return formatter
    }()

    private static let monthDayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.setLocalizedDateFormatFromTemplate("d MMMM")

        return formatter
    }()

    public var monthYearFormatter: DateFormatter { Self.monthYearFormatter }

    private static let monthYearFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.setLocalizedDateFormatFromTemplate("MMMM yyyy")

        return formatter
    }()

    private static let fullDateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.setLocalizedDateFormatFromTemplate("d MMMM yyyy")

        return formatter
    }()

    private static let longElapsedFormatter: DateComponentsFormatter = {
        let formatter = DateComponentsFormatter()
        formatter.unitsStyle = .full
        formatter.zeroFormattingBehavior = .dropTrailing
        formatter.allowedUnits = [.day, .hour, .minute, .second]

        return formatter
    }()

    private static let singleDigitFormatter: DateComponentsFormatter = {
        let formatter = DateComponentsFormatter()
        formatter.unitsStyle = .full
        formatter.maximumUnitCount = 1
        formatter.allowsFractionalUnits = false
        formatter.allowedUnits = [.year, .month, .day, .hour, .minute]

        return formatter
    }()

    // MARK: - 2 minutes, 30 seconds long elapsed time

    public func longElapsedTime(_ time: TimeInterval) -> String {
        if let formattedTime = Self.longElapsedFormatter.string(from: time) {
            return formattedTime
        }

        return "0 seconds"
    }

    // MARK: - 2 days or 2 years or 3 seconds

    public func shortTimeRemaining(_ time: TimeInterval) -> String {
        if let formattedTime = Self.singleDigitFormatter.string(from: round(time)) {
            return formattedTime
        }

        return "0 days"
    }

    // MARK: - Long d MMMM yyyy

    public func longLocalizedFormat(_ date: Date?) -> String {
        guard let date else { return "" }

        return Self.fullDateFormatter.string(from: date)
    }

    // MARK: - Short dd MMMM

    public func shortLocalizedFormat(_ date: Date?) -> String {
        guard let date else { return "" }

        return Self.shortLocalizedFormatter.string(from: date)
    }

    // MARK: - Tiny dd MMM

    public var tinyLocalizedFormatter: DateFormatter { Self.tinyLocalizedFormatter }

    private static let tinyLocalizedFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "d MMM"
        return formatter
    }()

    public func tinyLocalizedFormat(_ date: Date?) -> String {
        guard let date else { return "" }

        if !date.isCurrentYear() {
            return Self.fullDateFormatter.string(from: date)
        } else if abs(date.timeIntervalSinceNow) > 6.days {
            return Self.monthDayFormatter.string(from: date)
        } else {
            return Self.justDayFormatter.string(from: date)
        }
    }

    // MARK: - JSON

    public var localTimeJsonDateFormatter: DateFormatter { Self.localTimeJsonDateFormatter }

    private static let localTimeJsonDateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        formatter.locale = Locale(identifier: "en_US_POSIX")

        return formatter
    }()

    private static let jsonDateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        formatter.timeZone = TimeZone(abbreviation: "GMT")
        formatter.locale = Locale(identifier: "en_US_POSIX")

        return formatter
    }()

    public func jsonFormat(_ date: Date?) -> String {
        guard let date else { return "" }

        return Self.jsonDateFormatter.string(from: date)
    }

    public func jsonDate(_ string: String?) -> Date? {
        guard let string else { return nil }

        return Self.jsonDateFormatter.date(from: string)
    }

    // MARK: - HTTP

    private static let httpDateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "EEE, dd MMM yyyy HH:mm:ss z"
        formatter.timeZone = TimeZone(abbreviation: "GMT")
        formatter.locale = Locale(identifier: "en_US_POSIX")
        return formatter
    }()

    public func httpDate(_ string: String?) -> Date? {
        guard let string else { return nil }

        return Self.httpDateFormatter.date(from: string)
    }
}
