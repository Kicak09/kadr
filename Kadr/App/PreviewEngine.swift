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
    @ObservationIgnored private var isSeeking = false
    @ObservationIgnored private var pendingSeek: Double?
    @ObservationIgnored private var playbackStart: Date?
    /// Moment to show once the next build is ready
    @ObservationIgnored private var timeAfterBuild: Double?
    @ObservationIgnored private var stopTask: Task<Void, Never>?

    init() {
        player.actionAtItemEnd = .pause
        timeObserver = player.addPeriodicTimeObserver(forInterval: CMTime(value: 1, timescale: 30), queue: .main) { [weak self] time in
            MainActor.assumeIsolated {
                // While new tracks are on their way the player still counts in the old film.
                guard let self, self.isPlaying, !self.isSeeking, self.timeAfterBuild == nil else { return }
                self.currentTime = min(max(0, time.seconds), self.duration)
            }
        }
        observers.append(NotificationCenter.default.addObserver(forName: AVPlayerItem.didPlayToEndTimeNotification, object: nil, queue: .main) { [weak self] note in
            let item = note.object as? AVPlayerItem
            let identifier = item.map(ObjectIdentifier.init)
            MainActor.assumeIsolated {
                guard let self, identifier == self.player.currentItem.map(ObjectIdentifier.init) else { return }
                self.finishPlaybackReport()
                self.isPlaying = false
                self.currentTime = self.duration
            }
        })
        // A call or unplugged headphones stop the player by themselves: the button has to know it.
        observers.append(NotificationCenter.default.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] note in
            let hasBegun = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt == AVAudioSession.InterruptionType.began.rawValue
            MainActor.assumeIsolated { if hasBegun, let self, self.isPlaying { self.pause() } }
        })
        observers.append(NotificationCenter.default.addObserver(forName: AVAudioSession.routeChangeNotification, object: nil, queue: .main) { [weak self] note in
            let isUnplugged = note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt == AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue
            MainActor.assumeIsolated { if isUnplugged, let self, self.isPlaying { self.pause() } }
        })
        observers.append(NotificationCenter.default.addObserver(forName: UIApplication.didReceiveMemoryWarningNotification, object: nil, queue: .main) { _ in
            MetalContext.shared?.flushTextureCache()
            Task { await AudioAnalyzer.shared.purge() }
        })
    }

    // MARK: Transport

    func togglePlayback() { isPlaying ? pause() : play() }

    /// - Parameter isRecording: the microphone is on, so the audio session has to stay as it is
    func play(isRecording: Bool = false) {
        guard build != nil, duration > 0 else { return }
        if !isRecording { try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback) }
        try? AVAudioSession.sharedInstance().setActive(true)
        if currentTime >= duration - 0.05 { seek(to: 0) }
        isPlaying = true
        _ = RenderMeter.shared.take()
        playbackStart = Date()
        player.play()
    }

    /// How fluid the playback was, for the journal.
    private func finishPlaybackReport() {
        guard let started = playbackStart else { return }
        playbackStart = nil
        let seconds = Date().timeIntervalSince(started)
        let report = RenderMeter.shared.take()
        DiagnosticLog.shared.add("PLAY", String(format: "%.1f s, %d frames (%.1f per s), average %.1f ms, worst %.1f ms, too slow %d",
                                                seconds, report.frames, Double(report.frames) / max(seconds, 0.1), report.average, report.worstMilliseconds, report.late)
            + (report.error.map { ", error: \($0)" } ?? ""))
        if seconds > 5 { Guide.mark([.play]) }
    }

    func pause() {
        stopTask?.cancel()
        stopTask = nil
        finishPlaybackReport()
        isPlaying = false
        player.pause()
    }

    /// Frame-exact. While a seek is running only the newest target is kept, so scrubbing stays fluid.
    func seek(to time: Double) {
        // Before the first build is ready the length is unknown: remember the wish, install() applies it.
        guard build != nil else {
            currentTime = max(0, time)
            return
        }
        let target = min(max(0, time), duration)
        currentTime = target
        timeAfterBuild = nil
        guard !isSeeking else {
            pendingSeek = target
            return
        }
        performSeek(target)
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

    /// Plays a short part, for example the sound around a cut.
    func play(from start: Double, to end: Double) {
        pause()
        seek(to: start)
        play()
        stopTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(max(0.2, end - start)))
            if !Task.isCancelled { self?.pause() }
        }
    }

    private func performSeek(_ time: Double) {
        isSeeking = true
        player.seek(to: .timeline(min(time, max(0, duration - 0.02))), toleranceBefore: .zero, toleranceAfter: .zero) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                self.isSeeking = false
                if let next = self.pendingSeek {
                    self.pendingSeek = nil
                    self.performSeek(next)
                }
            }
        }
    }

    // MARK: Content

    /// Changed while tracks were being built
    private var newest: (ProjectDocument, CubeLUT?, RenderOptions)?

    /// New tracks. Short edits in a row are merged into one rebuild.
    func rebuild(_ document: ProjectDocument, lut: CubeLUT?, options: @escaping @MainActor () -> RenderOptions) {
        buildTask?.cancel()
        refreshTask?.cancel()
        guard !document.clips.isEmpty else {
            pause()
            player.replaceCurrentItem(with: nil)
            build = nil
            videoOutput = nil
            lastFrame = nil
            duration = 0
            currentTime = 0
            isBuilding = false
            return
        }
        isBuilding = true
        newest = nil
        buildTask = Task { [weak self] in
            do {
                try await Task.sleep(for: .milliseconds(120))
                let started = Date()
                let build = try await CompositionBuilder.build(document, requiresMastering: false)
                try Task.checkCancellation()
                let elapsed = Date().timeIntervalSince(started)
                if elapsed > 0.5 { DiagnosticLog.shared.add("BUILD", String(format: "preview built in %.1f s", elapsed)) }
                self?.install(build, document: document, lut: lut, options: options())
            } catch is CancellationError {
                return
            } catch {
                self?.isBuilding = false
                self?.errorMessage = error.localizedDescription
                DiagnosticLog.shared.add("ERROR", "preview: \((error as NSError).domain) \((error as NSError).code) \(error.localizedDescription)")
            }
        }
    }

    private func install(_ build: TimelineBuild, document: ProjectDocument, lut: CubeLUT?, options: RenderOptions) {
        let (document, lut, options) = newest ?? (document, lut, options)
        newest = nil
        self.build = build
        duration = build.duration
        currentTime = min(timeAfterBuild ?? currentTime, duration)
        timeAfterBuild = nil
        isBuilding = false
        errorMessage = nil
        let item = AVPlayerItem(asset: build.composition)
        item.audioMix = build.audioMix
        item.videoComposition = videoComposition(build, document, lut, options)
        let output = AVPlayerItemVideoOutput(pixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA, kCVPixelBufferMetalCompatibilityKey as String: true,
        ])
        item.add(output)
        videoOutput = output
        player.replaceCurrentItem(with: item)
        isSeeking = false
        pendingSeek = nil
        performSeek(currentTime)
        if isPlaying { player.play() }
    }

    /// Colours, captions, motion or layout changed: the tracks stay, only the description is replaced.
    func refresh(_ document: ProjectDocument, lut: CubeLUT?, options: RenderOptions) {
        // Tracks are just being made: they get this look as soon as they are ready.
        guard !isBuilding else { newest = (document, lut, options); return }
        guard let build else { return }
        refreshTask?.cancel()
        refreshTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(25))
            guard !Task.isCancelled, let self, let item = self.player.currentItem else { return }
            item.videoComposition = self.videoComposition(build, document, lut, options)
            if !self.isPlaying { self.seek(to: self.currentTime) }
        }
    }

    private func videoComposition(_ build: TimelineBuild, _ document: ProjectDocument, _ lut: CubeLUT?, _ options: RenderOptions) -> AVVideoComposition {
        let snapshot = CompositionBuilder.snapshot(document, build: build, lut: lut, options: options)
        return CompositionBuilder.videoComposition(build: build, snapshot: snapshot, frameRate: document.frameRate, scale: 1)
    }
}
