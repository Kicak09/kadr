import XCTest
#if canImport(Kadr)
@testable import Kadr
#endif

/// Choosing, correcting and reading the words of a film, and single pauses
final class TranscriptPageTests: XCTestCase {
    /// Words of 0.8 s, one every second
    private func words(_ text: String) -> [TranscriptWord] {
        text.split(separator: " ").enumerated().map { TranscriptWord(text: String($1), start: Double($0), end: Double($0) + 0.8) }
    }

    private func film(_ words: [TranscriptWord], length: Double = 20) -> (ProjectDocument, MediaItem) {
        var document = ProjectDocument(name: "Rozmowa")
        var item = MediaItem(kind: .video, fileName: "a.mov", title: "Rozmowa", duration: length)
        item.transcript = words
        document.media[item.id] = item
        document.clips = [VideoClip(mediaID: item.id, sourceStart: 0, sourceEnd: length)]
        return (document, item)
    }

    // MARK: Choosing

    func testHoldingAndDraggingChoosesInBothDirections() {
        let words = words("Ala ma kota. Kot ma psa i dom. Koniec.")
        let page = TranscriptPage(words: words)
        XCTAssertEqual(page.sentences.count, 3)
        let forward = page.words(from: words[1].id, to: words[6].id)
        XCTAssertEqual(forward.map(\.text), ["ma", "kota.", "Kot", "ma", "psa", "i"])
        XCTAssertEqual(page.words(from: words[6].id, to: words[1].id), forward)
        XCTAssertEqual(page.words(from: words[2].id, to: words[2].id), [words[2]])
        XCTAssertTrue(page.words(from: words[2].id, to: UUID()).isEmpty)
    }

    func testChosenWordsAreCutTogetherAndComeBackTogether() {
        let words = words("Ala ma kota. Kot ma psa i dom. Koniec.")
        let (before, item) = film(words)
        var document = before
        let chosen = Set(TranscriptPage(words: words).words(from: words[7].id, to: words[1].id).map(\.id))
        document.editTimeline { $0.updateWords(chosen) { $0.isCut = true } }
        XCTAssertEqual(document.media[item.id]?.transcript.filter(\.isCut).count, 7)
        XCTAssertLessThan(document.edl.duration, before.edl.duration - 5)
        document.editTimeline { $0.updateWords(chosen) { $0.isCut = false } }
        XCTAssertEqual(document.edl.duration, before.edl.duration, accuracy: 0.01)
    }

    func testAFingerFindsItsWord() {
        // Two lines: 0 1 2 | 3 4
        let lines = WordLines(widths: [40, 40, 40, 60, 30], width: 130, line: 44)
        XCTAssertEqual(lines.frames.map(\.minY), [0, 0, 0, 46, 46])
        XCTAssertEqual(lines.height, 90)
        XCTAssertEqual(lines.hit(CGPoint(x: 45, y: 20)), 1)
        XCTAssertNil(lines.hit(CGPoint(x: 125, y: 60)))
        // Beside the text the closest word of the same line counts.
        XCTAssertEqual(lines.nearest(to: CGPoint(x: 400, y: 20)), 2)
        XCTAssertEqual(lines.nearest(to: CGPoint(x: 400, y: 300)), 4)
        XCTAssertEqual(lines.nearest(to: CGPoint(x: -10, y: 60)), 3)
    }

    func testToolsStandBesideTheChoiceAndNeverOnIt() {
        func place(_ y: CGFloat, _ height: CGFloat) -> CGFloat { WordLines.barPlace(for: CGRect(x: 0, y: y, width: 100, height: height), page: 300, bar: 52) }
        XCTAssertEqual(place(20, 44), 70)
        XCTAssertEqual(place(240, 44), 182)
        // The choice fills the page, or was scrolled away.
        XCTAssertEqual(place(-20, 400), 242)
        XCTAssertEqual(place(-200, 44), 242)
        XCTAssertEqual(WordLines.barPlace(for: nil, page: 300, bar: 52), 242)
    }

    // MARK: Reading

