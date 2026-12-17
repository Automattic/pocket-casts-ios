import Foundation

public enum MimetypeHelper {
    public enum FileContent: Equatable {
        case media(contentType: String)
        case text
    }

    /// What the first bytes of the file say it holds, or `nil` when they match no known format.
    public static func content(ofFileAt url: URL) -> FileContent? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        guard let data = try? handle.read(upToCount: 512) else { return nil }
        return content(of: [UInt8](data))
    }

    static func content(of bytes: [UInt8]) -> FileContent? {
        if let contentType = mediaContentType(of: bytes) {
            return .media(contentType: contentType)
        }
        return isText(bytes) ? .text : nil
    }

    private static func mediaContentType(of bytes: [UInt8]) -> String? {
        if bytes.has("ID3", at: 0) || isMPEGAudioFrame(bytes) {
            return "audio/mpeg"
        }
        if isADTSFrame(bytes) {
            return "audio/aac"
        }
        if bytes.has("ftyp", at: 4), bytes.count >= 12 {
            return isoMediaContentType(brand: String(decoding: bytes[8..<12], as: UTF8.self))
        }
        if bytes.has("OggS", at: 0) {
            return bytes.has("OpusHead", at: 28) ? "audio/opus" : "audio/ogg"
        }
        if bytes.has("fLaC", at: 0) {
            return "audio/x-flac"
        }
        if bytes.has("RIFF", at: 0), bytes.has("WAVE", at: 8) {
            return "audio/x-wav"
        }
        if bytes.has("#!AMR\n", at: 0) {
            return "audio/amr"
        }
        return nil
    }

    private static func isoMediaContentType(brand: String) -> String {
        switch brand {
        case "M4A ", "M4B ", "M4P ": "audio/m4a"
        case "M4V ", "M4VH", "M4VP": "video/x-m4v"
        case "qt  ": "video/quicktime"
        default: "video/mp4"
        }
    }

    /// The 11 sync bits of an MPEG audio frame, followed by a layer other than the reserved `00`.
    private static func isMPEGAudioFrame(_ bytes: [UInt8]) -> Bool {
        bytes.count >= 2 && bytes[0] == 0xFF && bytes[1] & 0xE0 == 0xE0 && bytes[1] & 0x06 != 0
    }

    /// The 12 sync bits of an ADTS frame, followed by the layer, which ADTS always sets to `00`.
    private static func isADTSFrame(_ bytes: [UInt8]) -> Bool {
        bytes.count >= 2 && bytes[0] == 0xFF && bytes[1] & 0xF6 == 0xF0
    }

    private static func isText(_ bytes: [UInt8]) -> Bool {
        !bytes.isEmpty && bytes.allSatisfy { $0 >= 0x20 || [0x09, 0x0A, 0x0C, 0x0D].contains($0) }
    }
}

private extension Array where Element == UInt8 {
    func has(_ ascii: String, at offset: Int) -> Bool {
        let expected = Array(ascii.utf8)
        return count >= offset + expected.count && self[offset..<offset + expected.count].elementsEqual(expected)
    }
}
