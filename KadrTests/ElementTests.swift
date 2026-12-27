import XCTest
@testable import Kadr

final class ElementTests: XCTestCase {
    private let spring = MotionSettings().spring.solver

    func testEveryMoveStartsHiddenAndComesToRest() {
        for move in ElementMove.allCases where move != .none {
            let animation = ElementAnimation(entrance: move, exit: move, length: 0.5)
            for time in [0.0, 4.0] {
                let pose = animation.pose(local: time, duration: 4, spring: spring)
                XCTAssertTrue(pose.opacity < 0.01 || pose.scale < 0.01 || pose.drawn < 0.01, "\(move) at \(time)")
            }
            let rest = animation.pose(local: 2, duration: 4, spring: spring)
            XCTAssertEqual(rest.opacity, 1, accuracy: 0.001, "\(move)")
            XCTAssertEqual(rest.scale, 1, accuracy: 0.01, "\(move)")
            XCTAssertEqual(abs(rest.x) + abs(rest.y) + abs(rest.rotation), 0, accuracy: 0.001, "\(move)")
            XCTAssertEqual(rest.drawn, 1)
        }
        XCTAssertEqual(ElementAnimation.off.pose(local: 0, duration: 1, spring: spring), ElementPose())
    }

    func testNoMoveJumps() {
        for move in ElementMove.allCases where move != .none {
            let animation = ElementAnimation(entrance: move, exit: .none, length: 0.5)
            var last = animation.pose(local: 0, duration: 4, spring: spring)
            for frame in 1...120 {
                let pose = animation.pose(local: Double(frame) / 60, duration: 4, spring: spring)
                XCTAssertLessThan(abs(pose.scale - last.scale), 0.2, "\(move) \(frame)")
                XCTAssertLessThan(abs(pose.y - last.y) + abs(pose.x - last.x), 0.1, "\(move) \(frame)")
                last = pose
            }
        }
    }

    func testProgressFollowsTheWholeTime() {
        let animation = ElementAnimation(entrance: .none, loop: .progress, exit: .none)
        XCTAssertEqual(animation.pose(local: 5, duration: 20, spring: spring).drawn, 0.25, accuracy: 0.001)
        XCTAssertEqual(animation.pose(local: 20, duration: 20, spring: spring).drawn, 1, accuracy: 0.001)
    }

    func testNumbersRunUp() {
        let cue = TitleClip(text: "120 mm i 3,5%", start: 0, style: CaptionStyle()).cue
        XCTAssertEqual(cue.counting(0).words.map(\.text), ["0", "mm", "i", "0,0%"])
        XCTAssertEqual(cue.counting(1).words.map(\.text), cue.words.map(\.text))
        XCTAssertNotEqual(cue.counting(0.3), cue)
        // Thousands with a space, as they are written in Polish
        let large = TitleClip(text: "Koszt 10 000 zł", start: 0, style: CaptionStyle()).cue
        XCTAssertEqual(large.counting(0).words.map(\.text), ["Koszt", "", "0", "zł"])
        XCTAssertEqual(large.counting(1).words.map(\.text), large.words.map(\.text))
        var last = -1
        for step in 0...40 {
            let words = large.counting(Double(step) / 40).words.map(\.text)
            let value = Int(words[1] + words[2])
            XCTAssertNotNil(value)
            XCTAssertTrue(words[1].isEmpty || words[2].count == 3, "\(words)")
            XCTAssertGreaterThanOrEqual(value ?? -1, last)
            last = value ?? last
        }
        XCTAssertEqual(last, 10_000)
        let hard = TitleClip(text: "1\u{A0}250 km w 2024 roku", start: 0, style: CaptionStyle()).cue
        XCTAssertEqual(hard.counting(0).words.map(\.text), ["0", "km", "w", "0", "roku"])
        XCTAssertTrue(hard.counting(0.9).words[0].text.hasPrefix("1\u{A0}2"))
    }

    func testPaletteFindsTheColoursAndKeepsThemReadable() {
        // Two thirds dark blue, a third orange.
        let pixels = (0..<3000).map { $0 % 3 == 0 ? SIMD3<Float>(0.8, 0.2, 0.02) : SIMD3<Float>(0.01, 0.03, 0.15) }
        let colors = FilmPalette.colors(in: pixels)
        XCTAssertTrue(colors.contains { $0.red > 0.8 && $0.blue < 0.3 })
        XCTAssertTrue(colors.contains { $0.blue > 0.3 && $0.red < 0.2 })
        for background in [0.02, 0.2, 0.5, 0.9] {
            for index in 0..<3 {
                let accent = FilmPalette.accent(from: colors, on: background, index: index)
                XCTAssertGreaterThan(FilmPalette.contrast(FilmPalette.luminance(accent), background), 2.9, "\(background) \(index)")
            }
        }
        XCTAssertEqual(FilmPalette.ink(on: RGBAColor(hex: 0xFFD400)), RGBAColor(hex: 0x111111))
        XCTAssertEqual(FilmPalette.ink(on: RGBAColor(hex: 0x15233F)), .white)
        XCTAssertEqual(FilmPalette.colors(in: []), [])
    }

