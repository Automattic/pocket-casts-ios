#if targetEnvironment(macCatalyst)
import Foundation

struct MatchResult {
    var timestamp: Float
    var score: Float
}

struct WindowedFingerprint {
    var timestampMs: UInt32
    var durationMs: UInt32
    var hashes: [UInt32]
}

final class CheckpointMatcher: @unchecked Sendable {
    func add(timestamp: Float, hashes: [UInt32], duration: Float) {}
    func findTopMatches(queryHashes: [UInt32], maxResults: UInt32) -> [MatchResult] { [] }
}

final class StreamingWindowedFingerprinter: @unchecked Sendable {
    init(sampleRate: UInt32, channels: UInt16, windowDurationMs: UInt32, windowIntervalMs: UInt32) {}
    func pushSamplesF32(samples: [Float], channels: UInt16) -> [WindowedFingerprint] { [] }
    func flush() -> [WindowedFingerprint] { [] }
}
#endif
