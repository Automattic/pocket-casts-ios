import Foundation

public struct MimetypeHelper {
    // Matroska and WebM need the most bytes: their DocType can sit up to 4100 bytes in.
    private static let maxBytesNeeded: Int = 4500

    public static func contetType(for url: URL) -> String? {
        do {
            guard let fileSize = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize,
                  let fileHandle = FileHandle(forReadingAtPath: url.relativePath),
                  let data = try fileHandle.read(upToCount: min(fileSize, Self.maxBytesNeeded)) else {
                return nil
            }
            let mimeType = mimeType(for: [UInt8](data))
            fileHandle.closeFile()
            return mimeType ?? "application/octet-stream"
        } catch {
            return nil
        }
    }

    /// Matches the leading bytes of a file against the audio and video signatures, in order.
    static func mimeType(for bytes: [UInt8]) -> String? {
        signatures.first { bytes.count >= $0.minimumByteCount && $0.matches(bytes) }?.mime
    }

    private struct Signature {
        let mime: String
        let minimumByteCount: Int
        let matches: ([UInt8]) -> Bool
    }

    private static let signatures: [Signature] = [
        Signature(mime: "audio/aac", minimumByteCount: 2) {
            $0.starts(with: [0xFF, 0xF1])
        },
        Signature(mime: "video/mp4", minimumByteCount: 28) {
            ($0.starts(with: [0x00, 0x00, 0x00]) && ($0[3] == 0x18 || $0[3] == 0x20) && $0.has("ftyp", at: 4)) ||
                $0.has("3gp5", at: 0) ||
                $0.starts(with: [0x00, 0x00, 0x00, 0x1C] + Array("ftypisom".utf8)) ||
                $0.starts(with: [0x00, 0x00, 0x00, 0x1C] + Array("ftypmp42".utf8))
        },
        Signature(mime: "video/x-m4v", minimumByteCount: 11) {
            $0.starts(with: [0x00, 0x00, 0x00, 0x1C] + Array("ftypM4V".utf8))
        },
        Signature(mime: "audio/midi", minimumByteCount: 4) {
            $0.has("MThd", at: 0)
        },
        Signature(mime: "video/x-matroska", minimumByteCount: 4) {
            isEBML($0, docType: "matroska")
        },
        Signature(mime: "video/webm", minimumByteCount: 4) {
            isEBML($0, docType: "webm")
        },
        Signature(mime: "video/quicktime", minimumByteCount: 8) {
            $0.starts(with: [0x00, 0x00, 0x00, 0x14] + Array("ftyp".utf8))
        },
        Signature(mime: "video/x-msvideo", minimumByteCount: 11) {
            $0.has("RIFF", at: 0) && $0.has("AVI", at: 8)
        },
        Signature(mime: "video/x-ms-wmv", minimumByteCount: 10) {
            $0.starts(with: [0x30, 0x26, 0xB2, 0x75, 0x8E, 0x66, 0xCF, 0x11, 0xA6, 0xD9])
        },
        Signature(mime: "video/mpeg", minimumByteCount: 4) {
            $0.starts(with: [0x00, 0x00, 0x01]) && (0xB0...0xBF).contains($0[3])
        },
        Signature(mime: "audio/mpeg", minimumByteCount: 3) {
            $0.has("ID3", at: 0) || $0.starts(with: [0xFF, 0xFB])
        },
        Signature(mime: "audio/m4a", minimumByteCount: 11) {
            $0.has("M4A ", at: 0) || $0.has("ftypM4A", at: 4)
        },
        Signature(mime: "audio/opus", minimumByteCount: 36) {
            $0.has("OpusHead", at: 28)
        },
        Signature(mime: "audio/ogg", minimumByteCount: 4) {
            $0.has("OggS", at: 0)
        },
        Signature(mime: "audio/x-flac", minimumByteCount: 4) {
            $0.has("fLaC", at: 0)
        },
        Signature(mime: "audio/x-wav", minimumByteCount: 12) {
            $0.has("RIFF", at: 0) && $0.has("WAVE", at: 8)
        },
        Signature(mime: "audio/amr", minimumByteCount: 6) {
            $0.has("#!AMR\n", at: 0)
        },
        Signature(mime: "video/x-flv", minimumByteCount: 4) {
            $0.starts(with: Array("FLV".utf8) + [0x01])
        }
    ]

    /// Matroska and WebM share the EBML header and differ in the DocType element (ID 0x4282).
    private static func isEBML(_ bytes: [UInt8], docType: String) -> Bool {
        guard bytes.starts(with: [0x1A, 0x45, 0xDF, 0xA3]) else { return false }
        let header = Array(bytes.prefix(4100).dropFirst(4))
        guard let idIndex = header.indices.dropLast().first(where: { header[$0] == 0x42 && header[$0 + 1] == 0x82 }) else {
            return false
        }
        return header.has(docType, at: idIndex + 3)
    }
}

private extension Array where Element == UInt8 {
    func has(_ ascii: String, at offset: Int) -> Bool {
        let expected = Array(ascii.utf8)
        return count >= offset + expected.count && self[offset..<offset + expected.count].elementsEqual(expected)
    }
}
