import Foundation

/// The URL that returns the user to the Sonos app once their account is linked.
///
/// The Sonos access token is added to this URL, and any app or web page can open our link route with a callback of its choosing.
/// A value of this type can only be created for a callback that belongs to a Sonos app.
struct SonosCallback {
    /// The schemes Sonos asks services to allow, mapped to the name of the app that owns them.
    /// `sonos` isn't on that list, but it's in Sonos' `getAppLink` reference and older apps have sent it.
    ///
    /// https://docs.sonos.com/docs/add-app-authentication
    private static let appNames = [
        "sonos": "Sonos",
        "sonos-1": "Sonos S1",
        "sonos-1-alpha": "Sonos S1",
        "sonos-1-beta": "Sonos S1",
        "sonos-1-dev": "Sonos S1",
        "sonos-2": "Sonos S2",
        "sonos-2-alpha": "Sonos S2",
        "sonos-2-beta": "Sonos S2",
        "sonos-2-dev": "Sonos S2"
    ]
    private static let host = "x-callback-url"
    private static let linkPrefix = "pktc://applink/sonos/"

    /// The name of the Sonos app the account is being linked to
    let appName: String

    private let components: URLComponents

    /// Returns `nil` unless `linkURL` is a Sonos link, `pktc://applink/sonos/<callback>`, with a callback to a Sonos app
    init?(linkURL: URL) {
        let link = linkURL.absoluteString

        guard link.hasPrefix(Self.linkPrefix),
              let components = URLComponents(string: String(link.dropFirst(Self.linkPrefix.count))),
              let scheme = components.scheme?.lowercased(),
              let appName = Self.appNames[scheme],
              components.host == Self.host
        else {
            return nil
        }

        self.components = components
        self.appName = appName
    }

    /// The callback with the access token added as its `code`. The rest of the callback is returned to Sonos unchanged.
    func url(withToken token: String) -> URL? {
        guard let code = token.addingPercentEncoding(withAllowedCharacters: .alphanumerics.union(CharacterSet(charactersIn: "-._~"))) else {
            return nil
        }

        var components = components
        let query = [components.percentEncodedQuery, "code=\(code)"].compactMap { $0 }.filter { !$0.isEmpty }
        components.percentEncodedQuery = query.joined(separator: "&")
        return components.url
    }
}
