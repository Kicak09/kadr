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
    @ObservationIgnored private var zero: Double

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
    @ObservationIgnored private var keeping: Task<Void, Never>?

    init(film: UUID, clip: UUID?, start: Double, place: Double, drawing: InkDrawing, wasLarge: Bool, preview: PreviewEngine) {
        self.film = film
        self.clip = clip
        self.start = start
        self.place = place
        self.wasLarge = wasLarge
        self.preview = preview
        self.drawing = drawing
        first = drawing
        zero = Self.zero(after: drawing)
        color = drawing.strokes.last.map(drawing.color) ?? InkDrawing.usual(on: drawing.board)
    }

    private static func zero(after drawing: InkDrawing) -> Double {
        CACurrentMediaTime() - (drawing.strokes.last.map { $0.start + $0.length + InkTiming.pause } ?? 0)
    }

    var isChanged: Bool { drawing != first }
    var isEmpty: Bool { drawing.strokes.isEmpty }
    var canUndo: Bool { !done.isEmpty }
    var canRedo: Bool { !undone.isEmpty }
    /// Strokes get the time of the running film.
    var isLive: Bool { drawing.pace == .live && preview.isPlaying }

    /// When a stroke begins that touches the glass now
    /// - Parameter touch: time of the touch since the iPad was started
    func moment(of touch: Double) -> Double {
        // Written to the film: the film may have been playing for a while when the touch arrives.
        if isLive { return max(0, preview.currentTime - start - max(0, CACurrentMediaTime() - touch)) }
        if drawing.pace == .live { return drawing.moment(standing: preview.currentTime - start) }
        return max(touch - zero, drawing.strokes.last.map { $0.start + $0.length } ?? 0)
    }

    func add(_ capture: InkCapture, at moment: Double) {
        guard !capture.points.isEmpty, !isSaving else { return }
        remember()
        let color = drawing.index(of: color)
        drawing.strokes.append(capture.stroke(color: color, width: InkDrawing.widths[width], start: moment))
        keepSoon()
    }

    /// Everything one finger wipes away is one step back.
    func beginErasing() { isErasing = false }

    func erase(at x: Double, _ y: Double) {
        guard !isSaving, let index = drawing.stroke(at: x, y, reach: 0.014) else { return }
        if !isErasing { remember() }
        isErasing = true
        drawing.strokes.remove(at: index)
        keepSoon()
    }

    private func remember() {
        done.append(drawing.strokes)
        undone = []
    }

    func undo() {
        guard let last = done.popLast() else { return }
        undone.append(drawing.strokes)
        drawing.strokes = last
        keepSoon()
    }

    func redo() {
        guard let next = undone.popLast() else { return }
        done.append(drawing.strokes)
        drawing.strokes = next
        keepSoon()
    }

    func setBoard(_ board: InkBoard?) {
        let (was, erased) = (drawing.board, erases)
        color = InkDrawing.color(color, from: was, to: board)
        erases = erased
        // Steps back must be readable on the new page as well.
        done = done.map { drawing.recolored($0, from: was, to: board) }
        undone = undone.map { drawing.recolored($0, from: was, to: board) }
        drawing.setBoard(board)
        keepSoon()
    }

    /// The film runs as filmed, and what is written gets its moment. What is there already is written first.
    /// - Returns: `false` = the film ends before anything could be written; nothing has changed then
    func toggleLive() -> Bool {
        if isLive {
            preview.pause()
            return true
        }
        let timing = InkTiming(drawing)
        var from = start + timing.total
        if drawing.pace == .live { from = max(from, preview.currentTime) }
        guard from < preview.duration - 0.2 else { return false }
        if drawing.pace != .live {
            for index in drawing.strokes.indices { drawing.strokes[index].start = timing.spans[index].start }
            drawing.pace = .live
            // Their strokes have the times of another clock.
            (done, undone) = ([], [])
        }
        preview.play(from: from, to: preview.duration, asFilmed: true)
        return true
    }

    // MARK: Unfinished writing

    /// What iPadOS must not take along when it closes the app
    struct Draft: Codable {
        var film: UUID
        var clip: UUID?
        var start: Double
        var place: Double
        var drawing: InkDrawing
        /// "Anuluj" was tapped: it comes back only when somebody asks for it.
        var isGivenUp: Bool?
    }

    /// Every film keeps its own.
    static func draftKey(_ film: UUID) -> String { "ink.draft." + film.uuidString }

    /// A pause of the hand is long enough to write everything down: not even a crash costs more than the last strokes.
    private func keepSoon() {
        keeping?.cancel()
        keeping = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1.5))
            guard let self, !Task.isCancelled, !self.isSaving else { return }
            // Everything wiped away again: the older draft is not wanted either.
            if !self.keepDraft() { UserDefaults.standard.removeObject(forKey: Self.draftKey(self.film)) }
        }
    }

    /// The writing is over; from now on nobody else touches the draft.
    func close() { keeping?.cancel() }

    /// Written down when the app leaves the screen, another film is opened, or somebody gives up
    /// - Returns: `false` = there is nothing to keep
    @discardableResult
    func keepDraft(isGivenUp: Bool = false) -> Bool {
        guard isChanged, !isEmpty else { return false }
        let draft = Draft(film: film, clip: clip, start: start, place: place, drawing: drawing, isGivenUp: isGivenUp ? true : nil)
        guard let data = try? JSONEncoder().encode(draft) else { return false }
        UserDefaults.standard.set(data, forKey: Self.draftKey(film))
        return true
    }

    /// Goes on with the strokes of a draft.
    func resume(_ draft: Draft) {
        drawing = draft.drawing
        zero = Self.zero(after: drawing)
        if let last = drawing.strokes.last { color = drawing.color(of: last) } else { color = InkDrawing.usual(on: drawing.board) }
    }

    /// Nothing changes any more while the picture is being made.
    func save(_ isOn: Bool) { isSaving = isOn }
}