    func testATemplateFitsShotsOfOtherLengths() {
        var film = ProjectDocument(name: "A")
        let shots = [6.0, 40, 5].map { MediaItem(kind: .video, fileName: "a.mov", title: "a", duration: $0) }
        for shot in shots {
            film.media[shot.id] = shot
            film.clips.append(VideoClip(mediaID: shot.id, sourceStart: 0, sourceEnd: shot.duration))
        }
        film.titles = [TitleClip(text: "Koniec", start: 47, duration: 3, style: CaptionStyle())]
        let picture = MediaItem(kind: .image, fileName: "a.png", title: "a", duration: 0)
        film.media[picture.id] = picture
        film.overlays = [OverlayClip(mediaID: picture.id, start: 0, duration: 51), OverlayClip(mediaID: UUID(), start: 1, duration: 2)]
        let template = FilmTemplate(from: film, name: "B", about: "") { $0.mediaID == picture.id ? "p" : nil }
        XCTAssertEqual(template.scenes.map(\.duration), [6, 0, 5])
        XCTAssertEqual(template.titles.map(\.scene), [2])
        XCTAssertEqual(template.graphics.count, 1)

        let pack = AssetPack(id: "x", name: "x", version: 1, about: "", looks: [], styles: [], fonts: [], sounds: [], effects: [], titles: [],
                             graphics: [AssetPack.Graphic(id: "p", name: "p", file: "graphics/p.png")], templates: [template])
        let new = [10.0, 100, 20].map { MediaItem(kind: .video, fileName: "b.mov", title: "b", duration: $0) }
        var next = ProjectDocument(name: "C")
        for shot in new { next.media[shot.id] = shot }
        next.clips = template.clips(for: new)
        template.decorate(&next, pack: pack, media: ["p": picture])
        XCTAssertEqual(next.edl.duration, 111, accuracy: 0.01)
        XCTAssertEqual(next.titles[0].start, 107, accuracy: 0.01)
        XCTAssertEqual(next.overlays[0].duration, 111, accuracy: 0.01)
        // Used once more: nothing is there twice.
        template.decorate(&next, pack: pack, media: ["p": picture])
        XCTAssertEqual(next.titles.count, 1)
        XCTAssertEqual(next.overlays.count, 1)
        // Two shots only: the closing words stand at the end of the film.
        var short = ProjectDocument(name: "D")
        for shot in new { short.media[shot.id] = shot }
        short.clips = template.clips(for: Array(new.prefix(2)))
        template.decorate(&short, pack: pack, media: ["p": picture])
        XCTAssertEqual(short.edl.duration, 106, accuracy: 0.01)
        XCTAssertEqual(short.titles[0].start, 102, accuracy: 0.01)
        // Two shots more: the last one closes, the others stand before it.
        let many = new + [MediaItem(kind: .video, fileName: "c.mov", title: "c", duration: 9), MediaItem(kind: .video, fileName: "d.mov", title: "d", duration: 9)]
        XCTAssertEqual((0..<5).map { template.scene(ofClip: $0, count: many.count) }, [0, 1, 1, 1, 2])
    }

    func testATemplateKeepsMovementAndSounds() {
        var film = ProjectDocument(name: "A")
        let shot = MediaItem(kind: .video, fileName: "a.mov", title: "a", duration: 60)
        film.media[shot.id] = shot
        film.clips = [VideoClip(mediaID: shot.id, sourceStart: 10, sourceEnd: 14), VideoClip(mediaID: shot.id, sourceStart: 20, sourceEnd: 25)]
        film.clips[1].volume = 0.4
        film.clips[1].transform = CameraMove.pushIn.track(from: 20, to: 25)
        var music = AudioClip(lane: .music, asset: AudioAssetRef(origin: .user, path: "music/a.m4a", title: "a"))
        music.volume = 0.2
        let bell = AudioClip(lane: .sfx, asset: AudioAssetRef(origin: .bundled, path: "SFX/bell.wav", title: "b"), start: 5)
        film.audioClips = [music, bell]
        let template = FilmTemplate(from: film, name: "B", about: "") { _ in nil }

        let new = [20.0, 20].map { MediaItem(kind: .video, fileName: "b.mov", title: "b", duration: $0) }
        var next = ProjectDocument(name: "C")
        for item in new { next.media[item.id] = item }
        next.clips = template.clips(for: new)
        let pack = AssetPack(id: "x", name: "x", version: 1, about: "", looks: [], styles: [], fonts: [], sounds: [], effects: [], titles: [], graphics: [], templates: [template])
        template.decorate(&next, pack: pack, media: [:])
        XCTAssertEqual(next.edl.duration, 9, accuracy: 0.01)
        XCTAssertEqual(next.clips[1].volume, 0.4)
        XCTAssertEqual(next.clips[1].transform.keys.first?.time ?? 0, next.clips[1].sourceStart, accuracy: 0.01)
        XCTAssertEqual(next.audioClips.map(\.lane), [.music, .sfx])
        XCTAssertEqual(next.audioClips[1].start, 5, accuracy: 0.01)
        XCTAssertEqual(next.audioClips[0].volume, 0.2)
    }

