import XCTest
@testable import Kadr

final class TogetherTests: XCTestCase {
    private func film() -> ProjectDocument {
        var film = ProjectDocument(name: "Test")
        let main = MediaItem(kind: .video, fileName: "a.mov", title: "A", duration: 30, width: 1920, height: 1080)
        film.media[main.id] = main
        film.clips = [VideoClip(mediaID: main.id, sourceStart: 2, sourceEnd: 12), VideoClip(mediaID: main.id, sourceStart: 20, sourceEnd: 30)]
        film.overlays = [OverlayClip(mediaID: main.id, start: 3, duration: 2)]
        film.titles = [TitleClip(text: "Tekst", start: 5, duration: 2, style: CaptionStyle())]
        film.audioClips = [AudioClip(lane: .music, asset: AudioAssetRef(origin: .user, path: "a.m4a", title: "A"), start: 1), AudioClip(lane: .sfx, asset: AudioAssetRef(origin: .user, path: "b.m4a", title: "B"), start: 6)]
        return film
    }

    func testSeveralElementsMoveAsOne() {
        var film = film()
        let ids = film.elements(from: 2)
        XCTAssertEqual(ids.count, 3)
        film.shift(ids, by: 4)
        XCTAssertEqual([film.overlays[0].start, film.titles[0].start, film.audioClips[1].start, film.audioClips[0].start], [7, 9, 10, 1])
        film.shift(ids, by: -50)
        XCTAssertEqual([film.overlays[0].start, film.titles[0].start, film.audioClips[1].start], [0, 2, 3], "distances stay at the beginning of the film")
        film.remove(ids)
        XCTAssertTrue(film.overlays.isEmpty && film.titles.isEmpty)
        XCTAssertEqual(film.audioClips.count, 1)
        XCTAssertEqual(film.clips.count, 2)
    }

    /// Q and W stop at the nearest joint: in one long take with cut words the rest of the take stays.
    func testTheQuickCutStopsAtTheNearestJoint() throws {
        var film = ProjectDocument(name: "Test")
        var item = MediaItem(kind: .video, fileName: "a.mov", title: "A", duration: 60)
        item.transcript = [TranscriptWord(text: "raz", start: 1, end: 2), TranscriptWord(text: "dwa", start: 20, end: 22, isCut: true), TranscriptWord(text: "między", start: 30, end: 31), TranscriptWord(text: "trzy", start: 40, end: 42, isCut: true), TranscriptWord(text: "cztery", start: 55, end: 56)]
        film.media[item.id] = item
        film.clips = [VideoClip(mediaID: item.id, sourceStart: 0, sourceEnd: 60)]
        let joints = film.edl.segments
        guard joints.count == 3 else { return XCTFail("\(joints.count) parts") }
        let (length, middle) = (film.edl.duration, joints[1].start + 5)
        var before = film
        XCTAssertTrue(before.cutToJoint(at: middle, isStart: true))
        XCTAssertEqual(before.edl.duration, length - 5, accuracy: 0.05)
        XCTAssertEqual(before.edl.segments[0].sourceStart, 0, accuracy: 0.01, "the first part stays")
        XCTAssertFalse(before.cutToJoint(at: joints[1].start + 0.001, isStart: true), "nothing is left to cut")
        var after = film
        XCTAssertTrue(after.cutToJoint(at: middle, isStart: false))
        XCTAssertEqual(after.edl.duration, middle + length - joints[2].start, accuracy: 0.05)
        XCTAssertEqual(after.edl.segments.last?.sourceEnd ?? 0, 60, accuracy: 0.01, "the last part stays")
        var first = film
        XCTAssertTrue(first.cutToJoint(at: 5, isStart: true))
        XCTAssertEqual(first.clips.count, 1)
        XCTAssertEqual(first.clips[0].sourceStart, 5, accuracy: 0.05)
    }

    func testATypedNumberMeansWhatTheSliderShows() {
        func percent(_ value: Double) -> String { String(format: "%.0f%%", value * 100) }
        XCTAssertEqual(SliderNumber.value(of: "35", in: 0...1, format: percent) ?? 0, 0.35, accuracy: 0.0001)
        XCTAssertEqual(SliderNumber.value(of: "−20 %", in: -1...1) { String(format: "%+.0f", $0 * 100) } ?? 0, -0.2, accuracy: 0.0001)
        XCTAssertEqual(SliderNumber.value(of: "2,25", in: 0...5) { String(format: "%.2f s", $0) } ?? 0, 2.25, accuracy: 0.0001)
        XCTAssertEqual(SliderNumber.value(of: "900", in: 6...40) { String(format: "%.0f", $0) }, 40, "never beyond the slider")
        XCTAssertNil(SliderNumber.value(of: "dużo", in: 0...1, format: percent))
        XCTAssertFalse(SliderNumber.canType(in: 0...1) { $0 < 0.5 ? "miękko" : "ostro" })
    }

