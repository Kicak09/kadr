import XCTest
@testable import Kadr

final class HighlightAndTakeTests: XCTestCase {
    /// Words of 0.3 s; `|` is a pause of 1 s, `||` of 8 s.
    private func transcript(_ text: String) -> [TranscriptWord] {
        var time = 0.0
        var words: [TranscriptWord] = []
        for part in text.split(whereSeparator: \.isWhitespace) {
            if part == "|" { time += 1; continue }
            if part == "||" { time += 8; continue }
            words.append(TranscriptWord(text: String(part), start: time, end: time + 0.28))
            time += 0.3
        }
        return words
    }

    func testFindsTheHookAndStaysInsideTheLength() throws {
        let filler = String(repeating: "No i wtedy poszliśmy dalej tą samą drogą co zawsze. ", count: 12)
        let hook = "Dlaczego większość nagrań brzmi źle? Największy błąd to odległość mikrofonu od ust. Mikrofon postaw 20 centymetrów od siebie. Taka odległość usuwa pogłos i nagranie od razu brzmi lepiej. "
        let words = transcript(filler + "|| " + hook + "|| " + filler)
        let found = HighlightFinder.find(in: words, length: 6...20)
        let best = try XCTUnwrap(found.first)
        XCTAssertTrue(best.title.hasPrefix("Dlaczego większość"), best.title)
        XCTAssertTrue(best.reasons.contains(.question))
        XCTAssertTrue(best.reasons.contains(.complete))
        for highlight in found { XCTAssertTrue((6...20).contains(highlight.duration)) }
        for (index, a) in found.enumerated() {
            for b in found.dropFirst(index + 1) { XCTAssertTrue(a.span.end <= b.span.start || b.span.end <= a.span.start) }
        }
    }

    func testCutsCountAsShorter() {
        let words = transcript(String(repeating: "Możesz nagrywać spokojnie każdego dnia rano. ", count: 5))
        let cuts = [TimeSpan(start: 2, end: 6)]
        let found = HighlightFinder.find(in: words, cuts: cuts, length: 4...6)
        XCTAssertFalse(found.isEmpty)
        for highlight in found { XCTAssertLessThanOrEqual(highlight.duration, 6) }
        XCTAssertTrue(HighlightFinder.find(in: [], length: 4...6).isEmpty)
    }

    func testAnHourOfSpeechIsFast() {
        let words = transcript(String(repeating: "Dziś opowiem o świetle w małym pokoju. Jak ustawić lampę przy oknie? ", count: 900))
        let start = Date()
        XCTAssertEqual(HighlightFinder.find(in: words, length: 28...60).count, 8)
        XCTAssertLessThan(Date().timeIntervalSince(start), 5)
    }

    func testRepeatedSentencesKeepTheCompleteLastTake() throws {
        let words = transcript("Cześć, dzisiaj pokażę wam | Cześć, dzisiaj pokażę wam mój yyy warsztat. | Dobra jeszcze raz. | Cześć, dzisiaj pokażę wam mój warsztat. | Zaczynamy od stołu przy oknie.")
        let media = UUID()
        let groups = TakeFinder.groups(in: [(media, words)], fillers: FillerDetector.defaultPolishFillers)
        XCTAssertEqual(groups.count, 1)
        let group = try XCTUnwrap(groups.first)
        XCTAssertEqual(group.takes.count, 3)
        XCTAssertEqual(group.takes[group.best].text, "Cześć, dzisiaj pokażę wam mój warsztat.")
    }

    func testDifferentSentencesAreNotTakes() {
        let words = transcript("Najpierw ustaw lampę przy oknie. Potem ustaw kamerę na wysokości oczu. Na koniec sprawdź dźwięk w słuchawkach. To jest ważne. To jest proste.")
        XCTAssertTrue(TakeFinder.groups(in: [(UUID(), words)], fillers: []).isEmpty)
    }

    func testTakesAcrossRecordings() {
        let groups = TakeFinder.groups(in: [(UUID(), transcript("Ten kubek zrobiłem w zeszłym tygodniu.")), (UUID(), transcript("Ten kubek zrobiłam w zeszłym tygodniu."))], fillers: [])
        XCTAssertEqual(groups.first?.takes.count, 2)
    }
}