    func testAStyleDoesNotRecutAFinishedFilm() {
        var film = ProjectDocument(name: "A")
        let long = MediaItem(kind: .video, fileName: "a.mov", title: "a", duration: 60)
        let other = MediaItem(kind: .video, fileName: "b.mov", title: "b", duration: 60)
        film.media = [long.id: long, other.id: other]
        film.clips = [VideoClip(mediaID: long.id, sourceStart: 0, sourceEnd: 10), VideoClip(mediaID: long.id, sourceStart: 12, sourceEnd: 20), VideoClip(mediaID: other.id, sourceStart: 0, sourceEnd: 10)]
        film.clips[2].transition = ClipTransition(kind: .whipPan, duration: 0.4)
        XCTAssertFalse(film.isUntouched)
        let before = film.edl.duration
        for recipe in EditingRecipePreset.builtIn { film.editTimeline { $0.apply(recipe, catalog: [:]) } }
        XCTAssertEqual(film.edl.duration, before, accuracy: 0.001)
        XCTAssertEqual(film.clips[2].transition.kind, .whipPan)
    }

    func testMusicAndBeatsStayTogether() {
        var film = ProjectDocument(name: "A")
        let shot = MediaItem(kind: .video, fileName: "a.mov", title: "a", duration: 60)
        film.media[shot.id] = shot
        film.clips = [VideoClip(mediaID: shot.id, sourceStart: 0, sourceEnd: 20), VideoClip(mediaID: shot.id, sourceStart: 30, sourceEnd: 40)]
        let song = AudioAssetRef(origin: .user, path: "music/a.m4a", title: "a")
        film.audioClips = [AudioClip(lane: .music, asset: song), AudioClip(lane: .music, asset: song, start: 20), AudioClip(lane: .narration, asset: song, start: 22)]
        film.markers = [TimelineMarker(time: 21, title: "a"), TimelineMarker(time: 21, title: "b", isBeat: true)]
        film.editTimeline { $0.clips[0].sourceEnd = 15 }
        XCTAssertEqual(film.audioClips.map(\.start), [0, 15, 17])
        XCTAssertEqual(film.markers.map(\.time), [16, 16], "beats go with their music")
    }

    func testInsertsWaitForTheirScene() {
        var film = ProjectDocument(name: "Test")
        var item = MediaItem(kind: .video, fileName: "a.mov", title: "a", duration: 20)
        item.transcript = [TranscriptWord(text: "raz", start: 4, end: 8), TranscriptWord(text: "dwa", start: 8, end: 12)]
        let other = MediaItem(kind: .video, fileName: "b.mov", title: "b", duration: 20)
        let picture = MediaItem(kind: .image, fileName: "p.png", title: "p")
        film.media = [item.id: item, other.id: other, picture.id: picture]
        film.clips = [VideoClip(mediaID: item.id, sourceStart: 0, sourceEnd: 20)]
        film.overlays = [OverlayClip(mediaID: picture.id, start: 5, duration: 2), OverlayClip(mediaID: picture.id, start: 7, duration: 3)]
        film.titles = [TitleClip(text: "Tytuł", start: 14, style: CaptionStyle())]
        let before = film
        let word = Set([item.transcript[0].id])
        film.setCut(true, words: word, in: item.id)
        XCTAssertEqual(film.overlays.count, 1, "the first one stood on the removed sentence only")
        XCTAssertEqual(film.parked?.count, 1)
        XCTAssertEqual(film.titles[0].start, 10, accuracy: 0.01)
        film.setCut(false, words: word, in: item.id)
        XCTAssertNil(film.parked)
        XCTAssertEqual(film.overlays.first { $0.id == before.overlays[0].id }?.start ?? 0, 5, accuracy: 0.01)
        XCTAssertEqual(film.titles[0].start, 14, accuracy: 0.01)

        // Another recording in the same shot keeps everything.
        film.editTimeline { $0.clips[0].mediaID = other.id }
        XCTAssertEqual(film.overlays.count, 2)
        XCTAssertNil(film.parked)
    }

