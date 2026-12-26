import XCTest
@testable import Kadr

final class TextPlateTests: XCTestCase {
    /// A note at 2...5 with its words
    private func film() -> ProjectDocument {
        var document = ProjectDocument(name: "Test")
        let video = MediaItem(kind: .video, fileName: "film.mov", title: "Film", duration: 20)
        let note = MediaItem(kind: .image, fileName: "note.png", title: "Karteczka")
        document.media = [video.id: video, note.id: note]
        document.clips = [VideoClip(mediaID: video.id, sourceStart: 0, sourceEnd: 20)]
        document.overlays = [OverlayClip(mediaID: note.id, start: 2, duration: 3)]
        document.overlays[0].isGraphic = true
        var title = TitleClip(text: "Raz", start: 2, duration: 3, style: CaptionStyle())
        title.plate = TextPlate(overlay: document.overlays[0].id, area: CropArea(x: 0.1, y: 0.2, width: 0.5, height: 0.6), size: 0.08)
        document.titles = [title]
        return document
    }

    func testWordsAndCardKeepTheSameTime() {
        let old = film()
        var moved = old
        moved.overlays[0].start = 7
        moved.tieWords(since: old)
        XCTAssertEqual(moved.titles[0].start, 7)
        var longer = old
        longer.titles[0].duration = 9
        longer.tieWords(since: old)
        XCTAssertEqual(longer.overlays[0].duration, 9)
        XCTAssertEqual(longer.titles[0].duration, 9)
    }

    func testACardIsDeletedWithItsWordsButStaysWithoutThem() {
        let old = film()
        var without = old
        without.overlays = []
        without.tieWords(since: old)
        XCTAssertTrue(without.titles.isEmpty)
        var empty = old
        empty.titles = []
        empty.tieWords(since: old)
        XCTAssertEqual(empty.overlays.count, 1)
    }

    func testACopyHasItsOwnWords() throws {
        var document = film()
        document.paste(document.elements([document.titles[0].id]), at: [10])
        XCTAssertEqual(document.overlays.count, 2)
        XCTAssertEqual(document.titles.count, 2)
        XCTAssertEqual(document.titles[1].plate?.overlay, document.overlays[1].id)
        XCTAssertEqual(document.titles[1].start, 10)
        XCTAssertEqual(document.usedOverlays.first?.elements.titles.count, 1)
        XCTAssertTrue(document.usedTitles.isEmpty, "listed with its card")
        let read = try JSONDecoder().decode(ProjectDocument.self, from: JSONEncoder().encode(document))
        XCTAssertEqual(read.titles[1].plate, document.titles[1].plate)
    }

    func testLettersCanBeReadOnANewColour() {
        let old = film()
        var dark = old
        dark.overlays[0].tint = RGBAColor(hex: 0x101820)
        dark.tieWords(since: old)
        XCTAssertGreaterThan(dark.titles[0].style.textColor.red, 0.8)
        var outline = old
        outline.titles[0].plate?.followsTint = true
        outline.overlays[0].tint = .amber
        outline.tieWords(since: old)
        XCTAssertEqual(outline.titles[0].style.textColor, .amber)
    }

    func testTheRoomFollowsCropAndMirror() {
        let plate = TextPlate(overlay: UUID(), area: CropArea(x: 0.1, y: 0.2, width: 0.4, height: 0.5), size: 0.1)
        let box = CGRect(x: 0.2, y: 0.4, width: 0.5, height: 0.2)
        let room = plate.room(in: box, crop: nil, isMirrored: false)
        XCTAssertEqual(room.minX, 0.25, accuracy: 1e-9)
        XCTAssertEqual(room.minY, 0.44, accuracy: 1e-9)
        XCTAssertEqual(plate.room(in: box, crop: nil, isMirrored: true).minX, 0.45, accuracy: 1e-9)
        XCTAssertEqual(plate.room(in: box, crop: CropArea(x: 0.1, y: 0.2, width: 0.4, height: 0.5), isMirrored: false).width, 0.5, accuracy: 1e-9)
    }

    func testWordsTurnAroundTheMiddleOfTheCard() {
        let box = CGRect(x: 0.4, y: 0.4, width: 0.2, height: 0.2)
        let room = CGRect(x: 0.55, y: 0.45, width: 0.05, height: 0.1)
        let track = TransformTrack(base: FrameTransform(x: 0.1, scale: 2, rotation: 90))
        let own = TextPlate.follow(track, box: box, room: room, side: nil, pivot: (0.5, 0.5), aspect: 1)
        // 0.075 to the right becomes 0.15 downwards.
        XCTAssertEqual(own.base.x, 0.1, accuracy: 1e-6)
        XCTAssertEqual(own.base.y, 0.15, accuracy: 1e-6)
        XCTAssertEqual(own.base.scale, 2)
        XCTAssertEqual(own.base.rotation, 90)
    }

    func testLettersShrinkUntilTheyFit() {
        let size = TextPlate.fitting(0.1, into: CGSize(width: 0.3, height: 0.3)) { CGSize(width: $0 * 5, height: $0) }
        XCTAssertEqual(size, 0.06, accuracy: 0.001)
        XCTAssertEqual(TextPlate.fitting(0.05, into: CGSize(width: 0.3, height: 0.3)) { CGSize(width: $0 * 5, height: $0) }, 0.05)
    }
}
