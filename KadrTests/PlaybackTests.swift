import Foundation
import XCTest
@testable import Kadr

final class PlaybackTests: XCTestCase {
    func testTempoGoesRound() {
        XCTAssertEqual(PlaybackTempo.normal.next, .faster)
        XCTAssertEqual(PlaybackTempo.faster.next, .fastest)
        XCTAssertEqual(PlaybackTempo.fastest.next, .normal)
        XCTAssertEqual(PlaybackTempo.fastest.raised, .fastest)
    }

    func testOnlyTheNewestSeekWaits() {
        var seeks = SeekQueue()
        XCTAssertEqual(seeks.ask(.init(time: 1, tolerance: 0.2))?.time, 1)
        XCTAssertNil(seeks.ask(.init(time: 2, tolerance: 0.2)))
        XCTAssertNil(seeks.ask(.init(time: 3)))
        XCTAssertEqual(seeks.finish(round: seeks.round), .init(time: 3))
        let old = seeks.round
        seeks.startAgain()
        XCTAssertEqual(seeks.ask(.init(time: 4))?.time, 4)
        XCTAssertNil(seeks.finish(round: old), "An answer of the old film")
        XCTAssertEqual(seeks.running?.time, 4)
        XCTAssertNil(seeks.finish(round: seeks.round))
        XCTAssertNil(seeks.running)
    }

    func testCacheKeepsWhatWasUsedLast() {
        var cache = LimitedCache<String, Int>(limit: 100)
        cache.insert(1, for: "a", size: 40)
        cache.insert(2, for: "b", size: 40)
        XCTAssertEqual(cache.value(for: "a"), 1)
        cache.insert(3, for: "c", size: 40)
        XCTAssertFalse(cache.contains("b"))
        XCTAssertTrue(cache.contains("a"))
        XCTAssertEqual(cache.size, 80)
        cache.insert(4, for: "a", size: 10)
        XCTAssertEqual(cache.size, 50)
        cache.insert(5, for: "huge", size: 500)
        XCTAssertEqual(cache.value(for: "huge"), 5)
        XCTAssertEqual(cache.size, 500)
        cache.removeAll()
        XCTAssertEqual(cache.size, 0)
        XCTAssertFalse(cache.contains("huge"))
    }

    // MARK: The cuts

    /// - Returns: shots of one recording that overlap in places, with cuts and hidden words
    private func film(shots: Int, words: Int, isInOrder: Bool = true) -> ProjectDocument {
        var item = MediaItem(kind: .video, fileName: "a.mov", title: "a", duration: Double(words) * 0.4, width: 1920, height: 1080)
        item.transcript = (0..<words).map { index in
            var word = TranscriptWord(text: "słowo\(index)", start: Double(index) * 0.4, end: Double(index) * 0.4 + 0.3)
            word.isCut = index % 11 == 3
            word.isHidden = index % 7 == 5 ? true : nil
            return word
        }
        if !isInOrder { item.transcript.swapAt(2, words / 2) }
        item.pauseCuts = (0..<words / 20).map { TimeSpan(start: Double($0) * 8 + 0.31, end: Double($0) * 8 + 0.39) }
        var document = ProjectDocument(name: "Test", recipe: .essay)
        document.media[item.id] = item
        let length = item.duration / Double(shots)
        document.clips = (0..<shots).map { VideoClip(mediaID: item.id, sourceStart: Double($0) * length, sourceEnd: min(Double($0 + 1) * length + 0.5, item.duration)) }
        return document
    }

    func testWordsOfTheShotsAreFoundAsBefore() throws {
        for isInOrder in [true, false] {
            let document = film(shots: 9, words: 120, isInOrder: isInOrder)
            let edl = document.edl
            let transcript = try XCTUnwrap(document.media.values.first?.transcript)
            // Every word of every shot looked at one by one
            let expected = edl.segments.flatMap { segment in
                transcript.filter { word in
                    let middle = (word.start + word.end) / 2
                    return !word.isCut && word.isHidden != true && middle >= segment.sourceStart && middle < segment.sourceEnd
                }.map(\.id)
            }
            XCTAssertFalse(expected.isEmpty)
            XCTAssertEqual(edl.captionWords(media: document.media).map(\.id), expected)
        }
    }