    func testAnInsertComesBackHoweverItsSentenceWasCut() {
        var film = ProjectDocument(name: "Test")
        var item = MediaItem(kind: .video, fileName: "a.mov", title: "a", duration: 20)
        item.transcript = (0..<3).map { TranscriptWord(text: "słowo", start: 4 + Double($0) * 2, end: 6 + Double($0) * 2) }
        let picture = MediaItem(kind: .image, fileName: "p.png", title: "p")
        film.media = [item.id: item, picture.id: picture]
        film.clips = [VideoClip(mediaID: item.id, sourceStart: 0, sourceEnd: 20)]
        film.overlays = [OverlayClip(mediaID: picture.id, start: 4.2, duration: 5.6)]
        // Word by word, as somebody does with a finger.
        for word in item.transcript { film.setCut(true, words: [word.id], in: item.id) }
        XCTAssertTrue(film.overlays.isEmpty)
        XCTAssertEqual(film.parked?.count, 1)
        // Only the end of the sentence returns: the picture returns over it.
        film.setCut(false, words: [item.transcript[2].id], in: item.id)
        XCTAssertNil(film.parked)
        XCTAssertEqual(film.overlays.count, 1)
        film.setCut(false, words: Set(item.transcript.map(\.id)), in: item.id)
        XCTAssertEqual(film.overlays[0].start, 4.2, accuracy: 0.05)
        XCTAssertEqual(film.overlays[0].duration, 5.6, accuracy: 0.05)
    }

    func testLinesOfATitleAreEven() {
        let widths = [3.0, 3, 3, 1]
        let lines = TextRules.lines(count: 4, room: 9.5) { widths[$0].reduce(0, +) }
        XCTAssertEqual(lines, [0..<2, 2..<4], "not three words above a lonely one")
        XCTAssertEqual(TextRules.lines(count: 4, room: 20) { widths[$0].reduce(0, +) }, [0..<4])
    }

    func testAReelTakesItsPicturesAlong() {
        var film = ProjectDocument(name: "Test")
        let item = MediaItem(kind: .video, fileName: "a.mov", title: "a", duration: 40)
        let picture = MediaItem(kind: .image, fileName: "p.png", title: "p")
        film.media = [item.id: item, picture.id: picture]
        film.clips = [VideoClip(mediaID: item.id, sourceStart: 0, sourceEnd: 40)]
        film.overlays = [OverlayClip(mediaID: picture.id, start: 12, duration: 3), OverlayClip(mediaID: picture.id, start: 30, duration: 3)]
        let reel = film.reel(from: Highlight(span: TimeSpan(start: 10, end: 20), duration: 10, title: "a", score: 50, reasons: []), of: item, name: "r")
        XCTAssertEqual(reel.overlays.count, 1)
        XCTAssertEqual(reel.overlays.first?.start ?? 0, 2.12, accuracy: 0.05)
        XCTAssertNotNil(reel.media[picture.id])
    }

    func testAProgressBarEndsWithTheFilm() {
        var film = ProjectDocument(name: "Test")
        let item = MediaItem(kind: .video, fileName: "a.mov", title: "a", duration: 20)
        film.media = [item.id: item]
        film.clips = [VideoClip(mediaID: item.id, sourceStart: 0, sourceEnd: 20)]
        var bar = OverlayClip(mediaID: UUID(), start: 0, duration: 20)
        bar.fillsFilm = true
        film.overlays = [bar]
        var old = film
        film.editTimeline { $0.clips[0].sourceEnd = 12 }
        film.stretchWholeFilm(since: old)
        XCTAssertEqual(film.overlays[0].duration, 12, accuracy: 0.01)
        old = film
        film.overlays[0].duration = 5
        film.stretchWholeFilm(since: old)
        XCTAssertNil(film.overlays[0].fillsFilm, "trimmed by hand")
        XCTAssertEqual(film.overlays[0].duration, 5)
    }

    func testOneLayoutForAllInserts() {
        var film = ProjectDocument(name: "Test")
        var arrow = OverlayClip(mediaID: UUID(), start: 0, duration: 1)
        arrow.animation = ElementAnimation()
        arrow.isGraphic = true
        film.overlays = [OverlayClip(mediaID: UUID(), start: 0, duration: 1, layout: .fullscreen), OverlayClip(mediaID: UUID(), start: 2, duration: 1), arrow]
        film.useLayout(of: film.overlays[0].id)
        XCTAssertEqual(film.overlays.map(\.layout), [.fullscreen, .fullscreen, .framed])
    }

