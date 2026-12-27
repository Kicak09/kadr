import AVFoundation
import Observation
import UIKit

/// Plays the edited film. The frames come from the same compositor as the export.
@MainActor @Observable
final class PreviewEngine {
    private(set) var currentTime: Double = 0
    private(set) var duration: Double = 0
    private(set) var isPlaying = false
    private(set) var isBuilding = false
    /// New tracks take so long that somebody has to be told. Until then the last picture stays without a word.
    private(set) var isSlow = false
    /// Speed of the playback; the voice keeps its pitch.
    var tempo = PlaybackTempo.remembered {
        didSet {
            PlaybackTempo.remembered = tempo
            if isPlaying { run() }
        }
    }
    private(set) var errorMessage: String?

    @ObservationIgnored let scope = WaveformScope()
    @ObservationIgnored let player = AVPlayer()
    /// What the preview shows now
    @ObservationIgnored var lastFrame: CVPixelBuffer?
    @ObservationIgnored private(set) var videoOutput: AVPlayerItemVideoOutput?
    @ObservationIgnored private var build: TimelineBuild?
    @ObservationIgnored private var buildTask: Task<Void, Never>?
    @ObservationIgnored private var refreshTask: Task<Void, Never>?
    @ObservationIgnored private var observers: [any NSObjectProtocol] = []
    @ObservationIgnored private var timeObserver: Any?
    @ObservationIgnored private var watchedRate: Float = 0
    @ObservationIgnored private var seeks = SeekQueue()
    /// How often the player has given up one after the other
    @ObservationIgnored private var failedSeeks = 0
    /// New tracks are in the player, but it has not found the moment to show yet.
    var isArriving: Bool { arrivalStart.map { Date().timeIntervalSince($0) < 3 } ?? false }
    /// Forgotten after a while: a film that cannot be sought is still shown.
    @ObservationIgnored private var arrivalStart: Date?
    @ObservationIgnored private var restTask: Task<Void, Never>?
    @ObservationIgnored private var slowTask: Task<Void, Never>?
    @ObservationIgnored private var playbackStart: Date?
    /// Moment to show once the next build is ready
    @ObservationIgnored private var timeAfterBuild: Double?
    /// End of a short part that is played
    @ObservationIgnored private var stopTime: Double?
    /// Where the playhead goes after that part, when it does not stay at the end
    @ObservationIgnored private var returnTime: Double?
    /// This run goes at the speed of the film, whatever the button says.
    @ObservationIgnored private var isAsFilmed = false

    typealias Builder = @Sendable (ProjectDocument, CutFilm) async throws -> TimelineBuild
    @ObservationIgnored private let builder: Builder

    /// A commentary that is being spoken ends with the picture, whatever stopped it. Called once, with `true` when nobody asked for the stop.
    @ObservationIgnored var onRecordingStop: ((_ isInterrupted: Bool) -> Void)?
    private(set) var isRecording = false