    func testPlayingInsideASentenceDividesNothingAgain() {
        let memo = TranscriptPageMemo()
        let words = words("Ala ma kota. Kot ma psa i dom. Koniec.")
        for step in 0..<100 {
            let page = memo.page(words: words, shots: nil, pauses: [])
            let time = 3.05 + Double(step) * 0.04
            XCTAssertEqual(page.reading(at: time)?.sentence, words[3].id)
            _ = memo.hits("kot")
        }
        XCTAssertEqual(memo.divisions, 1)
        XCTAssertEqual(memo.hits("kot"), [words[2].id, words[3].id])
        XCTAssertEqual(memo.hits("KOT ma"), [words[3].id])
        var other = words
        other[0].isCut = true
        XCTAssertEqual(memo.page(words: other, shots: nil, pauses: []).sentences[0].words[0].isCut, true)
        XCTAssertEqual(memo.divisions, 2)
        // Between two words the sentence stays, but no word is spoken.
        XCTAssertNil(memo.page.reading(at: 3.9)?.word)
        XCTAssertNil(memo.page.reading(at: -1))
    }

    func testWordsWithoutAShotAreMarked() {
        let page = TranscriptPage(words: words("raz dwa trzy cztery"), shots: [TimeSpan(start: 0, end: 1), TimeSpan(start: 3, end: 4)])
        XCTAssertEqual(page.sentences[0].outside, [1, 2])
    }

    // MARK: Correcting

    func testCorrectingASentenceKeepsTheTimeOfItsWords() throws {
        let old = words("Witaj w moim studjo nagran dzis")
        let new = try XCTUnwrap(WordRewrite.apply("Witaj w moim studio nagrań dziś", to: old.map(\.id), in: old))
        XCTAssertEqual(new.map(\.text), ["Witaj", "w", "moim", "studio", "nagrań", "dziś"])
        XCTAssertEqual(new.map(\.start), old.map(\.start))
        XCTAssertEqual(new.map(\.end), old.map(\.end))
        XCTAssertEqual(new.map(\.id), old.map(\.id))
    }

    func testAddedAndRemovedWordsLeaveTheOthersAlone() throws {
        let old = words("Ala ma kota")
        let longer = try XCTUnwrap(WordRewrite.apply("Ala ma dużego kota", to: old.map(\.id), in: old))
        XCTAssertEqual(longer.map(\.text), ["Ala", "ma", "dużego", "kota"])
        XCTAssertEqual(longer.last, old.last)
        XCTAssertEqual(longer[0], old[0])
        XCTAssertEqual(longer[2].end, old[1].end, accuracy: 0.001)
        // A word taken out of the caption can still be cut out of the film.
        let shorter = try XCTUnwrap(WordRewrite.apply("Ala kota", to: old.map(\.id), in: old))
        XCTAssertEqual(shorter.map(\.text), ["Ala", "ma", "kota"])
        XCTAssertEqual(shorter[1].isHidden, true)
        XCTAssertEqual(shorter[2], old[2])
    }

    func testAnExchangedWordIsOfferedEverywhere() {
        let pair = WordRewrite.exchanged(["To", "jest", "kadre"], by: "To jest Kadr")
        XCTAssertEqual(pair?.old, "kadre")
        XCTAssertEqual(pair?.new, "Kadr")
        XCTAssertNil(WordRewrite.exchanged(["To", "jest"], by: "To jest"))
    }

    func testReturnGoesToTheNextWordOfTheCaptions() {
        var words = words("Ala ma kota. Kot ma psa.")
        words[3].isCut = true
        words[4].isHidden = true
        XCTAssertEqual(TranscriptPage(words: words).nextShown(after: words[2].id), words[5].id)
        XCTAssertNil(TranscriptPage(words: words).nextShown(after: words[5].id))
    }

    func testDoubtfulWordsAreVisitedInARoundAndClearedByReading() throws {
        var words = words("Ala ma kota i psa")
        words[1].confidence = 0.2
        words[3].confidence = 0.9
        words[4].confidence = 0.4
        let page = TranscriptPage(words: words)
        XCTAssertEqual(page.doubts, 2)
        XCTAssertEqual(page.nextDoubt(after: nil), words[1].id)
        XCTAssertEqual(page.nextDoubt(after: words[1].id), words[4].id)
        XCTAssertEqual(page.nextDoubt(after: words[4].id), words[1].id)
        let read = try XCTUnwrap(WordRewrite.apply("Ala ma kota i psa", to: words.map(\.id), in: words))
        XCTAssertEqual(TranscriptPage(words: read).doubts, 0)
    }

