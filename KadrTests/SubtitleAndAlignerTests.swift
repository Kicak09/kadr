import XCTest
@testable import Kadr

final class SubtitleAndAlignerTests: XCTestCase {
    // MARK: Parsers

    func testSRTWithPolishLetters() throws {
        let srt = "1\r\n00:00:01,000 --> 00:00:03,000\r\nZażółć gęślą\r\njaźń!\r\n\r\n2\r\n00:01:00,500 --> 00:01:01,000\r\n<i>Koniec</i>\r\n"
        let words = try SubtitleParser.parse(Data(srt.utf8), fileExtension: "srt")
        XCTAssertEqual(words.map(\.text), ["Zażółć", "gęślą", "jaźń!", "Koniec"])
        XCTAssertEqual(words[0].start, 1, accuracy: 1e-9)
        XCTAssertEqual(words[2].end, 3, accuracy: 1e-9)
        XCTAssertEqual(words[3].start, 60.5, accuracy: 1e-9)
    }

#if canImport(Darwin)
    func testSRTInWindows1250() throws {
        let srt = "1\n00:00:00,000 --> 00:00:01,000\nłąka\n"
        let data = try XCTUnwrap(srt.data(using: .windowsCP1250))
        XCTAssertEqual(try SubtitleParser.parse(data, fileExtension: "SRT").map(\.text), ["łąka"])
    }
#endif

    func testVTTWordTimestamps() throws {
        let vtt = "WEBVTT\n\nNOTE x\n\n00:01.000 --> 00:03.000 align:start\n<c>Dzień</c><00:00:02.000> dobry\n"
        let words = try SubtitleParser.parse(Data(vtt.utf8), fileExtension: "vtt")
        XCTAssertEqual(words.map(\.text), ["Dzień", "dobry"])
        XCTAssertEqual(words[0].end, 2, accuracy: 1e-9)
        XCTAssertEqual(words[1].start, 2, accuracy: 1e-9)
    }

    func testOpenAIWhisperJSON() throws {
        let json = #"{"text":"a","language":"pl","segments":[{"id":0,"start":0,"end":2,"text":" Cześć wam","words":[{"word":" Cześć","start":0.1,"end":0.6,"probability":0.9},{"word":" wam","start":0.7,"end":1.0}]},{"id":1,"start":2,"end":3,"text":" bez słów"}]}"#
        let words = try SubtitleParser.parse(Data(json.utf8), fileExtension: "json")
        XCTAssertEqual(words.map(\.text), ["Cześć", "wam", "bez", "słów"])
        XCTAssertEqual(words[1].start, 0.7, accuracy: 1e-9)
        XCTAssertEqual(words[3].end, 3, accuracy: 1e-9)
    }

    func testWhisperCppJSON() throws {
        let json = #"{"transcription":[{"offsets":{"from":0,"to":1500},"text":" Dobranoc pchły","tokens":[{"text":"[_BEG_]","offsets":{"from":0,"to":0}},{"text":" Dobra","offsets":{"from":0,"to":400}},{"text":"noc","offsets":{"from":400,"to":700}},{"text":" pchły","offsets":{"from":800,"to":1500}}]}]}"#
        let words = try SubtitleParser.parse(Data(json.utf8), fileExtension: "json")
        XCTAssertEqual(words.map(\.text), ["Dobranoc", "pchły"])
        XCTAssertEqual(words[0].end, 0.7, accuracy: 1e-9)
    }

    func testBadFilesThrow() {
        XCTAssertThrowsError(try SubtitleParser.parse(Data("{}".utf8), fileExtension: "json"))
        XCTAssertThrowsError(try SubtitleParser.parse(Data("abc".utf8), fileExtension: "srt"))
        XCTAssertThrowsError(try SubtitleParser.parse(Data(), fileExtension: "docx"))
    }

    func testExportRoundTrip() throws {
        let cue = CaptionCue(id: UUID(), words: [
            CaptionWord(id: UUID(), text: "Świt", start: 3661.5, end: 3662, isEmphasized: false),
            CaptionWord(id: UUID(), text: "<3", start: 3662, end: 3662.25, isEmphasized: false),
        ], start: 3661.5, end: 3662.25)
        let srt = SubtitleExporter.export([cue], format: .srt)
        XCTAssertEqual(srt, "1\n01:01:01,500 --> 01:01:02,250\nŚwit <3\n")
        let vtt = SubtitleExporter.export([cue], format: .vtt)
        XCTAssertTrue(vtt.hasPrefix("WEBVTT\n\n01:01:01.500 --> 01:01:02.250\n"))
        XCTAssertEqual(try SubtitleParser.parse(Data(vtt.utf8), fileExtension: "vtt").map(\.text), ["Świt", "<3"])
    }

    // MARK: Alignment

    func testPolishSyllables() {
        let expected = ["mama": 2, "niebo": 2, "miasto": 2, "auto": 2, "książka": 2, "Europa": 3, "gżegżółka": 3, "w": 0]
        for (word, count) in expected { XCTAssertEqual(TranscriptAligner.syllables(in: word), count, word) }
    }

    func testPastedTextFillsSpeechBlocksAtSentenceBorders() {
        let speech = [TimeSpan(start: 1, end: 3), TimeSpan(start: 4, end: 5.2), TimeSpan(start: 6.5, end: 9)]
        let text = "Dzisiaj opowiem wam o spokoju. To proste zdanie.\n\nA potem wracamy do domu, bo robi się ciemno."
        let words = TranscriptAligner.align(text: text, speech: speech)
        XCTAssertEqual(words.map(\.text).joined(separator: " "), text.replacingOccurrences(of: "\n\n", with: " "))
        XCTAssertEqual(words[0].start, 1, accuracy: 1e-9)
        XCTAssertEqual(words[words.count - 1].end, 9, accuracy: 1e-6)
        XCTAssertEqual(words.first { $0.text == "To" }?.start ?? 0, 4, accuracy: 1e-6)
        XCTAssertEqual(words.first { $0.text == "A" }?.start ?? 0, 6.5, accuracy: 1e-6)
        assertOrdered(words)
        for word in words {
            XCTAssertTrue(speech.contains { word.start >= $0.start - 1e-6 && word.end <= $0.end + 1e-6 }, word.text)
        }
    }

    func testAlignmentWithMoreBlocksThanWords() {
        let speech = (0..<10).map { TimeSpan(start: Double($0), end: Double($0) + 0.5) }
        let words = TranscriptAligner.align(text: "tylko trzy słowa", speech: speech)
        XCTAssertEqual(words.count, 3)
        assertOrdered(words)
    }

    func testLongTranscriptAlignsQuickly() {
        let text = (0..<1500).map { "Zdanie numer \($0) ma kilka słów." }.joined(separator: " ")
        let speech = (0..<700).map { TimeSpan(start: Double($0) * 4, end: Double($0) * 4 + 3) }
        let started = Date()
        let words = TranscriptAligner.align(text: text, speech: speech)
        XCTAssertEqual(words.count, 9000)
        assertOrdered(words)
        XCTAssertLessThan(Date().timeIntervalSince(started), 15)
    }