    func testTracksAreSwitchedOff() {
        var film = film()
        XCTAssertEqual(film.shown, film)
        film.setLane("A3", isOff: true)
        XCTAssertEqual(film.shown.audioClips.map(\.lane), [.sfx])
        film.setLane("V2", isOff: true, isLocked: true)
        XCTAssertTrue(film.shown.overlays.isEmpty)
        XCTAssertEqual(film.shown.titles.count, 1)
        XCTAssertEqual(film.overlays.count, 1, "nothing is lost")
        film.setLane("A1", isOff: true)
        XCTAssertTrue(film.shown.clips.allSatisfy { $0.volume == 0 })
        for lane in ["A3", "V2", "A1"] { film.setLane(lane, isOff: false, isLocked: false) }
        XCTAssertNil(film.lanes)
    }

    func testSwitchingCameras() throws {
        var film = film()
        film.overlays = []
        let main = film.clips[0].mediaID
        // The second camera was started a second later and stopped before the end.
        var second = MediaItem(kind: .video, fileName: "b.mov", title: "B", duration: 27, width: 1920, height: 1080)
        second.camera = CameraLink(main: main, offset: -1)
        film.media[second.id] = second
        XCTAssertEqual(film.cameras(at: 4, edl: film.edl).map(\.id), [second.id])

        film.showCamera(second.id, from: 4)
        XCTAssertEqual(film.overlays.count, 2, "one piece for each shot")
        XCTAssertEqual(film.overlays[0].sourceStart, 5, accuracy: 0.01)
        XCTAssertEqual(film.overlays[0].end, 10, accuracy: 0.05)
        XCTAssertEqual(film.overlays[1].sourceStart, 19, accuracy: 0.05)
        XCTAssertEqual(film.overlays[1].end, 18, accuracy: 0.05, "then the main one again: the other one was off")

        film.showCamera(nil, from: 6)
        XCTAssertEqual(film.overlays.count, 1)
        XCTAssertEqual(film.overlays[0].end, 6, accuracy: 0.001)
        XCTAssertNil(film.cameraShown(at: 7))

        // Only until the change that is already there
        film.showCamera(second.id, from: 1)
        XCTAssertEqual(film.cameraShown(at: 2), second.id)
        XCTAssertEqual(film.cameraShown(at: 5), second.id)
        XCTAssertNil(film.cameraShown(at: 6.5))
        XCTAssertTrue(film.overlays.allSatisfy { $0.volume == 0 && $0.layout == .fullscreen })
        film.showCamera(nil, from: 1)
        XCTAssertTrue(film.overlays.isEmpty)
    }

