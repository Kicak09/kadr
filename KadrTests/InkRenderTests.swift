#if canImport(UIKit)
import CoreVideo
import Metal
import QuartzCore
import XCTest
@testable import Kadr

/// Handwriting through the real renderer. Skipped on machines without Metal.
@MainActor
final class InkRenderTests: XCTestCase {
    private let (width, height) = (480, 270)

    /// A straight white line over the middle of the film, two seconds long
    private func film(board: InkBoard? = nil) -> RenderSnapshot {
        var capture = InkCapture(pen: .fineliner, ratio: 16.0 / 9, time: 0)
        for step in 0...100 { capture.add(x: 0.1 + 0.008 * Double(step), y: 0.5, time: Double(step) / 50, force: 0.5) }
        var ink = InkDrawing(ratio: 16.0 / 9, board: board)
        ink.colors = [board == nil ? .white : InkDrawing.ink]
        ink.strokes = [capture.stroke(color: 0, width: 0.06, start: 0)]
        let area = ink.area ?? .zero
        var clip = OverlayClip(mediaID: UUID(), start: 1, duration: 5)
        clip.writing = ink
        (clip.frame.cornerRadius, clip.frame.shadow, clip.frame.springIn, clip.animation) = (0, 0, false, .off)
        if board != nil { clip.layout = .fullscreen }
        var snapshot = RenderSnapshot()
        snapshot.aspect = .cinema
        snapshot.duration = 6
        snapshot.overlays = [RenderSnapshot.Overlay(clip: clip, imageURL: URL(fileURLWithPath: "/ink.png"), geometry: SourceGeometry(naturalWidth: area.width * 1920, naturalHeight: area.height * 1080), appliesLook: false)]
        return snapshot
    }

    private func buffer() throws -> CVPixelBuffer { try XCTUnwrap(LookThumbnailer.buffer(width: width, height: height)) }

