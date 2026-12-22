import Foundation
@testable import podcasts
import Testing

struct SonosCallbackTests {
    @Test(arguments: [
        ("sonos", "Sonos"),
        ("sonos-1", "Sonos S1"),
        ("sonos-1-alpha", "Sonos S1"),
        ("sonos-1-beta", "Sonos S1"),
        ("sonos-1-dev", "Sonos S1"),
        ("sonos-2", "Sonos S2"),
        ("sonos-2-alpha", "Sonos S2"),
        ("sonos-2-beta", "Sonos S2"),
        ("sonos-2-dev", "Sonos S2"),
        ("SONOS-2", "Sonos S2")
    ])
    func acceptsSonosApps(scheme: String, appName: String) throws {
        let callback = try #require(try makeCallback("\(scheme)://x-callback-url/addAccount?state=abc"))

        #expect(callback.appName == appName)
    }

    @Test(arguments: [
        "",
        "/addAccount",
        "https://attacker.example/cb?x=1",
        "https://x-callback-url/addAccount?state=abc",
        "https://sonos-2://x-callback-url/addAccount",
        "attacker://x-callback-url/addAccount?state=abc",
        "sonos-3://x-callback-url/addAccount?state=abc",
        "sonos-2.attacker://x-callback-url/addAccount?state=abc",
        "sonos-2://attacker.example/addAccount?state=abc",
        "sonos-2://x-callback-url.attacker.example/addAccount?state=abc",
        "sonos-2://x-callback-url@attacker.example/addAccount?state=abc",
        "sonos-2:x-callback-url/addAccount?state=abc",
        "pktc://applink/sonos/sonos-2://x-callback-url/addAccount"
    ])
    func rejectsOtherCallbacks(callback: String) throws {
        #expect(try makeCallback(callback) == nil)
    }

    @Test
    func rejectsLinksFromOtherRoutes() throws {
        let url = try #require(URL(string: "https://pocketcasts.com/applink/sonos/sonos-2://x-callback-url/addAccount"))

        #expect(SonosCallback(linkURL: url) == nil)
    }

    @Test
    func addsTokenAndKeepsStateUnchanged() throws {
        let uri = "sonos-2://x-callback-url/addAccount?state=sid%3D123%26OAuthDeviceID%3DSonos_abc%26callbackPath%3D%2FaddAccount"
        let callback = try #require(try makeCallback(uri))

        #expect(callback.url(withToken: "abc.DEF-1_2")?.absoluteString == uri + "&code=abc.DEF-1_2")
    }

    @Test
    func addsTokenToCallbackWithoutQuery() throws {
        let callback = try #require(try makeCallback("sonos-2://x-callback-url/reauth"))

        #expect(callback.url(withToken: "token")?.absoluteString == "sonos-2://x-callback-url/reauth?code=token")
    }

    @Test
    func encodesReservedCharactersInToken() throws {
        let callback = try #require(try makeCallback("sonos-2://x-callback-url/addAccount?state=abc"))

        #expect(callback.url(withToken: "a+b&c=d/e")?.absoluteString == "sonos-2://x-callback-url/addAccount?state=abc&code=a%2Bb%26c%3Dd%2Fe")
    }

    private func makeCallback(_ callback: String) throws -> SonosCallback? {
        let url = try #require(URL(string: "pktc://applink/sonos/\(callback)"))
        return SonosCallback(linkURL: url)
    }
}
