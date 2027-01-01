import Foundation
@testable import PocketCastsServer
import XCTest

final class MimetypeHelperTests: XCTestCase {
    private func content(_ prefix: [UInt8], paddedTo count: Int = 64) -> MimetypeHelper.FileContent? {
        MimetypeHelper.content(of: prefix + [UInt8](repeating: 0x00, count: max(0, count - prefix.count)))
    }

    private func ftyp(boxSize: UInt8, brand: String) -> [UInt8] {
        [0x00, 0x00, 0x00, boxSize] + Array("ftyp\(brand)".utf8)
    }

    func testMP3() {
        XCTAssertEqual(content(Array("ID3".utf8) + [0x03, 0x00]), .media(contentType: "audio/mpeg"))
        XCTAssertEqual(content([0xFF, 0xFB, 0x50, 0xC4]), .media(contentType: "audio/mpeg"), "MPEG-1 Layer III")
        XCTAssertEqual(content([0xFF, 0xFA, 0x50, 0xC4]), .media(contentType: "audio/mpeg"), "MPEG-1 Layer III with CRC")
        XCTAssertEqual(content([0xFF, 0xF3, 0x40, 0xC4]), .media(contentType: "audio/mpeg"), "MPEG-2 Layer III")
        XCTAssertEqual(content([0xFF, 0xE3, 0x40, 0xC4]), .media(contentType: "audio/mpeg"), "MPEG-2.5 Layer III")
    }

    func testADTS() {
        XCTAssertEqual(content([0xFF, 0xF1, 0x50, 0x40]), .media(contentType: "audio/aac"), "MPEG-4")
        XCTAssertEqual(content([0xFF, 0xF9, 0x50, 0x40]), .media(contentType: "audio/aac"), "MPEG-2")
        XCTAssertEqual(content([0xFF, 0xF0, 0x50, 0x40]), .media(contentType: "audio/aac"), "MPEG-4 with CRC")
    }

    func testISOMediaUsesTheBrandWhateverTheBoxSize() {
        for boxSize: UInt8 in [0x14, 0x18, 0x1C, 0x20, 0x24] {
            XCTAssertEqual(content(ftyp(boxSize: boxSize, brand: "M4A ")), .media(contentType: "audio/m4a"))
            XCTAssertEqual(content(ftyp(boxSize: boxSize, brand: "M4B ")), .media(contentType: "audio/m4a"))
            XCTAssertEqual(content(ftyp(boxSize: boxSize, brand: "M4V ")), .media(contentType: "video/x-m4v"))
            XCTAssertEqual(content(ftyp(boxSize: boxSize, brand: "qt  ")), .media(contentType: "video/quicktime"))
            XCTAssertEqual(content(ftyp(boxSize: boxSize, brand: "isom")), .media(contentType: "video/mp4"))
            XCTAssertEqual(content(ftyp(boxSize: boxSize, brand: "mp42")), .media(contentType: "video/mp4"))
            XCTAssertEqual(content(ftyp(boxSize: boxSize, brand: "iso5")), .media(contentType: "video/mp4"))
            XCTAssertEqual(content(ftyp(boxSize: boxSize, brand: "dash")), .media(contentType: "video/mp4"))
        }
    }

    func testOtherAudio() {
        var opus = Array("OggS".utf8) + [UInt8](repeating: 0x00, count: 24)
        opus += Array("OpusHead".utf8)
        XCTAssertEqual(content(opus), .media(contentType: "audio/opus"))
        XCTAssertEqual(content(Array("OggS".utf8)), .media(contentType: "audio/ogg"))
        XCTAssertEqual(content(Array("fLaC".utf8)), .media(contentType: "audio/x-flac"))
        XCTAssertEqual(content(Array("RIFF".utf8) + [0x24, 0x08, 0x00, 0x00] + Array("WAVEfmt ".utf8)), .media(contentType: "audio/x-wav"))
        XCTAssertEqual(content(Array("#!AMR\n".utf8)), .media(contentType: "audio/amr"))
    }

    func testText() {
        let pages = [
            "<!DOCTYPE html>\n<html><head><title>404 Not Found</title></head></html>",
            "\u{FEFF}<html lang=\"fr\"><body>Épisode introuvable</body></html>",
            "<?xml version=\"1.0\"?>\r\n<Error><Code>AccessDenied</Code></Error>",
            "{\"error\": \"forbidden\"}",
            "Service Unavailable\tTry again later"
        ]
        for page in pages {
            XCTAssertEqual(MimetypeHelper.content(of: Array(page.utf8)), .text, page)
        }
    }

    func testUnknownContent() {
        XCTAssertNil(MimetypeHelper.content(of: []))
        XCTAssertNil(content([]), "All zeros")
        XCTAssertNil(content([0x89] + Array("PNG\r\n".utf8) + [0x1A, 0x0A]))
        XCTAssertNil(content([0xFF, 0xD8, 0xFF, 0xE0]), "JPEG")
        XCTAssertNil(content([0x1A, 0x45, 0xDF, 0xA3]), "Matroska")
        XCTAssertNil(MimetypeHelper.content(of: [0x00, 0x00, 0x00, 0x18] + Array("ftyp".utf8)), "Too short for a brand")
    }

    func testContentOfFile() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let m4a = directory.appendingPathComponent("episode.tmp")
        try Data(ftyp(boxSize: 0x1C, brand: "M4A ") + [UInt8](repeating: 0x00, count: 20 * 1024)).write(to: m4a)
        XCTAssertEqual(MimetypeHelper.content(ofFileAt: m4a), .media(contentType: "audio/m4a"))

        let page = directory.appendingPathComponent("page.tmp")
        try Data(("<html><body>" + String(repeating: "Sign in to continue. ", count: 1000) + "</body></html>").utf8).write(to: page)
        XCTAssertEqual(MimetypeHelper.content(ofFileAt: page), .text)

        XCTAssertNil(MimetypeHelper.content(ofFileAt: directory.appendingPathComponent("missing")))
    }
}