    func testRefineKeepsUserTextAndUsesAnchorTimes() {
        let heard = [("dzień", 1.0, 1.4), ("dobry", 1.4, 1.9), ("nazywam", 2.5, 3.0), ("sie", 3.0, 3.1), ("ania", 3.2, 3.8)]
            .map { TranscriptWord(text: $0.0, start: $0.1, end: $0.2) }
        let words = TranscriptAligner.refine(text: "Dzień dobry wszystkim, nazywam się Ania.", anchors: heard)
        XCTAssertEqual(words.map(\.text), ["Dzień", "dobry", "wszystkim,", "nazywam", "się", "Ania."])
        XCTAssertEqual(words[0].start, 1.0, accuracy: 1e-9)
        XCTAssertEqual(words[2].start, 1.9, accuracy: 1e-9)
        XCTAssertEqual(words[2].end, 2.5, accuracy: 1e-9)
        XCTAssertEqual(words[5].end, 3.8, accuracy: 1e-9)
        assertOrdered(words)
    }

    func testRefineSkipsWordsTheUserRemoved() {
        let heard = ["no", "więc", "yyy", "zaczynamy", "teraz"].enumerated().map {
            TranscriptWord(text: $0.element, start: Double($0.offset), end: Double($0.offset) + 0.8)
        }
        let words = TranscriptAligner.refine(text: "Więc zaczynamy teraz", anchors: heard)
        XCTAssertEqual(words.map(\.start), [1, 3, 4])
    }

    // MARK: Silence and fillers

    func testPauseCutsKeepPadding() {
        let speech = [TimeSpan(start: 0.5, end: 2), TimeSpan(start: 2.3, end: 4), TimeSpan(start: 5, end: 6)]
        let cuts = SilenceDetector.pauseCuts(speech: speech, duration: 6.2, settings: .dynamic)
        XCTAssertEqual(cuts.count, 2)
        XCTAssertEqual(cuts[0].start, 0, accuracy: 1e-9)
        XCTAssertEqual(cuts[0].end, 0.445, accuracy: 1e-9)
        XCTAssertEqual(cuts[1].start, 4.055, accuracy: 1e-9)
        XCTAssertEqual(cuts[1].end, 4.945, accuracy: 1e-9)
    }

    func testVoiceActivityFindsBursts() {
        let rate = 16_000.0
        var generator = SystemRandomNumberGenerator()
        let samples = (0..<Int(rate * 5)).map { index -> Float in
            let time = Double(index) / rate
            let speaking = (1..<2).contains(time) || (3..<4.5).contains(time)
            return Float.random(in: -0.001...0.001, using: &generator) + (speaking ? Float(0.2 * sin(time * 1400)) : 0)
        }
        let speech = SilenceDetector.speech(in: EnergyEnvelope(samples: samples, sampleRate: rate))
        XCTAssertEqual(speech.count, 2)
        XCTAssertEqual(speech[0].start, 1, accuracy: 0.03)
        XCTAssertEqual(speech[1].end, 4.5, accuracy: 0.03)
        XCTAssertTrue(SilenceDetector.speech(in: EnergyEnvelope(hop: 0.01, rms: [Float](repeating: 0, count: 100))).isEmpty)
    }

    func testFillers() {
        let words = "No yyyyy, jakby to no jakby działa Eee".split(separator: " ")
            .map { TranscriptWord(text: String($0), start: 0, end: 0) }
        let found = FillerDetector.matches(in: words, fillers: ["yyy", "eee", "no jakby"])
        XCTAssertEqual(words.filter { found.contains($0.id) }.map(\.text), ["yyyyy,", "no", "jakby", "Eee"])
    }

    // MARK: Edit decision list

    private func makeProject() -> (ProjectDocument, UUID) {
        var document = ProjectDocument(name: "Test")
        var item = MediaItem(kind: .video, fileName: "a.mov", title: "A", duration: 10)
        item.transcript = (0..<10).map { TranscriptWord(text: "s\($0)", start: Double($0) + 0.1, end: Double($0) + 0.9) }
        document.media[item.id] = item
        document.clips = [VideoClip(mediaID: item.id, sourceStart: 0, sourceEnd: 10)]
        return (document, item.id)
    }

    func testTheFilmDoesNotOpenWithTheSilenceBeforeACutSentence() {
        var (document, mediaID) = makeProject()
        let original = document
        let words = document.media[mediaID]!.transcript.map(\.id)
        document.setCut(true, words: Set(words[0...2] + words[8...9]), in: mediaID)
        // A quarter of a second at most before the first word that stays, and after the last one
        XCTAssertGreaterThan(document.edl.segments[0].sourceStart, 2.8)
        XCTAssertLessThan(document.edl.segments.last!.sourceEnd, 8.2)
        document.setCut(false, words: Set(words[0...2] + words[8...9]), in: mediaID)
        XCTAssertEqual(document.edl.duration, original.edl.duration, accuracy: 1e-9)
    }

    func testAChapterGoesWithItsWholeSection() {
        var (document, mediaID) = makeProject()
        func chapter(_ start: Double) -> TitleClip {
            var title = TitleClip(text: "\(start)", start: start, duration: 1, style: document.titleStyle)
            title.isChapter = true
            return title
        }
        document.titles = [chapter(0), chapter(3), chapter(6)]
        let ids = Set(document.media[mediaID]!.transcript[3...5].map(\.id))
        document.setCut(true, words: ids, in: mediaID)
        XCTAssertEqual(document.titles.map(\.text), ["0.0", "6.0"])
        document.setCut(false, words: ids, in: mediaID)
        XCTAssertEqual(document.titles.count, 3)
    }

    /// A title that repeats what is said: the captions below it go, picture and voice stay.
    func testCaptionsGoWithoutTheFilm() {
        var (document, mediaID) = makeProject()
        document.captionStyle.maxWordsPerCue = 4
        let cues = document.captionCues(using: document.edl)
        let spoken = cues.flatMap(\.words)
        let title = TitleClip(text: "to samo", start: spoken[2].start, duration: spoken[4].end - spoken[2].start, style: document.titleStyle)
        let below = title.wordsBelow(among: cues)
        XCTAssertEqual(below, Set(spoken[2...4].map(\.id)))
        let film = document.edl
        document.hideWords(below, true)
        XCTAssertEqual(document.edl.segments, film.segments)
        XCTAssertTrue(document.media[mediaID]!.transcript.allSatisfy { !$0.isCut })
        let left = document.captionCues(using: document.edl).flatMap(\.words).map(\.id)
        XCTAssertEqual(left, spoken.map(\.id).filter { !below.contains($0) })
        document.hideWords(below, false)
        XCTAssertEqual(document.captionCues(using: document.edl).flatMap(\.words).map(\.id), spoken.map(\.id))
    }