    func testCutsSurviveANewTranscription() {
        let old = [TranscriptWord(text: "no", start: 0, end: 0.4, isCut: true), TranscriptWord(text: "yyy", start: 0.45, end: 1, isCut: true), TranscriptWord(text: "witaj", start: 1.2, end: 1.8)]
        let new = [TranscriptWord(text: "No,", start: 0.02, end: 0.42), TranscriptWord(text: "yyy", start: 0.44, end: 0.95), TranscriptWord(text: "witajcie", start: 1.15, end: 1.8)]
        XCTAssertEqual(ProjectDocument.carryCuts(from: old, to: new).map(\.isCut), [true, true, false])
    }

    func testChaptersBeginAtZeroAndKeepTheirDistance() {
        var film = ProjectDocument(name: "A")
        film.titles = [("Wstęp", 2.0), ("Za blisko", 6), ("Druga\nczęść", 75), ("Koniec", 3700)].map { TitleClip(text: $0.0, start: $0.1, style: CaptionStyle()) }
        XCTAssertEqual(film.chapters, "0:00 Wstęp\n1:15 Druga część\n1:01:40 Koniec")
    }

    func testMatchingColorMovesTowardsTheModel() throws {
        let warm = try XCTUnwrap(LookStatistics(linearPixels: (0..<400).map { let v = Float($0 % 40) / 100 + 0.05; return SIMD3(v * 1.2, v, v * 0.8) }))
        let dark = try XCTUnwrap(LookStatistics(linearPixels: (0..<400).map { let v = Float($0 % 40) / 200 + 0.025; return SIMD3(v, v, v) }))
        let color = ClipColor.matching(dark, to: warm, adjusted: ClipColor())
        XCTAssertEqual(color.exposure, 1, accuracy: 0.15)
        XCTAssertGreaterThan(color.temperature, 0.2)
        XCTAssertEqual(ClipColor.matching(warm, to: warm, adjusted: ClipColor()), ClipColor())
    }

    func testAStyleLeavesDrawingsAsTheyAre() {
        var film = ProjectDocument(name: "A")
        let arrow = AssetPack.Graphic(id: "a", name: "a", file: "graphics/a.png").clip(of: UUID())
        film.overlays = [arrow, OverlayClip(mediaID: UUID(), start: 0, duration: 2)]
        film.apply(.igMinimal, catalog: [:])
        XCTAssertEqual(film.overlays[0].frame, arrow.frame)
        XCTAssertEqual(film.overlays[1].frame, EditingRecipePreset.igMinimal.overlayFrame)
    }

    private func filmWithSpeech() -> (ProjectDocument, MediaItem) {
        var film = ProjectDocument(name: "Test")
        var item = MediaItem(kind: .video, fileName: "a.mov", title: "a", duration: 20)
        item.transcript = (0..<10).map { TranscriptWord(text: "w\($0)", start: Double($0) * 2, end: Double($0) * 2 + 2) }
        film.media = [item.id: item]
        film.clips = [VideoClip(mediaID: item.id, sourceStart: 0, sourceEnd: 20)]
        return (film, item)
    }

    func testAnInsertGivesBackTheTimeThatWasCutBelowIt() {
        var (film, item) = filmWithSpeech()
        let picture = MediaItem(kind: .image, fileName: "p.png", title: "p")
        film.media[picture.id] = picture
        film.overlays = [OverlayClip(mediaID: picture.id, start: 5, duration: 5)]
        let word = Set([item.transcript[3].id])
        film.setCut(true, words: word, in: item.id)
        XCTAssertEqual(film.overlays[0].start, 5, accuracy: 0.05)
        XCTAssertEqual(film.overlays[0].duration, 3, accuracy: 0.05)
        film.setCut(false, words: word, in: item.id)
        XCTAssertEqual(film.overlays[0].duration, 5, accuracy: 0.05)
    }

    func testCommentaryIsWrittenInPlaceOfTheSpeechBelow() {
        var (film, _) = filmWithSpeech()
        var comment = AudioClip(lane: .narration, asset: AudioAssetRef(origin: .user, path: "music/a.m4a", title: "a"), start: 6)
        comment.transcript = [TranscriptWord(text: "komentarz", start: 0.5, end: 1.5)]
        film.audioClips = [comment]
        let words = film.spokenWords(using: film.edl)
        XCTAssertFalse(words.contains { $0.text == "w3" })
        XCTAssertTrue(words.contains { $0.text == "w5" })
        XCTAssertEqual(words.first { $0.text == "komentarz" }?.start ?? 0, 6.5, accuracy: 0.001)
    }