    private func bytes(_ buffer: CVPixelBuffer) -> Data {
        CVPixelBufferLockBaseAddress(buffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
        return CVPixelBufferGetBaseAddress(buffer).map { Data(bytes: $0, count: CVPixelBufferGetBytesPerRow(buffer) * CVPixelBufferGetHeight(buffer)) } ?? Data()
    }

    private func bright(_ data: Data) -> Int { stride(from: 0, to: data.count, by: 4).filter { data[$0 + 1] > 128 }.count }

    private func pipeline() throws -> RenderPipeline {
        try XCTSkipIf(MTLCreateSystemDefaultDevice() == nil, "No Metal device")
        return try RenderPipeline(context: XCTUnwrap(MetalContext.shared))
    }

    func testHalfTheTimeShowsHalfTheStroke() throws {
        let (pipeline, snapshot, output) = (try pipeline(), film(), try buffer())
        func shown(_ time: Double) throws -> Int {
            try pipeline.render(snapshot: snapshot, time: time, frameIndex: 0, output: output) { _ in nil }
            return bright(bytes(output))
        }
        let (half, all) = (try shown(2), try shown(3.5))
        XCTAssertGreaterThan(all, 1000)
        XCTAssertEqual(Double(half) / Double(all), 0.5, accuracy: 0.06)
    }

    /// The export writes frame after frame, the preview jumps: both show the same picture.
    func testEveryWayToAMomentShowsTheSamePicture() throws {
        for board in [nil, InkBoard(paper: .cream, pattern: .dots)] {
            let (steady, snapshot, output, jumped) = (try pipeline(), film(board: board), try buffer(), try buffer())
            for frame in 30..<96 {
                let time = Double(frame) / 30
                try steady.render(snapshot: snapshot, time: time, frameIndex: UInt32(frame), output: output) { _ in nil }
                guard frame % 13 == 0 else { continue }
                try pipeline().render(snapshot: snapshot, time: time, frameIndex: UInt32(frame), output: jumped) { _ in nil }
                XCTAssertEqual(bytes(output), bytes(jumped), "frame \(frame)")
            }
            // And back again
            try steady.render(snapshot: snapshot, time: 1.5, frameIndex: 45, output: output) { _ in nil }
            try pipeline().render(snapshot: snapshot, time: 1.5, frameIndex: 45, output: jumped) { _ in nil }
            XCTAssertEqual(bytes(output), bytes(jumped))
        }
    }

    // MARK: Session

    private func studio() -> AppState {
        let state = AppState()
        let item = MediaItem(kind: .video, fileName: "ink-test.mov", title: "A", duration: 10)
        state.edit { film in
            film.media[item.id] = item
            film.clips = [VideoClip(mediaID: item.id, sourceStart: 0, sourceEnd: 10)]
        }
        return state
    }

    private func line() -> InkCapture {
        var capture = InkCapture(pen: .fineliner, ratio: 16.0 / 9, time: 0)
        for step in 0...10 {
            let share = Double(step) / 10
            capture.add(x: 0.1 + 0.5 * share, y: 0.5, time: share, force: 0.5)
        }
        return capture
    }

    /// iPadOS may close the app while somebody is writing.
    func testUnfinishedWritingComesBack() throws {
        let state = studio()
        state.beginInk()
        let session = try XCTUnwrap(state.ink)
        session.add(line(), at: 0)
        session.keepDraft()
        state.ink = nil
        state.resumeInk()
        XCTAssertEqual(state.ink?.drawing.strokes.count, 1)
        XCTAssertEqual(state.ink?.isChanged, true)
        state.endInk(saves: false)
        XCTAssertNil(state.ink)
        state.resumeInk()
        XCTAssertNil(state.ink, "given up on purpose")
    }

    func testOneTapOnCancelCanBeTakenBack() throws {
        let state = studio()
        let film = state.document
        state.beginInk()
        try XCTUnwrap(state.ink).add(line(), at: 0)
        state.endInk(saves: false)
        XCTAssertEqual(state.document, film)
        XCTAssertEqual(state.note?.ink, film.id)
        state.resumeInk(givenUp: true)
        XCTAssertEqual(state.ink?.drawing.strokes.count, 1)
        state.endInk(saves: false)
        // Nothing written, nothing to ask
        state.note = nil
        state.beginInk()
        state.endInk(saves: false)
        XCTAssertNil(state.note)
    }

    /// Nobody leaves the app: it simply ends.
    func testACrashCostsNoStrokes() async throws {
        let state = studio()
        state.beginInk()
        let key = InkSession.draftKey(state.document.id)
        defer { UserDefaults.standard.removeObject(forKey: key) }
        try XCTUnwrap(state.ink).add(line(), at: 0)
        for _ in 0..<200 where UserDefaults.standard.data(forKey: key) == nil { try await Task.sleep(for: .milliseconds(50)) }
        let draft = try JSONDecoder().decode(InkSession.Draft.self, from: XCTUnwrap(UserDefaults.standard.data(forKey: key)))
        XCTAssertEqual(draft.drawing.strokes.count, 1)
        XCTAssertNil(draft.isGivenUp)
        // The page was wiped, then given up: nothing comes back later.
        try XCTUnwrap(state.ink).undo()
        state.endInk(saves: false)
        try await Task.sleep(for: .seconds(2))
        XCTAssertNil(UserDefaults.standard.data(forKey: key))
    }

    func testAnotherFilmDoesNotTakeTheWritingAlong() throws {
        let state = studio()
        let film = state.document
        state.beginInk()
        try XCTUnwrap(state.ink).add(line(), at: 0)
        XCTAssertTrue(state.openNew(ProjectDocument.fresh(name: "B")))
        XCTAssertNil(state.ink)
        XCTAssertFalse(state.isPreviewLarge)
        XCTAssertTrue(state.openNew(film))
        XCTAssertEqual(state.ink?.drawing.strokes.count, 1)
        let ids = [state.document.id, film.id]
        state.leaveInk()
        for id in ids { UserDefaults.standard.removeObject(forKey: InkSession.draftKey(id)) }
    }

    func testTheStandingFilmGivesItsOwnTime() {
        var drawing = InkDrawing(ratio: 16.0 / 9)
        drawing.pace = .live
        drawing.colors = [.cream]
        drawing.strokes = [line().stroke(color: 0, width: 0.01, start: 2)]
        let preview = PreviewEngine()
        preview.seek(to: 6)
        let session = InkSession(film: UUID(), clip: nil, start: 1, place: 1, drawing: drawing, wasLarge: false, preview: preview)
        let now = CACurrentMediaTime() + 60
        XCTAssertEqual(session.moment(of: now), 5, accuracy: 0.001)
        session.add(line(), at: 5)
        XCTAssertEqual(session.moment(of: now), 6.25, accuracy: 0.01)
    }

    /// The end of the film is reached: nothing happens, and nothing is lost.
    func testWritingToTheFilmNeedsRoom() {
        var drawing = InkDrawing(ratio: 16.0 / 9)
        drawing.colors = [.cream]
        let session = InkSession(film: UUID(), clip: nil, start: 0, place: 0, drawing: drawing, wasLarge: false, preview: PreviewEngine())
        session.add(line(), at: 0)
        XCTAssertFalse(session.toggleLive())
        XCTAssertEqual(session.drawing.pace, .written)
        XCTAssertTrue(session.canUndo)
    }

    func testStepsBackCanBeReadOnTheNewPage() {
        let drawing = InkDrawing(ratio: 16.0 / 9)
        let session = InkSession(film: UUID(), clip: nil, start: 0, place: 0, drawing: drawing, wasLarge: false, preview: PreviewEngine())
        session.color = .cream
        session.add(line(), at: 0)
        session.add(line(), at: 2)
        session.setBoard(InkBoard(paper: .cream))
        session.undo()
        let stroke = session.drawing.strokes[0]
        XCTAssertEqual(session.drawing.color(of: stroke), InkDrawing.ink)
        XCTAssertEqual(session.color, InkDrawing.ink)
    }

    // MARK: Title animation "Pismo"

    func testATitleIsWrittenFromLeftToRight() throws {
        var style = CaptionStyle()
        (style.animation, style.shadowOpacity, style.fontID) = (.handwriting, 0, "Caveat")
        let title = TitleClip(text: "Zażółć gęślą jaźń", start: 0, duration: 6, style: style)
        let renderer = CaptionRenderer()
        func columns(_ time: Double) -> (count: Int, right: Int) {
            guard let bitmap = renderer.render(cue: title.cue, style: style, time: time, canvasWidth: 960, canvasHeight: 540, aspect: .cinema, motion: MotionSettings()) else { return (0, 0) }
            var (count, right) = (0, 0)
            for row in 0..<bitmap.height { for column in 0..<bitmap.width where bitmap.data[row * bitmap.bytesPerRow + column * 4 + 3] > 100 { count += 1; right = max(right, bitmap.x + column) } }
            return (count, right)
        }
        let (early, late, all) = (columns(0.4), columns(0.9), columns(3))
        XCTAssertGreaterThan(early.count, 0)
        XCTAssertLessThan(early.count, late.count)
        XCTAssertLessThan(late.count, all.count)
        XCTAssertLessThan(early.right, late.right)
        XCTAssertLessThan(late.right, all.right)
    }
}
#endif
