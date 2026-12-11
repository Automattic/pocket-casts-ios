
import Foundation
import PocketCastsUtils
import SJUtils
import UIKit

class ShowNotesFormatter {
    class func format(showNotes: String, tintColor: UIColor, convertTimesToLinks: Bool, bgColor: UIColor?, textColor: UIColor) -> String {
        let cssBgColor = bgColor?.hexString() ?? "transparent"

        return format(showNotes: showNotes, tintColor: tintColor, textColor: textColor, cssBgColor: cssBgColor, convertTimesToLinks: convertTimesToLinks)
    }

    private class func format(showNotes: String, tintColor: UIColor, textColor: UIColor, cssBgColor: String, convertTimesToLinks: Bool) -> String {
        var styledShowNotes = "<html><head>" +
            "<meta http-equiv='Content-Type' content='text/html; charset=utf-16le'>" +
            "<meta name='viewport' content='initial-scale=1.0' />" +
            "<style type='text/css'>" +
            ":root { font: -apple-system-body; } " +
            "body { " +
            "background-color: \(cssBgColor);" +
            "color: \(textColor.hexString());" +
            "margin: 8px 16px; word-wrap: break-word; } " +
            (Theme.shared.usesSerifText ? "body { font-family: ui-serif; } body::first-letter { float: left; font-size: 3.4em; line-height: 0.85; font-weight: 700; padding: 3px 6px 0 0; } " : "") +
            (UIFont.usesPocketCastsFont ? UIFont.pocketCastsFontCSS + "body { font-family: PocketCasts, -apple-system; } " : "") +
            "pre { white-space: pre-wrap; } " +
            "a { color:\(tintColor.hexString()); text-decoration:underline; } " +
            "h1,h2,h3,h4,h5,h6 { font-weight: normal; padding: 0; } " +
            imageTag() +
            "</style>"

        let cleanedShowNotes = removeHtml(string: showNotes)
        styledShowNotes = styledShowNotes + "</head><body dir=\"auto\">"
        styledShowNotes = styledShowNotes + "\(cleanedShowNotes)</body></html>"

        if convertTimesToLinks {
            styledShowNotes = ShowNotesFormatterUtils.convertToLinks(stringWithTimes: styledShowNotes)
        }

        return styledShowNotes
    }

    class func jumpTime(from url: URL) -> TimeInterval? {
        guard url.host == "localhost", let fragment = url.fragment else { return nil }

        let components = fragment.components(separatedBy: "=")
        guard components.count == 2, components[0] == "playerJumpTo" else { return nil }

        let time = SJCommonUtils.colonFormattedString(toTime: components[1])
        guard time >= 0 else { return nil }
        return time
    }

    private class func removeHtml(string: String) -> String {
        let bodyStartRange = string.range(of: "<body>")
        let bodyEndRange = string.range(of: "</body>")

        if let startRange = bodyStartRange, let endRange = bodyEndRange {
            let rangeToKeep = Range(uncheckedBounds: (lower: startRange.upperBound, upper: endRange.lowerBound))
            return String(string[rangeToKeep])
        } else {
            return string.replacingOccurrences(of: "<body>", with: "").replacingOccurrences(of: "</body>", with: "").replacingOccurrences(of: "<html>", with: "").replacingOccurrences(of: "</html>", with: "")
        }
    }

    private class func imageTag() -> String {
        let hideImagesInShowNotes = UserDefaults.standard.bool(forKey: Constants.UserDefaults.hideImagesInShowNotes)
        if hideImagesInShowNotes {
            return "img { display: none; } html { -webkit-text-size-adjust: none; }"
        } else {
            return "img { width: auto !important; height: auto !important; max-width:100%; max-height: auto; padding-bottom: 10px; padding-top: 10px; display: block; } img[src*=\"coverart\" i] { display: none; } html { -webkit-text-size-adjust: none; } img[src*='feeds.feedburner.com'] { display: none; }"
        }
    }
}