    func testASpokenShotOfATemplateTakesTheWholeSentence() {
        var (film, _) = filmWithSpeech()
        let detail = MediaItem(kind: .video, fileName: "b.mov", title: "b", duration: 30)
        film.media[detail.id] = detail
        film.clips.append(VideoClip(mediaID: detail.id, sourceStart: 0, sourceEnd: 4))
        film.clips[1].speed.rate = 2
        let template = FilmTemplate(from: film, name: "B", about: "") { _ in nil }
        XCTAssertEqual(template.scenes.map(\.duration), [0, 2])
        let new = [12.0, 30].map { MediaItem(kind: .video, fileName: "n.mov", title: "n", duration: $0) }
        let clips = template.clips(for: new, speech: [new[1].id: 0.2])
        XCTAssertEqual(clips[0].map.duration, 12, accuracy: 0.01)
        XCTAssertEqual(clips[1].map.duration, 2, accuracy: 0.01)
        XCTAssertLessThanOrEqual(clips[1].sourceStart, 0.06, "the first word stays")
    }

    func testFilterWithoutStrengthLeavesTheColoursOfATable() {
        var look = LookPreset.warmMinimal.parameters
        look.lutFileName = "a.cube"
        XCTAssertEqual(look.scaled(0).lutMix, 0)
        XCTAssertEqual(look.scaled(1).lutMix, look.lutMix)
    }

    func testAppleLogGreyAndFrameRates() {
        XCTAssertEqual(AppleLog.linear(0.488), 0.18, accuracy: 0.01)
        XCTAssertEqual(FrameRate.of(average: 17.3, shortestFrame: 1.0 / 60), 60)
        XCTAssertEqual(FrameRate.of(average: 11, shortestFrame: 1.0 / 30), 30)
        XCTAssertEqual(FrameRate.of(average: 24, shortestFrame: 1.0 / 60), 24)
    }

    func testClocksOfRecorderAndCamera() {
        let link = ExternalAudioLink(fileName: "a.wav", offset: 3, confidence: 1, drift: 0.0001)
        XCTAssertEqual(link.offset(at: 3600), 3.36, accuracy: 0.0001)
        XCTAssertEqual(link.cameraTime(of: 3600 + link.offset(at: 3600)), 3600, accuracy: 0.0001)
    }

    func testADividedLoopGoesOnWhereItWas() {
        let whole = LoopPlanner.passes(start: 0, end: 40, sourceStart: 0, sourceDuration: 15, loops: true)
        XCTAssertGreaterThan(whole.count, 2)
        let second = LoopPlanner.passes(start: 20, end: 40, sourceStart: 6, sourceDuration: 15, loops: true, loopStart: 0)
        XCTAssertEqual(second.first?.sourceStart ?? -1, 6, accuracy: 0.001)
        XCTAssertGreaterThan(second.count, 1)
    }

    private func twoShotTemplate() -> (FilmTemplate, AssetPack, [MediaItem], ProjectDocument) {
        var film = ProjectDocument(name: "A")
        let shot = MediaItem(kind: .video, fileName: "a.mov", title: "a", duration: 60)
        film.media[shot.id] = shot
        film.clips = [VideoClip(mediaID: shot.id, sourceStart: 10, sourceEnd: 14), VideoClip(mediaID: shot.id, sourceStart: 20, sourceEnd: 25)]
        film.audioClips = [AudioClip(lane: .music, asset: AudioAssetRef(origin: .user, path: "music/a.m4a", title: "a")),
                           AudioClip(lane: .sfx, asset: AudioAssetRef(origin: .bundled, path: "SFX/bell.wav", title: "b"), start: 5)]
        let template = FilmTemplate(from: film, name: "B", about: "") { _ in nil }
        let pack = AssetPack(id: "x", name: "x", version: 1, about: "", looks: [], styles: [], fonts: [], sounds: [], effects: [], titles: [], graphics: [], templates: [template])
        let new = [20.0, 30].map { MediaItem(kind: .video, fileName: "b.mov", title: "b", duration: $0) }
        var next = ProjectDocument(name: "C")
        for item in new { next.media[item.id] = item }
        next.clips = template.clips(for: new)
        template.decorate(&next, pack: pack, media: [:])
        return (template, pack, new, next)
    }

    func testShotsOfATemplateChangePlacesWithTheirCuts() {
        var (template, _, media, film) = twoShotTemplate()
        // A piece is taken out of the middle of the second recording.
        var tail = film.clips[1]
        tail.id = UUID()
        tail.sourceStart = film.clips[1].sourceStart + 3
        film.clips[1].sourceEnd = film.clips[1].sourceStart + 2
        film.clips.append(tail)
        XCTAssertEqual(template.shots(in: film.clips).map(\.pieces), [0..<1, 1..<3])
        let cut = film.clips[1].sourceEnd
        template.swapShots(0, 1, in: &film)
        XCTAssertEqual(film.clips.map(\.mediaID), [media[1].id, media[1].id, media[0].id])
        XCTAssertEqual(film.clips[0].sourceEnd, cut, accuracy: 0.001)
        XCTAssertEqual(film.clips.map(\.templatePlace), [0, 0, 1])
        // The recording nobody touched is as long as its new place wants it.
        XCTAssertEqual(film.clips[2].sourceEnd - film.clips[2].sourceStart, 5, accuracy: 0.01)
    }

