import XCTest
@testable import Kadr

final class SpeedAndTransformTests: XCTestCase {
    private func project(_ clips: (UUID) -> [VideoClip]) -> ProjectDocument {
        var document = ProjectDocument(name: "Test")
        var item = MediaItem(kind: .video, fileName: "a.mov", title: "A", duration: 10)
        item.transcript = (0..<10).map { TranscriptWord(text: "s\($0)", start: Double($0) + 0.1, end: Double($0) + 0.9) }
        document.media[item.id] = item
        document.clips = clips(item.id)
        return document
    }

    func testConstantSpeedMovesEverythingTogether() throws {
        var document = project { [VideoClip(mediaID: $0, sourceStart: 0, sourceEnd: 10)] }
        let mediaID = try XCTUnwrap(document.clips.first?.mediaID)
        document.titles = [TitleClip(text: "T", start: 6, style: document.titleStyle)]
        document.editTimeline { $0.clips[0].speed.rate = 2 }
        let edl = document.edl
        XCTAssertEqual(edl.duration, 5, accuracy: 1e-9)
        XCTAssertEqual(edl.source(at: 3)?.time ?? 0, 6, accuracy: 1e-9)
        XCTAssertEqual(document.titles[0].start, 3, accuracy: 1e-9, "the title stays on its picture")
        XCTAssertEqual(edl.captionWords(media: document.media)[4].start, 2.05, accuracy: 1e-9)
        let speech = DuckingEnvelope.timelineSpeech(spans: edl.voiceSpans(), activity: [mediaID: [TimeSpan(start: 4, end: 6)]])
        XCTAssertEqual(speech, [TimeSpan(start: 2, end: 3)])
    }

    func testCurveIsMonotonicAndInvertible() {
        for shape in SpeedShape.allCases {
            let clip = TimeSpan(start: 2, end: 8)
            let map = ClipSpeed(rate: 1, curve: shape.points).map(clip, in: clip)
            XCTAssertEqual(map.sourceStart, 2)
            XCTAssertEqual(map.sourceEnd, 8)
            for (a, b) in zip(map.knots, map.knots.dropFirst()) {
                XCTAssertGreaterThan(b.source, a.source)
                XCTAssertGreaterThan(b.time, a.time)
            }
            for source in stride(from: 2.0, through: 8, by: 0.37) {
                XCTAssertEqual(map.source(at: map.time(ofSource: source)), source, accuracy: 1e-6)
            }
            XCTAssertLessThan(map.knots.count, 120, "few pieces, or the sound would be chopped up")
        }
    }

    func testRampLengthMatchesTheIntegral() {
        // Rate 1 -> 4 along a logarithmic line over 6 s: the length is 6 * (1 - 1/4) / ln 4.
        let clip = TimeSpan(start: 0, end: 6)
        let map = ClipSpeed(rate: 1, curve: [SpeedPoint(position: 0, rate: 1), SpeedPoint(position: 1, rate: 4)]).map(clip, in: clip)
        XCTAssertEqual(map.duration, 6 * 0.75 / log(4), accuracy: 0.002)
        XCTAssertEqual(map.headRate, 1, accuracy: 0.06)
        XCTAssertEqual(map.tailRate, 4, accuracy: 0.25)
    }

    func testSplittingACurveKeepsThePicture() {
        var document = project { [VideoClip(mediaID: $0, sourceStart: 1, sourceEnd: 9, speed: ClipSpeed(rate: 1, curve: SpeedShape.montage.points))] }
        let before = document.edl
        XCTAssertNotNil(document.split(at: before.duration * 0.4))
        let after = document.edl
        XCTAssertEqual(after.duration, before.duration, accuracy: 0.01)
        for share in [0.1, 0.3, 0.5, 0.8] {
            let time = before.duration * share
            XCTAssertEqual(after.source(at: time)?.time ?? 0, before.source(at: time)?.time ?? -1, accuracy: 0.03)
        }
    }

    func testCutWordsInsideAFastClip() {
        var document = project { [VideoClip(mediaID: $0, sourceStart: 0, sourceEnd: 10, speed: ClipSpeed(rate: 2))] }
        let item = document.media.values.first!
        document.setCut(true, words: [item.transcript[3].id], in: item.id)
        XCTAssertEqual(document.edl.duration, 4.6, accuracy: 1e-9)
        XCTAssertEqual(document.edl.segments[1].start, 1.55, accuracy: 1e-9)
    }

    func testJCutInAFastClip() {
        var document = project { [VideoClip(mediaID: $0, sourceStart: 0, sourceEnd: 4), VideoClip(mediaID: $0, sourceStart: 5, sourceEnd: 9, speed: ClipSpeed(rate: 2))] }
        document.clips[1].audioOffset = -0.5
        let spans = document.edl.voiceSpans()
        XCTAssertEqual(spans[1].start, 3.5, accuracy: 1e-9)
        XCTAssertEqual(spans[1].sourceStart, 4, accuracy: 1e-9)
        XCTAssertEqual(spans[1].end, 6, accuracy: 1e-9)
    }