    func testAFilmTravelsInOneFile() throws {
        var film = film()
        let name = "travel-\(UUID().uuidString)"
        let id = film.clips[0].mediaID
        film.media[id]?.fileName = name + ".mov"
        film.audioClips[0].asset.path = name + ".m4a"
        film.look.lutFileName = name + ".cube"
        let places = [AppFolders.media.appendingPathComponent(name + ".mov"), AppFolders.userAudio.appendingPathComponent(name + ".m4a"), AppFolders.luts.appendingPathComponent(name + ".cube")]
        let contents = [Data((0..<5_000_000).map { UInt8(truncatingIfNeeded: $0 &* 31) }), Data([1, 2, 3]), Data("LUT".utf8)]
        for (data, url) in zip(contents, places) { try data.write(to: url) }
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(name + ".kadrfilm")
        var last = 0.0
        try FilmArchive.write(film, fonts: [], to: file) { last = $0 }
        XCTAssertEqual(last, 1, accuracy: 0.001)

        // On another iPad nothing of it is there; here one name is taken by another file.
        for url in places { try FileManager.default.removeItem(at: url) }
        try Data("other".utf8).write(to: places[0])
        let back = try FilmArchive.read(file)
        XCTAssertNotEqual(back.id, film.id)
        XCTAssertEqual(back.clips, film.clips)
        XCTAssertNotEqual(back.media[id]?.fileName, name + ".mov")
        XCTAssertEqual(try Data(contentsOf: AppFolders.media.appendingPathComponent(back.media[id]?.fileName ?? "")), contents[0])
        XCTAssertEqual(try Data(contentsOf: places[1]), contents[1])
        XCTAssertEqual(try Data(contentsOf: places[0]), Data("other".utf8))
        XCTAssertEqual(back.look.lutFileName, film.look.lutFileName)

        // Half a file is refused and leaves nothing behind.
        for url in places.dropFirst() { try FileManager.default.removeItem(at: url) }
        try Data(contentsOf: file).prefix(3_000_000).write(to: file)
        let before = try FileManager.default.contentsOfDirectory(atPath: AppFolders.media.path).count
        XCTAssertThrowsError(try FilmArchive.read(file))
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: AppFolders.media.path).count, before)
        XCTAssertThrowsError(try FilmArchive.read(places[0]))
    }

    func testAFilmFileTellsWhatItCannotBringAlong() throws {
        var film = film()
        let name = "gone-\(UUID().uuidString)"
        film.audioClips.removeLast()
        (film.audioClips[0].asset.path, film.audioClips[0].asset.title) = (name + ".m4a", "Dzwonek")
        film.look.lutFileName = name + ".cube"
        var chart = ChartSpec(.bars, [.init(1), .init(2)])
        chart.font = "Moja czcionka"
        film.overlays[0].chart = chart
        let fonts = try XCTUnwrap(PackNeeds(of: film)?.fonts)
        XCTAssertTrue(fonts.contains("Moja czcionka"), "the font of a chart travels too")
        XCTAssertEqual(film.lost(besides: fonts.subtracting(["Moja czcionka"])), [L.Travel.sound("Dzwonek"), L.Travel.table(name), L.Travel.font("Moja czcionka")])
        let places = [AppFolders.userAudio.appendingPathComponent(name + ".m4a"), AppFolders.luts.appendingPathComponent(name + ".cube")]
        for url in places { try Data([1]).write(to: url) }
        XCTAssertEqual(film.lost(besides: fonts), [])
        // A sound that waits for its scene goes along as well.
        let sound = film.audioClips.removeFirst()
        film.parked = [ParkedElement(place: SourcePosition(mediaID: film.clips[0].mediaID, clipID: film.clips[0].id, time: 1), lead: 0, audio: sound)]
        XCTAssertTrue(FilmArchive.files(of: film, fonts: []).contains { $0.entry.name == name + ".m4a" })
        for url in places { try FileManager.default.removeItem(at: url) }
    }

    func testAReplacedDrawingLeavesTheFilm() {
        var film = film()
        let first = film.overlays[0].mediaID
        var old = first
        for number in 0..<5 {
            let item = MediaItem(kind: .image, fileName: "ink-\(number).png", title: "Pismo", width: 10, height: 10)
            film.media[item.id] = item
            film.overlays[0].mediaID = item.id
            film.dropReplaced(old)
            old = item.id
        }
        XCTAssertEqual(film.media.values.filter { $0.title == "Pismo" }.count, 1)
        // The copy of an element still needs it.
        var copy = film.overlays[0]
        copy.id = UUID()
        film.overlays.append(copy)
        film.dropReplaced(old)
        XCTAssertNotNil(film.media[old])
    }

    func testSingleColoursFadeWithTheLook() {
        var look = LookParameters.neutral
        look.hues = [HueShift](repeating: HueShift(), count: 8)
        look.hues?[1].saturation = 0.8
        XCTAssertEqual(look.scaled(0.5).hues?[1].saturation ?? 0, 0.4, accuracy: 0.001)
        XCTAssertNil(look.scaled(0).hues)
        XCTAssertNil(LookParameters.neutral.scaled(1).hues)
    }
}

final class PrompterTests: XCTestCase {
    func testLinesFollowTheBreath() {
        let lines = Prompter.lines("Dzień dobry. To jest dłuższe zdanie, które ma swoją przerwę w środku i nie mieści się w jednej linii.\nKoniec")
        XCTAssertEqual(lines.first, "Dzień dobry.")
        XCTAssertEqual(lines[1], "To jest dłuższe zdanie, które ma swoją przerwę w środku i")
        XCTAssertEqual(lines.last, "Koniec")
        XCTAssertEqual(Prompter.line(at: 0, of: lines, wordsPerMinute: 120), 0)
        XCTAssertEqual(Prompter.line(at: 2, of: lines, wordsPerMinute: 120), 1)
        XCTAssertEqual(Prompter.line(at: 500, of: lines, wordsPerMinute: 120), lines.count - 1)
        XCTAssertEqual(Prompter.line(at: 1, of: [], wordsPerMinute: 120), 0)
        XCTAssertEqual(SubtitleExporter.srt([(1, 2.5, "Hello")]), "1\n00:00:01,000 --> 00:00:02,500\nHello\n")
    }
}