    init(builder: @escaping Builder = { try await CompositionBuilder.build($0, cut: $1, requiresMastering: false) }) {
        self.builder = builder
        player.actionAtItemEnd = .pause
        watchTime(at: 1)
        observers.append(NotificationCenter.default.addObserver(forName: AVPlayerItem.didPlayToEndTimeNotification, object: nil, queue: .main) { [weak self] note in
            let item = note.object as? AVPlayerItem
            let identifier = item.map(ObjectIdentifier.init)
            MainActor.assumeIsolated {
                guard let self, identifier == self.player.currentItem.map(ObjectIdentifier.init) else { return }
                self.finishPlaybackReport()
                self.isPlaying = false
                self.stopTime = nil
                self.currentTime = self.duration
                if let place = self.returnTime { self.seek(to: place) }
                self.stopped()
            }
        })
        // A call or unplugged headphones stop the player by themselves: the button has to know it.
        observers.append(NotificationCenter.default.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] note in
            let hasBegun = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt == AVAudioSession.InterruptionType.began.rawValue
            MainActor.assumeIsolated { if hasBegun, let self, self.isPlaying { self.pause(isInterrupted: true) } }
        })
        observers.append(NotificationCenter.default.addObserver(forName: AVAudioSession.routeChangeNotification, object: nil, queue: .main) { [weak self] note in
            let isUnplugged = note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt == AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue
            MainActor.assumeIsolated { if isUnplugged, let self, self.isPlaying { self.pause(isInterrupted: true) } }
        })
        observers.append(NotificationCenter.default.addObserver(forName: UIApplication.didReceiveMemoryWarningNotification, object: nil, queue: .main) { _ in
            MetalContext.shared?.releaseMemory()
            InkStops.shared.purge()
            Task {
                await AudioAnalyzer.shared.purge()
                await TilePictures.shared.purge()
            }
            MainActor.assumeIsolated { TimelineMediaCache.shared.purge() }
        })
    }

    // MARK: Transport

    func togglePlayback() { isPlaying ? pause() : play() }

    private var rate: Float { isAsFilmed || isRecording ? 1 : Float(tempo.rawValue) }

    private func run() {
        RenderMeter.shared.setTempo(Double(rate))
        if watchedRate != rate { watchTime(at: rate) }
        player.rate = rate
    }

    /// The player counts in seconds of the film, so a faster run would move the playhead more often than anybody sees.
    private func watchTime(at rate: Float) {
        if let timeObserver { player.removeTimeObserver(timeObserver) }
        watchedRate = rate
        timeObserver = player.addPeriodicTimeObserver(forInterval: CMTime(value: CMTimeValue(20 * rate), timescale: 600), queue: .main) { [weak self] time in
            MainActor.assumeIsolated {
                // While new tracks are on their way the player still counts in the old film.
                guard let self, self.isPlaying, self.seeks.running == nil, self.timeAfterBuild == nil else { return }
                if let end = self.stopTime, time.seconds >= end {
                    let place = self.returnTime ?? end
                    self.pause()
                    self.seek(to: place)
                    return
                }
                self.currentTime = min(max(0, time.seconds), self.duration)
            }
        }
    }

    /// - Parameter isRecording: the microphone is on, so the audio session has to stay as it is and the film runs as filmed
    func play(isRecording: Bool = false) {
        guard build != nil, duration > 0 else { return }
        if !isRecording { try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback) }
        try? AVAudioSession.sharedInstance().setActive(true)
        if currentTime >= duration - 0.05 { seek(to: 0) }
        self.isRecording = isRecording
        isAsFilmed = false
        dropEdge()
        isPlaying = true
        _ = RenderMeter.shared.take()
        playbackStart = Date()
        run()
    }

    /// The key L: plays, and once the film runs, plays faster. A commentary is spoken to the film as it is.
    func playFaster() {
        guard !isRecording else { return }
        if isPlaying { tempo = tempo.raised } else { play() }
    }

    /// The key J: hears the last words again.
    func jumpBack() {
        guard !isRecording else { return }
        seek(to: currentTime - 3)
    }

    /// How fluid the playback was, for the journal.
    private func finishPlaybackReport() {
        guard let started = playbackStart else { return }
        playbackStart = nil
        let seconds = Date().timeIntervalSince(started)
        let report = RenderMeter.shared.take()
        DiagnosticLog.shared.add("PLAY", String(format: "%.1f s, %d frames (%.1f per s), average %.1f ms, worst %.1f ms, too slow %d, texts drawn %d, pictures waited for %d",
                                                seconds, report.frames, Double(report.frames) / max(seconds, 0.1), report.average, report.worstMilliseconds, report.late, report.texts, report.waits)
            + (report.error.map { ", error: \($0)" } ?? ""))
        if seconds > 5 { Guide.mark([.play]) }
    }

    func pause(isInterrupted: Bool = false) {
        (stopTime, returnTime) = (nil, nil)
        finishPlaybackReport()
        isPlaying = false
        player.pause()
        stopped(isInterrupted)
    }

    private func stopped(_ isInterrupted: Bool = false) {
        guard isRecording else { return }
        isRecording = false
        onRecordingStop?(isInterrupted)
    }

    /// Frame-exact.
    func seek(to time: Double) {
        restTask?.cancel()
        look(at: time, tolerance: 0)
    }

    /// Under a moving finger: a picture close to the moment is enough. Call `seek(to:)` when the finger lifts.
    /// - Parameter tolerance: seconds by which the picture may miss the moment
    func scrub(to time: Double, tolerance: Double) {
        look(at: time, tolerance: max(0, tolerance))
        restTask?.cancel()
        guard tolerance > 0 else { return }
        // A finger that rests wants to see exactly this frame.
        restTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(180))
            guard !Task.isCancelled, let self, !self.isPlaying else { return }
            self.look(at: self.currentTime, tolerance: 0)
        }
    }

    private func look(at time: Double, tolerance: Double) {
        // Words that go on after a jump would belong to another picture.
        if isRecording, isPlaying { pause() }
        (stopTime, returnTime) = (nil, nil)
        // Before the first build is ready the length is unknown: remember the wish, install() applies it.
        guard build != nil else {
            currentTime = max(0, time)
            return
        }
        currentTime = min(max(0, time), duration)
        timeAfterBuild = nil
        ask(currentTime, tolerance)
    }

    private func ask(_ time: Double, _ tolerance: Double = 0) {
        if let target = seeks.ask(.init(time: time, tolerance: tolerance)) { perform(target) }
    }

    private func perform(_ target: SeekQueue.Target) {
        let round = seeks.round
        let tolerance = CMTime(seconds: target.tolerance, preferredTimescale: 600)
        player.seek(to: .timeline(min(target.time, max(0, duration - 0.02))), toleranceBefore: tolerance, toleranceAfter: tolerance) { [weak self] isFinished in
            Task { @MainActor in
                guard let self, round == self.seeks.round else { return }
                // Given up by the player, for example because its tracks were still loading: the picture is not the one that was asked for.
                if !isFinished, !self.isPlaying, !self.seeks.hasNext, self.failedSeeks < 5 {
                    self.failedSeeks += 1
                    try? await Task.sleep(for: .milliseconds(60 * self.failedSeeks))
                    guard round == self.seeks.round else { return }
                    return self.perform(self.seeks.newest ?? target)
                }
                (self.arrivalStart, self.failedSeeks) = (nil, 0)
                // Tracks that were not ready yet may have forgotten that the film runs.
                if self.isPlaying, self.player.rate == 0, self.currentTime < self.duration - 0.05 { self.run() }
                if let next = self.seeks.finish(round: round) { self.perform(next) }
            }
        }
    }

    /// After an edit: the old tracks still have the old times, so the seek waits for the new ones.
    func showAfterBuild(_ time: Double) {
        if isBuilding { timeAfterBuild = max(0, time) } else { seek(to: time) }
    }

    /// The film changed in front of this moment. Playback goes on with the same picture.
    func follow(_ time: Double) {
        currentTime = max(0, time)
        if isBuilding { timeAfterBuild = currentTime } else { seek(to: currentTime) }
    }

    /// Plays a short part, for example the sound around a cut, and stands at its end.
    /// - Parameter asFilmed: a movement is judged at its real speed
    ///   - place: where the playhead stands afterwards; `nil` = at the end of the part
    func play(from start: Double, to end: Double, asFilmed: Bool = false, returningTo place: Double? = nil) {
        pause()
        seek(to: start)
        play()
        guard isPlaying else { return }
        (stopTime, returnTime) = (max(end, start + 0.2), place)
        isAsFilmed = asFilmed
        run()
    }

    // MARK: Edge

    /// Lies over the film while an edge is trimmed.
    @ObservationIgnored private(set) var edgeFrame: CVPixelBuffer?
    @ObservationIgnored private var edgeWish: (mediaID: UUID, time: Double)?
    @ObservationIgnored private var edgeTask: Task<Void, Never>?
    @ObservationIgnored private var isEdgeEnding = false
    /// The newest state of the film, also while its tracks are being made
    @ObservationIgnored private var film: ProjectDocument?

    /// Shows the frame of a recording at the edge that is being trimmed, in seconds of that recording.
    func showEdge(of mediaID: UUID, at sourceTime: Double) {
        guard !isPlaying, film?.media[mediaID]?.kind == .video else { return }
        isEdgeEnding = false
        edgeWish = (mediaID, sourceTime)
        guard edgeTask == nil else { return }
        edgeTask = Task { [weak self] in
            // The newest wish wins. First a frame close by, and the exact one as soon as the finger rests.
            var rough: (mediaID: UUID, time: Double)?
            while let self, !Task.isCancelled {
                if let wish = self.edgeWish {
                    self.edgeWish = nil
                    rough = wish
                    await self.show(wish, tolerance: 0.12)
                } else if let wish = rough {
                    try? await Task.sleep(for: .milliseconds(80))
                    guard self.edgeWish == nil else { continue }
                    rough = nil
                    await self.show(wish, tolerance: 0)
                } else {
                    self.edgeTask = nil
                    return
                }
            }
        }
    }

    private func show(_ wish: (mediaID: UUID, time: Double), tolerance: Double) async {
        guard let film, let picture = await EdgePictures.shared.picture(of: wish.mediaID, at: wish.time, in: film, lut: lut, tolerance: tolerance), !Task.isCancelled else { return }
        edgeFrame = picture.value
    }

    /// The finger is up: back to the film, as soon as its new tracks are ready.
    func endEdge() {
        edgeTask?.cancel()
        (edgeTask, edgeWish) = (nil, nil)
        guard edgeFrame != nil else { return }
        isEdgeEnding = true
        if isBuilding { watchBuilding() }
        // An edge that is back in its old place brings no new picture of the film.
        Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(250))
            while let self, self.isEdgeEnding, self.isBuilding || self.isArriving { try? await Task.sleep(for: .milliseconds(50)) }
            if let self, self.isEdgeEnding { self.dropEdge() }
        }
    }

    /// The film has drawn a frame.
    func filmArrived(_ frame: CVPixelBuffer) {
        lastFrame = frame
        if isEdgeEnding, !isBuilding { dropEdge() }
    }

    private func dropEdge() {
        edgeTask?.cancel()
        (edgeTask, edgeWish, edgeFrame, isEdgeEnding) = (nil, nil, nil, false)
    }

    // MARK: Content

    /// Everything that can change while the tracks stay
    private struct Look: Sendable {
        var document: ProjectDocument
        var cut: CutFilm
        var lut: CubeLUT?
        var options: RenderOptions
    }

    /// The newest look that is not shown yet
    @ObservationIgnored private var wanted: Look?
    @ObservationIgnored private var lut: CubeLUT?

    /// New tracks. Short edits in a row are merged into one rebuild.
    /// - Parameter cut: of this document, when somebody has worked it out already
    func rebuild(_ document: ProjectDocument, cut: CutFilm? = nil, lut: CubeLUT?, options: @escaping @MainActor () -> RenderOptions) {
        buildTask?.cancel()
        refreshTask?.cancel()
        (refreshTask, wanted, film, self.lut) = (nil, nil, document, lut)
        guard !document.clips.isEmpty else {
            pause()
            dropEdge()
            seeks.startAgain()
            player.replaceCurrentItem(with: nil)
            build = nil
            videoOutput = nil
            lastFrame = nil
            duration = 0
            currentTime = 0
            finishBuilding()
            return
        }
        isBuilding = true
        watchBuilding()
        let builder = builder
        buildTask = Task { [weak self] in
            do {
                try await Task.sleep(for: .milliseconds(120))
                let started = Date()
                let cut = if let cut { cut } else { await Task.detached { CutFilm(document) }.value }
                let build = try await builder(document, cut)
                try Task.checkCancellation()
                let elapsed = Date().timeIntervalSince(started)
                if elapsed > 0.5 { DiagnosticLog.shared.add("BUILD", String(format: "preview built in %.1f s", elapsed)) }
                var look = Look(document: document, cut: cut, lut: lut, options: options())
                var description: Unchecked<AVVideoComposition>
                repeat {
                    // Colours may change while the tracks are made.
                    if let newer = self?.wanted { look = newer }
                    self?.wanted = nil
                    description = await Self.describe(look, build)
                    try Task.checkCancellation()
                } while self?.wanted != nil
                self?.install(build, description.value)
            } catch {
                // A build that was replaced has nothing to say any more, however it ended.
                guard !Task.isCancelled, let self else { return }
                self.finishBuilding()
                self.timeAfterBuild = nil
                // The old film goes on, so its playhead has to stand in it.
                if self.build != nil {
                    self.currentTime = min(self.currentTime, self.duration)
                    if !self.isPlaying { self.ask(self.currentTime) }
                }
                self.errorMessage = error.localizedDescription
                DiagnosticLog.shared.add("ERROR", "preview: \((error as NSError).domain) \((error as NSError).code) \(error.localizedDescription)")
                // The old tracks stay, but they follow the newest colours.
                self.showWanted()
            }
        }
    }

    /// Says something about a build only when it takes long after the last edit.
    private func watchBuilding() {
        slowTask?.cancel()
        isSlow = false
        slowTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(400))
            guard !Task.isCancelled, let self else { return }
            self.isSlow = self.isBuilding && (self.edgeFrame == nil || self.isEdgeEnding)
        }
    }

    private func finishBuilding() {
        slowTask?.cancel()
        (isBuilding, isSlow) = (false, false)
    }

    private func install(_ build: TimelineBuild, _ description: AVVideoComposition) {
        self.build = build
        duration = build.duration
        currentTime = min(timeAfterBuild ?? currentTime, duration)
        timeAfterBuild = nil
        finishBuilding()
        errorMessage = nil
        let item = AVPlayerItem(asset: build.composition)
        item.audioMix = build.audioMix
        item.videoComposition = description
        let output = AVPlayerItemVideoOutput(pixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA, kCVPixelBufferMetalCompatibilityKey as String: true,
        ])
        item.add(output)
        videoOutput = output
        // The first picture of new tracks is that of their beginning. The old one stays until the right one is there.
        arrivalStart = Date()
        seeks.startAgain()
        player.replaceCurrentItem(with: item)
        ask(currentTime)
        if isPlaying { run() }
    }

    /// Colours, captions, motion or layout changed: the tracks stay, only the description is replaced.
    func refresh(_ document: ProjectDocument, cut: CutFilm? = nil, lut: CubeLUT?, options: RenderOptions) {
        (film, self.lut) = (document, lut)
        wanted = Look(document: document, cut: cut ?? CutFilm(document), lut: lut, options: options)
        // Tracks are just being made: they get this look as soon as they are ready.
        if !isBuilding { showWanted() }
    }

    /// One description after the other, always the newest: the picture follows a slider while it moves.
    private func showWanted() {
        guard refreshTask == nil, wanted != nil, build != nil else { return }
        refreshTask = Task { [weak self] in
            while let self, let look = self.wanted, let build = self.build {
                self.wanted = nil
                let description = await Self.describe(look, build)
                guard !Task.isCancelled else { return }
                self.player.currentItem?.videoComposition = description.value
                if !self.isPlaying { self.ask(self.currentTime) }
                try? await Task.sleep(for: .milliseconds(25))
                guard !Task.isCancelled else { return }
            }
            self?.refreshTask = nil
        }
    }

    /// Hundreds of shots and captions are put together away from the main thread.
    private nonisolated static func describe(_ look: Look, _ build: TimelineBuild) async -> Unchecked<AVVideoComposition> {
        await Task.detached(priority: .userInitiated) {
            let snapshot = CompositionBuilder.snapshot(look.document, cut: look.cut, build: build, lut: look.lut, options: look.options)
            return Unchecked(CompositionBuilder.videoComposition(build: build, snapshot: snapshot, frameRate: look.document.frameRate, scale: 1))
        }.value
    }
}