    func testManyShotsOfALongRecordingAreCutQuickly() {
        let document = film(shots: 300, words: 3000)
        let started = Date()
        let cut = CutFilm(document)
        XCTAssertLessThan(Date().timeIntervalSince(started), 1.5)
        XCTAssertGreaterThan(cut.edl.segments.count, 299)
        XCTAssertFalse(cut.cues.isEmpty)
    }

    // MARK: One edit

    /// Two hours with everything that follows from the words
    private func longFilm() -> ProjectDocument {
        var film = film(shots: 600, words: 18_000)
        (film.sfx.isEnabled, film.sfx.emphasisSound, film.captionsVisible) = (true, "click", true)
        for key in film.media.keys { for index in film.media[key]?.transcript.indices ?? 0..<0 where index % 200 == 0 { film.media[key]?.transcript[index].isEmphasized = true } }
        film.titles = (0..<60).map { TitleClip(text: "Rozdział \($0)", start: Double($0) * 100, duration: 4, style: film.titleStyle) }
        film.overlays = (0..<150).map { OverlayClip(mediaID: UUID(), start: Double($0) * 40, duration: 5) }
        film.overlays[0].fillsFilm = true
        return film
    }

    private func content(_ film: ProjectDocument) -> TimelineContent {
        TimelineContent(revision: 0, document: film, edl: film.edl, cues: film.captionCues(using: film.edl), soundLength: { _ in 1 })
    }

    /// What the app works out after every edit
    private func step(_ film: ProjectDocument, _ change: (inout ProjectDocument) -> Void) -> ProjectDocument {
        var after = film
        change(&after)
        after.stretchWholeFilm(since: film)
        after.refreshAutoSFX(catalog: [:])
        _ = PreviewStructure(after)
        _ = CutFilm(after)
        _ = TimelineDrawing(content(after))
        return after
    }

    func testAnEditWorksOutItsCutsOnce() {
        let film = longFilm()
        _ = film.edl
        var made = CutMemo.shared.made
        _ = step(film) { $0.titles[3].start += 1 }
        XCTAssertEqual(CutMemo.shared.made - made, 0, "The shots are as they were.")
        made = CutMemo.shared.made
        let shorter = step(film) { film in film.editTimeline { $0.clips[5].trim(end: $0.clips[5].sourceEnd - 1) } }
        XCTAssertEqual(CutMemo.shared.made - made, 1)
        XCTAssertEqual(shorter.edl, EditDecisionList(clips: shorter.clips, media: shorter.media, usesHandles: shorter.usesHandles == true))
        // A step back finds what was known before.
        made = CutMemo.shared.made
        XCTAssertGreaterThan(film.edl.duration, shorter.edl.duration)
        XCTAssertEqual(CutMemo.shared.made - made, 0)
    }

    /// Generous limits: a slow machine passes, a walk through all words for every shot does not.
    func testALongFilmIsEditedAndSavedInTime() throws {
        let film = longFilm()
        func seconds(_ work: () throws -> Void) rethrows -> Double {
            let started = Date()
            try work()
            let passed = Date().timeIntervalSince(started)
            print("CHECK long film: \(passed) s")
            return passed
        }
        let cuts = seconds { _ = EditDecisionList(clips: film.clips, media: film.media, usesHandles: true) }
        XCTAssertLessThan(cuts, 3, "the list of cuts alone")
        _ = film.edl
        XCTAssertLessThan(seconds { _ = step(film) { $0.titles[3].start += 1 } }, 8)
        XCTAssertLessThan(seconds { _ = step(film) { film in film.editTimeline { $0.clips[300].trim(end: $0.clips[300].sourceEnd - 1) } } }, 8)
        var data = Data()
        XCTAssertLessThan(try seconds { data = try JSONEncoder().encode(film) }, 20)
        XCTAssertLessThan(try seconds { _ = try JSONDecoder().decode(ProjectDocument.self, from: data) }, 30)
    }