    func testAChangedSongAndADeletedBellStayThatWay() {
        var (template, pack, _, film) = twoShotTemplate()
        film.audioClips.removeAll { $0.lane == .sfx }
        film.audioClips[0].asset = AudioAssetRef(origin: .user, path: "music/mine.m4a", title: "mine")
        template.refill(&film, pack: pack, media: [:]) { template.swapShots(0, 1, in: &$0) }
        XCTAssertEqual(film.audioClips.map(\.asset.path), ["music/mine.m4a"])
    }

    /// Two songs at once, or the same rain twice, is never what somebody wanted.
    func testATemplateLaysNoSecondBedUnderAnOwnOne() {
        let (template, pack, _, made) = twoShotTemplate()
        var film = made
        film.audioClips = [AudioClip(lane: .music, asset: AudioAssetRef(origin: .user, path: "music/a.m4a", title: "a"))]
        let own = film.audioClips[0].id
        template.decorate(&film, pack: pack, media: [:])
        XCTAssertEqual(film.audioClips.filter { $0.lane == .music }.map(\.id), [own])
        XCTAssertEqual(film.audioClips.filter { $0.lane == .sfx }.count, 1, "the bell comes")
        template.decorate(&film, pack: pack, media: [:])
        XCTAssertEqual(film.audioClips.count, 2)
        film.audioClips.removeAll { $0.lane == .music }
        template.decorate(&film, pack: pack, media: [:])
        XCTAssertEqual(film.audioClips.filter { $0.lane == .music }.count, 1)
        // An own song beside the one of the template: a new order of the shots changes nothing.
        film.audioClips.append(AudioClip(lane: .music, asset: AudioAssetRef(origin: .user, path: "music/c.m4a", title: "c"), start: 7))
        template.decorate(&film, pack: pack, media: [:])
        XCTAssertEqual(film.audioClips.filter { $0.lane == .music }.count, 2)
    }

    func testALoopCutAtItsStartStillRepeatsAsAWhole() {
        var clip = AudioClip(lane: .ambient, asset: AudioAssetRef(origin: .bundled, path: "a.m4a", title: "a"), start: 0)
        (clip.loops, clip.duration) = (true, 40)
        clip.moveStart(by: 6)
        XCTAssertEqual(clip.start, 6)
        XCTAssertEqual(clip.sourceStart, 6)
        XCTAssertEqual(clip.loopStart, 0)
        XCTAssertEqual(clip.duration, 34)
    }

    func testAPhoneTemplateKeepsDrawingsOffTheButtons() {
        let mark = MediaItem(kind: .image, fileName: "m.png", title: "m", duration: 0, width: 500, height: 500)
        var clip = OverlayClip(mediaID: mark.id, start: 0, duration: 3, layout: .framed)
        clip.frame.scale = 0.2
        clip.transform.base.x = 0.36
        clip.transform.base.y = -0.36
        var wide = clip
        wide.keepClear(of: .youtube, mark)
        XCTAssertEqual(wide.transform.base.x, 0.36)
        clip.keepClear(of: .reels, mark)
        let insets = AspectPreset.reels.safeInsets
        XCTAssertEqual(0.4 + clip.transform.base.x + 0.2, 1 - insets.trailing, accuracy: 0.001)
        XCTAssertGreaterThanOrEqual(0.42 - 0.2 * AspectPreset.reels.ratio / 2 + clip.transform.base.y, insets.top - 0.001)
    }

    func testAChartStandsWholeAndAboveTheCaptions() {
        for (aspect, width, height, captions) in [(AspectPreset.reels, 1000.0, 1250.0, Optional(0.64)), (.portrait, 1000, 1250, 0.7), (.youtube, 1600, 1000, nil), (.square, 1000, 1000, 0.6)] {
            let item = MediaItem(kind: .image, fileName: "c.png", title: "c", duration: 0, width: width, height: height)
            var clip = OverlayClip(mediaID: item.id, start: 0, duration: 3, layout: .framed)
            clip.chart = ChartSpec(.bars, [.init(1), .init(2)])
            clip.frame.scale = 0.84
            clip.transform.base.y = -0.14
            clip.keepWhole(in: aspect, item, above: captions)
            let canvas = CGSize(width: aspect.ratio, height: 1)
            let rect = RenderPlaces.framed(clip, item, in: canvas)
            XCTAssertGreaterThanOrEqual(rect.minY, 0.029, "\(aspect)")
            XCTAssertLessThanOrEqual(rect.maxY, (captions ?? 0.97) + 0.001, "\(aspect)")
            XCTAssertGreaterThan(rect.height, 0.3, "\(aspect)")
            let kept = clip
            clip.keepWhole(in: aspect, item, above: captions)
            XCTAssertEqual(clip, kept, "\(aspect)")
            clip.returnHome()
            XCTAssertEqual(clip.transform.base.y, -0.14, accuracy: 0.0001)
        }
    }

