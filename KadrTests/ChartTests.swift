import XCTest
@testable import Kadr

final class ChartTests: XCTestCase {
    /// About as wide as Inter in its bold weight
    private static func measure(_ text: String) -> Double { text.reduce(0) { $0 + ("iljtfr.,:' \u{202F}\u{A0}".contains($1) ? 0.32 : "mwMWŚ".contains($1) ? 0.9 : 0.66) } }
    private let long = [(1850.0, "Październik 2024"), (1240, "Listopad"), (990, "Grudzień świąteczny"), (1410, "Styczeń"), (1620, "Luty"), (1980, "Marzec i kwiecień"), (2210, "Maj"), (1530, "Wrzesień")]

    private func spec(_ json: String) throws -> ChartSpec { try JSONDecoder().decode(ChartSpec.self, from: Data(json.utf8)) }

    private func marks(_ spec: ChartSpec, _ ratio: Double, _ parts: [Double]? = nil) -> [ChartMark] {
        ChartLayout.marks(spec, ratio: ratio, parts: parts ?? spec.parts(local: 100, duration: 200), measure: Self.measure)
    }

    private func boxes(_ marks: [ChartMark]) -> [(text: String, box: CGRect)] {
        marks.compactMap { mark in
            guard case .words(let words) = mark.shape else { return nil }
            let width = Self.measure(words.whole) * words.size
            let x = words.side == .leading ? words.x : words.side == .middle ? words.x - width / 2 : words.x - width
            return (words.whole, CGRect(x: x, y: words.baseline - words.size * 0.74, width: width, height: words.size * 0.94))
        }
    }

