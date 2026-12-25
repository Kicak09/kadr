import XCTest
@testable import Kadr

final class CropAndScanTests: XCTestCase {
    // MARK: Format and crop

    func testTheFormatFollowsTheFootage() {
        XCTAssertEqual(AspectPreset.matching(width: 3840, height: 2160), .youtube)
        XCTAssertEqual(AspectPreset.matching(width: 1080, height: 1920), .reels)
        XCTAssertEqual(AspectPreset.matching(width: 1080, height: 1080), .square)
        XCTAssertEqual(AspectPreset.matching(width: 4032, height: 3024), .classic)
        XCTAssertEqual(AspectPreset.matching(width: 0, height: 0), .youtube)
        for format in AspectPreset.allCases {
            XCTAssertEqual(format.canvasWidth % 2, 0)
            XCTAssertEqual(format.canvasHeight % 2, 0)
        }
    }

    func testOldProjectsStillOpen() throws {
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(ProjectDocument(name: "A"))) as? [String: Any])
        object["aspectIsAutomatic"] = nil
        let project = try JSONDecoder().decode(ProjectDocument.self, from: JSONSerialization.data(withJSONObject: object))
        XCTAssertEqual(project.aspect, .reels)
        XCTAssertNil(project.aspectIsAutomatic)
        XCTAssertEqual(ProjectDocument.fresh(name: "B").aspectIsAutomatic, true)
    }

    func testCropKeepsItsShapeAndStaysInside() {
        let source = 16.0 / 9
        let start = CropArea.centered(ratio: 9.0 / 16, source: source)
        XCTAssertEqual(start.height, 1, accuracy: 1e-9)
        XCTAssertEqual(start.ratio(source: source), 9.0 / 16, accuracy: 1e-9)
        for corner in CropArea.Corner.allCases {
            for (dx, dy) in [(0.1, 0.1), (-0.4, 0.2), (3, -3), (-0.05, -0.6)] {
                let moved = start.resized(corner, x: dx, y: dy, ratio: 9.0 / 16, source: source)
                XCTAssertEqual(moved.ratio(source: source), 9.0 / 16, accuracy: 1e-6)
                inside(moved)
                inside(start.resized(corner, x: dx, y: dy, ratio: nil, source: source))
            }
        }
        inside(start.moved(x: 5, y: -5))
        // The opposite corner stays.
        let free = CropArea(x: 0.2, y: 0.2, width: 0.5, height: 0.5).resized(.topLeading, x: 0.1, y: 0.2, ratio: nil, source: 1)
        XCTAssertEqual(free.x + free.width, 0.7, accuracy: 1e-9)
        XCTAssertEqual(free.y + free.height, 0.7, accuracy: 1e-9)
        XCTAssertEqual(free.x, 0.3, accuracy: 1e-9)
    }

    private func inside(_ area: CropArea, line: UInt = #line) {
        XCTAssertGreaterThanOrEqual(area.x, -1e-9, line: line)
        XCTAssertGreaterThanOrEqual(area.y, -1e-9, line: line)
        XCTAssertLessThanOrEqual(area.x + area.width, 1 + 1e-9, line: line)
        XCTAssertLessThanOrEqual(area.y + area.height, 1 + 1e-9, line: line)
        XCTAssertGreaterThan(area.width, 0, line: line)
    }

    func testCropReachesTheTextureOfAPortraitFilm() {
        var geometry = SourceGeometry(naturalWidth: 1920, naturalHeight: 1080, preferredTransform: Affine2D(a: 0, b: 1, c: -1, d: 0, tx: 1080, ty: 0))
        // The upper left quarter of the upright picture.
        geometry.crop = CropArea(x: 0, y: 0, width: 0.5, height: 0.5)
        XCTAssertEqual(geometry.displayedSize.width, 540, accuracy: 1e-6)
        let uv = geometry.textureTransform(aspect: 9.0 / 16, fits: false)
        let (first, last) = (uv.apply(0, 0), uv.apply(1, 1))
        XCTAssertEqual(first.x, 0, accuracy: 1e-6)
        XCTAssertEqual(first.y, 1, accuracy: 1e-6)
        XCTAssertEqual(last.x, 0.5, accuracy: 1e-6)
        XCTAssertEqual(last.y, 0.5, accuracy: 1e-6)
        let limits = geometry.textureLimits
        XCTAssertEqual(limits.left, 0, accuracy: 1e-6)
        XCTAssertEqual(limits.right, 0.5, accuracy: 1e-6)
        XCTAssertEqual(limits.top, 0.5, accuracy: 1e-6)
        XCTAssertEqual(limits.bottom, 1, accuracy: 1e-6)
    }

    // MARK: Journal

    func testJournalKeepsTheNewestLines() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("journal-\(UUID().uuidString).txt")
        defer { try? FileManager.default.removeItem(at: url) }
        let log = DiagnosticLog(url: url, limit: 4000)
        for index in 0..<200 { log.add("TEST", "line \(index)\nsecond") }
        let lines = log.text().split(separator: "\n")
        XCTAssertLessThan(log.text().utf8.count, 4200)
        XCTAssertTrue(lines.last?.hasSuffix("line 199 / second") ?? false)
        XCTAssertTrue(lines.allSatisfy { $0.contains("[TEST] line") })
    }

    func testMeterCountsSlowFrames() {
        let meter = RenderMeter()
        for value in [0.01, 0.02, 0.05] { meter.add(seconds: value, budget: 0.033) }
        let report = meter.take()
        XCTAssertEqual(report.frames, 3)
        XCTAssertEqual(report.late, 1)
        XCTAssertEqual(report.worstMilliseconds, 50, accuracy: 1e-6)
        XCTAssertEqual(meter.take(), RenderMeter.Report())
    }

    func testReportHidesNamesAndWords() {
        var project = ProjectDocument(name: "Tajny projekt")
        var item = MediaItem(kind: .video, fileName: "IMG_1234.MOV", title: "IMG_1234")
        item.duration = 12
        item.transcript = [TranscriptWord(text: "sekretneslowo", start: 0, end: 1)]
        project.media[item.id] = item
        project.clips = [VideoClip(mediaID: item.id, sourceStart: 0, sourceEnd: 12)]
        let text = ScanReport(device: "iPad", project: project, results: ["OK A: b"], notes: "uwaga", finished: [.export],
                              journal: "cannot open IMG_1234.MOV of Tajny projekt", crashes: ["{}"], privateNames: ["Tajny projekt", "IMG_1234", "IMG_1234.MOV", ""]).text()
        XCTAssertFalse(text.contains("Tajny") || text.contains("IMG_1234") || text.contains("sekretneslowo"))
        XCTAssertTrue(text.contains("cannot open <name> of <name>"))
        XCTAssertTrue(text.contains("[x] export") && text.contains("[ ] crop") && text.contains("uwaga") && text.contains("words 1"))
    }

    func testGuideTicksWhatWasTried() {
        let empty = ProjectDocument(name: "A")
        var project = empty
        let item = MediaItem(kind: .video, fileName: "a.mov", title: "a", duration: 10)
        project.media[item.id] = item
        project.clips = [VideoClip(mediaID: item.id, sourceStart: 0, sourceEnd: 10)]
        XCTAssertEqual(GuideStep.finished(from: empty, to: project), [.addFilm])
        var next = project
        next.clips[0].crop = CropArea(x: 0, y: 0, width: 0.5, height: 0.5)
        next.clips[0].cutout.mode = .person
        XCTAssertEqual(GuideStep.finished(from: project, to: next), [.crop, .cutout])
        XCTAssertEqual(ChangeSummary.areas(from: empty, to: project), "media, clips 0->1")
        XCTAssertTrue(GuideStep.finished(from: next, to: next).isEmpty)
    }
}