    func testACaptionDoesWhatTheNearestTrySays() {
        var (document, _) = makeProject()
        document.captionStyle.maxWordsPerCue = 1
        let cues = document.captionCues(using: document.edl)
        XCTAssertTrue(document.clearCaptions(among: cues).isEmpty)
        let id = document.clips[0].mediaID
        document.shadeTries = [CaptionTry(surface: id, time: 1, isClear: true), CaptionTry(surface: id, time: 9, isClear: false)]
        let clear = document.clearCaptions(among: cues)
        XCTAssertTrue(clear.contains(cues[0].id))
        XCTAssertFalse(clear.contains(cues[cues.count - 1].id))
        // An insert nobody has looked at keeps the shade, and becomes clear once it was seen.
        let insert = OverlayClip(mediaID: UUID(), start: 0, duration: 2, layout: .fullscreen)
        document.overlays = [insert]
        XCTAssertFalse(document.clearCaptions(among: cues).contains(cues[0].id))
        document.shadeTries?.append(CaptionTry(surface: insert.id, time: 0.5, isClear: true))
        XCTAssertTrue(document.clearCaptions(among: cues).contains(cues[0].id))
        // A caption over the edge of an insert has to be readable on both.
        document.overlays[0].start = (cues[0].start + cues[0].end) / 2
        document.shadeTries = [CaptionTry(surface: id, time: 1, isClear: false), CaptionTry(surface: insert.id, time: 0.5, isClear: true)]
        XCTAssertFalse(document.clearCaptions(among: cues).contains(cues[0].id))
        document.shadeTries = [CaptionTry(surface: id, time: 1, isClear: true)]
        // A shot with a look of its own is a surface of its own.
        document.overlays = []
        document.clips[0].color = ClipColor(exposure: 1)
        XCTAssertTrue(document.clearCaptions(among: cues).isEmpty)
    }

    func testMatchingKeepsShadowsAndHighlights() throws {
        var model = ClipColor()
        (model.shadows, model.highlights) = (0.3, -0.2)
        let gray = try XCTUnwrap(LookStatistics(linearPixels: [SIMD3<Float>](repeating: SIMD3(0.2, 0.2, 0.2), count: 50)))
        let color = ClipColor.matching(gray, to: gray, adjusted: model)
        XCTAssertEqual(color.shadows, 0.3)
        XCTAssertEqual(color.highlights, -0.2)
    }

    func testCuttingAndRestoringWordsIsLossless() {
        var (document, mediaID) = makeProject()
        let original = document
        document.overlays = [OverlayClip(mediaID: mediaID, start: 6, duration: 1)]
        let ids = Set(document.media[mediaID]!.transcript[2...3].map(\.id))
        document.setCut(true, words: ids, in: mediaID)
        // Two neighbours disappear together with the breath between them, and one of the two breaths around them: 2.0 ... 4.0.
        XCTAssertEqual(document.edl.duration, 8, accuracy: 1e-9)
        XCTAssertEqual(document.edl.segments.count, 2)
        XCTAssertEqual(document.edl.captionWords(media: document.media).count, 8)
        XCTAssertEqual(document.overlays[0].start, 4, accuracy: 1e-9, "the insert stays on its picture")
        document.setCut(false, words: ids, in: mediaID)
        XCTAssertEqual(document.edl, original.edl)
        XCTAssertEqual(document.overlays[0].start, 6, accuracy: 1e-9)
    }

    func testASplitShotKeepsItsSound() {
        var (document, _) = makeProject()
        XCTAssertNotNil(document.split(at: 3.5))
        let spans = document.edl.voiceSpans()
        XCTAssertEqual(spans.count, 2)
        XCTAssertEqual(spans[0].fadeOut, 0)
        XCTAssertEqual(spans[1].fadeIn, 0)
        XCTAssertEqual(spans[0].fadeIn, EditDecisionList.declick)
    }

    func testRecorderThatStartsLateAndStopsEarly() {
        let span = VoiceSpan(clipID: UUID(), mediaID: UUID(), map: TimeMap(sourceStart: 10, sourceEnd: 30), start: 5, fadeIn: 0.01, fadeOut: 0.01, volume: 1)
        let parts = span.divided(by: TimeSpan(start: 12, end: 25), hasCameraSound: true)
        XCTAssertEqual(parts.map(\.usesRecorder), [false, true, false])
        XCTAssertEqual(parts[1].span.start, 7, accuracy: 1e-9)
        XCTAssertEqual(parts[1].span.sourceStart, 12, accuracy: 1e-9)
        XCTAssertEqual(parts[1].span.end, 20, accuracy: 1e-9)
        XCTAssertGreaterThan(parts[0].span.end, parts[1].span.start)
        XCTAssertEqual(span.divided(by: TimeSpan(start: 0, end: 40), hasCameraSound: true).count, 1)
        XCTAssertEqual(span.divided(by: TimeSpan(start: 50, end: 60), hasCameraSound: true).map(\.usesRecorder), [false])
        XCTAssertEqual(span.divided(by: TimeSpan(start: 12, end: 25), hasCameraSound: false).map(\.usesRecorder), [true])
    }

    func testAnEdgeMovesFromWhereItIsSeen() {
        var (document, mediaID) = makeProject()
        document.media[mediaID]?.pauseCuts = [TimeSpan(start: 8, end: 10)]
        XCTAssertEqual(document.edl.duration, 8, accuracy: 1e-9)
        document.moveEdge(of: document.clips[0].id, isStart: false, by: -0.5)
        XCTAssertEqual(document.edl.duration, 7.5, accuracy: 1e-9)
        document.moveEdge(of: document.clips[0].id, isStart: false, by: 1.5)
        XCTAssertEqual(document.edl.duration, 9, accuracy: 1e-9)
    }

    func testOnePauseIsLeftAroundACutSentence() {
        var item = MediaItem(kind: .video, fileName: "a.mov", title: "A", duration: 10)
        item.transcript = [TranscriptWord(text: "a", start: 1, end: 2), TranscriptWord(text: "b", start: 3, end: 4, isCut: true), TranscriptWord(text: "c", start: 5.5, end: 6)]
        item.closeJoints()
        let cut = item.effectiveCuts
        XCTAssertEqual(cut.count, 1)
        // 1 s and 1.5 s of silence become half a second.
        XCTAssertEqual(cut[0].start, 2.25, accuracy: 1e-9)
        XCTAssertEqual(cut[0].end, 5.25, accuracy: 1e-9)
        item.transcript[1].isCut = false
        item.closeJoints()
        XCTAssertTrue(item.effectiveCuts.isEmpty)
    }

    func testALongSilentSceneSurvivesACutHesitation() {
        var item = MediaItem(kind: .video, fileName: "a.mov", title: "A", duration: 60)
        item.transcript = [TranscriptWord(text: "a", start: 0.2, end: 0.8), TranscriptWord(text: "yyy", start: 1.1, end: 1.4, isCut: true), TranscriptWord(text: "b", start: 41.4, end: 42)]
        item.closeJoints()
        XCTAssertEqual(item.effectiveCuts.reduce(0) { $0 + $1.duration }, 0.3, accuracy: 0.001)
    }

