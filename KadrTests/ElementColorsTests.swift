import XCTest
@testable import Kadr

final class ElementColorsTests: XCTestCase {
    private let (red, white, ink) = (RGBAColor(hex: 0xD63A2F), RGBAColor(hex: 0xFFFFFF), RGBAColor(hex: 0x1B1C1F))
    private let film = [RGBAColor(hex: 0x2F6F73), RGBAColor(hex: 0xC98B4A)]

    private func recolour(_ colors: ElementColors, _ color: RGBAColor) -> RGBAColor { FilmPalette.color(ElementColors.apply(colors.shifts, to: FilmPalette.lab(color))) }
    private func distance(_ a: RGBAColor, _ b: RGBAColor) -> Double { FilmPalette.lab(a).distance(FilmPalette.lab(b)) }

    func testMainColoursAreFoundByTheirSize() {
        let pixels = [RGBAColor](repeating: white, count: 600) + [RGBAColor](repeating: red, count: 300) + [RGBAColor](repeating: ink, count: 100)
        let found = ElementColors.main(of: pixels)
        XCTAssertEqual(found.count, 3)
        XCTAssertLessThan(distance(found[0], white), 0.02)
        XCTAssertLessThan(distance(found[1], red), 0.02)
    }

    func testOneColourChangesWithItsShadesAndNothingElse() {
        var colors = ElementColors([white, red, ink])
        let blue = RGBAColor(hex: 0x2B62D9)
        colors.to[1] = blue
        XCTAssertLessThan(distance(recolour(colors, red), blue), 0.02)
        XCTAssertLessThan(distance(recolour(colors, white), white), 0.02)
        XCTAssertLessThan(distance(recolour(colors, ink), ink), 0.02)
        let shade = recolour(colors, RGBAColor(hex: 0x9E2A22))
        XCTAssertGreaterThan(shade.blue, shade.red + 0.2, "the shaded side turns too")
        XCTAssertLessThan(FilmPalette.luminance(shade), FilmPalette.luminance(blue))
        let green = RGBAColor(hex: 0x2FA84F)
        XCTAssertLessThan(distance(recolour(colors, green), green), 0.05, "a colour that only appears later")
    }

    func testFilmColoursKeepLightAndGrey() {
        let drawn = ElementColors([white, red, RGBAColor(hex: 0x8E231C), ink])
        let fresh = drawn.matching(film, turn: 0, keepsSkin: false)
        XCTAssertEqual(fresh.to[0], white)
        XCTAssertEqual(fresh.to[3], ink)
        XCTAssertNotEqual(fresh.to[1], red)
        let (light, dark) = (FilmPalette.lab(fresh.to[1]), FilmPalette.lab(fresh.to[2]))
        XCTAssertGreaterThan(light.l, dark.l)
        XCTAssertEqual(atan2(light.b, light.a), atan2(dark.b, dark.a), accuracy: 0.2, "shades of one colour stay together")
        XCTAssertNotEqual(drawn.matching(film, turn: 1, keepsSkin: false).to[1], fresh.to[1])
    }

    func testPeopleKeepTheirSkin() {
        let skin = RGBAColor(hex: 0xE8B08A)
        let drawn = ElementColors([red, skin])
        XCTAssertEqual(drawn.matching(film, turn: 0, keepsSkin: true).to[1], skin)
        XCTAssertNotEqual(drawn.matching(film, turn: 0, keepsSkin: false).to[1], skin)
    }

    func testAGreyDrawingGetsAHueOnItsLargestPart() {
        let fresh = ElementColors([RGBAColor(hex: 0xBFBBAF), ink]).matching(film, turn: 0, keepsSkin: false)
        XCTAssertGreaterThan(FilmPalette.lab(fresh.to[0]).chroma, 0.025)
        XCTAssertEqual(fresh.to[1], ink)
        // A white card stays white: only a breath of the film.
        let card = ElementColors([white, ink]).matching(film, turn: 0, keepsSkin: false)
        XCTAssertLessThan(FilmPalette.lab(card.to[0]).chroma, 0.02)
    }

    func testLettersStayReadable() {
        XCTAssertEqual(ElementColors.written(ink, on: white), ink)
        let night = RGBAColor(hex: 0x14203A)
        XCTAssertGreaterThanOrEqual(FilmPalette.contrast(FilmPalette.luminance(ElementColors.written(ink, on: night)), FilmPalette.luminance(night)), 7)
    }
}

final class ThinLineTests: XCTestCase {
    /// A white card with a thin dark outline has two colours that can be changed.
    func testAThinOutlineIsAColourOfItsOwn() {
        let white = RGBAColor(red: 0.98, green: 0.97, blue: 0.94)
        let ink = RGBAColor(red: 0.15, green: 0.15, blue: 0.16)
        let card = (0..<5000).map { $0 % 140 == 0 ? ink : white }
        XCTAssertEqual(ElementColors.main(of: card).count, 2)
        XCTAssertEqual(ElementColors.main(of: [RGBAColor](repeating: white, count: 5000)).count, 1)
    }
}
