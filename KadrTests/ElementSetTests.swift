import XCTest
@testable import Kadr

final class ElementSetTests: XCTestCase {
    private let photo = MediaItem(kind: .image, fileName: "frame.png", title: "Ramka")

    /// Twenty seconds of film with a frame at 2...5 and a title at 3...5
    private func film(length: Double = 20) -> ProjectDocument {
        var document = ProjectDocument(name: "Test")
        let video = MediaItem(kind: .video, fileName: "film.mov", title: "Film", duration: length)
        document.media = [video.id: video, photo.id: photo]
        document.clips = [VideoClip(mediaID: video.id, sourceStart: 0, sourceEnd: length)]
        var frame = OverlayClip(mediaID: photo.id, start: 2, duration: 3)
        (frame.isGraphic, frame.tint) = (true, .amber)
        document.overlays = [frame]
        document.titles = [TitleClip(text: "Raz", start: 3, duration: 2, style: CaptionStyle())]
        return document
    }

    func testAPasteStartsExactlyAtThePlayhead() {
        var document = film()
        let ids = document.paste(document.elements([document.overlays[0].id]), at: [11.4])
        XCTAssertEqual(ids.count, 1)
        XCTAssertEqual(document.overlays.count, 2)
        XCTAssertEqual(document.overlays[1].start, 11.4, accuracy: 1e-9)
        XCTAssertEqual(document.overlays[1].duration, 3)
        XCTAssertEqual(document.overlays[1].tint, .amber)
        XCTAssertNotEqual(document.overlays[1].id, document.overlays[0].id)
        XCTAssertEqual(document.media.count, 2, "the same file is not listed twice")
    }

    func testElementsCopiedTogetherKeepTheirDistance() {
        var document = film()
        XCTAssertEqual(document.elements(at: 2.5).count, 1)
        let set = document.elements(at: 4)
        XCTAssertEqual(set.count, 2)
        XCTAssertEqual(document.paste(set, at: [8, 14]).count, 4)
        XCTAssertEqual(document.overlays.map(\.start), [2, 8, 14])
        XCTAssertEqual(document.titles.map(\.start), [3, 9, 15])
    }

    func testAPasteStaysInsideTheFilm() {
        var document = film()
        document.paste(document.elements(at: 4), at: [18.5])
        XCTAssertEqual(document.overlays[1].end, 20, accuracy: 0.001)
        XCTAssertEqual(document.titles[1].start, 19.5, accuracy: 0.001)
        XCTAssertEqual(document.titles[1].duration, 0.5, accuracy: 0.001)
        var empty = ProjectDocument(name: "")
        XCTAssertEqual(empty.paste(film().elements(at: 4), at: [0]).count, 0)
    }

    func testTheFileComesAlongIntoAnotherFilm() throws {
        let set = film().elements(at: 2.5)
        var other = film()
        other.media[photo.id] = nil
        other.overlays = []
        other.paste(try JSONDecoder().decode(ElementSet.self, from: JSONEncoder().encode(set)), at: [1])
        XCTAssertEqual(other.media[try XCTUnwrap(other.overlays.first).mediaID]?.fileName, "frame.png")
    }

    func testTheLookIsGivenWithoutPlaceAndTime() {
        var document = film()
        document.paste(document.elements([document.overlays[0].id]), at: [10])
        document.overlays[0].tint = .butter
        document.overlays[0].frame.scale = 0.2
        document.overlays[0].animation = ElementAnimation(entrance: .spin)
        document.overlays[1].frame.scale = 0.7
        let model = document.overlays[0].id
        XCTAssertEqual(document.alike(model), [document.overlays[1].id])
        XCTAssertEqual(document.giveLook(of: document.elements([model]), to: document.alike(model)), 1)
        XCTAssertEqual(document.overlays[1].tint, .butter)
        XCTAssertEqual(document.overlays[1].animation?.entrance, .spin)
        XCTAssertEqual(document.overlays[1].frame.scale, 0.7)
        XCTAssertEqual(document.overlays[1].start, 10)
        XCTAssertEqual(document.giveLook(of: document.elements([model]), to: document.alike(model)), 0)
    }

