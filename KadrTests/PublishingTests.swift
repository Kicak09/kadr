import XCTest
@testable import Kadr

/// Sources, the description for the film and the version check
final class PublishingTests: XCTestCase {
    private let page = SourceCredit(title: "Most nocą", author: "Studio Rzeka", link: "https://example.org/most", licence: "CC BY 4.0", note: "zgoda mailem")
    private let song = AudioAssetRef(origin: .bundled, path: "Music/a.m4a", title: "Spokój")

    /// Ten seconds of the user's camera, cut at 4–6, so the film is eight seconds long
    private func film() -> (film: ProjectDocument, camera: UUID, insert: UUID) {
        var film = ProjectDocument(name: "Mój film")
        film.sfx.isEnabled = false
        let camera = MediaItem(kind: .video, fileName: "a.mov", title: "Kamera", duration: 10, hasAudio: true)
        let other = MediaItem(kind: .video, fileName: "b.mov", title: "Obcy film", duration: 20)
        film.media = [camera.id: camera, other.id: other]
        film.clips = [VideoClip(mediaID: camera.id, sourceStart: 0, sourceEnd: 4), VideoClip(mediaID: camera.id, sourceStart: 6, sourceEnd: 10)]
        film.overlays = [OverlayClip(mediaID: other.id, start: 1, duration: 2)]
        return (film, camera.id, film.overlays[0].id)
    }

    func testOnlyWebPagesAreLinks() {
        func link(_ text: String) -> String? { SourceCredit(link: text).webLink?.absoluteString }
        XCTAssertEqual(link(" https://example.org/a?b=1 "), "https://example.org/a?b=1")
        XCTAssertEqual(link("HTTP://example.org"), "HTTP://example.org")
        XCTAssertEqual(link("example.org/wiki/Plik:Kot.jpg"), "https://example.org/wiki/Plik:Kot.jpg")
        for bad in ["", "javascript:alert(1)", "file:///etc/hosts", "tel:123", "ftp://example.org", "sidestore://source", "zdjęcie od kolegi", "https://", "mailto:a@example.org"] { XCTAssertNil(link(bad), bad) }
        XCTAssertEqual(SourceCredit(link: "https://www.example.org/x").short, "example.org")
    }

    func testTimesFollowTheFinishedFilm() throws {
        var (film, camera, insert) = film()
        XCTAssertEqual(film.edl.duration, 8, accuracy: 0.01)
        var used = film.usedSources()
        XCTAssertEqual(used.map(\.name), ["Obcy film"], "the camera of the user is not listed")
        XCTAssertNil(used[0].credit)
        XCTAssertTrue(used[0].isInsert)
        film.media[film.overlays[0].mediaID]?.source = page
        // The same film again right behind it, once more later, and once behind the end
        for start in [3.0, 7, 20] { film.overlays.append(OverlayClip(mediaID: film.overlays[0].mediaID, start: start, duration: start == 3 ? 1 : 4)) }
        used = film.usedSources()
        XCTAssertEqual(used.count, 1)
        XCTAssertEqual(used[0].clock, "0:01–0:04, 0:07–0:08")
        XCTAssertEqual(used[0].target, .overlay(insert))
        // A film of somebody else as a shot: only the parts that were kept
        film.media[camera]?.source = SourceCredit(title: "Kronika")
        XCTAssertEqual(film.usedSources().first { $0.name == "Kamera" }?.clock, "0:00–0:08")
        film.clips.removeFirst()
        XCTAssertEqual(film.usedSources().first { $0.name == "Kamera" }?.clock, "0:00–0:04")
    }

    func testWhatIsNotSeenIsNotListed() {
        var (film, _, _) = film()
        film.overlays[0].needsFilm = true
        XCTAssertTrue(film.usedSources().isEmpty)
        XCTAssertEqual(film.exportChecks([]).map(\.problem), [.noFilm])
        film.overlays[0].needsFilm = nil
        film.setLane("V2", isOff: true)
        XCTAssertTrue(film.usedSources().isEmpty)
        film.setLane("V2", isOff: false)
        XCTAssertEqual(film.exportChecks(film.usedSources()).map(\.problem), [.noSource])
        film.media[film.overlays[0].mediaID]?.source = SourceCredit(isOwn: true)
        XCTAssertTrue(film.usedSources().isEmpty, "own material needs no source")
    }

