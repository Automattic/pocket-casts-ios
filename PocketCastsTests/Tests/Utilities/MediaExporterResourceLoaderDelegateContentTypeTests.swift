import XCTest
@testable import podcasts

final class MediaExporterResourceLoaderDelegateContentTypeTests: XCTestCase {

    // AVFoundation reads the content type as a uniform type identifier. A MIME type there is ignored, and an
    // episode whose URL has no file extension then fails with "This media format is not supported".
    func testAudioMimeTypeBecomesUniformTypeIdentifier() {
        let response = makeResponse(url: "https://example.com/audio/episode-id/", mimeType: "audio/mpeg")

        XCTAssertEqual(MediaExporterResourceLoaderDelegate.contentType(for: response), "public.mp3")
    }

    func testOtherAudioAndVideoMimeTypesBecomeUniformTypeIdentifiers() {
        let expected = [
            "audio/mp3": "public.mp3",
            "audio/x-m4a": "com.apple.m4a-audio",
            "audio/mp4": "public.mpeg-4-audio",
            "video/mp4": "public.mpeg-4"
        ]

        for (mimeType, identifier) in expected {
            let response = makeResponse(url: "https://example.com/episode", mimeType: mimeType)

            XCTAssertEqual(MediaExporterResourceLoaderDelegate.contentType(for: response), identifier, "for \(mimeType)")
        }
    }

    // A feed URL without an extension can redirect to one that has it, on a server that sends a generic MIME type.
    func testGenericMimeTypeUsesExtensionOfResponseURL() {
        let response = makeResponse(url: "https://cdn.example.com/show/episode.mp3", mimeType: "application/octet-stream")

        XCTAssertEqual(MediaExporterResourceLoaderDelegate.contentType(for: response), "public.mp3")
    }

    // Nothing says what the audio is: pass the MIME type through, as before, and leave AVFoundation to its own fallback.
    func testUnknownTypeIsPassedThrough() {
        let generic = makeResponse(url: "https://example.com/episode", mimeType: "application/octet-stream")
        let page = makeResponse(url: "https://example.com/episode.php", mimeType: "text/html")

        XCTAssertEqual(MediaExporterResourceLoaderDelegate.contentType(for: generic), "application/octet-stream")
        XCTAssertEqual(MediaExporterResourceLoaderDelegate.contentType(for: page), "text/html")
    }

    private func makeResponse(url: String, mimeType: String) -> URLResponse {
        URLResponse(url: URL(string: url)!, mimeType: mimeType, expectedContentLength: 1024, textEncodingName: nil)
    }
}