    /// The quick way over the own shot gives the same as looking at every piece.
    func testAMomentIsFoundAsByLookingAtEveryPiece() throws {
        let film = film(shots: 40, words: 1200)
        let before = film.edl
        var changed = film
        changed.clips[7].trim(end: changed.clips[7].sourceEnd - 1)
        // Shows again what the shot before it showed
        changed.clips[12].sourceStart = changed.clips[11].sourceStart
        changed.clips.remove(at: 20)
        let after = changed.edl
        func slow(_ position: SourcePosition) -> Double? {
            func shows(_ piece: TimelineSegment) -> Bool { piece.mediaID == position.mediaID && position.time >= piece.map.sourceStart && position.time < piece.map.sourceEnd }
            let found = after.segments.filter { piece in
                shows(piece) && (piece.clipID == position.clipID || !before.segments.contains { $0.clipID == piece.clipID && shows($0) })
            }
            return (found.first { $0.clipID == position.clipID } ?? found.first).map { $0.start + $0.map.time(ofSource: position.time) }
        }
        var (kept, gone) = (0, 0)
        for step in 0..<400 {
            let position = try XCTUnwrap(before.source(at: before.duration * Double(step) / 400))
            let time = after.keptTime(of: position, before: before)
            XCTAssertEqual(time, slow(position))
            if time == nil { gone += 1 } else { kept += 1 }
        }
        XCTAssertGreaterThan(kept, 300)
        XCTAssertGreaterThan(gone, 0)
    }

    /// The quick way through cuts in order gives the same as looking at every one.
    func testPiecesBetweenManyCuts() {
        let cuts = (0..<500).map { TimeSpan(start: Double($0), end: Double($0) + 0.3) }
        for (start, end) in [(-2.0, 1.2), (10.1, 10.2), (10.1, 14.05), (499.2, 510), (600, 601), (20.3, 21)] {
            let span = TimeSpan(start: start, end: end)
            var slow: [TimeSpan] = []
            var cursor = start
            for cut in cuts where cut.end > start && cut.start < end {
                if cut.start > cursor { slow.append(TimeSpan(start: cursor, end: cut.start)) }
                cursor = max(cursor, cut.end)
            }
            if cursor < end { slow.append(TimeSpan(start: cursor, end: end)) }
            XCTAssertEqual(span.subtracting(joined: cuts), slow)
        }
    }

    func testAGivenUpSearchGoesOnWithTheNewestWish() {
        var seeks = SeekQueue()
        XCTAssertNotNil(seeks.ask(.init(time: 1)))
        XCTAssertFalse(seeks.hasNext)
        XCTAssertEqual(seeks.newest?.time, 1)
        XCTAssertNil(seeks.ask(.init(time: 2)))
        XCTAssertTrue(seeks.hasNext)
        XCTAssertEqual(seeks.newest?.time, 2)
        XCTAssertNil(seeks.finish(round: 0))
        XCTAssertNil(seeks.running)
    }

    func testTheTimelineIsDrawnOnlyForWhatIsSeenOnIt() {
        var film = film(shots: 4, words: 60)
        film.overlays = [OverlayClip(mediaID: UUID(), start: 1, duration: 2)]
        film.audioClips = [AudioClip(lane: .music, asset: AudioAssetRef(origin: .user, path: "a.m4a", title: "a"), start: 0, duration: 5)]
        let drawing = TimelineDrawing(content(film))
        func isSame(_ change: (inout ProjectDocument) -> Void) -> Bool {
            var after = film
            change(&after)
            return TimelineDrawing(content(after)) == drawing
        }
        XCTAssertTrue(isSame { $0.lookIntensity = 0.3 })
        XCTAssertTrue(isSame { $0.clips[1].volume = 0.4 })
        XCTAssertTrue(isSame { $0.audioClips[0].volume = 0.1 })
        XCTAssertTrue(isSame { $0.overlays[0].frame.scale = 0.7 })
        XCTAssertFalse(isSame { $0.overlays[0].start = 1.5 })
        XCTAssertFalse(isSame { $0.overlays[0].tint = RGBAColor(hex: 0xFF0000) })
        XCTAssertFalse(isSame { $0.clips[1].trim(end: $0.clips[1].sourceEnd - 1) })
        XCTAssertFalse(isSame { $0.audioClips[0].sourceStart = 1 })
        XCTAssertFalse(isSame { $0.markers = [TimelineMarker(time: 2)] })
        XCTAssertFalse(isSame { $0.setLane("A3", isOff: true) })
    }

    func testAFasterFilmLeavesLessTimeForAFrame() {
        let meter = RenderMeter()
        meter.add(seconds: 0.025, budget: 1.0 / 30)
        XCTAssertEqual(meter.take().late, 0)
        meter.setTempo(2)
        meter.add(seconds: 0.025, budget: 1.0 / 30)
        XCTAssertEqual(meter.take().late, 1)
    }

    // MARK: The patch behind texts

