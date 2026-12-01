import Foundation

extension URLRequest {
    /// Sets the private Pocket Casts User-Agent, for example `Pocket Casts/iOS/8.25`.
    /// Use it only for requests to Pocket Casts servers. Requests to podcast hosts use `ServerConstants.Values.appUserAgent`.
    public mutating func addPrivateUserAgent() {
        guard let userAgent = ServerConfig.shared.syncDelegate?.privateUserAgent() else { return }
        setValue(userAgent, forHTTPHeaderField: ServerConstants.HttpHeaders.userAgent)
    }
}