    func testShotsStayInOrderUnderALongTransition() {
        var (document, mediaID) = makeProject()
        // A last piece of 0.35 s at the very end of the file, then a long dissolve.
        document.media[mediaID]?.transcript = []
        document.media[mediaID]?.pauseCuts = [TimeSpan(start: 8, end: 9.65)]
        document.clips = [VideoClip(mediaID: mediaID, sourceStart: 3, sourceEnd: 10), VideoClip(mediaID: mediaID, sourceStart: 2, sourceEnd: 7, transition: ClipTransition(kind: .filmDissolve, duration: 0.8))]
        let segments = document.edl.segments
        XCTAssertEqual(segments.count, 3)
        for (a, b) in zip(segments, segments.dropFirst()) {
            XCTAssertGreaterThan(b.start, a.start)
            XCTAssertGreaterThanOrEqual(b.end, a.end)
        }
    }

    func testAnEdgeStepsOverCutWords() {
        var (document, mediaID) = makeProject()
        document.clips[0].sourceEnd = 6
        let last = Set(document.media[mediaID]!.transcript[4...5].map(\.id))
        document.setCut(true, words: last, in: mediaID)
        let before = document.edl.duration
        document.moveEdge(of: document.clips[0].id, isStart: false, by: 0.3)
        XCTAssertGreaterThan(document.edl.duration, before)
        document.setCut(false, words: last, in: mediaID)
        XCTAssertGreaterThanOrEqual(document.edl.duration, 6)
    }

    func testADeletedOpeningDoesNotMoveItsTitle() {
        var (document, mediaID) = makeProject()
        document.clips = [VideoClip(mediaID: mediaID, sourceStart: 5, sourceEnd: 8), VideoClip(mediaID: mediaID, sourceStart: 0, sourceEnd: 10)]
        document.titles = [TitleClip(text: "Haczyk", start: 0.5, duration: 1, style: document.titleStyle)]
        document.editTimeline { $0.clips.removeFirst() }
        XCTAssertTrue(document.titles.isEmpty)
        XCTAssertEqual(document.parked?.count, 1)
        document.editTimeline { $0.clips[0].sourceEnd = 9 }
        XCTAssertTrue(document.titles.isEmpty)
    }

    func testTwoPiecesOfMusicMeetAgain() {
        var (document, mediaID) = makeProject()
        let song = AudioAssetRef(origin: .bundled, path: "a.m4a", title: "A")
        document.audioClips = [AudioClip(lane: .music, asset: song, duration: 5), AudioClip(lane: .music, asset: song, start: 5, duration: 3)]
        let words = Set(document.media[mediaID]!.transcript[4...5].map(\.id))
        document.setCut(true, words: words, in: mediaID)
        document.setCut(false, words: words, in: mediaID)
        XCTAssertEqual(document.audioClips[0].duration ?? 0, 5, accuracy: 0.001)
        XCTAssertEqual(document.audioClips[1].start, 5, accuracy: 0.001)
        XCTAssertEqual(document.audioClips[1].duration ?? 0, 3, accuracy: 0.001)
    }

    func testAnInsertStaysWhereItIsAfterASplit() {
        var (document, mediaID) = makeProject()
        let words = document.media[mediaID]!.transcript
        document.overlays = [OverlayClip(mediaID: UUID(), start: words[4].start, duration: 2)]
        document.setCut(true, words: [words[4].id], in: mediaID)
        document.editTimeline { _ = $0.split(at: 1) }
        let before = document.overlays[0].start
        document.setCut(true, words: [words[0].id], in: mediaID)
        XCTAssertGreaterThan(document.overlays[0].start, before - 1.6)
        document.setCut(false, words: [words[0].id, words[4].id], in: mediaID)
        XCTAssertEqual(document.overlays[0].start, words[4].start, accuracy: 0.001)
    }

    func testWorkBetweenTwoHesitationsStays() {
        var item = MediaItem(kind: .video, fileName: "a.mov", title: "A", duration: 60)
        item.transcript = [TranscriptWord(text: "a", start: 0.2, end: 0.8), TranscriptWord(text: "yyy", start: 0.9, end: 1.4), TranscriptWord(text: "eee", start: 41.4, end: 42), TranscriptWord(text: "b", start: 42.1, end: 43)]
        let both = Set(item.transcript[1...2].map(\.id))
        func removed() -> Double { item.effectiveCuts.reduce(0) { $0 + $1.duration } }
        item.setCut(true, words: both, keepsSilence: true)
        XCTAssertLessThan(removed(), 1.5)
        // One after the other, by hand
        item.setCut(false, words: both)
        item.setCut(true, words: [item.transcript[1].id])
        item.setCut(true, words: [item.transcript[2].id])
        XCTAssertLessThan(removed(), 1.5)
        // The whole passage was chosen.
        item.setCut(true, words: both)
        XCTAssertGreaterThan(removed(), 40)
    }

    func testAReelLeavesDeletedSectionsOut() {
        var (document, mediaID) = makeProject()
        document.clips = [VideoClip(mediaID: mediaID, sourceStart: 0, sourceEnd: 3), VideoClip(mediaID: mediaID, sourceStart: 6, sourceEnd: 10)]
        let highlight = Highlight(span: TimeSpan(start: 1, end: 8), duration: 7, title: "A", score: 1, reasons: [])
        let reel = document.reel(from: highlight, of: document.media[mediaID]!, name: "A")
        XCTAssertEqual(reel.clips.map(\.sourceStart), [0.88, 6])
        XCTAssertEqual(reel.clips.map(\.sourceEnd), [3, 8.3])
    }

    func testASentenceOpensTheFilm() {
        var (document, mediaID) = makeProject()
        let length = document.edl.duration
        let words = document.media[mediaID]!.transcript
        XCTAssertNotNil(document.putFirst(words: [words[4].id], of: mediaID))
        XCTAssertEqual(document.clips.count, 2)
        XCTAssertGreaterThan(document.edl.duration, length)
        XCTAssertEqual(document.clips[0].sourceStart, words[4].start - 0.1, accuracy: 0.001)
    }

    func testTheSoundOfTwoPlacesCrosses() {
        var (document, mediaID) = makeProject()
        document.media[mediaID]?.transcript = []
        document.clips = [VideoClip(mediaID: mediaID, sourceStart: 1, sourceEnd: 4), VideoClip(mediaID: mediaID, sourceStart: 5, sourceEnd: 9, transition: ClipTransition(kind: .filmDissolve, duration: 0.8))]
        var spans = document.edl.voiceSpans()
        XCTAssertEqual(spans[0].end, spans[1].start, accuracy: 0.001)
        document.media[mediaID]?.soundsLikePlace = true
        spans = document.edl.voiceSpans()
        XCTAssertEqual(spans[0].end - spans[1].start, 0.8, accuracy: 0.001)
        XCTAssertEqual(spans[1].fadeIn, 0.8, accuracy: 0.001)
    }

