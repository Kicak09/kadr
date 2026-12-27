#if canImport(UIKit)
import XCTest
@testable import Kadr

/// Real pixels: what the preview, the export and the tiles all get.
final class ChartDrawingTests: XCTestCase {
    private func pixels(_ spec: ChartSpec, _ phases: [Double], isInk: Bool = false, width: Int = 500, height: Int = 360) throws -> [UInt8] {
        try XCTUnwrap(LiveDrawing.chart(spec, isInk: isInk, delay: 0).pixels(phases, width: width, height: height))
    }

    /// Opaque pixels near a colour
    private func count(_ data: [UInt8], _ hex: UInt32) -> Int {
        let (red, green, blue) = (Int(hex >> 16 & 0xFF), Int(hex >> 8 & 0xFF), Int(hex & 0xFF))
        var found = 0
        for index in stride(from: 0, to: data.count, by: 4) where data[index + 3] > 250 {
            let far = max(abs(Int(data[index + 2]) - red), abs(Int(data[index + 1]) - green), abs(Int(data[index]) - blue))
            if far < 6 { found += 1 }
        }
        return found
    }

    func testOnlyTheTwoColoursOfThePacks() throws {
        let bars = ChartSpec(.bars, [.init(3, "a"), .init(5, "b")])
        let light = try pixels(bars, [1, 1])
        XCTAssertGreaterThan(count(light, 0xF5EBD9), 500)
        XCTAssertGreaterThan(count(light, 0xE8C15A), 200)
        let ink = try pixels(bars, [1, 1], isInk: true)
        XCTAssertGreaterThan(count(ink, 0x1B1C1F), 500)
        XCTAssertGreaterThan(count(ink, 0x9A6A14), 200)
        XCTAssertEqual(count(ink, 0xF5EBD9), 0)
        XCTAssertEqual(light[3], 0, "the ground stays open")
    }

    func testEveryKindGrows() throws {
        for kind in ChartSpec.Kind.allCases {
            let spec = ChartSpec(kind, [.init(60, "Dom"), .init(30, "Praca"), .init(45, "Las")])
            let none = Array(repeating: 0.0, count: spec.values.count), all = Array(repeating: 1.0, count: spec.values.count)
            func ink(_ data: [UInt8]) -> Int { stride(from: 3, to: data.count, by: 4).filter { data[$0] > 20 }.count }
            XCTAssertGreaterThan(ink(try pixels(spec, all)), ink(try pixels(spec, none)), "\(kind)")
        }
    }

    /// The upper edge of the picture is the upper edge of the drawing, and letters are not mirrored.
    func testItStandsUpright() throws {
        var bars = ChartSpec(.bars, [.init(1), .init(10)])
        bars.showsValues = false
        let data = try pixels(bars, [1, 1])
        func ink(_ rows: Range<Int>, _ columns: Range<Int>) -> Int { rows.reduce(0) { sum, y in sum + columns.filter { data[(y * 500 + $0) * 4 + 3] > 100 }.count } }
        XCTAssertGreaterThan(ink(330..<360, 0..<500), ink(0..<30, 0..<500))
        XCTAssertGreaterThan(ink(20..<180, 250..<500), ink(20..<180, 0..<250))
    }

    /// A tint must hit the colour that is really drawn, not the one of the picture file.
    func testToneFollowsTheGround() {
        func tone(_ ground: ChartSpec.Ground, _ isInk: Bool) -> Double {
            var spec = ChartSpec(.ring, [.init(75)])
            spec.ground = ground
            return LiveDrawing.chart(spec, isInk: isInk, delay: 0).tone
        }
        XCTAssertGreaterThan(tone(.none, false), 0.85)
        XCTAssertLessThan(tone(.none, true), 0.15)
        XCTAssertLessThan(tone(.dark, false), 0.2)
        XCTAssertGreaterThan(tone(.light, true), 0.9)
    }

