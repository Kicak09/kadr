import Foundation
import Observation

/// The film as it is edited. The window plays the sound and asks for a picture whenever its clock moves on.
/// Same calls as `PreviewEngine` of the iPad, so the editing code does not know the difference.
@MainActor @Observable
final class PreviewEngine {
    private(set) var currentTime: Double = 0
    private(set) var duration: Double = 0
    private(set) var isPlaying = false
    private(set) var isBuilding = false
    private(set) var isSlow = false
    let player = SilentPlayer()
    private(set) var isRecording = false
    private(set) var errorMessage: String?
    var tempo = PlaybackTempo.remembered { didSet { PlaybackTempo.remembered = tempo; starts += 1 } }
    var onRecordingStop: ((_ isInterrupted: Bool) -> Void)?

    /// Counts up with every jump, new plan and new look, so the window knows when to begin again.
    private(set) var starts = 0
    private(set) var plans = 0
    private(set) var looks = 0
    private(set) var build: TimelineBuild?
    private(set) var snapshot: RenderSnapshot?
    private(set) var film: ProjectDocument?
    private(set) var edge: (media: UUID, time: Double)?
    private var lut: CubeLUT?
    private var buildTask: Task<Void, Never>?
    private var timeAfterBuild: Double?
    private var stopTime: Double?
    private var returnTime: Double?
    private var isAsFilmed = false
    private struct Look { var document: ProjectDocument; var cut: CutFilm; var lut: CubeLUT?; var options: RenderOptions }
    private var wanted: Look?

    var rate: Double { isAsFilmed || isRecording ? 1 : Double(tempo.rawValue) }

    // MARK: Transport

    func togglePlayback() { isPlaying ? pause() : play() }

    func play(isRecording: Bool = false) {
        guard build != nil, duration > 0 else { return }
        if currentTime >= duration - 0.05 { seek(to: 0) }
        (self.isRecording, isAsFilmed, edge, isPlaying) = (isRecording, false, nil, true)
        starts += 1
    }

    func playFaster() {
        guard !isRecording else { return }
        if isPlaying { tempo = tempo.raised } else { play() }
    }

    func jumpBack() { if !isRecording { seek(to: currentTime - 3) } }

    func pause(isInterrupted: Bool = false) {
        (stopTime, returnTime, isPlaying) = (nil, nil, false)
        stopped(isInterrupted)
    }

    private func stopped(_ isInterrupted: Bool = false) {
        guard isRecording else { return }
        isRecording = false
        onRecordingStop?(isInterrupted)
    }

    func seek(to time: Double) {
        if isRecording, isPlaying { pause() }
        (stopTime, returnTime) = (nil, nil)
        starts += 1
        guard build != nil else {
            currentTime = max(0, time)
            return
        }
        currentTime = min(max(0, time), duration)
        timeAfterBuild = nil
    }

    func scrub(to time: Double, tolerance: Double) { seek(to: time) }
    func showAfterBuild(_ time: Double) { if isBuilding { timeAfterBuild = max(0, time) } else { seek(to: time) } }
    func follow(_ time: Double) {
        currentTime = max(0, time)
        if isBuilding { timeAfterBuild = currentTime } else { seek(to: currentTime) }
    }

    func play(from start: Double, to end: Double, asFilmed: Bool = false, returningTo place: Double? = nil) {
        pause()
        seek(to: start)
        play()
        guard isPlaying else { return }
        (stopTime, returnTime, isAsFilmed) = (max(end, start + 0.2), place, asFilmed)
    }

    /// The clock of the window has moved on.
    func tick(_ time: Double) {
        guard isPlaying, timeAfterBuild == nil else { return }
        if let end = stopTime, time >= end {
            let place = returnTime ?? end
            pause()
            seek(to: place)
        } else if time >= duration {
            (isPlaying, stopTime, currentTime) = (false, nil, duration)
            stopped()
        } else {
            currentTime = max(0, time)
        }
    }

    // MARK: Edge

    func showEdge(of mediaID: UUID, at sourceTime: Double) { if !isPlaying, film?.media[mediaID]?.kind == .video { edge = (mediaID, sourceTime) } }
    func endEdge() { edge = nil }

    // MARK: Content

    func rebuild(_ document: ProjectDocument, cut: CutFilm? = nil, lut: CubeLUT?, options: @escaping @MainActor () -> RenderOptions) {
        buildTask?.cancel()
        (wanted, film, self.lut) = (nil, document, lut)
        guard !document.clips.isEmpty else {
            pause()
            (build, snapshot, edge, duration, currentTime, isBuilding, isSlow) = (nil, nil, nil, 0, 0, false, false)
            plans += 1
            return
        }
        isBuilding = true
        buildTask = Task { [weak self] in
            do {
                try await Task.sleep(for: .milliseconds(60))
                let cut = cut ?? CutFilm(document)
                let build = try await CompositionBuilder.build(document, cut: cut, requiresMastering: false)
                try Task.checkCancellation()
                guard let self else { return }
                self.build = build
                self.duration = build.duration
                self.currentTime = min(self.timeAfterBuild ?? self.currentTime, build.duration)
                (self.timeAfterBuild, self.isBuilding, self.isSlow, self.errorMessage) = (nil, false, false, nil)
                self.plans += 1
                self.wanted = self.wanted ?? Look(document: document, cut: cut, lut: lut, options: options())
                self.showWanted()
            } catch {
                guard !Task.isCancelled, let self else { return }
                (self.isBuilding, self.isSlow, self.timeAfterBuild, self.errorMessage) = (false, false, nil, error.localizedDescription)
                self.currentTime = min(self.currentTime, self.duration)
                DiagnosticLog.shared.add("ERROR", "preview: \(error.localizedDescription)")
                self.showWanted()
            }
        }
    }

    func refresh(_ document: ProjectDocument, cut: CutFilm? = nil, lut: CubeLUT?, options: RenderOptions) {
        (film, self.lut) = (document, lut)
        wanted = Look(document: document, cut: cut ?? CutFilm(document), lut: lut, options: options)
        if !isBuilding { showWanted() }
    }

    private func showWanted() {
        guard let look = wanted, let build else { return }
        wanted = nil
        snapshot = CompositionBuilder.snapshot(look.document, cut: look.cut, build: build, lut: look.lut, options: look.options)
        looks += 1
    }
}