    func testOneStepOpensAPieceBehindACut() {
        var (document, mediaID) = makeProject()
        let words = document.media[mediaID]!.transcript
        document.clips[0].sourceEnd = words[4].start
        document.setCut(true, words: [words[4].id], in: mediaID)
        for _ in 0..<8 {
            let before = document.edl.duration
            document.moveEdge(of: document.clips[0].id, isStart: false, by: 1.0 / 30)
            XCTAssertGreaterThan(document.edl.duration, before + 0.02)
        }
    }

    func testAShortMoveKeepsItsLength() {
        func value(_ scale: Double) -> FrameTransform { var value = FrameTransform.identity; value.scale = scale; return value }
        var track = TransformTrack()
        for (time, scale) in [(2, 1), (2.2, 1.3), (18, 1.3), (18.5, 1)] { track.setKey(value(scale), at: time) }
        track.fitKeys(from: 20, to: 40)
        XCTAssertEqual(track.keys.map(\.time), [2, 2.2, 38, 38.5])
        track = TransformTrack()
        for (time, scale) in [(0.0, 1), (20, 1.3)] { track.setKey(value(scale), at: time) }
        track.fitKeys(from: 20, to: 40)
        XCTAssertEqual(track.keys.map(\.time), [0, 40])
    }

    func testASceneCutInStepsGivesItsInsertBackWhole() {
        for steps in [[[2], [3], [4], [5], [6]], [[2, 3], [4, 5, 6]], [[6], [5], [4], [3], [2]], [[4], [2], [6], [3], [5]]] {
            var (document, mediaID) = makeProject()
            let words = document.media[mediaID]!.transcript
            document.overlays = [OverlayClip(mediaID: UUID(), start: words[2].start, duration: 4.5)]
            for step in steps { document.setCut(true, words: Set(step.map { words[$0].id }), in: mediaID) }
            document.setCut(false, words: Set(words[2...6].map(\.id)), in: mediaID)
            XCTAssertEqual(document.overlays.count, 1, "\(steps)")
            XCTAssertEqual(document.overlays[0].start, words[2].start, accuracy: 0.001, "\(steps)")
            XCTAssertEqual(document.overlays[0].duration, 4.5, accuracy: 0.001, "\(steps)")
            // Restored one by one it is whole again as well.
            for step in steps { document.setCut(true, words: Set(step.map { words[$0].id }), in: mediaID) }
            for step in steps { document.setCut(false, words: Set(step.map { words[$0].id }), in: mediaID) }
            XCTAssertEqual(document.overlays[0].start, words[2].start, accuracy: 0.001, "one by one \(steps)")
            XCTAssertEqual(document.overlays[0].duration, 4.5, accuracy: 0.001, "one by one \(steps)")
        }
    }

    func testAPartOfASceneBringsItsInsertBackOverThatPart() {
        var (document, mediaID) = makeProject()
        let words = document.media[mediaID]!.transcript
        let whole = document
        for part in [[2, 3], [5, 6]] {
            document = whole
            document.overlays = [OverlayClip(mediaID: UUID(), start: words[2].start, duration: 4.9)]
            document.setCut(true, words: Set(words[2...6].map(\.id)), in: mediaID)
            XCTAssertTrue(document.overlays.isEmpty)
            document.setCut(false, words: Set(part.map { words[$0].id }), in: mediaID)
            XCTAssertEqual(document.overlays.count, 1)
            guard let clip = document.overlays.first else { return }
            let shown = document.edl.captionWords(media: document.media).filter { word in part.contains { words[$0].id == word.id } }
            XCTAssertEqual(clip.start, shown[0].start, accuracy: 0.3, "\(part)")
            XCTAssertEqual(clip.start + clip.duration, shown[shown.count - 1].end, accuracy: 0.5, "\(part)")
            document.setCut(false, words: Set(words[2...6].map(\.id)), in: mediaID)
            XCTAssertEqual(document.overlays[0].start, words[2].start, accuracy: 0.001)
            XCTAssertEqual(document.overlays[0].duration, 4.9, accuracy: 0.001)
        }
    }

    func testTwoDeletedShotsInARowShortenTheInsert() {
        var (document, mediaID) = makeProject()
        document.clips = [(0.0, 3.0), (3, 5), (5, 7), (7, 10)].map { VideoClip(mediaID: mediaID, sourceStart: $0.0, sourceEnd: $0.1) }
        document.overlays = [OverlayClip(mediaID: UUID(), start: 1, duration: 5)]
        document.editTimeline { $0.clips.remove(at: 2) }
        document.editTimeline { $0.clips.remove(at: 1) }
        XCTAssertEqual(document.overlays[0].start, 1, accuracy: 0.01)
        XCTAssertEqual(document.overlays[0].duration, 2, accuracy: 0.05)
    }

    func testAnOpeningLookAtTheWorkStaysInTheTemplate() {
        var document = ProjectDocument(name: "A")
        let item = MediaItem(kind: .video, fileName: "a.mov", title: "A", duration: 30, hasAudio: true)
        document.media[item.id] = item
        document.clips = [VideoClip(mediaID: item.id, sourceStart: 10, sourceEnd: 12), VideoClip(mediaID: item.id, sourceStart: 0, sourceEnd: 20)]
        XCTAssertEqual(FilmTemplate(from: document, name: "A", about: "") { _ in nil }.scenes.count, 2)
    }

    func testAStepCloserSurvivesInTheTemplate() {
        var (document, _) = makeProject()
        document.editTimeline { _ = $0.split(at: 5) }
        document.clips[1].transform.base.scale = 1.3
        let template = FilmTemplate(from: document, name: "A", about: "") { _ in nil }
        XCTAssertEqual(template.scenes.count, 1)
        XCTAssertEqual(template.scenes[0].clip?.transform.value(at: 2).scale ?? 0, 1, accuracy: 0.001)
        XCTAssertEqual(template.scenes[0].clip?.transform.value(at: 8).scale ?? 0, 1.3, accuracy: 0.001)
        XCTAssertFalse(template.scenes[0].hint.isEmpty)
    }

    func testRefillKeepsWhatWasDoneByHand() {
        let shots = [6.0, 40, 5].map { MediaItem(kind: .video, fileName: "a.mov", title: "a", duration: $0) }
        var film = ProjectDocument(name: "A")
        for shot in shots { film.media[shot.id] = shot; film.clips.append(VideoClip(mediaID: shot.id, sourceStart: 0, sourceEnd: shot.duration)) }
        film.titles = [0.5, 10, 47].map { TitleClip(text: "\($0)", start: $0, duration: 3, style: CaptionStyle()) }
        let template = FilmTemplate(from: film, name: "B", about: "") { _ in nil }
        let pack = AssetPack(id: "x", name: "x", version: 1, about: "", looks: [], styles: [], fonts: [], sounds: [], effects: [], titles: [], graphics: [], templates: [template])
        film.titles = []
        template.decorate(&film, pack: pack, media: [:])
        film.titles.removeAll { $0.templatePlace == 1 }
        film.titles[0].text = "Moje"
        template.refill(&film, pack: pack, media: [:]) { film in
            film.clips = template.clips(for: [shots[2], shots[1], shots[0]])
            template.decorate(&film, pack: pack, media: [:])
        }
        XCTAssertEqual(film.titles.map(\.text), ["Moje", "47.0"])
    }