    func testSoundsEndWithTheirFileOrTheFilm() {
        var (film, _, _) = film()
        film.overlays = []
        film.audioClips = [AudioClip(lane: .music, asset: song, loops: true),
                           AudioClip(lane: .sfx, asset: AudioAssetRef(origin: .user, path: "sfx/b.wav", title: "Trzask"), start: 2),
                           AudioClip(lane: .narration, asset: AudioAssetRef(origin: .user, path: "narration/c.wav", title: "Komentarz"))]
        let used = film.usedSources(known: { $0 == self.song ? SourceCredit(title: "Spokój", author: "Anna", link: "https://example.org/s", licence: "CC0-1.0") : nil }, seconds: { _ in 1 })
        XCTAssertEqual(used.map(\.name), ["Spokój", "Trzask"], "the own voice is not listed")
        XCTAssertEqual(used.map(\.clock), ["0:00–0:08", "0:02–0:03"])
        film.audioClips[0].source = SourceCredit(title: "Inny tytuł")
        XCTAssertEqual(film.usedSources().first?.credit?.short, "Inny tytuł", "what was written in the film goes first")
    }

    func testDescriptionHasItsPartsInOrder() {
        var (film, _, _) = film()
        film.media[film.overlays[0].mediaID]?.source = page
        film.audioClips = [AudioClip(lane: .music, asset: song, loops: true)]
        let used = film.usedSources(known: { _ in SourceCredit(title: "Spokój", author: "Anna", link: "https://example.org/s", licence: "CC0-1.0") })
        film.intro = "Dzień dobry.\n"
        XCTAssertEqual(film.publishingText(used, links: "https://example.org/ja\n"), """
        Dzień dobry.

        \(L.Publish.pictures)
        0:01 Studio Rzeka, Most nocą · https://example.org/most · CC BY 4.0

        \(L.Publish.music)
        Anna, Spokój · https://example.org/s · CC0-1.0

        https://example.org/ja
        """)
        XCTAssertFalse(film.publishingText(used, links: "").contains("zgoda mailem"), "the note is for the user")
        XCTAssertTrue(film.sourceReport(used).contains { $0.text == "zgoda mailem" })
        XCTAssertEqual(film.sourceReport(used).compactMap { $0.link?.absoluteString }, ["https://example.org/most", "https://example.org/s"])
        film.intro = nil
        XCTAssertEqual(film.publishingText([], links: ""), "")
    }

    func testChaptersStandInTheDescriptionWithoutTheSources() {
        var film = film().film
        film.media = film.media.mapValues { var item = $0; item.duration = 100; return item }
        film.clips = [VideoClip(mediaID: film.clips[0].mediaID, sourceStart: 0, sourceEnd: 90)]
        film.media[film.overlays[0].mediaID]?.source = page
        film.titles = [("Wstęp", 0.0), ("Środek", 20), ("Koniec", 50)].map { TitleClip(text: $0.0, start: $0.1, style: film.titleStyle) }
        XCTAssertNotNil(film.sign(film.overlays[0].id))
        XCTAssertEqual(film.chapters, "0:00 Wstęp\n0:20 Środek\n0:50 Koniec")
        XCTAssertTrue(film.publishingText([], links: "").hasSuffix(film.chapters))
        XCTAssertNil(film.chapterProblem)
    }

    func testTheSignatureStandsExactlyAsLongAsTheInsert() throws {
        var (film, _, insert) = film()
        XCTAssertNil(film.sign(insert), "nothing to write yet")
        film.media[film.overlays[0].mediaID]?.source = page
        let id = try XCTUnwrap(film.sign(insert))
        XCTAssertEqual(film.titles.map(\.text), ["Źródło: Studio Rzeka, Most nocą"])
        XCTAssertEqual([film.titles[0].start, film.titles[0].duration], [1, 2])
        // Again after the insert was moved: the same text follows it, and it ends with the film.
        (film.overlays[0].start, film.overlays[0].duration) = (6, 5)
        XCTAssertEqual(film.sign(insert), id)
        XCTAssertEqual(film.titles.count, 1)
        XCTAssertEqual(film.titles[0].start, 6)
        XCTAssertEqual(film.titles[0].duration, 2, accuracy: 0.01)
    }

    func testWritingASourceDoesNotRebuildThePreview() {
        var (film, _, _) = film()
        film.audioClips = [AudioClip(lane: .music, asset: song)]
        let before = PreviewStructure(film)
        film.media[film.overlays[0].mediaID]?.source = page
        film.audioClips[0].source = page
        XCTAssertEqual(PreviewStructure(film), before)
    }

