import XCTest
@testable import Kadr

final class FilmEffectTests: XCTestCase {
    private func film() -> ProjectDocument {
        var film = ProjectDocument(name: "Test")
        film.titles = [TitleClip(text: "Tekst", start: 4, duration: 3, style: CaptionStyle())]
        var effect = FilmEffect(.blur)
        effect.title = film.titles[0].id
        film.overlays = [effect.clip(start: 3.8, duration: 3.2)]
        return film
    }

    func testItComesAndGoes() {
        let blur = FilmEffect(.blur)
        XCTAssertEqual(blur.presence(at: 0, of: 3), 0, accuracy: 0.001)
        XCTAssertEqual(blur.presence(at: 0.2, of: 3), 0.5, accuracy: 0.01)
        XCTAssertEqual(blur.presence(at: 1.5, of: 3), 1, accuracy: 0.001)
        XCTAssertEqual(blur.presence(at: 3, of: 3), 0, accuracy: 0.001)
        // A short one keeps both ends, a mosaic covers from the first frame on.
        XCTAssertLessThan(blur.presence(at: 0.02, of: 0.3), 0.2)
        XCTAssertEqual(FilmEffect(.mosaic).presence(at: 0, of: 3), 1)
        XCTAssertEqual(FilmEffect.sigma(0, shorterSide: 1080), 0)
        XCTAssertEqual(FilmEffect.sigma(FilmEffect(.blur).amount, shorterSide: 1080) / 1080, 0.015, accuracy: 0.005)
    }

    func testABlurFollowsItsTitle() {
        let old = film()
        var moved = old
        moved.titles[0].start = 6
        moved.titles[0].duration = 2
        moved.settleEffects(since: old)
        XCTAssertEqual(moved.overlays[0].start, 5.8, accuracy: 0.001)
        XCTAssertEqual(moved.overlays[0].end, 8, accuracy: 0.001)
        XCTAssertNotNil(moved.overlays[0].effect?.title)

        var freed = old
        freed.overlays[0].start = 1
        freed.settleEffects(since: old)
        XCTAssertEqual(freed.overlays[0].start, 1)
        XCTAssertNil(freed.overlays[0].effect?.title)

        var gone = old
        gone.titles = []
        gone.settleEffects(since: old)
        XCTAssertTrue(gone.overlays.isEmpty)
    }

    func testOrder() {
        var film = ProjectDocument(name: "Test")
        film.overlays = [1.0, 2, 3].map { FilmEffect(.blur).clip(start: $0, duration: 1) }
        let ids = film.overlays.map(\.id)
        XCTAssertEqual(film.overlaysInOrder.map(\.id), ids)
        film.reorder(ids[0], toFront: true)
        XCTAssertEqual(film.overlaysInOrder.last?.id, ids[0])
        film.reorder(ids[2], toFront: false)
        XCTAssertEqual(film.overlaysInOrder.first?.id, ids[2])
    }

    func testOlderFilmsOpen() throws {
        let clip = OverlayClip(mediaID: UUID(), start: 0, duration: 1)
        let copy = try JSONDecoder().decode(OverlayClip.self, from: JSONEncoder().encode(clip))
        XCTAssertNil(copy.effect)
        let effect = FilmEffect(.magnify).clip(start: 0, duration: 2)
        XCTAssertEqual(try JSONDecoder().decode(OverlayClip.self, from: JSONEncoder().encode(effect)), effect)
    }

    func testBlackEnds() {
        let ends = FilmEnds(opening: 1, closing: 2)
        XCTAssertEqual(ends.level(at: 0, of: 10), 0)
        XCTAssertEqual(ends.level(at: 0.5, of: 10), 0.5, accuracy: 0.001)
        XCTAssertEqual(ends.level(at: 5, of: 10), 1)
        XCTAssertEqual(ends.level(at: 9, of: 10), 0.5, accuracy: 0.001)
        XCTAssertNil(FilmEnds().gain(of: 10))
        XCTAssertNotNil(ends.gain(of: 10))
    }

    func testVolumeChanges() throws {
        let change = VolumeChange(start: 2, duration: 4, gain: -12)
        let curve = try XCTUnwrap(VolumeChange.curve([change], from: 10))
        XCTAssertEqual(curve.gain(at: 11), 1, accuracy: 0.001)
        XCTAssertEqual(curve.gain(at: 14), 0.251, accuracy: 0.001)
        XCTAssertEqual(curve.gain(at: 17), 1, accuracy: 0.001)
        // Two apart from each other: normal in between
        let two = try XCTUnwrap(VolumeChange.curve([change, VolumeChange(start: 10, duration: 2, gain: 6)], from: 0))
        XCTAssertEqual(two.gain(at: 4), 0.251, accuracy: 0.001)
        XCTAssertEqual(two.gain(at: 8), 1, accuracy: 0.001)
        XCTAssertEqual(two.gain(at: 11), 1.995, accuracy: 0.001)
        XCTAssertEqual(two.gain(at: 20), 1, accuracy: 0.001)
    }
}