    func testEveryDesignIsListedOnce() {
        var document = film()
        document.paste(document.elements([document.overlays[0].id]), at: [10])
        XCTAssertEqual(document.usedOverlays.map(\.count), [2])
        XCTAssertEqual(document.usedOverlays[0].id, document.overlays[0].id, "leads to the first one")
        document.overlays[1].tint = .sage
        XCTAssertEqual(document.usedOverlays.count, 2)
        XCTAssertEqual(document.usedOverlays[0].elements.overlays[0].tint, .sage, "the newest first")
        document.titles.append(TitleClip(text: "Dwa", start: 9, style: CaptionStyle()))
        document.titles[1].motionLength = document.titles[0].motionLength
        document.titles[1].style = document.titles[0].style
        XCTAssertEqual(document.usedTitles.map(\.count), [2])
    }

    func testAnEndGoesToThePlayheadFromBothSides() {
        var document = film()
        let (frame, title) = (document.overlays[0].id, document.titles[0].id)
        XCTAssertTrue(document.setEdge(of: frame, isStart: false, to: 17))
        XCTAssertEqual(document.overlays[0].duration, 15, accuracy: 0.001)
        XCTAssertTrue(document.setEdge(of: frame, isStart: true, to: 0.5))
        XCTAssertEqual(document.overlays[0].start, 0.5)
        XCTAssertEqual(document.overlays[0].end, 17, accuracy: 0.001)
        XCTAssertFalse(document.setEdge(of: frame, isStart: false, to: 0.2))
        XCTAssertFalse(document.setEdge(of: title, isStart: true, to: 6))
        XCTAssertTrue(document.setEdge(of: title, isStart: false, to: 12))
        XCTAssertEqual(document.titles[0].duration, 9, accuracy: 0.001)
    }

    func testAFilmOnlyReachesAsFarAsItsRecording() {
        var document = film()
        let short = MediaItem(kind: .video, fileName: "short.mov", title: "Short", duration: 4)
        document.media[short.id] = short
        document.overlays = [OverlayClip(mediaID: short.id, start: 5, duration: 2, sourceStart: 1)]
        let id = document.overlays[0].id
        document.setEdge(of: id, isStart: false, to: 15)
        XCTAssertEqual(document.overlays[0].duration, 3, accuracy: 0.001)
        document.setEdge(of: id, isStart: true, to: 0)
        XCTAssertEqual(document.overlays[0].start, 4, accuracy: 0.001)
        XCTAssertEqual(document.overlays[0].sourceStart, 0, accuracy: 0.001)
        XCTAssertEqual(document.overlays[0].end, 8, accuracy: 0.001)
    }

    func testAFrameOverTheWholeFilmCanBeShortened() {
        var document = film()
        (document.overlays[0].start, document.overlays[0].duration, document.overlays[0].fillsFilm) = (0, 20, true)
        let before = document
        document.setEdge(of: document.overlays[0].id, isStart: false, to: 7)
        document.stretchWholeFilm(since: before)
        XCTAssertEqual(document.overlays[0].duration, 7, accuracy: 0.001)
        XCTAssertNil(document.overlays[0].fillsFilm)
        // Switched on again it covers everything.
        let short = document
        (document.overlays[0].start, document.overlays[0].duration, document.overlays[0].fillsFilm) = (0, 20, true)
        document.stretchWholeFilm(since: short)
        XCTAssertEqual(document.overlays[0].fillsFilm, true)
    }

    func testTheEndOfTheShot() {
        var document = film(length: 6)
        document.clips.append(VideoClip(mediaID: document.clips[0].mediaID, sourceStart: 0, sourceEnd: 6))
        let edl = document.edl
        XCTAssertEqual(document.endOfShot(after: 2, edl: edl), 6, accuracy: 0.01)
        XCTAssertEqual(document.endOfShot(after: 6, edl: edl), edl.duration, accuracy: 0.01)
    }
}
