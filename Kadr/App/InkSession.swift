import Foundation
import Observation
import QuartzCore

/// Somebody is writing on the film. Everything lies in shares of the film's picture; the document hears of it only at the end.
@MainActor @Observable
final class InkSession {
    let film: UUID
    /// The element that is written on; `nil` = a new one
    let clip: UUID?
    /// When the element comes, in seconds of the film
    let start: Double
    /// The moment that is seen below the writing
    let place: Double
    /// The picture was large before.
    let wasLarge: Bool
    private(set) var drawing: InkDrawing
    private(set) var isSaving = false
    @ObservationIgnored private let first: InkDrawing
    @ObservationIgnored private let preview: PreviewEngine
    /// Zero of the clock for everything written now, after what was there before
    @ObservationIgnored private let zero: Double

    var pen = InkSession.kept.pen { didSet { (Self.kept.pen, erases) = (pen, false) } }
    /// Number of the thickness
    var width = InkSession.kept.width { didSet { Self.kept.width = width } }
    var color: RGBAColor { didSet { if erases { erases = false } } }
    var erases = false
    /// A pencil has touched the glass: from now on the hand may rest on it.
    @ObservationIgnored var hasPencil = false
    /// The next session begins with the same pen.
    private static var kept = (pen: InkPen.pen, width: 1)

    private var undone: [[InkStroke]] = []
    private var done: [[InkStroke]] = []
    @ObservationIgnored private var isErasing = false

    init(film: UUID, clip: UUID?, start: Double, place: Double, drawing: InkDrawing, wasLarge: Bool, preview: PreviewEngine) {
        self.film = film
        self.clip = clip
        self.start = start
        self.place = place
        self.wasLarge = wasLarge
        self.preview = preview
        self.drawing = drawing
        first = drawing
        zero = CACurrentMediaTime() - (drawing.strokes.last.map { $0.start + $0.length + InkTiming.pause } ?? 0)
        color = drawing.strokes.last.map(drawing.color) ?? Self.usual(on: drawing.board)
    }

    var isChanged: Bool { drawing != first }
    var isEmpty: Bool { drawing.strokes.isEmpty }
    var canUndo: Bool { !done.isEmpty }
    var canRedo: Bool { !undone.isEmpty }
    /// Strokes get the time of the running film.
    var isLive: Bool { drawing.pace == .live && preview.isPlaying }

    private static func usual(on board: InkBoard?) -> RGBAColor { board.map { !$0.paper.isDark } ?? false ? InkDrawing.ink : .cream }

    /// When a stroke begins that touches the glass now
    /// - Parameter touch: time of the touch since the iPad was started
    func moment(of touch: Double) -> Double {
        // Written to the film: the film may have been playing for a while when the touch arrives.
        if isLive { return max(0, preview.currentTime - start - max(0, CACurrentMediaTime() - touch)) }
        return max(touch - zero, drawing.strokes.last.map { $0.start + $0.length } ?? 0)
    }

    func add(_ capture: InkCapture, at moment: Double) {
        guard !capture.points.isEmpty, !isSaving else { return }
        remember()
        let color = drawing.index(of: color)
        drawing.strokes.append(capture.stroke(color: color, width: InkDrawing.widths[width], start: moment))
    }

    /// Everything one finger wipes away is one step back.
    func beginErasing() { isErasing = false }

    func erase(at x: Double, _ y: Double) {
        guard !isSaving, let index = drawing.stroke(at: x, y, reach: 0.014) else { return }
        if !isErasing { remember() }
        isErasing = true
        drawing.strokes.remove(at: index)
    }

    private func remember() {
        done.append(drawing.strokes)
        undone = []
    }

    func undo() {
        guard let last = done.popLast() else { return }
        undone.append(drawing.strokes)
        drawing.strokes = last
    }

    func redo() {
        guard let next = undone.popLast() else { return }
        done.append(drawing.strokes)
        drawing.strokes = next
    }

    func setBoard(_ board: InkBoard?) {
        let was = drawing.board
        drawing.board = board
        // On another ground the usual colour is another one.
        if color == Self.usual(on: was) { color = Self.usual(on: board) }
    }

    /// The film runs as filmed, and what is written gets its moment. What is there already is written first.
    func toggleLive() {
        if isLive { return preview.pause() }
        let timing = InkTiming(drawing)
        var from = start + timing.total
        if drawing.pace == .live { from = max(from, preview.currentTime) } else {
            for index in drawing.strokes.indices { drawing.strokes[index].start = timing.spans[index].start }
            drawing.pace = .live
            // Their strokes have the times of another clock.
            (done, undone) = ([], [])
        }
        guard from < preview.duration - 0.2 else { return }
        preview.play(from: from, to: preview.duration, asFilmed: true)
    }

    // MARK: Unfinished writing

    /// What iPadOS must not take along when it closes the app
    struct Draft: Codable {
        var film: UUID
        var clip: UUID?
        var start: Double
        var place: Double
        var drawing: InkDrawing
    }

    static let draftKey = "ink.draft"

    /// Written down when the app leaves the screen
    func keepDraft() {
        guard isChanged, !isEmpty, !isSaving else { return }
        UserDefaults.standard.set(try? JSONEncoder().encode(Draft(film: film, clip: clip, start: start, place: place, drawing: drawing)), forKey: Self.draftKey)
    }

    /// Goes on with the strokes of a draft.
    func resume(_ draft: Draft) { drawing = draft.drawing }

    /// Nothing changes any more while the picture is being made.
    func save(_ isOn: Bool) { isSaving = isOn }
}
