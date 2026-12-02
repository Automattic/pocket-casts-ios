import Foundation
@testable import PocketCastsServer
import Testing

struct PublicUserAgentTests {
    @Test func includesVersionAndPlatform() {
        #expect(ServerConstants.Values.publicUserAgent(version: "8.25", platform: "iOS") == "Pocket Casts/8.25 (iOS)")
    }

    @Test func omitsVersionWhenMissing() {
        #expect(ServerConstants.Values.publicUserAgent(version: nil, platform: "iOS") == "Pocket Casts (iOS)")
        #expect(ServerConstants.Values.publicUserAgent(version: "", platform: "iOS") == "Pocket Casts (iOS)")
    }

    @Test func privateUserAgentIncludesPlatformAndVersion() {
        #expect(ServerConstants.Values.privateUserAgent(version: "8.25", platform: "iOS") == "Pocket Casts/iOS/8.25")
        #expect(ServerConstants.Values.privateUserAgent(version: "8.25", platform: "tvOS") == "Pocket Casts/tvOS/8.25")
    }

    @Test func appUserAgentUsesBundleVersionAndCurrentPlatform() {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
        #expect(ServerConstants.Values.appUserAgent == ServerConstants.Values.publicUserAgent(version: version, platform: ServerConstants.Values.platformName))
    }
}