    func testPacksSayOnlyWhatDiffers() throws {
        let ring = try spec(#"{"kind": "ring", "values": [75], "unit": "%"}"#)
        XCTAssertEqual(ring.values, [.init(75)])
        XCTAssertTrue(ring.isAnimated && ring.showsValues)
        XCTAssertEqual(ring.text(75), "75%")
        XCTAssertEqual(try JSONDecoder().decode(ChartSpec.self, from: JSONEncoder().encode(ring)), ring)
        // More than fits and less than needed
        XCTAssertEqual(try spec(#"{"kind": "bars", "values": [1,2,3,4,5,6,7,8,9,10]}"#).values.count, 8)
        XCTAssertEqual(try spec(#"{"kind": "pie", "values": [{"value": -4, "label": "a"}]}"#).values, [.init(0, "a"), .init(0)])
        XCTAssertEqual(try spec(#"{"kind": "line", "values": [-4, 2], "second": [1]}"#).second, [1, 0])
        XCTAssertThrowsError(try spec(#"{"kind": "cake", "values": [1]}"#))
    }

    func testNumbersAreWrittenAndReadInPolish() {
        XCTAssertEqual(ChartSpec.text(1850, places: 0), "1\u{202F}850")
        XCTAssertEqual(ChartSpec.text(1_234_567.5, places: 1), "1\u{202F}234\u{202F}567,5")
        XCTAssertEqual(ChartSpec.text(-0.4, places: 1), "−0,4")
        XCTAssertEqual(ChartSpec.text(-0.04, places: 1), "0,0")
        for (text, value) in [("1 850,5", 1850.5), ("−12.4", -12.4), ("75%", 75), ("1.250,5", 1250.5), ("1,250.5", 1250.5), ("12,", 12), (",5", 0.5), ("1 200 zł", 1200)] { XCTAssertEqual(ChartSpec.number(text), value, text) }
        for text in ["", "-", "abc", "12a4", "3/4"] { XCTAssertNil(ChartSpec.number(text), text) }
        XCTAssertEqual(ChartSpec.places(of: [75, 12.5]), 1)
        XCTAssertEqual(ChartSpec.places(of: [1.0 / 3]), 2)
    }

    func testSeveralValuesArePastedAtOnce() {
        func values(_ text: String) -> [ChartSpec.Value]? { ChartSpec.values(text) }
        let three: [ChartSpec.Value] = [.init(12), .init(18), .init(30)]
        for text in ["12, 18, 30", "12,18,30", "12 18 30", "12;18;30", "12\n18\n30", "12\t18\t30"] { XCTAssertEqual(values(text), three, text) }
        XCTAssertEqual(values("12,5; 18,25"), [.init(12.5), .init(18.25)])
        XCTAssertEqual(values("Maj 12\nCzerwiec: 1 200 zł"), [.init(12, "Maj"), .init(1200, "Czerwiec")])
        XCTAssertEqual(values("Maj 12 Czerwiec 18"), [.init(12, "Maj"), .init(18, "Czerwiec")])
        XCTAssertEqual(values("Maj 12, Czerwiec 18"), [.init(12, "Maj"), .init(18, "Czerwiec")])
        XCTAssertEqual(values("2023\t14\n2024\t19"), [.init(14, "2023"), .init(19, "2024")])
        XCTAssertNil(values("1 850"))
        XCTAssertNil(values("12,5"))
        XCTAssertNil(values("tekst"))
    }

    func testValuesGrowOneAfterTheOtherAndRest() {
        var bars = ChartSpec(.bars, [.init(3), .init(5), .init(4)])
        XCTAssertEqual(bars.parts(local: 0, duration: 10), [0, 0, 0])
        XCTAssertEqual(bars.parts(local: 1.4, duration: 10), [1, 1, 1])
        XCTAssertEqual(bars.parts(local: 1.4, duration: 10), bars.parts(local: 9, duration: 10))
        let early = bars.parts(local: 0.5, duration: 10)
        XCTAssertGreaterThan(early[0], early[1])
        XCTAssertGreaterThan(early[1], early[2])
        // Between two values nothing moves, so nothing is drawn again.
        bars.pause = 2
        XCTAssertEqual(bars.parts(local: 1.6, duration: 60), [1, 0, 0])
        XCTAssertEqual(bars.parts(local: 1.6, duration: 60), bars.parts(local: 2, duration: 60))
        XCTAssertEqual(bars.parts(local: bars.growth, duration: 60), [1, 1, 1])
        // A clip that is too short shows everything all the same.
        XCTAssertEqual(bars.parts(local: 2.7, duration: 3), [1, 1, 1])
        bars.isAnimated = false
        XCTAssertEqual(bars.parts(local: 0, duration: 3), [1, 1, 1])
        for kind in ChartSpec.Kind.allCases {
            var spec = ChartSpec(kind, long.prefix(kind.room.upperBound).map { .init($0.0, $0.1) })
            for pause in [0.0, 0.7] {
                spec.pause = pause
                var last = Array(repeating: 0.0, count: spec.values.count)
                for step in 0...200 {
                    let parts = spec.parts(local: Double(step) / 200 * spec.growth, duration: 100)
                    XCTAssertTrue(zip(parts, last).allSatisfy { $0 >= $1 - 1e-9 && (0...1).contains($0) }, "\(kind) \(step)")
                    last = parts
                }
                XCTAssertTrue(last.allSatisfy { $0 == 1 }, "\(kind)")
            }
        }
    }

    func testCountingEndsAtTheValueAndNeverPassesIt() {
        let spec = ChartSpec(.number, [.init(12.5)])
        XCTAssertEqual(spec.text(spec.counted(12.5, 0)), "0,0")
        XCTAssertEqual(spec.text(spec.counted(12.5, 1)), "12,5")
        XCTAssertLessThan(spec.counted(12.5, 0.999), 12.5)
    }

    func testRingsAndBarsFillByTheirMaximum() {
        XCTAssertEqual(ChartSpec(.ring, [.init(75)]).top, 100)
        XCTAssertEqual(ChartSpec(.progress, [.init(180)]).top, 200)
        XCTAssertEqual(ChartSpec(.bars, [.init(3), .init(8)]).top, 8)
        XCTAssertEqual(ChartSpec(.pie, [.init(3), .init(8)]).top, 11)
        var bars = ChartSpec(.bars, [.init(0), .init(0)])
        XCTAssertEqual(bars.top, 1)
        bars.maximum = -3
        bars.clean()
        XCTAssertNil(bars.maximum)
    }

    /// Eight long names in every form: nothing leaves the picture and no two texts meet.
    func testWordsNeitherMeetNorLeaveThePicture() {
        for kind in ChartSpec.Kind.allCases {
            for (unit, title) in [("", nil), ("zł", "Wydatki całej rodziny w ostatnich miesiącach roku"), ("%", "Krótko")] as [(String, String?)] {
                for ratio in [1.0, 1.39, 0.8] {
                    for ground in ChartSpec.Ground.allCases {
                        for count in Set([kind.room.lowerBound, min(5, kind.room.upperBound), kind.room.upperBound]) {
                            var spec = ChartSpec(kind, long.prefix(count).map { .init($0.0, $0.1) })
                            (spec.unit, spec.title, spec.ground) = (unit, title, ground)
                            let name = "\(kind) \(unit) \(ratio) \(ground) \(count)"
                            let texts = boxes(marks(spec, ratio))
                            for (index, text) in texts.enumerated() {
                                XCTAssertTrue(text.box.minX > -1 && text.box.maxX < 1001 && text.box.minY > -1 && text.box.maxY < 1000 / ratio + 6, "\(name): \(text)")
                                for other in texts[..<index] {
                                    let shared = text.box.intersection(other.box)
                                    XCTAssertTrue(shared.isNull || shared.width < 3 || shared.height < 5, "\(name): \(text) \(other)")
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    /// What stands beside a running number does not move.
    func testLayoutKeepsItsPlacesWhileItGrows() {
        for kind in ChartSpec.Kind.allCases where kind != .line {
            var spec = ChartSpec(kind, long.prefix(kind.room.upperBound).map { .init($0.0, $0.1) })
            spec.unit = "zł"
            let end = boxes(marks(spec, 1.39))
            for text in boxes(marks(spec, 1.39, Array(repeating: 0.4, count: spec.values.count))) {
                XCTAssertTrue(end.contains { $0.text == text.text && abs($0.box.minX - text.box.minX) < 0.01 && abs($0.box.width - text.box.width) < 0.01 }, "\(kind) \(text)")
            }
        }
    }

    func testLineGoesBelowZeroAndKeepsItsHead() {
        let spec = ChartSpec(.line, [.init(3), .init(-4), .init(6)])
        let all = marks(spec, 1.39, [1, 0.7, 0])
        for mark in all {
            guard case .path(let points, _, _, _) = mark.shape else { continue }
            XCTAssertTrue(points.allSatisfy { $0.x.isFinite && $0.y > 0 && $0.y < 720 }, "\(points)")
        }
        // On the way from 3 to -4
        XCTAssertTrue(all.contains { if case .words(let words) = $0.shape { words.shown == "−1" } else { false } })
    }

    func testNeighboursAreMovedApartAsLittleAsPossible() {
        XCTAssertEqual(ChartLayout.spread([100, 300], apart: 50, from: 0, to: 400), [100, 300])
        XCTAssertEqual(ChartLayout.spread([100, 110], apart: 50, from: 0, to: 400), [80, 130])
        XCTAssertEqual(ChartLayout.spread([0, 0, 0], apart: 50, from: 0, to: 400), [0, 50, 100])
        XCTAssertEqual(ChartLayout.spread([], apart: 50, from: 0, to: 400), [])
    }

    func testAnotherDrawingKeepsTheNumbers() {
        var bars = ChartSpec(.bars, [.init(3, "a"), .init(5, "b"), .init(9, "c")])
        bars.unit = "km"
        let pie = ChartSpec(.pie, [.init(1), .init(2)]).taking(valuesOf: bars)
        XCTAssertEqual(pie.values, bars.values)
        XCTAssertEqual(pie.unit, "km")
        XCTAssertEqual(ChartSpec(.ring, [.init(75)]).taking(valuesOf: bars).values, [.init(3, "a")])
        XCTAssertEqual(ChartSpec(.bars, [.init(1), .init(2)]).taking(valuesOf: ChartSpec(.ring, [.init(75)])).values, [.init(75), .init(2)])
    }

    // MARK: In the film

    func testValuesTravelWithTheElement() throws {
        var film = ProjectDocument(name: "Film")
        let item = MediaItem(kind: .image, fileName: "a.png", title: "Wykres (Wykresy)", width: 1000, height: 720)
        film.media[item.id] = item
        let video = MediaItem(kind: .video, fileName: "a.mov", title: "a", duration: 20, width: 1920, height: 1080)
        film.media[video.id] = video
        film.clips = [VideoClip(mediaID: video.id, sourceStart: 0, sourceEnd: 20)]
        var clip = OverlayClip(mediaID: item.id, start: 0, duration: 6)
        (clip.isGraphic, clip.chart) = (true, ChartSpec(.bars, [.init(3), .init(5)]))
        film.overlays = [clip]
        XCTAssertEqual(try JSONDecoder().decode(ProjectDocument.self, from: JSONEncoder().encode(film)).overlays[0].chart, clip.chart)
        // Old films know nothing of it.
        clip.chart = nil
        XCTAssertFalse(String(decoding: try JSONEncoder().encode(clip), as: UTF8.self).contains("chart"))
        let set = film.elements([film.overlays[0].id])
        var other = film
        other.overlays = []
        other.paste(set, at: [1])
        XCTAssertEqual(other.overlays.first?.chart, film.overlays[0].chart)
        // Two charts with other numbers are two entries in "W filmie".
        other.overlays.append(film.overlays[0])
        other.overlays[other.overlays.count - 1].id = UUID()
        other.overlays[other.overlays.count - 1].chart?.values[0].value = 9
        XCTAssertEqual(other.usedOverlays.count, 2)
    }

    // MARK: Numbers in texts

    private func counted(_ text: String, _ part: Double) -> [String] { TitleClip(text: text, start: 0, style: CaptionStyle()).cue.counting(part).words.map(\.text) }

    func testTextsCountOnlyAmounts() {
        XCTAssertEqual(counted("12,5 %", 0), ["0,0", "%"])
        XCTAssertEqual(counted("12,5 %", 1), ["12,5", "%"])
        XCTAssertEqual(counted("1 850 m", 0), ["", "0", "m"])
        XCTAssertEqual(counted("1 850,5 zł", 0), ["", "0,0", "zł"])
        XCTAssertEqual(counted("1 850,5 zł", 1), ["1", "850,5", "zł"])
        XCTAssertEqual(counted("1\u{A0}850\u{A0}m", 0), ["0\u{A0}m"])
        for text in ["3/4", "5:40", "10–12", "01", "A4", "16:9", "24.12.2025", "bez liczb"] {
            XCTAssertEqual(counted(text, 0).joined(separator: " "), text)
            XCTAssertFalse(TitleClip(text: text, start: 0, style: CaptionStyle()).cue.canCount, text)
        }
        XCTAssertTrue(TitleClip(text: "73%\nwidzów", start: 0, style: CaptionStyle()).cue.canCount)
    }

    func testLargeNumbersCountByThemselvesAndBadgesDoNot() {
        for text in ["73%\nkrótkie wyjaśnienie", "1 850 m", "12,5 %", "+24 osoby"] { XCTAssertTrue(CaptionCue.isLargeNumber(text), text) }
        for text in ["1", "01\nTytuł", "3/4", "Krok 12", "5:40", "", "Tytuł\n73%"] { XCTAssertFalse(CaptionCue.isLargeNumber(text), text) }
    }
}