    private func patch(lines count: Int, share: Double = 1) throws -> (patch: TextPatch, rests: [CGRect]) {
        let em = 80.0
        let rests = (0..<count).map { CGRect(x: 200, y: 400 + Double($0) * em * 1.1, width: 600, height: em * 0.8) }
        let lines = rests.enumerated().map { (rest: $1, width: $1.width, share: $0 == count - 1 ? share : 1) }
        return (try XCTUnwrap(TextPatch(lines: lines, em: em, color: TextShade.neutral)), rests)
    }

    /// White letters on a white wall can be read in the middle and at both ends of every line.
    func testWhiteLettersAreReadableOnWhite() throws {
        for count in [1, 2, 5] {
            let (patch, rests) = try patch(lines: count)
            let pixels = patch.pixels()
            let opacity = TextShade.opacity(strength: CaptionStyle.automaticBacking, height: patch.height(inEm: 80))
            for rest in rests {
                for x in [rest.minX + 40, rest.midX, rest.maxX - 40] {
                    let place = (Int((Double(x) - patch.x) * patch.scale), Int((Double(rest.midY) - patch.y) * patch.scale))
                    let index = (place.1 * patch.width + place.0) * 4
                    let alpha = Double(pixels[index + 3]) * opacity
                    let shown = (1 - alpha) + Double(pixels[index + 1]) * opacity
                    let ground = FilmPalette.luminance(RGBAColor(red: shown, green: shown, blue: shown))
                    XCTAssertGreaterThan(1.05 / (ground + 0.05), 3, "\(count) lines")
                    XCTAssertLessThan(alpha, 0.66, "\(count) lines")
                }
            }
        }
    }

    func testThePatchHasNoEdge() throws {
        let (patch, _) = try patch(lines: 2)
        let pixels = patch.pixels()
        func alpha(_ x: Int, _ y: Int) -> Float { pixels[(y * patch.width + x) * 4 + 3] }
        for x in 0..<patch.width {
            XCTAssertLessThan(alpha(x, 0), 0.004)
            XCTAssertLessThan(alpha(x, patch.height - 1), 0.004)
        }
        for y in 0..<patch.height {
            XCTAssertLessThan(alpha(0, y), 0.004)
            for x in 1..<patch.width { XCTAssertLessThan(abs(alpha(x, y) - alpha(x - 1, y)), 0.08) }
        }
        // The size does not change while a line comes, so the picture can be written over.
        let coming = try self.patch(lines: 2, share: 0.3).patch
        XCTAssertEqual([coming.width, coming.height], [patch.width, patch.height])
        XCTAssertNotEqual(coming, patch)
    }

    func testTheShadeTakesTheColourOfTheFilm() throws {
        let blue = [SIMD3<Float>](repeating: SIMD3(0.01, 0.02, 0.06), count: 40) + [SIMD3<Float>](repeating: SIMD3(0.9, 0.9, 0.9), count: 60)
        let color = try XCTUnwrap(TextShade.color(from: blue))
        XCTAssertGreaterThan(color.blue, color.red)
        XCTAssertLessThan(FilmPalette.luminance(color), 0.03)
        XCTAssertLessThan(color.blue - color.red, 0.12, "A trace of the hue, no coloured cloud")
        XCTAssertNil(TextShade.color(from: []))
        XCTAssertEqual(TextShade.color(color, behind: .white), color)
        XCTAssertGreaterThan(FilmPalette.luminance(TextShade.color(color, behind: RGBAColor(hex: 0x111111))), 0.8)
    }

    func testLabelsOfOneColourAreOnePlate() {
        var style = CaptionStyle()
        XCTAssertFalse(style.sharesLabel)
        style.boxColor = .white
        XCTAssertFalse(style.sharesLabel)
        style.secondLine = SecondLineStyle(fontID: "Inter", boxColor: .white)
        XCTAssertTrue(style.sharesLabel)
        style.secondLine?.boxColor = .sage
        XCTAssertFalse(style.sharesLabel)
    }

    func testTheShadeIsSavedAndOldFilmsOpen() throws {
        var document = film(shots: 1, words: 20)
        document.shadeColor = TextShade.neutral
        let saved = try JSONEncoder().encode(document)
        XCTAssertEqual(try JSONDecoder().decode(ProjectDocument.self, from: saved).shadeColor, TextShade.neutral)
        var old = try XCTUnwrap(JSONSerialization.jsonObject(with: saved) as? [String: Any])
        old["shadeColor"] = nil
        XCTAssertNil(try JSONDecoder().decode(ProjectDocument.self, from: JSONSerialization.data(withJSONObject: old)).shadeColor)
    }
}
