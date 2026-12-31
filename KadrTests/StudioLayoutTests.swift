import XCTest
@testable import Kadr

final class StudioLayoutTests: XCTestCase {
    /// Size of the picture between two panels
    private func picture(_ size: (width: Double, height: Double), _ ratio: Double, _ panels: Double) -> Double {
        let room = (width: size.width - panels - 2 - PanelWidths.margin, height: size.height - PanelWidths.bars - PanelWidths.timelineHeight(size.height) - PanelWidths.margin)
        return min(room.width, room.height * ratio)
    }

    func testPanelsNeverMakeThePictureSmaller() {
        for size in [(1180.0, 820.0), (1194, 834), (1024, 768), (1366, 1024), (1133, 744)] {
            for ratio in [0.5625, 0.8, 1, 1.333, 1.778, 2.35] {
                let panels = PanelWidths.fitting(width: size.0, height: size.1, ratio: ratio)
                let least = min(max(size.0 * 0.205, 236), 280) + min(max(size.0 * 0.25, 292), 340)
                XCTAssertGreaterThanOrEqual(panels.left + panels.right, least - 1)
                XCTAssertEqual(picture(size, ratio, panels.left + panels.right), picture(size, ratio, least), accuracy: 1.5, "\(size) \(ratio)")
            }
        }
    }

    func testTallFilmsGiveTheirRoomToThePanels() {
        XCTAssertEqual(PanelWidths.fitting(width: 1180, height: 820, ratio: 0.5625), PanelWidths(left: 340, right: 360))
        XCTAssertEqual(PanelWidths.fitting(width: 1180, height: 820, ratio: 0.8), PanelWidths(left: 310, right: 335))
        XCTAssertEqual(PanelWidths.fitting(width: 1180, height: 820, ratio: 1), PanelWidths(left: 310, right: 335))
        XCTAssertLessThan(PanelWidths.fitting(width: 1180, height: 820, ratio: 1.778).left, 245)
        XCTAssertEqual(PanelWidths.fitting(width: 800, height: 820, ratio: 0.5625, hasLibrary: false).left, 0)
    }

    func testToolsKeepTheirNamesInLandscape() {
        let plan = BarPlan.fitting(width: 1180)
        XCTAssertEqual(plan.rows, 1)
        XCTAssertGreaterThanOrEqual(plan.editing ?? 0, 48)
        XCTAssertNotNil(plan.viewing)
        XCTAssertEqual(BarPlan.fitting(width: 820).rows, 2)
        XCTAssertNotNil(BarPlan.fitting(width: 820).editing)
        XCTAssertFalse(BarPlan.fitting(width: 590).scrolls)
        XCTAssertTrue(BarPlan.fitting(width: 340).scrolls)
    }

    func testNotesStayLongEnough() {
        XCTAssertEqual(StudioNote.seconds(for: "Skopiowano", undoes: false), 2.2)
        XCTAssertEqual(StudioNote.seconds(for: "Napis ukryty", undoes: true), 6)
        XCTAssertGreaterThan(StudioNote.seconds(for: String(repeating: "a", count: 90), undoes: false), 5)
    }

    func testTimesHaveACommaAndNamesNoPack() {
        XCTAssertEqual(TimeFormat.short(65.34), "1:05,3")
        XCTAssertEqual(TimeFormat.short(59.99), "0:59,9")
        XCTAssertEqual(TimeFormat.decimal(2.5), "2,5")
        XCTAssertEqual("Żarówka (Nauka i praca)".withoutPack, "Żarówka")
        XCTAssertEqual("Żarówka".withoutPack, "Żarówka")
        XCTAssertEqual("(1)".withoutPack, "(1)")
        var film = ProjectDocument(name: "")
        let own = MediaItem(kind: .video, fileName: "a.mov", title: "Film (1)", duration: 3)
        film.media = [own.id: own]
        var clip = OverlayClip(mediaID: own.id, start: 0, duration: 2)
        clip.isGraphic = false
        XCTAssertEqual(film.shownName(of: clip), "Film (1)", "an own file keeps its whole name")
    }

    /// One name for one thing: the line is red and has no other name.
    func testTheRedLineHasOneName() throws {
        let file = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Kadr/UI/Localization/L10n.swift")
        guard let text = try? String(contentsOf: file, encoding: .utf8) else { throw XCTSkip("no sources here") }
        for line in text.split(separator: "\n") where line.contains("tr(\"") { XCTAssertFalse(line.lowercased().contains("kursor"), String(line)) }
    }
}

final class CardColourTests: XCTestCase {
    /// Colours of a film from a workshop: wood, skin and a dark apron
    private let film = [RGBAColor(hex: 0x8A5A34), RGBAColor(hex: 0xC99A78), RGBAColor(hex: 0x33393F)]
    private let greys = [RGBAColor(hex: 0x565960), RGBAColor(hex: 0xA9ADB6), RGBAColor(hex: 0x17191D), .white]

    private func contrast(_ a: RGBAColor, _ b: RGBAColor) -> Double { FilmPalette.contrast(FilmPalette.luminance(a), FilmPalette.luminance(b)) }

    func testAWhiteCardStaysPaper() {
        for drawn in [[RGBAColor.white], [RGBAColor(hex: 0xF4F4F2), RGBAColor(hex: 0xD63A2F)]] {
            for turn in 0..<3 {
                let ground = ElementColors(drawn).matching(film, turn: turn, keepsSkin: false, isCard: true).to[0]
                let tone = FilmPalette.lab(ground)
                XCTAssertGreaterThan(FilmPalette.luminance(ground), 0.8)
                XCTAssertGreaterThanOrEqual(tone.l, 0.93)
                XCTAssertLessThanOrEqual(tone.chroma, 0.02)
                XCTAssertGreaterThan(tone.b, 0, "warm")
                for grey in greys { XCTAssertGreaterThanOrEqual(contrast(ElementColors.written(grey, on: ground), ground), 7) }
            }
        }
    }

