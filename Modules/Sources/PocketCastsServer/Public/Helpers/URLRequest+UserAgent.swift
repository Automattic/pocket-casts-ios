import Foundation

extension URLRequest {
    /// Sets the Pocket Casts User-Agent, for example `PocketCasts/8.25 (iOS; Phone)`.
    public mutating func addUserAgent() {
        setValue(ServerConstants.Values.appUserAgent, forHTTPHeaderField: ServerConstants.HttpHeaders.userAgent)
    }
}