    func testOldFilmsWithoutConfidenceAndKeptPausesOpen() throws {
        let (document, item) = film(words("Ala ma kota"))
        let data = try JSONEncoder().encode(document)
        let text = String(decoding: data, as: UTF8.self)
        XCTAssertFalse(text.contains("confidence"))
        XCTAssertFalse(text.contains("keptPauses"))
        let opened = try JSONDecoder().decode(ProjectDocument.self, from: data)
        XCTAssertEqual(opened.media[item.id]?.transcript.first?.confidence, nil)
        XCTAssertEqual(opened.media[item.id]?.transcript.contains(where: \.isDoubtful), false)
    }

    // MARK: Pauses

    func testAPauseBroughtBackStaysWithAnyOtherLimit() throws {
        var (document, item) = film(words("Ala ma kota"))
        // Speech with two silences of two seconds each
        let speech = [item.id: [TimeSpan(start: 0, end: 4), TimeSpan(start: 6, end: 10), TimeSpan(start: 12, end: 20)]]
        func cut(_ settings: PauseSettings) { for (id, spans) in document.pauseCuts(speech: speech, settings: settings) { document.media[id]?.pauseCuts = spans } }
        cut(.natural)
        let all = try XCTUnwrap(document.media[item.id]?.pauses)
        XCTAssertEqual(all.filter(\.isCut).count, 2)
        XCTAssertEqual(document.effect(of: document.pauseCuts(speech: speech, settings: .natural)).count, 2)
        let shorter = document.edl.duration

        document.setPause(all[0], isCut: false)
        XCTAssertEqual(document.edl.duration, shorter + all[0].span.duration, accuracy: 0.05)
        cut(.dynamic)
        XCTAssertEqual(document.media[item.id]?.pauses.map(\.isCut), [false, true])
        XCTAssertEqual(document.effect(of: document.pauseCuts(speech: speech, settings: .dynamic)).count, 1)

        let kept = try XCTUnwrap(document.media[item.id]?.pauses.first)
        document.setPause(kept, isCut: true)
        XCTAssertEqual(document.media[item.id]?.pauses.map(\.isCut), [true, true])
        XCTAssertNil(document.media[item.id]?.keptPauses)
    }

    func testAPauseIsFoundAtItsRedLine() throws {
        var (document, item) = film(words("Ala ma kota"))
        document.media[item.id]?.pauseCuts = [TimeSpan(start: 5, end: 7)]
        let joint = try XCTUnwrap(document.edl.segments.dropFirst().first?.start)
        XCTAssertEqual(document.pause(atJoint: joint)?.span, TimeSpan(start: 5, end: 7))
        XCTAssertNil(document.pause(atJoint: joint + 1))
    }

    func testPausesStandInFrontOfTheirWord() {
        let words = [TranscriptWord(text: "Ala", start: 0, end: 1), TranscriptWord(text: "ma", start: 3, end: 4), TranscriptWord(text: "kota.", start: 4, end: 5)]
        let pause = SpokenPause(mediaID: UUID(), span: TimeSpan(start: 1.2, end: 2.8), isCut: true)
        XCTAssertEqual(TranscriptPage(words: words, pauses: [pause]).sentences[0].pauses, [1: [pause]])
        var cut = words
        cut[0].isCut = true
        XCTAssertTrue(TranscriptPage(words: cut, pauses: [pause]).sentences[0].pauses.isEmpty)
    }

    // MARK: Reels

    func testChosenWordsBecomeAReelOfTheirOwn() throws {
        var words = words("Ala ma kota. Kot ma psa.")
        words[1].isCut = true
        let own = try XCTUnwrap(HighlightFinder.own(Array(words[1...4]), cuts: [TimeSpan(start: 3, end: 3.5)]))
        XCTAssertTrue(own.isOwn)
        XCTAssertEqual(own.span, TimeSpan(start: 2, end: 4.8))
        XCTAssertEqual(own.duration, 2.3, accuracy: 0.001)
        XCTAssertNil(HighlightFinder.own([words[1]]))
    }
}