    /// Another kind keeps the numbers, gets a picture of its own proportion and is one step back.
    @MainActor func testAnotherKindIsOneStep() async throws {
        let state = AppState()
        defer { state.deleteProject(state.document.id) }
        var film = ProjectDocument(name: "Kinds")
        let video = MediaItem(kind: .video, fileName: "none.mov", title: "none", duration: 20, width: 1920, height: 1080)
        let item = MediaItem(kind: .image, fileName: "none.png", title: "Pasek", width: 1000, height: 260)
        (film.media[video.id], film.media[item.id]) = (video, item)
        film.clips = [VideoClip(mediaID: video.id, sourceStart: 0, sourceEnd: 20)]
        var clip = OverlayClip(mediaID: item.id, start: 1, duration: 6)
        (clip.isGraphic, clip.chart) = (true, ChartSpec(.progress, [.init(60, "Postęp")]))
        film.overlays = [clip]
        state.edit { $0 = film }
        state.turnChart(clip.id, into: .ring)
        // The picture is drawn away from the main thread.
        for _ in 0..<600 where state.document.overlays.first?.chart?.kind != .ring { try await Task.sleep(for: .milliseconds(50)) }
        let new = try XCTUnwrap(state.document.overlays.first)
        XCTAssertEqual(new.chart?.kind, .ring)
        XCTAssertEqual(new.chart?.values, clip.chart?.values)
        XCTAssertLessThan(new.frame.scale, clip.frame.scale)
        let size = try XCTUnwrap(state.document.media[new.mediaID])
        XCTAssertEqual([size.width, size.height], [600, 600])
        XCTAssertNil(state.document.media[item.id], "The picture before is not left behind")
        state.undo()
        XCTAssertEqual(state.document.overlays.first?.chart, clip.chart)
        XCTAssertEqual(state.document.overlays.first?.mediaID, item.id)
    }

    /// The panel of colours names what is really drawn on the card.
    @MainActor func testColoursOfACardAreItsOwn() async {
        let state = AppState()
        defer { state.deleteProject(state.document.id) }
        let item = MediaItem(kind: .image, fileName: "none.png", title: "Słupki", width: 1000, height: 720)
        state.edit { $0.media[item.id] = item }
        var clip = OverlayClip(mediaID: item.id, start: 0, duration: 6)
        (clip.isGraphic, clip.chart) = (true, ChartSpec(.bars, [.init(3), .init(5)]))
        let open = await state.colors(of: clip)
        clip.chart?.ground = .light
        let card = await state.colors(of: clip)
        XCTAssertEqual(open.count, 2)
        XCTAssertEqual(card.count, 3)
        XCTAssertNotEqual(open[0], card[1])
    }

    func testDigitsKeepTheirWidth() {
        for font in ["Inter", "Playfair Display", "Caveat"] {
            let measure = ChartDrawing.measure(font)
            XCTAssertEqual(measure("111 zł"), measure("888 zł"), accuracy: 0.0001, font)
            XCTAssertEqual(measure("888"), measure("8") * 3, accuracy: 0.0001, font)
        }
    }

    func testRestIsOneTexture() throws {
        guard let device = MTLCreateSystemDefaultDevice() else { throw XCTSkip("no Metal") }
        let textures = LiveTextures(device: device)
        var clip = OverlayClip(mediaID: UUID(), start: 0, duration: 6)
        clip.chart = ChartSpec(.ring, [.init(75)])
        let content = try XCTUnwrap(RenderStore.texture(device, 200, 200))
        let source = SourceGeometry(naturalWidth: 600, naturalHeight: 600)
        func texture(_ time: Double, _ frame: Int) -> (any MTLTexture)? { textures.texture(of: clip, at: time, source: source, for: content, frame: frame) }
        let rest = try XCTUnwrap(texture(4, 1))
        XCTAssertTrue(rest === texture(5, 2))
        XCTAssertFalse(rest === texture(0.6, 2), "used in this picture already")
        clip.chart?.values[0].value = 20
        XCTAssertNotNil(texture(5, 3))
        clip.chart = nil
        XCTAssertNil(texture(5, 4))
    }
}
#endif
