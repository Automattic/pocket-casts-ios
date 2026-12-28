import XCTest

@testable import podcasts

final class TranscriptWordInterpolatorTests: XCTestCase {

    private func makeCue(_ text: NSString, start: Double, end: Double) -> TranscriptCue {
        TranscriptCue(startTime: start, endTime: end, characterRange: NSRange(location: 0, length: text.length))
    }

    // MARK: - Syllables

    func testSyllableCountForCommonWords() {
        XCTAssertEqual(TranscriptWordInterpolator.syllableCount(of: "the"), 1)
        XCTAssertEqual(TranscriptWordInterpolator.syllableCount(of: "make"), 1)
        XCTAssertEqual(TranscriptWordInterpolator.syllableCount(of: "table"), 2)
        XCTAssertEqual(TranscriptWordInterpolator.syllableCount(of: "podcast"), 2)
        XCTAssertEqual(TranscriptWordInterpolator.syllableCount(of: "admissions."), 3)
        XCTAssertEqual(TranscriptWordInterpolator.syllableCount(of: "Researchers"), 3)
    }

    func testSyllableCountIsNeverZero() {
        XCTAssertEqual(TranscriptWordInterpolator.syllableCount(of: "—"), 1)
        XCTAssertEqual(TranscriptWordInterpolator.syllableCount(of: "hmm"), 1)
    }

    func testNumbersCountOneSyllablePerDigit() {
        XCTAssertEqual(TranscriptWordInterpolator.syllableCount(of: "1999"), 4)
    }

    // MARK: - Weights

    func testPunctuationAddsAPause() {
        XCTAssertEqual(TranscriptWordInterpolator.weight(of: "right"), 1)
        XCTAssertEqual(TranscriptWordInterpolator.weight(of: "right,"), 1 + TranscriptWordInterpolator.shortPauseWeight)
        XCTAssertEqual(TranscriptWordInterpolator.weight(of: "right."), 1 + TranscriptWordInterpolator.longPauseWeight)
        XCTAssertEqual(TranscriptWordInterpolator.weight(of: "right.\""), 1 + TranscriptWordInterpolator.longPauseWeight)
    }

    func testStandaloneMarksOnlyWeighTheirPause() {
        XCTAssertEqual(TranscriptWordInterpolator.weight(of: "\u{2014}"), TranscriptWordInterpolator.shortPauseWeight)
        XCTAssertEqual(TranscriptWordInterpolator.weight(of: "\u{2026}"), TranscriptWordInterpolator.longPauseWeight)
        XCTAssertEqual(TranscriptWordInterpolator.weight(of: "-"), TranscriptWordInterpolator.shortPauseWeight)
    }

    // MARK: - Interpolation

    func testWordsShareTheCueDurationBySyllables() throws {
        // "go" is 1 syllable and "tomorrow" 3, so "go" gets a quarter of the cue.
        let text: NSString = "go tomorrow"
        let words = TranscriptWordInterpolator.words(in: makeCue(text, start: 10, end: 14), text: text)

        XCTAssertEqual(words.count, 2)
        XCTAssertEqual(text.substring(with: words[0].characterRange), "go")
        XCTAssertEqual(text.substring(with: words[1].characterRange), "tomorrow")
        XCTAssertEqual(words[0].startTime, 10, accuracy: 0.0001)
        XCTAssertEqual(words[0].endTime, 11, accuracy: 0.0001)
        XCTAssertEqual(words[1].startTime, 11, accuracy: 0.0001)
        XCTAssertEqual(words[1].endTime, 14)
    }

    func testWordsCoverTheCueBackToBack() {
        let text: NSString = "Right, and that's why some researchers have floated the lottery idea."
        let words = TranscriptWordInterpolator.words(in: makeCue(text, start: 3, end: 9.5), text: text)

        XCTAssertEqual(words.first?.startTime, 3)
        XCTAssertEqual(words.last?.endTime, 9.5)
        for (previous, next) in zip(words, words.dropFirst()) {
            XCTAssertEqual(previous.endTime, next.startTime, accuracy: 0.0001)
            XCTAssertLessThan(previous.startTime, previous.endTime)
        }
    }

    func testOnlyWordsInsideTheCueRangeAreReturned() {
        let text: NSString = "\nSpeaker 1\nhello there"
        let cueStart = text.range(of: "hello").location
        let cue = TranscriptCue(startTime: 0, endTime: 1, characterRange: NSRange(location: cueStart, length: text.length - cueStart))

        let words = TranscriptWordInterpolator.words(in: cue, text: text).map { text.substring(with: $0.characterRange) }

        XCTAssertEqual(words, ["hello", "there"])
    }

    func testZeroLengthCuePutsEveryWordAtItsStart() {
        let text: NSString = "quick one"
        let words = TranscriptWordInterpolator.words(in: makeCue(text, start: 5, end: 5), text: text)

        XCTAssertEqual(words.map(\.startTime), [5, 5])
        XCTAssertEqual(TranscriptWordInterpolator.wordIndex(at: 5, in: words), 1)
    }

    func testBlankCueHasNoWords() {
        let text: NSString = "   \n "
        XCTAssertTrue(TranscriptWordInterpolator.words(in: makeCue(text, start: 0, end: 1), text: text).isEmpty)
    }

    func testRangePastTheEndOfTheTextIsClamped() {
        let text: NSString = "short"
        let cue = TranscriptCue(startTime: 0, endTime: 1, characterRange: NSRange(location: 0, length: 50))

        XCTAssertEqual(TranscriptWordInterpolator.words(in: cue, text: text).count, 1)
    }

    // MARK: - Lookup

    func testWordIndexFollowsTime() {
        let text: NSString = "go tomorrow"
        let words = TranscriptWordInterpolator.words(in: makeCue(text, start: 10, end: 14), text: text)

        XCTAssertEqual(TranscriptWordInterpolator.wordIndex(at: 9, in: words), 0)
        XCTAssertEqual(TranscriptWordInterpolator.wordIndex(at: 10.5, in: words), 0)
        XCTAssertEqual(TranscriptWordInterpolator.wordIndex(at: 11, in: words), 1)
        XCTAssertEqual(TranscriptWordInterpolator.wordIndex(at: 20, in: words), 1)
        XCTAssertNil(TranscriptWordInterpolator.wordIndex(at: 10, in: []))
    }

    func testWordsFromAParsedTranscript() throws {
        let vtt = """
        WEBVTT

        0:00:00.000 --> 0:00:05.000
        <v Speaker 1>that's the thing about selective admissions.
        """
        let model = try XCTUnwrap(TranscriptModel.makeModel(from: vtt, format: .vtt))
        let text = model.attributedText.string as NSString
        let cue = try XCTUnwrap(model.cues.first)

        let words = TranscriptWordInterpolator.words(in: cue, text: text).map { text.substring(with: $0.characterRange) }

        XCTAssertEqual(words, ["that's", "the", "thing", "about", "selective", "admissions."])
    }
}