    func testARecorderGetsItsOwnTreatment() {
        var voice = VoiceSettings()
        XCTAssertEqual(voice.treatment(.recorder).preset, .externalMic)
        XCTAssertEqual(voice.treatment(.camera).preset, .iphone)
        voice.mastering.noiseReduction = 0.9
        XCTAssertEqual(voice.treatment(.camera).settings.noiseReduction, 0.9)
        XCTAssertEqual(voice.treatment(.recorder).settings.noiseReduction, VoicePreset.externalMic.settings.noiseReduction, "The camera sound is cleaned, the recorder is left alone")
        voice.recorderPreset = .reverberant
        XCTAssertEqual(voice.treatment(.recorder).settings, VoicePreset.reverberant.settings)
    }

    func testCommentaryFollowsTheCameraUntilItIsChosen() {
        var voice = VoiceSettings()
        voice.mastering.noiseReduction = 0.9
        XCTAssertEqual(voice.treatment(.commentary).settings, voice.mastering)
        voice.set(\.noiseReduction, to: 0.1, for: .commentary)
        XCTAssertEqual(voice.treatment(.commentary).settings.noiseReduction, 0.1)
        XCTAssertEqual(voice.mastering.noiseReduction, 0.9)
    }

    func testOlderShotColoursStillOpen() throws {
        let old = Data(#"{"exposure":0.5,"temperature":0,"tint":0,"contrast":1,"saturation":1}"#.utf8)
        var color = try JSONDecoder().decode(ClipColor.self, from: old)
        XCTAssertEqual(color, ClipColor(exposure: 0.5))
        color.shadows = 0.4
        XCTAssertEqual(try JSONDecoder().decode(ClipColor.self, from: JSONEncoder().encode(color)).shadows, 0.4)
    }

    func testStretchedSoundKeepsItsPitch() {
        let speed = ClipSpeed(rate: 1, curve: SpeedShape.montage.points)
        let clip = VideoClip(mediaID: UUID(), sourceStart: 0, sourceEnd: 3, speed: speed)
        let tone = (0..<144_000).flatMap { index -> [Float] in
            let value = Float(sin(2 * Double.pi * 220 * Double(index) / 48_000) * 0.5)
            return [value, value]
        }
        var whole = TimeStretcher(map: clip.map, sampleRate: 48_000, channels: 2)
        let once = whole.append(tone) + whole.finish()
        XCTAssertEqual(once.count / 2, Int((clip.map.duration * 48_000).rounded()))
        // The size of the buffers of the reader changes nothing.
        var pieces = TimeStretcher(map: clip.map, sampleRate: 48_000, channels: 2)
        var joined: [Float] = []
        for start in stride(from: 0, to: tone.count, by: 8_192) { joined += pieces.append(Array(tone[start..<min(start + 8_192, tone.count)])) }
        joined += pieces.finish()
        XCTAssertEqual(joined, once)
        let left = stride(from: 0, to: once.count, by: 2).map { once[$0] }
        let rises = zip(left, left.dropFirst()).filter { $0 <= 0 && $1 > 0 }.count
        XCTAssertEqual(Double(rises) / clip.map.duration, 220, accuracy: 2.5)
        XCTAssertLessThan(zip(left, left.dropFirst()).map { abs($1 - $0) }.max() ?? 1, 0.03, "no clicks")
        var plain = TimeStretcher(map: TimeMap(sourceStart: 0, duration: 1, rate: 1), sampleRate: 48_000, channels: 2)
        let same = plain.append(tone) + plain.finish()
        XCTAssertEqual(same.count, 96_000)
        XCTAssertLessThan(zip(same, tone).map { abs($0 - $1) }.max() ?? 1, 1e-6)
    }

    func testACastIsNotColour() throws {
        // Dull colours under warm light against the same ones in neutral light
        let plain = (0..<600).map { index -> SIMD3<Float> in let v = Float(index % 50) / 80 + 0.06; let s = Float(index % 3) * 0.12; return SIMD3(v, v * (1 - s), v * (1 - s * 0.5)) }
        let gain = SIMD3<Float>(Float(exp2(0.22)), 1, Float(exp2(-0.28)))
        let model = try XCTUnwrap(LookStatistics(linearPixels: plain))
        let warm = try XCTUnwrap(LookStatistics(linearPixels: plain.map { $0 * gain }))
        XCTAssertEqual(ClipColor.matching(warm, to: model, adjusted: ClipColor()).saturation, 1, accuracy: 0.1)
    }

    func testALineOfATitleStartsWithReturn() {
        let title = TitleClip(text: "Jan Kowalski\nw studiu z\u{A0}gościem", start: 2, duration: 4, style: CaptionStyle())
        XCTAssertEqual(title.cue.words.map(\.line), [0, 0, 1, 1, 1])
        XCTAssertEqual(title.cue.words.last?.text, "z\u{A0}gościem")
        XCTAssertTrue(TextRules.clings("w"))
        XCTAssertFalse(TextRules.clings("we"))
        XCTAssertFalse(TextRules.clings("5"))
    }

    func testATitleLeavesTheWayItCame() {
        var style = CaptionStyle()
        style.animation = .popWord
        style.lineDelay = 1
        let title = TitleClip(text: "Raz\nDwa", start: 10, duration: 5, style: style, motionLength: 1)
        let timing = TextTiming(title.cue, style)
        XCTAssertGreaterThan(timing.local(line: 0, at: 10.5), 0)
        XCTAssertLessThan(timing.local(line: 1, at: 10.9), 0)
        XCTAssertGreaterThan(timing.local(line: 1, at: 12.5), 0.3)
        XCTAssertLessThan(timing.local(line: 0, at: 14.9), 0.06)
        XCTAssertEqual(timing.local(line: 0, at: 15), 0, accuracy: 0.001)
        XCTAssertLessThan(timing.fade(at: 14.99), 0.2)
        // A caption fades and is never delayed.
        var caption = title.cue
        caption.isTitle = nil
        XCTAssertLessThan(TextTiming(caption, style).fade(at: 14.99), 0.2)
    }

    func testCaptionsMakeRoomForATitle() {
        let caption = CGRect(x: 0.2, y: 0.76, width: 0.6, height: 0.06)
        let name = CGRect(x: 0.05, y: 0.78, width: 0.5, height: 0.08)
        let moved = TextRules.evasion(of: caption, from: [name], top: 0.1, bottom: 0.9)
        XCTAssertFalse(caption.offsetBy(dx: 0, dy: CGFloat(moved)).intersects(name))
        XCTAssertLessThan(moved, 0)
        XCTAssertEqual(TextRules.evasion(of: caption, from: [CGRect(x: 0.1, y: 0.2, width: 0.8, height: 0.1)], top: 0.1, bottom: 0.9), 0)
        // A title just above pushes it down when there is room.
        XCTAssertGreaterThan(TextRules.evasion(of: caption, from: [CGRect(x: 0.1, y: 0.68, width: 0.8, height: 0.1)], top: 0.1, bottom: 0.9), 0)
    }

    func testALightTextIsLostOnABrightPlace() {
        let bright = [SIMD3<Float>](repeating: SIMD3(0.8, 0.8, 0.75), count: 100)
        let dark = [SIMD3<Float>](repeating: SIMD3(0.03, 0.03, 0.04), count: 100)
        XCTAssertTrue(FilmPalette.isLost(.cream, on: bright))
        XCTAssertFalse(FilmPalette.isLost(.cream, on: dark))
        XCTAssertTrue(FilmPalette.isLost(.cream, on: dark + bright))
        XCTAssertTrue(FilmPalette.isLost(RGBAColor(hex: 0x111111), on: dark))
    }

    func testADeletedShotDoesNotSendItsInsertToTheHook() {
        var (document, mediaID) = makeProject()
        document.clips = [VideoClip(mediaID: mediaID, sourceStart: 8, sourceEnd: 10), VideoClip(mediaID: mediaID, sourceStart: 0, sourceEnd: 4), VideoClip(mediaID: mediaID, sourceStart: 4, sourceEnd: 7), VideoClip(mediaID: mediaID, sourceStart: 7, sourceEnd: 8)]
        let words = document.media[mediaID]!.transcript
        document.overlays = [OverlayClip(mediaID: UUID(), start: 5.1, duration: 2.5)]
        document.setCut(true, words: [words[3].id], in: mediaID)
        var first = document
        first.editTimeline { $0.clips.remove(at: 1) }
        XCTAssertEqual(first.overlays[0].start, 2, accuracy: 0.05)
        document.setCut(false, words: [words[3].id], in: mediaID)
        document.editTimeline { $0.clips.remove(at: 2) }
        XCTAssertEqual(document.overlays[0].start, 5.1, accuracy: 0.01)
        XCTAssertEqual(document.overlays[0].duration, 0.9, accuracy: 0.05)
    }

    func testASplitSentenceOpensTheFilmWhole() {
        var (document, mediaID) = makeProject()
        document.editTimeline { _ = $0.split(at: 5) }
        let words = document.media[mediaID]!.transcript
        document.putFirst(words: Set(words[4...5].map(\.id)), of: mediaID)
        XCTAssertEqual(document.clips.count, 4)
        XCTAssertEqual(document.clips[1].sourceEnd, words[5].end + 0.1, accuracy: 0.06)
    }

    func testAPlaceFadesUnderAVoice() {
        var (document, mediaID) = makeProject()
        var sea = MediaItem(kind: .video, fileName: "b.mov", title: "B", duration: 20)
        sea.soundsLikePlace = true
        document.media[sea.id] = sea
        document.clips = [VideoClip(mediaID: sea.id, sourceStart: 2, sourceEnd: 6), VideoClip(mediaID: mediaID, sourceStart: 3, sourceEnd: 8, transition: ClipTransition(kind: .filmDissolve, duration: 1))]
        let spans = document.edl.voiceSpans()
        XCTAssertEqual(spans[0].end - spans[1].start, 0.5, accuracy: 0.001)
        XCTAssertEqual(spans[0].fadeOut, 1, accuracy: 0.001)
        XCTAssertLessThan(spans[1].fadeIn, 0.05)
    }

    func testASplitStatementIsOnePlaceInATemplate() {
        var (document, mediaID) = makeProject()
        let detail = MediaItem(kind: .video, fileName: "b.mov", title: "B", duration: 30)
        document.media[detail.id] = detail
        document.clips.append(VideoClip(mediaID: detail.id, sourceStart: 1, sourceEnd: 3))
        document.editTimeline { _ = $0.split(at: 5) }
        document.putFirst(words: [document.media[mediaID]!.transcript[7].id], of: mediaID)
        XCTAssertEqual(document.clips.count, 4)
        let template = FilmTemplate(from: document, name: "A", about: "") { _ in nil }
        XCTAssertEqual(template.scenes.map(\.duration), [0, 2])
        XCTAssertEqual(template.scenes[0].length ?? 0, 10, accuracy: 0.01)
    }

    func testAHeldCloseUpKeepsItsLength() {
        func value(_ scale: Double) -> FrameTransform { var value = FrameTransform.identity; value.scale = scale; return value }
        var track = TransformTrack()
        for (time, scale) in [(3, 1), (3.2, 1.3), (8, 1.3), (8.2, 1)] { track.setKey(value(scale), at: time) }
        track.fitKeys(from: 20, to: 40)
        XCTAssertEqual(track.keys.map(\.time), [3, 3.2, 8, 8.2])
    }

    func testChaptersThatYouTubeAccepts() {
        var document = ProjectDocument(name: "Test")
        document.titles = [TitleClip(text: "A", start: 0, style: document.titleStyle), TitleClip(text: "B", start: 20, style: document.titleStyle)]
        XCTAssertNotNil(document.chapterProblem)
        document.titles.append(TitleClip(text: "C", start: 40, style: document.titleStyle))
        XCTAssertNil(document.chapterProblem)
        document.titles.append(TitleClip(text: "D", start: 44, style: document.titleStyle))
        XCTAssertNotNil(document.chapterProblem)
    }

    func testTransitionOverlapsAndJCutMovesOnlyAudio() {
        var (document, mediaID) = makeProject()
        document.clips = [VideoClip(mediaID: mediaID, sourceStart: 0, sourceEnd: 4),
                          VideoClip(mediaID: mediaID, sourceStart: 5, sourceEnd: 9, transition: ClipTransition(kind: .filmDissolve, duration: 1))]
        // The trimmed picture on both sides fills the transition; nobody loses a word.
        XCTAssertEqual(document.edl.duration, 8, accuracy: 1e-9)
        XCTAssertEqual(document.edl.segments[0].end, 4.5, accuracy: 1e-9)
        XCTAssertEqual(document.edl.segments[1].start, 3.5, accuracy: 1e-9)
        XCTAssertEqual(document.edl.segments[1].sourceStart, 5, accuracy: 1e-9)
        XCTAssertEqual(document.edl.voiceSpans()[1].start, 4, accuracy: 1e-9)
        XCTAssertEqual(document.edl.captionWords(media: document.media).count, 8)
        // Films from before keep their length.
        document.usesHandles = nil
        XCTAssertEqual(document.edl.duration, 7, accuracy: 1e-9)
        document.usesHandles = true
        // Without spare picture the shots give their own.
        document.clips[0].sourceEnd = 10
        document.clips[1].sourceStart = 0
        XCTAssertEqual(document.edl.duration, 18, accuracy: 1e-9)
        document.clips[0].sourceEnd = 4
        document.clips[1].sourceStart = 5
        document.clips[1].transition.kind = .cut
        document.clips[1].audioOffset = -0.5
        var spans = document.edl.voiceSpans()
        XCTAssertEqual(document.edl.segments[1].start, 4, accuracy: 1e-9)
        XCTAssertEqual(spans[0].end, 3.5, accuracy: 1e-9)
        XCTAssertEqual(spans[1].start, 3.5, accuracy: 1e-9)
        XCTAssertEqual(spans[1].sourceStart, 4.5, accuracy: 1e-9)
        document.clips[1].audioOffset = 0.5
        spans = document.edl.voiceSpans()
        XCTAssertEqual(spans[0].end, 4.5, accuracy: 1e-9)
        XCTAssertEqual(spans[1].start, 4.5, accuracy: 1e-9)
    }

    func testSplitKeepsDurationAndMapping() {
        var (document, _) = makeProject()
        XCTAssertNotNil(document.split(at: 4))
        XCTAssertEqual(document.clips.count, 2)
        XCTAssertEqual(document.edl.duration, 10, accuracy: 1e-9)
        XCTAssertEqual(document.edl.source(at: 7)?.time ?? 0, 7, accuracy: 1e-9)
        XCTAssertNil(document.split(at: 4.02), "no slivers")
    }

    func testCuesBreakAtSentences() {
        let words = "Ala ma kota. Kot ma Alę, a ona się śmieje".split(separator: " ").enumerated().map {
            CaptionWord(id: UUID(), text: String($0.element), start: Double($0.offset) * 0.3, end: Double($0.offset) * 0.3 + 0.25, isEmphasized: false)
        }
        let cues = CaptionBuilder.cues(from: words, maxWords: 6)
        XCTAssertEqual(cues.map(\.text), ["Ala ma kota.", "Kot ma Alę,", "a ona się śmieje"])
        for (cue, next) in zip(cues, cues.dropFirst()) { XCTAssertLessThanOrEqual(cue.end, next.start) }
    }

    func testRecipesRoundTripAndReelTemplate() throws {
        XCTAssertEqual(EditingRecipePreset.builtIn.count, 11)
        XCTAssertEqual(Set(EditingRecipePreset.builtIn.map(\.id)).count, 11)
        XCTAssertEqual(CaptionAnimationStyle.allCases.count, 11)
        for recipe in EditingRecipePreset.builtIn {
            let decoded = try JSONDecoder().decode(EditingRecipePreset.self, from: JSONEncoder().encode(recipe))
            XCTAssertEqual(decoded, recipe)
            XCTAssertEqual(recipe.slots.count, 4)
        }

        var document = ProjectDocument(name: "Rolka")
        let video = MediaItem(kind: .video, fileName: "v.mov", title: "V", duration: 8)
        let image = MediaItem(kind: .image, fileName: "s.png", title: "S")
        document.media = [video.id: video, image.id: image]
        document.slots[0].mediaID = video.id
        document.slots[1].mediaID = video.id
        document.slots[2].mediaID = image.id
        document.buildFromSlots()
        XCTAssertEqual(document.clips.count, 2)
        XCTAssertEqual(document.overlays.count, 1)
        XCTAssertGreaterThan(document.overlays[0].start, document.edl.segments[1].start)
        XCTAssertLessThan(document.overlays[0].end, document.edl.duration)
        let restored = try JSONDecoder().decode(ProjectDocument.self, from: JSONEncoder().encode(document))
        XCTAssertEqual(restored, document)
    }

    func testAutoSFXFollowOverlays() {
        var (document, mediaID) = makeProject()
        document.overlays = [OverlayClip(mediaID: mediaID, start: 2, duration: 1), OverlayClip(mediaID: mediaID, start: 2.1, duration: 1)]
        document.sfx = AutoSFXSettings(isEnabled: true, overlaySound: "soft_pop", volume: 0.2)
        let pop = AudioAssetRef(origin: .bundled, path: "SFX/soft_pop.wav", title: "Pop")
        XCTAssertEqual(pop.id, "soft_pop")
        for _ in 0..<2 { document.refreshAutoSFX(catalog: [pop.id: pop]) }
        XCTAssertEqual(document.audioClips.count, 1, "close events make one sound and a refresh replaces the old plan")
        XCTAssertEqual(document.audioClips[0].start, 2)
    }

    func testAutoSFXTakeTurnsAndSkipWholeFilmGraphics() {
        var (document, mediaID) = makeProject()
        document.overlays = (0..<3).map { OverlayClip(mediaID: mediaID, start: Double($0) + 0.5, duration: 0.5) }
        document.sfx = AutoSFXSettings(isEnabled: true, overlaySound: "soft_pop", volume: 0.2)
        let sounds = ["soft_pop", "bubble_pop"].map { AudioAssetRef(origin: .bundled, path: "SFX/\($0).wav", title: $0) }
        let catalog = Dictionary(uniqueKeysWithValues: sounds.map { ($0.id, $0) })
        document.refreshAutoSFX(catalog: catalog)
        XCTAssertEqual(document.audioClips.map(\.asset.id), ["soft_pop", "bubble_pop", "soft_pop"])
        document.sfx.isVaried = false
        document.overlays[1].fillsFilm = true
        document.refreshAutoSFX(catalog: catalog)
        XCTAssertEqual(document.audioClips.map(\.asset.id), ["soft_pop", "soft_pop"], "a progress bar does not appear, so it makes no sound")
    }

    func testChapterSurvivesItsSentence() {
        var (document, _) = makeProject()
        let first = document.clips[0]
        var chapter = TitleClip(text: "Rozdział", start: 0.2, duration: 0.5, style: CaptionStyle())
        chapter.isChapter = true
        var plain = chapter
        (plain.id, plain.isChapter) = (UUID(), nil)
        document.titles = [chapter, plain]
        document.editTimeline { $0.clips[0].sourceStart = first.sourceStart + 1.5 }
        XCTAssertEqual(document.titles.map(\.id), [chapter.id], "the chapter goes on with the film, the plain title waits for its scene")
        XCTAssertEqual(document.parked?.map(\.id), [plain.id])
        document.editTimeline { $0.clips[0].sourceStart = first.sourceStart }
        XCTAssertEqual(Set(document.titles.map { ($0.start * 100).rounded() }), [20], "both are back at their place")
    }

    private func assertOrdered(_ words: [TranscriptWord], file: StaticString = #filePath, line: UInt = #line) {
        for (a, b) in zip(words, words.dropFirst()) { XCTAssertLessThanOrEqual(a.end, b.start + 1e-6, file: file, line: line) }
        XCTAssertTrue(words.allSatisfy { $0.end > $0.start }, file: file, line: line)
    }
}
