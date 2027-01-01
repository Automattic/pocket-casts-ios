import Foundation

public final class SizeFormatter: Sendable {
    public static let shared = SizeFormatter()
    public var placeholder: String {
        defaultFormat(bytes: 0)
    }

    public func defaultFormat(bytes: Int64) -> String {
        let formatter = ByteCountFormatter()
        formatter.allowedUnits = [.useGB, .useMB, .useKB]
        formatter.countStyle = .file
        formatter.allowsNonnumericFormatting = false

        return formatter.string(fromByteCount: bytes)
    }

    public func noDecimalFormat(bytes: Int64) -> String {
        let formatter = ByteCountFormatter()
        formatter.countStyle = .file
        formatter.allowsNonnumericFormatting = false

        return formatter.string(fromByteCount: bytes)
    }
}
