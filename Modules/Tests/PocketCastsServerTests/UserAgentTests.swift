import Foundation
@testable import PocketCastsServer
import Testing

struct UserAgentTests {
    @Test(arguments: [
        (UserAgentPlatform.phone, "PocketCasts/8.25 (iOS; Phone)"),
        (UserAgentPlatform.tablet, "PocketCasts/8.25 (iPadOS; Tablet)"),
        (UserAgentPlatform.tv, "PocketCasts/8.25 (tvOS; TV)"),
        (UserAgentPlatform.watch, "PocketCasts/8.25 (watchOS; Watch)")
    ])
    func includesVersionOSAndDevice(platform: UserAgentPlatform, expected: String) {
        #expect(ServerConstants.Values.userAgent(version: "8.25", platform: platform) == expected)
    }

    @Test func omitsVersionWhenMissing() {
        #expect(ServerConstants.Values.userAgent(version: nil, platform: .phone) == "PocketCasts (iOS; Phone)")
        #expect(ServerConstants.Values.userAgent(version: "", platform: .phone) == "PocketCasts (iOS; Phone)")
    }

    @Test func appUserAgentUsesBundleVersionAndCurrentPlatform() {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
        #expect(ServerConstants.Values.appUserAgent == ServerConstants.Values.userAgent(version: version, platform: .current))
    }

    @Test func addUserAgentSetsTheHeader() {
        var request = URLRequest(url: URL(string: "https://example.com")!)
        request.addUserAgent()
        #expect(request.value(forHTTPHeaderField: "User-Agent") == ServerConstants.Values.appUserAgent)
    }
}