    func testANightStaysDark() {
        let ground = ElementColors([RGBAColor(hex: 0x1D2027), RGBAColor(hex: 0x3A3E48)]).matching(film, turn: 0, keepsSkin: false, isCard: true).to[0]
        XCTAssertLessThanOrEqual(FilmPalette.lab(ground).l, 0.285)
        for grey in greys { XCTAssertGreaterThanOrEqual(contrast(ElementColors.written(grey, on: ground), ground), 7) }
    }

    func testAColouredNoteCanBeRead() {
        for note in [0xF2C94C, 0xD63A2F, 0x2B62D9, 0x7A8F55] {
            for turn in 0..<3 {
                let ground = ElementColors([RGBAColor(hex: UInt32(note))]).matching(film, turn: turn, keepsSkin: false, isCard: true).to[0]
                XCTAssertGreaterThanOrEqual(contrast(ElementColors.written(greys[2], on: ground), ground), 7)
            }
        }
    }

    func testTheSecondLineStaysQuieterThanTheFirst() {
        let paper = ElementColors([.white]).matching(film, turn: 0, keepsSkin: false, isCard: true).to[0]
        XCTAssertGreaterThan(FilmPalette.luminance(ElementColors.written(greys[0], on: paper)), FilmPalette.luminance(ElementColors.written(greys[2], on: paper)))
    }

    func testCaptionsKeepAVisibleGapFromTitles() {
        let title = CGRect(x: 0.1, y: 0.5, width: 0.8, height: 0.1)
        let way = TextRules.evasion(of: CGRect(x: 0.1, y: 0.58, width: 0.8, height: 0.06), from: [title], top: 0.1, bottom: 0.9)
        XCTAssertGreaterThanOrEqual(0.58 + way - 0.6, 0.054)
    }

    // MARK: Panels moved by hand

    func testUntouchedPanelsStayAsTheyWere() {
        let layout = DeskLayout()
        for (width, height) in [(1180.0, 820.0), (1366, 1024), (1024, 768)] {
            let usual = PanelWidths.fitting(width: width, height: height, ratio: 0.5625)
            XCTAssertEqual(layout.widths(width, usual: usual), usual)
            XCTAssertEqual(layout.height(height, own: nil, usual: 300, bars: 98), 300)
        }
        let narrow = PanelWidths.fitting(width: 500, height: 800, ratio: 1.778, hasLibrary: false)
        XCTAssertEqual(layout.widths(500, usual: narrow, hasLibrary: false), narrow)
        XCTAssertTrue(layout.isUsual)
    }

    func testThePictureAlwaysKeepsRoom() {
        var layout = DeskLayout(library: 900, settings: 900, timeline: 2000)
        for width in [1000.0, 1180, 1366] {
            let usual = PanelWidths.fitting(width: width, height: 820, ratio: 1.778), panels = layout.widths(width, usual: usual)
            XCTAssertGreaterThanOrEqual(width - panels.left - panels.right, DeskLayout.least.stage - 1)
            XCTAssertGreaterThanOrEqual(panels.left, DeskLayout.least.library)
            XCTAssertGreaterThanOrEqual(panels.right, DeskLayout.least.settings)
        }
        XCTAssertEqual(layout.height(820, own: layout.timeline, usual: 300, bars: 98), 820 - 98 - DeskLayout.least.picture)
        // High panels upright leave less for the words, not for the picture.
        XCTAssertEqual(layout.height(1180, own: nil, usual: 378, bars: 163 + 520), 1180 - 683 - DeskLayout.least.picture)
        layout.turn(.settings)
        XCTAssertEqual(layout.widths(1180, usual: .init(left: 280, right: 300)).right, DeskLayout.strip)
    }

    func testAPanelDraggedToTheEdgeGoesAwayAndKeepsItsSize() {
        var layout = DeskLayout(library: 420)
        layout.drag(.library, \.library, to: 180, least: 200, before: 420)
        XCTAssertEqual(layout.library, 200)
        layout.drag(.library, \.library, to: 40, least: 200, before: 420)
        XCTAssertFalse(layout.shows(.library))
        XCTAssertEqual(layout.library, 420)
        // The finger comes back.
        layout.drag(.library, \.library, to: 300, least: 200, before: 420)
        XCTAssertTrue(layout.shows(.library))
        XCTAssertEqual(layout.library, 300)
    }

    func testTheArrangementIsKept() throws {
        var layout = DeskLayout(library: 420, words: 500)
        layout.isTall = true
        layout.turn(.timeline)
        XCTAssertEqual(try JSONDecoder().decode(DeskLayout.self, from: JSONEncoder().encode(layout)), layout)
        XCTAssertFalse(layout.isUsual)
    }

    func testWidePanelsShowMoreCards() {
        XCTAssertEqual(DeskLayout.columns(nil, card: 105, least: 3), 3)
        XCTAssertEqual(DeskLayout.columns(280, card: 105, least: 3), 3)
        XCTAssertEqual(DeskLayout.columns(560, card: 105, least: 3), 5)
        XCTAssertEqual(DeskLayout.columns(236, card: 140, least: 2), 2)
    }
}
