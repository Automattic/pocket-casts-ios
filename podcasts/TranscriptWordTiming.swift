import Foundation

/// The estimated time span of one word inside a transcript cue.
///
/// Transcripts only time whole cues, so these spans are interpolated: a cue's duration is shared
/// between its words in proportion to how long each one takes to say.
struct TranscriptWordTiming: Equatable, Sendable {
    let startTime: Double
    let endTime: Double
    /// The word's range in the transcript's full text, punctuation attached to it included.
    let characterRange: NSRange
}

enum TranscriptWordInterpolator {

    /// Extra weight, in syllables, for the pause a speaker makes after a comma-like mark.
    static let shortPauseWeight = 0.5
    /// Extra weight, in syllables, for the pause a speaker makes at the end of a sentence.
    static let longPauseWeight = 1.0

    private static let wordRegex = try! NSRegularExpression(pattern: "\\S+")
    private static let shortPauseMarks: Set<Character> = [",", ";", ":", "\u{2013}", "\u{2014}"]
    private static let longPauseMarks: Set<Character> = [".", "!", "?", "\u{2026}"]
    private static let closingMarks = CharacterSet(charactersIn: "\"')]\u{201D}\u{2019}")
    private static let vowels: Set<Character> = ["a", "e", "i", "o", "u", "y"]

    /// Splits `cue` into words and interpolates when each is spoken.
    ///
    /// - Parameter text: the transcript's full text, which `cue.characterRange` points into.
    /// - Returns: the words in reading order. They cover the cue's whole duration back to back,
    ///   with each word's span holding the pause that follows it.
    static func words(in cue: TranscriptCue, text: NSString) -> [TranscriptWordTiming] {
        let cueRange = NSIntersectionRange(cue.characterRange, NSRange(location: 0, length: text.length))
        guard cueRange.length > 0 else { return [] }

        let tokens: [(range: NSRange, weight: Double)] = wordRegex.matches(in: text as String, range: cueRange).map {
            ($0.range, weight(of: text.substring(with: $0.range)))
        }
        guard !tokens.isEmpty else { return [] }

        let totalWeight = tokens.reduce(0) { $0 + $1.weight }
        let duration = max(0, cue.endTime - cue.startTime)
        var elapsedWeight = 0.0

        return tokens.enumerated().map { index, token in
            let start = cue.startTime + duration * elapsedWeight / totalWeight
            elapsedWeight += token.weight
            // Pin the last word to the cue's end so rounding never leaves a gap.
            let end = index == tokens.count - 1 ? cue.endTime : cue.startTime + duration * elapsedWeight / totalWeight
            return TranscriptWordTiming(startTime: start, endTime: end, characterRange: token.range)
        }
    }

    /// The index of the word being spoken at `time`, clamped to the first and last words.
    static func wordIndex(at time: Double, in words: [TranscriptWordTiming]) -> Int? {
        guard !words.isEmpty else { return nil }
        return words.firstIndex { time < $0.endTime } ?? words.count - 1
    }

    /// How long `word` takes to say, in syllables, with the pause after any trailing punctuation.
    static func weight(of word: String) -> Double {
        // A standalone mark such as "—" isn't spoken: it only stands for the pause it makes.
        let isSpoken = word.contains { $0.isLetter || $0.isNumber }
        let spoken = isSpoken ? Double(syllableCount(of: word)) : 0
        // Look past closing quotes and brackets: `said."` still ends a sentence.
        guard let last = word.trimmingCharacters(in: closingMarks).last else {
            return isSpoken ? spoken : shortPauseWeight
        }
        if longPauseMarks.contains(last) {
            return spoken + longPauseWeight
        }
        if shortPauseMarks.contains(last) {
            return spoken + shortPauseWeight
        }
        // Never zero, so every token gets some time and the weights can't all sum to zero.
        return isSpoken ? spoken : shortPauseWeight
    }

    /// A rough syllable count. Never less than 1, so every word gets some time on screen.
    ///
    /// - Latin script: counts vowel groups, dropping a silent final "e" ("make", but not "table").
    /// - Numbers: one syllable per digit, since "1999" takes a while to read out.
    /// - Other scripts, where vowel groups mean nothing: one syllable per two letters.
    static func syllableCount(of word: String) -> Int {
        let letters = word.lowercased().filter { $0.isLetter }
        let digits = word.filter { $0.isNumber }.count

        guard !letters.isEmpty else {
            return max(1, digits)
        }

        guard letters.contains(where: { vowels.contains($0) }) else {
            // "hmm" and "shh" are a single beat; scripts without these vowels are not.
            let isLatin = letters.allSatisfy { $0.isASCII }
            return max(1, digits + (isLatin ? 1 : (letters.count + 1) / 2))
        }

        var count = 0
        var previousWasVowel = false
        for character in letters {
            let isVowel = vowels.contains(character)
            if isVowel, !previousWasVowel {
                count += 1
            }
            previousWasVowel = isVowel
        }

        if count > 1, letters.hasSuffix("e"), !letters.hasSuffix("le"), !letters.hasSuffix("ee") {
            count -= 1
        }

        return max(1, count + digits)
    }
}
