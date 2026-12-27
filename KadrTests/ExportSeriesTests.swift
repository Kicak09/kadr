import XCTest
@testable import Kadr

/// What happens to a row of exports when iPadOS stops the work, and which files a film needs.
@MainActor
final class ExportSeriesTests: XCTestCase {
    func testAnInterruptedFilmIsMadeAgainAndTheOthersFollow() async throws {
        var (made, tries, returns) = ([Int](), [Int](), 0)
        let problems = try await ExportSeries.run(3) { film in
            tries.append(film)
            if film == 1, returns == 0 { throw KadrError.interrupted }
            made.append(film)
        } comeBack: { returns += 1 }
        XCTAssertEqual(tries, [0, 1, 1, 2])
        XCTAssertEqual(made, [0, 1, 2])
        XCTAssertEqual(returns, 1)
        XCTAssertTrue(problems.isEmpty)
    }

    func testAProblemOfOneFilmDoesNotStopTheOthers() async throws {
        var made: [Int] = []
        let problems = try await ExportSeries.run(3) { film in
            if film == 0 { throw KadrError.missingFile("plaża") }
            made.append(film)
        } comeBack: { XCTFail("The app was never away") }
        XCTAssertEqual(made, [1, 2])
        XCTAssertEqual(problems.map(\.film), [0])
        XCTAssertEqual(problems.first?.problem as? KadrError, .missingFile("plaża"))
    }

    func testCancellingEndsTheWholeRow() async throws {
        var made: [Int] = []
        do {
            _ = try await ExportSeries.run(3) { film in
                if film == 1 { throw CancellationError() }
                made.append(film)
            } comeBack: {}
            XCTFail("Cancelled exports must not look finished")
        } catch is CancellationError {}
        XCTAssertEqual(made, [0])
        // Also while the app is away
        do {
            _ = try await ExportSeries.run(1) { _ in throw KadrError.interrupted } comeBack: { throw CancellationError() }
            XCTFail("Waiting can be cancelled")
        } catch is CancellationError {}
    }

    // MARK: Needed files

    func testAFilmNeedsItsPicturesAndRecorderSounds() {
        var film = ProjectDocument(name: "Film")
        var shot = MediaItem(kind: .video, fileName: "a.mov", title: "Ujęcie")
        shot.externalAudio = ExternalAudioLink(fileName: "dzień.wav", offset: 2, confidence: 1, drift: 0.001, duration: 50)
        var second = MediaItem(kind: .video, fileName: "b.mov", title: "Wstawka")
        second.externalAudio = shot.externalAudio
        let ground = MediaItem(kind: .image, fileName: "tło.png", title: "Tło")
        let unused = MediaItem(kind: .image, fileName: "x.png", title: "Nieużyte")
        for item in [shot, second, ground, unused] { film.media[item.id] = item }
        film.clips = [VideoClip(mediaID: shot.id, sourceStart: 0, sourceEnd: 5)]
        film.clips[0].backdrop.style = .picture
        film.clips[0].backdrop.pictureID = ground.id
        film.overlays = [OverlayClip(mediaID: second.id, start: 1, duration: 1)]
        XCTAssertEqual(film.neededFiles.map(\.name), ["tło.png", "a.mov", "dzień.wav", "b.mov"], "A silent insert does not need its sound")
        XCTAssertEqual(film.neededFiles.filter(\.isSound).map(\.title), [L.Browser.recorderSound("Ujęcie")])
        film.overlays[0].volume = 1
        XCTAssertEqual(film.neededFiles.filter(\.isSound).map(\.media), [shot.id, second.id])

        film.replaceSound("dzień.wav", with: "kopia.wav", duration: 49)
        XCTAssertEqual(film.media[shot.id]?.externalAudio, ExternalAudioLink(fileName: "kopia.wav", offset: 2, confidence: 1, drift: 0.001, duration: 49))
        XCTAssertEqual(film.media[second.id]?.externalAudio?.fileName, "kopia.wav")
        XCTAssertNil(film.media[ground.id]?.externalAudio)
    }

    // MARK: Texts to be looked at

    func testOnlyWhatChangesTheLookOfATextAsksForAnotherLook() {
        var film = ProjectDocument(name: "Film")
        let item = MediaItem(kind: .video, fileName: "a.mov", title: "a")
        film.media[item.id] = item
        film.clips = [VideoClip(mediaID: item.id, sourceStart: 0, sourceEnd: 5)]
        var style = film.titleStyle
        (style.boxColor, style.outline) = (nil, nil)
        film.titles = [TitleClip(text: "Tytuł", start: 0, duration: 2, style: style)]
        func state(_ change: (inout ProjectDocument) -> Void) -> TextPlace.State? { var film = film; change(&film); return TextPlace.all(in: film).first?.state }
        let before = state { _ in }
        XCTAssertNotNil(before)
        XCTAssertEqual(before, state { $0.clips[0].volume = 0.2; $0.name = "Inny"; $0.titles[0].style.backing = CaptionStyle.automaticBacking })
        XCTAssertNotEqual(before, state { $0.titles[0].text = "Inny tytuł" })
        XCTAssertNotEqual(before, state { $0.titles[0].transform.base.y = 0.3 })
        XCTAssertNotEqual(before, state { $0.look.exposureEV += 0.5 })
        XCTAssertNotEqual(before, state { $0.clips[0].sourceStart = 1 })
        XCTAssertNil(state { $0.titles[0].style.outline = 0.1 }, "A contour already does the work")
    }
}