    /// The same place as the picture draws it
    private enum RenderPlaces {
        static func framed(_ clip: OverlayClip, _ item: MediaItem, in canvas: CGSize) -> CGRect {
            let shape = item.width / item.height
            let width = min(canvas.width * clip.frame.scale, canvas.height * min(clip.frame.scale, 0.62) * shape)
            let height = width / shape
            return CGRect(x: (canvas.width - width) / 2 + clip.transform.base.x * canvas.width, y: max(canvas.height * 0.42 - height / 2, canvas.height * 0.06) + clip.transform.base.y * canvas.height, width: width, height: height)
        }
    }

    func testTheNumberOfAStepStandsBesideItsTitle() {
        let mark = MediaItem(kind: .image, fileName: "m.png", title: "m", duration: 0, width: 500, height: 500)
        var clip = OverlayClip(mediaID: mark.id, start: 0, duration: 3, layout: .framed)
        clip.frame.scale = 0.12
        for aspect in [AspectPreset.youtube, .reels] {
            let (width, height) = (0.12 * min(1, 1 / aspect.ratio), 0.12 * min(1, 1 / aspect.ratio) * aspect.ratio)
            func box() -> CGRect { CGRect(x: (1 - width) / 2 + clip.transform.base.x, y: max(0.42 - height / 2, 0.06) + clip.transform.base.y, width: width, height: height) }
            let short = CGRect(x: 0.4, y: 0.3, width: 0.2, height: 0.05)
            clip.stand(beside: short, isLeading: false, in: aspect, mark)
            XCTAssertLessThan(box().maxX, short.minX)
            XCTAssertGreaterThan(box().maxX, short.minX - 0.03)
            XCTAssertEqual(box().midY, short.midY, accuracy: 0.001)
            // A long name leaves no room at the side.
            let long = CGRect(x: 0.06, y: 0.4, width: 0.88, height: 0.1)
            clip.stand(beside: long, isLeading: false, in: aspect, mark)
            XCTAssertLessThan(box().maxY, long.minY)
            XCTAssertGreaterThan(box().minX, 0)
        }
    }

    func testEveryNumberOfShotsGetsItsCaptionsLookedAt() {
        for shots in [0, 1, 11, 12, 13, 23, 24, 25, 59, 60, 61, 200] {
            let ids = (0..<shots).map { _ in UUID() }
            let cues: [UUID?] = ids.flatMap { [$0, $0, $0] } + (shots > 0 ? [nil] : [])
            let chosen = CaptionTry.choice(surfaces: cues)
            XCTAssertLessThanOrEqual(chosen.count, 60)
            XCTAssertTrue(chosen.allSatisfy(cues.indices.contains))
            XCTAssertEqual(Set(chosen.compactMap { cues[$0] }).count, min(shots, 60))
        }
    }

    func testAnotherFormatAndBackLeavesDrawingsWhereTheyWere() {
        let mark = MediaItem(kind: .image, fileName: "m.png", title: "m", duration: 0, width: 500, height: 500)
        var clip = OverlayClip(mediaID: mark.id, start: 0, duration: 3, layout: .framed)
        clip.frame.scale = 0.2
        (clip.transform.base.x, clip.transform.base.y) = (0.36, -0.36)
        let old = clip.transform.base
        clip.returnHome()
        clip.keepClear(of: .reels, mark)
        XCTAssertNotEqual(clip.transform.base, old)
        clip.returnHome()
        clip.keepClear(of: .youtube, mark)
        XCTAssertEqual(clip.transform.base, old)
        var leader = CalloutLeader()
        leader.fit(.reels)
        XCTAssertLessThan(leader.x, 0.3)
        leader.fit(.youtube)
        XCTAssertEqual(leader.x, 0.36)
    }

    func testAMomentGrowsByASentence() {
        let words = ["Pierwsze", "zdanie.", "Drugie", "zdanie.", "Trzecie", "zdanie."].enumerated().map { index, text in
            TranscriptWord(text: text, start: Double(index) + Double(index / 2) * 2, end: Double(index) + Double(index / 2) * 2 + 0.8)
        }
        let middle = Highlight(span: TimeSpan(start: words[2].start, end: words[3].end), duration: 2, title: "a", score: 1, reasons: [])
        XCTAssertEqual(HighlightFinder.moved(middle, atStart: true, by: -1, in: words)?.span.start ?? -1, words[0].start, accuracy: 0.3)
        XCTAssertEqual(HighlightFinder.moved(middle, atStart: false, by: 1, in: words)?.span.end ?? -1, words[5].end, accuracy: 0.8)
    }
}