    func testSourcesSurviveSavingAndAreNotWrittenWithoutNeed() throws {
        var (film, _, insert) = film()
        let plain = try XCTUnwrap(String(data: JSONEncoder().encode(film), encoding: .utf8))
        for key in ["\"source\"", "\"signs\"", "\"intro\""] { XCTAssertFalse(plain.contains(key), key) }
        film.media[film.overlays[0].mediaID]?.source = page
        film.intro = "Wstęp"
        film.sign(insert)
        let again = try JSONDecoder().decode(ProjectDocument.self, from: JSONEncoder().encode(film))
        XCTAssertEqual(again.media, film.media)
        XCTAssertEqual(again.titles, film.titles)
        XCTAssertEqual(again.intro, "Wstęp")
    }

    func testTheSameFileIsRecognised() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        func write(_ name: String, _ data: Data) throws -> String? {
            let url = folder.appendingPathComponent(name)
            try data.write(to: url)
            return SourceMemory.mark(of: url)
        }
        var data = Data((0..<200_000).map { UInt8(truncatingIfNeeded: $0 &* 31) })
        let first = try write("a.mov", data)
        XCTAssertNotNil(first)
        XCTAssertEqual(try write("inna nazwa.mov", data), first)
        data[199_999] ^= 1
        XCTAssertNotEqual(try write("c.mov", data), first)
        XCTAssertNotNil(try write("d.png", Data(repeating: 1, count: 70_000)))
        XCTAssertNil(try write("e.png", Data()))
        let name = "kadr.tests.\(UUID().uuidString)"
        let store = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { store.removePersistentDomain(forName: name) }
        SourceMemory.keep(page, for: "x", SourceMemory.mediaKey, in: store)
        XCTAssertEqual(SourceMemory.all(SourceMemory.mediaKey, in: store), ["x": page])
        SourceMemory.keep(nil, for: "x", SourceMemory.mediaKey, in: store)
        XCTAssertTrue(SourceMemory.all(SourceMemory.mediaKey, in: store).isEmpty)
    }

    func testEverySoundOfTheLibraryNamesItsSource() throws {
        let file = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Kadr/Resources/AudioLibrary/catalog.json")
        guard let data = try? Data(contentsOf: file) else { throw XCTSkip("no sources here") }
        let sounds = try LibrarySound.bundled(data)
        XCTAssertFalse(sounds.isEmpty)
        for sound in sounds {
            XCTAssertNotNil(sound.source?.webLink, sound.asset.path)
            XCTAssertEqual(sound.source?.licence, "CC0-1.0", sound.asset.path)
        }
    }

    func testVersionsAreComparedAsNumbers() throws {
        func list(_ versions: String) -> Data { Data(#"{"name":"Kadr","apps":[{"name":"Kadr","versions":[\#(versions)]}],"news":[]}"#.utf8) }
        let update = try AppUpdate.newest(in: list(#"{"version":"2.0.99","buildVersion":"99"},{"version":"2.0.104","buildVersion":"104","localizedDescription":"- Nowe\n"}"#))
        XCTAssertEqual(update, AppUpdate(version: "2.0.104", build: 104, notes: "- Nowe"))
        XCTAssertTrue(update.isNewer(than: "99"))
        XCTAssertFalse(update.isNewer(than: "104"))
        XCTAssertFalse(update.isNewer(than: "110"))
        XCTAssertEqual(try AppUpdate.newest(in: list(#"{"version":"2.0.7"}"#)).build, 7)
        XCTAssertThrowsError(try AppUpdate.newest(in: list("")))
        XCTAssertThrowsError(try AppUpdate.newest(in: Data("<html>".utf8)))
    }

    func testPagesAreFilledInOrder() {
        let places = PageLayout.places([40, 40, 40, 200, 10], room: 100)
        XCTAssertEqual(places.map(\.page), [0, 0, 1, 2, 3])
        XCTAssertEqual(places.map(\.y), [0, 40, 0, 0, 0])
    }

    func testButtonsOfThePhoneApps() {
        let insets = AspectPreset.reels.safeInsets
        XCTAssertFalse(insets.covers(left: insets.leading, top: 0.4, right: 0.8, bottom: 0.79))
        XCTAssertTrue(insets.covers(left: 0.2, top: 0.7, right: 0.8, bottom: 0.9))
        XCTAssertTrue(insets.covers(left: 0.2, top: 0.4, right: 0.97, bottom: 0.5))
    }
}