    func testTimeMapInTheCutList() {
        let document = project { [VideoClip(mediaID: $0, sourceStart: 2, sourceEnd: 6, speed: ClipSpeed(rate: 2))] }
        let xml = FCPXMLExporter.export(document) { URL(fileURLWithPath: "/Media/\($0)") }
        XCTAssertTrue(xml.contains("<timept time=\"0/90000s\" value=\"180000/90000s\""))
        XCTAssertTrue(xml.contains("<timept time=\"180000/90000s\" value=\"540000/90000s\""))
    }

    // MARK: Keyframes

    func testKeysRestAtTheEndsAndNeverOvershoot() {
        var track = TransformTrack()
        track.setKey(FrameTransform(scale: 1), at: 0)
        track.setKey(FrameTransform(scale: 2), at: 1)
        track.setKey(FrameTransform(scale: 3), at: 2)
        XCTAssertEqual(track.value(at: -1).scale, 1)
        XCTAssertEqual(track.value(at: 5).scale, 3)
        XCTAssertEqual(track.value(at: 1).scale, 2, accuracy: 1e-9)
        XCTAssertLessThan(track.value(at: 0.05).scale - 1, 0.02, "a soft start")
        XCTAssertGreaterThan(track.value(at: 1.05).scale - track.value(at: 0.95).scale, 0.08, "no stop in the middle")
        var last = 0.0
        for step in 0...100 {
            let scale = track.value(at: Double(step) / 50).scale
            XCTAssertGreaterThanOrEqual(scale, last)
            last = scale
        }
    }

    func testEditingWithAndWithoutKeys() {
        var track = TransformTrack()
        track.change(at: 1) { $0.x = 0.2 }
        XCTAssertTrue(track.keys.isEmpty)
        track.toggleKey(at: 1)
        track.change(at: 3) { $0.x = 0.6 }
        XCTAssertEqual(track.keys.count, 2)
        track.change(at: 3.01) { $0.x = 0.5 }
        XCTAssertEqual(track.keys.count, 2, "the same key")
        track.toggleKey(at: 1)
        track.toggleKey(at: 3)
        XCTAssertEqual(track.base.x, 0.5, "the picture stays where it was")
    }

    func testMatrixTurnsClockwiseAndIsUndone() {
        let transform = FrameTransform(x: 0.1, y: -0.2, scale: 1.5, rotation: 90)
        let matrix = transform.matrix(aspect: 0.5625)
        let center = matrix.apply(0.5, 0.5)
        XCTAssertEqual(center.x, 0.6, accuracy: 1e-9)
        XCTAssertEqual(center.y, 0.3, accuracy: 1e-9)
        XCTAssertGreaterThan(matrix.apply(1, 0.5).y, center.y, "the right side goes down")
        let point = matrix.apply(0.2, 0.9)
        let back = matrix.inverse.apply(point.x, point.y)
        XCTAssertEqual(back.x, 0.2, accuracy: 1e-9)
        XCTAssertEqual(back.y, 0.9, accuracy: 1e-9)
    }

    func testOlderProjectsOpen() throws {
        let document = project { [VideoClip(mediaID: $0, sourceStart: 0, sourceEnd: 4)] }
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(document)) as? [String: Any])
        var clips = try XCTUnwrap(json["clips"] as? [[String: Any]])
        XCTAssertNotNil(clips[0].removeValue(forKey: "speed"))
        XCTAssertNotNil(clips[0].removeValue(forKey: "transform"))
        json["clips"] = clips
        let opened = try JSONDecoder().decode(ProjectDocument.self, from: JSONSerialization.data(withJSONObject: json))
        XCTAssertEqual(opened.clips, document.clips)
    }
}

final class CutoutModelTests: XCTestCase {
    func testScreenColorComesFromTheBorder() throws {
        let green = [SIMD3<Float>](repeating: SIMD3(0.1, 0.7, 0.25), count: 80), wall = [SIMD3<Float>](repeating: SIMD3(0.6, 0.58, 0.55), count: 40)
        XCTAssertEqual(try XCTUnwrap(ScreenColor.detect(border: green + wall)).green, 0.7, accuracy: 0.01)
        XCTAssertNil(ScreenColor.detect(border: wall), "a beige wall is not a screen")
        XCTAssertNil(ScreenColor.detect(border: []))
    }

    func testOldProjectsOpenWithoutTheNewSettings() throws {
        let clip = VideoClip(mediaID: UUID(), sourceStart: 0, sourceEnd: 3)
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(clip)) as? [String: Any])
        object["cutout"] = nil
        object["backdrop"] = nil
        let decoded = try JSONDecoder().decode(VideoClip.self, from: JSONSerialization.data(withJSONObject: object))
        XCTAssertEqual(decoded, clip)
        var settings = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(VoicePreset.iphone.settings)) as? [String: Any])
        settings["isolation"] = nil
        XCTAssertEqual(try JSONDecoder().decode(MasteringSettings.self, from: JSONSerialization.data(withJSONObject: settings)), VoicePreset.iphone.settings)
    }
}
