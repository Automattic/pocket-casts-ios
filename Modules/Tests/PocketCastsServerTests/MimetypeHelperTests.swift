import Foundation
@testable import PocketCastsServer
import XCTest

final class MimetypeHelperTests: XCTestCase {

    private func bytes(_ prefix: [UInt8], at offset: Int = 0, count: Int = 64) -> [UInt8] {
        var bytes = [UInt8](repeating: 0x00, count: max(count, offset + prefix.count))
        bytes.replaceSubrange(offset..<offset + prefix.count, with: prefix)
        return bytes
    }

    private func ascii(_ string: String) -> [UInt8] {
        Array(string.utf8)
    }

    func testAudioSignatures() {
        XCTAssertEqual(MimetypeHelper.mimeType(for: bytes(ascii("ID3"))), "audio/mpeg")
        XCTAssertEqual(MimetypeHelper.mimeType(for: bytes([0xFF, 0xFB, 0x90])), "audio/mpeg")
        XCTAssertEqual(MimetypeHelper.mimeType(for: bytes([0xFF, 0xF1])), "audio/aac")
        XCTAssertEqual(MimetypeHelper.mimeType(for: bytes([0x00, 0x00, 0x00, 0x1C] + ascii("ftypM4A "))), "audio/m4a")
        var opus = bytes(ascii("OggS"))
        opus.replaceSubrange(28..<36, with: ascii("OpusHead"))
        XCTAssertEqual(MimetypeHelper.mimeType(for: opus), "audio/opus")
        XCTAssertEqual(MimetypeHelper.mimeType(for: bytes(ascii("OggS"))), "audio/ogg")
        XCTAssertEqual(MimetypeHelper.mimeType(for: bytes(ascii("fLaC"))), "audio/x-flac")
        XCTAssertEqual(MimetypeHelper.mimeType(for: bytes(ascii("RIFF\u{0}\u{0}\u{0}\u{0}WAVE"))), "audio/x-wav")
        XCTAssertEqual(MimetypeHelper.mimeType(for: bytes(ascii("#!AMR\n"))), "audio/amr")
        XCTAssertEqual(MimetypeHelper.mimeType(for: bytes(ascii("MThd"))), "audio/midi")
    }

    func testVideoSignatures() {
        XCTAssertEqual(MimetypeHelper.mimeType(for: bytes([0x00, 0x00, 0x00, 0x18] + ascii("ftypmp42"))), "video/mp4")
        XCTAssertEqual(MimetypeHelper.mimeType(for: bytes([0x00, 0x00, 0x00, 0x1C] + ascii("ftypisom"))), "video/mp4")
        XCTAssertEqual(MimetypeHelper.mimeType(for: bytes([0x00, 0x00, 0x00, 0x1C] + ascii("ftypmp42"))), "video/mp4")
        XCTAssertEqual(MimetypeHelper.mimeType(for: bytes(ascii("3gp5"))), "video/mp4")
        XCTAssertEqual(MimetypeHelper.mimeType(for: bytes([0x00, 0x00, 0x00, 0x1C] + ascii("ftypM4V"))), "video/x-m4v")
        XCTAssertEqual(MimetypeHelper.mimeType(for: bytes([0x00, 0x00, 0x00, 0x14] + ascii("ftypqt  "))), "video/quicktime")
        XCTAssertEqual(MimetypeHelper.mimeType(for: bytes(ascii("RIFF\u{0}\u{0}\u{0}\u{0}AVI "))), "video/x-msvideo")
        XCTAssertEqual(MimetypeHelper.mimeType(for: bytes([0x30, 0x26, 0xB2, 0x75, 0x8E, 0x66, 0xCF, 0x11, 0xA6, 0xD9])), "video/x-ms-wmv")
        XCTAssertEqual(MimetypeHelper.mimeType(for: bytes([0x00, 0x00, 0x01, 0xBA])), "video/mpeg")
        XCTAssertEqual(MimetypeHelper.mimeType(for: bytes(ascii("FLV") + [0x01])), "video/x-flv")
    }

    func testMatroskaAndWebMAreToldApartByDocType() {
        let ebmlHeader: [UInt8] = [0x1A, 0x45, 0xDF, 0xA3, 0x9F, 0x42, 0x86, 0x81, 0x01, 0x42, 0x82, 0x88]
        XCTAssertEqual(MimetypeHelper.mimeType(for: bytes(ebmlHeader + ascii("matroska"))), "video/x-matroska")
        XCTAssertEqual(MimetypeHelper.mimeType(for: bytes(ebmlHeader + ascii("webm"))), "video/webm")
        XCTAssertNil(MimetypeHelper.mimeType(for: bytes(ebmlHeader + ascii("other"))))
    }

    func testSignaturesAreCheckedInOrder() {
        // A 32-byte ftyp box matches the MP4 signature before the M4A one, as it did with Swime.
        XCTAssertEqual(MimetypeHelper.mimeType(for: bytes([0x00, 0x00, 0x00, 0x20] + ascii("ftypM4A "))), "video/mp4")
    }

    func testUnknownOrShortInputReturnsNil() {
        XCTAssertNil(MimetypeHelper.mimeType(for: []))
        XCTAssertNil(MimetypeHelper.mimeType(for: ascii("<!DOCTYPE html><html></html>")))
        XCTAssertNil(MimetypeHelper.mimeType(for: [0x00, 0x00, 0x00, 0x18] + ascii("ftyp")))
    }

    func testContentTypeForFile() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let mp3 = directory.appendingPathComponent("episode")
        try Data(bytes(ascii("ID3"), count: 10 * 1024)).write(to: mp3)
        XCTAssertEqual(MimetypeHelper.contetType(for: mp3), "audio/mpeg")

        let html = directory.appendingPathComponent("error")
        try Data(ascii("<html>Not found</html>")).write(to: html)
        XCTAssertEqual(MimetypeHelper.contetType(for: html), "application/octet-stream")
    }
}
