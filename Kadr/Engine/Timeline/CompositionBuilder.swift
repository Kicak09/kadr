import AVFoundation
import ImageIO

/// Loaded properties of a media file. Loading is asynchronous and slow, so results are kept.
actor MediaAssetCache {
    static let shared = MediaAssetCache()

    struct Entry: @unchecked Sendable {
        var asset: AVURLAsset
        var video: AVAssetTrack?
        var videoEnd: Double
        var audio: AVAssetTrack?
        var audioEnd: Double
        var geometry: SourceGeometry
        var duration: Double
    }

    private var entries: [URL: Entry] = [:]

    func entry(for url: URL) async throws -> Entry {
        if let entry = entries[url] { return entry }
        let asset = AVURLAsset(url: url, options: [AVURLAssetPreferPreciseDurationAndTimingKey: true])
        let (duration, _) = try await asset.load(.duration, .isPlayable)
        let video = try await Self.mainVideoTrack(of: asset)
        let audio = try await asset.loadTracks(withMediaType: .audio).first
        var geometry = SourceGeometry(naturalWidth: 0, naturalHeight: 0)
        var videoEnd = 0.0
        if let video {
            let (size, transform, range) = try await video.load(.naturalSize, .preferredTransform, .timeRange)
            geometry = SourceGeometry(naturalWidth: size.width, naturalHeight: size.height, preferredTransform: Affine2D(transform))
            videoEnd = range.end.seconds
        }
        var audioEnd = 0.0
        if let audio { audioEnd = try await audio.load(.timeRange).end.seconds }
        let entry = Entry(asset: asset, video: video, videoEnd: videoEnd, audio: audio, audioEnd: audioEnd,
                          geometry: geometry, duration: duration.seconds)
        entries[url] = entry
        return entry
    }

    /// Cinematic mode files carry a second, disabled track with the disparity map.
    static func mainVideoTrack(of asset: AVAsset) async throws -> AVAssetTrack? {
        let tracks = try await asset.loadTracks(withMediaType: .video)
        for track in tracks where try await track.load(.isEnabled) { return track }
        return tracks.first
    }

    func purge() { entries.removeAll() }
}

extension Affine2D {
    init(_ t: CGAffineTransform) {
        self.init(a: t.a, b: t.b, c: t.c, d: t.d, tx: t.tx, ty: t.ty)
    }
}

/// Structure of the film: tracks and audio automation. Colours, captions and motion are not part of it,
/// so those can change without touching the tracks.
struct TimelineBuild: @unchecked Sendable {
    struct Overlay {
        var clip: OverlayClip
        var trackID: Int32?
        var imageURL: URL?
        var geometry: SourceGeometry
    }

    var composition: AVComposition
    var audioMix: AVAudioMix
    var segments: [RenderSnapshot.Segment]
    var overlays: [Overlay]
    var duration: Double
}

struct RenderOptions: Equatable, Sendable {
    var showsOriginal = false
    var compareSplit: Double?
    /// Export quality of masks
    var isFinal = false
}

/// Small pictures of the finished film without its texts and drawings: what they will stand on, inserts and movements included.
enum FilmSampler {
    static func generator(_ document: ProjectDocument, lut: CubeLUT?) async throws -> Unchecked<AVAssetImageGenerator> {
        var bare = document
        (bare.titles, bare.captionsVisible, bare.audioClips) = ([], false, [])
        bare.overlays.removeAll { $0.isGraphic == true && $0.effect == nil || $0.needsFilm == true }
        bare.ends = nil
        for id in Array(bare.media.keys) {
            bare.media[id]?.hasAudio = false
            bare.media[id]?.externalAudio = nil
        }
        let build = try await CompositionBuilder.build(bare, requiresMastering: false)
        let snapshot = CompositionBuilder.snapshot(bare, build: build, lut: lut, options: RenderOptions())
        let generator = AVAssetImageGenerator(asset: build.composition)
        generator.videoComposition = CompositionBuilder.videoComposition(build: build, snapshot: snapshot, frameRate: bare.frameRate, scale: 1)
        generator.maximumSize = CGSize(width: 240, height: 240)
        (generator.requestedTimeToleranceBefore, generator.requestedTimeToleranceAfter) = (CMTime(value: 1, timescale: 10), CMTime(value: 1, timescale: 10))
        return Unchecked(generator)
    }

    static func picture(_ generator: Unchecked<AVAssetImageGenerator>, at time: Double) async throws -> Unchecked<CGImage> {
        Unchecked(try await generator.value.image(at: CMTime(seconds: time, preferredTimescale: 600)).image)
    }
}

extension FilmSampler {
    /// One picture of the film in its full size.
    /// - Parameters:
    ///   - withWords: with everything that is drawn and written on it
    ///   - withEffects: also what changes the film for a while; a frozen picture gets that from the film above it
    static func still(_ document: ProjectDocument, lut: CubeLUT?, at time: Double, withWords: Bool, withEffects: Bool = true) async throws -> Unchecked<CGImage> {
        var film = document
        film.audioClips = []
        // A cover is not taken from the black.
        film.ends = nil
        if !withWords {
            (film.titles, film.captionsVisible) = ([], false)
            film.overlays.removeAll { $0.isGraphic == true && $0.effect == nil }
        }
        if !withEffects { film.overlays.removeAll { $0.effect != nil } }
        let build = try await CompositionBuilder.build(film, requiresMastering: false)
        let snapshot = CompositionBuilder.snapshot(film, build: build, lut: lut, options: RenderOptions(isFinal: true))
        let generator = AVAssetImageGenerator(asset: build.composition)
        generator.videoComposition = CompositionBuilder.videoComposition(build: build, snapshot: snapshot, frameRate: film.frameRate, scale: 1)
        (generator.requestedTimeToleranceBefore, generator.requestedTimeToleranceAfter) = (.zero, .zero)
        let last = max(0, build.duration - 1 / Double(max(1, film.frameRate)))
        return try await picture(Unchecked(generator), at: min(max(0, time), last))
    }

    static func write(_ picture: CGImage, to url: URL) throws {
        guard let target = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil) else { throw KadrError.cannotReadFrames }
        CGImageDestinationAddImage(target, picture, nil)
        guard CGImageDestinationFinalize(target) else { throw KadrError.cannotReadFrames }
    }
}

enum CompositionBuilder {
    /// - Parameters:
    ///   - cut: of this document, when somebody has worked it out already
    ///   - requiresMastering: the export waits for the mastered voice; the preview uses the raw one until it is ready
    static func build(_ document: ProjectDocument, cut: CutFilm? = nil, requiresMastering: Bool) async throws -> TimelineBuild {
        // The volume of a shot is part of the cut, so a track that is switched off asks for a new one.
        let known = document.lanes?.off.isEmpty ?? true ? cut?.edl : nil
        let document = document.shown.playable
        let edl = known ?? document.edl
        guard !edl.segments.isEmpty else { throw KadrError.emptyTimeline }
        let composition = AVMutableComposition()
        let video = TrackAllocator(composition: composition, mediaType: .video)
        let cache = MediaAssetCache.shared

        // Main track
        var segments: [RenderSnapshot.Segment] = []
        var missing = 0
        for segment in edl.segments {
            try Task.checkCancellation()
            guard let item = document.media[segment.mediaID] else { continue }
            let start = CMTime.timeline(segment.start)
            if item.isMissing {
                // Black instead of a film that does not open at all.
                missing += 1
                var snapped = segment
                snapped.start = start.seconds
                segments.append(RenderSnapshot.Segment(timeline: snapped, trackID: kCMPersistentTrackID_Invalid,
                                                       geometry: SourceGeometry(naturalWidth: item.width, naturalHeight: item.height), fitsWholeFrame: false, reframePath: []))
                continue
            }
            let entry = try await cache.entry(for: AppFolders.media.appendingPathComponent(item.fileName))
            guard let source = entry.video else { throw KadrError.noVideoTrack }
            // The picture is often a few milliseconds shorter than the sound.
            guard let track = try video.insert(source, sourceEnd: entry.videoEnd, map: segment.map, at: segment.start) else { continue }
            var snapped = segment
            snapped.start = start.seconds
            segments.append(RenderSnapshot.Segment(
                timeline: snapped, trackID: track.trackID, geometry: entry.geometry,
                fitsWholeFrame: document.clips.first { $0.id == segment.clipID }?.fitsWholeFrame ?? false,
                reframePath: item.reframePath, isLog: item.isLog == true))
        }
        if missing > 0, missing == segments.count { throw KadrError.missingFile(document.missingMedia.first { !$0.isSound }?.title ?? "") }

        // Voice
        let mixer = AudioMixerAndDucking(composition: composition, ends: document.ends?.gain(of: edl.duration))
        let voiceSpans = edl.voiceSpans()
        // An insert that is heard goes through the same mix as a shot.
        let insertSpans = document.overlays.filter { $0.volume > 0 && $0.start < edl.duration && document.media[$0.mediaID]?.kind == .video }.map { clip in
            VoiceSpan(clipID: clip.id, mediaID: clip.mediaID, map: clip.map, start: clip.start, fadeIn: 0.2, fadeOut: 0.25, volume: clip.volume)
        }
        let spoken = voiceSpans + insertSpans
        var activity: [UUID: [TimeSpan]] = [:]
        for item in document.media.values where item.kind == .video && !item.isMissing && spoken.contains(where: { $0.mediaID == item.id }) {
            guard item.hasAudio || item.externalAudio != nil else { continue }
            activity[item.id] = await speech(of: item)
        }
        // A commentary pushes the music back like the voice in the film does.
        var speech = DuckingEnvelope.timelineSpeech(spans: spoken, activity: activity)
        var commentary: [TimeSpan] = []
        for clip in document.audioClips where clip.lane == .narration && clip.volume > 0 {
            guard let url = AudioLibraryManager.url(for: clip.asset), let spans = try? await AudioAnalyzer.shared.speech(in: url) else { continue }
            commentary += spans.map { TimeSpan(start: clip.start + $0.start - clip.sourceStart, end: min(clip.start + $0.end - clip.sourceStart, clip.duration.map { clip.start + $0 } ?? .infinity)) }
                .filter { $0.end > max($0.start, clip.start) }
        }
        speech = TimeSpan.union(speech + commentary)
        commentary = TimeSpan.union(commentary)
        func ducking(_ reduction: Double, below speech: [TimeSpan]) -> GainCurve {
            guard document.ducking.isEnabled else { return GainCurve(constant: 1) }
            return DuckingEnvelope.curve(speech: speech, duration: edl.duration, reductionDB: reduction,
                                         attackMs: document.ducking.attackMs, releaseMs: document.ducking.releaseMs)
        }
        let placeDucking = ducking(document.ducking.ambientReductionDB, below: speech)
        // Somebody who speaks in the picture makes room for the commentary too.
        let voiceDucking = ducking(document.ducking.voiceReductionDB ?? document.ducking.musicReductionDB, below: commentary)
        for span in voiceSpans where span.volume > 0 {
            try Task.checkCancellation()
            guard let item = document.media[span.mediaID], !item.isMissing else { continue }
            for voice in try await voiceSources(for: item, span: span, document: document, requiresMastering: requiresMastering) {
                let map = voice.span.map.shifted(bySource: voice.offset)
                let (entry, placed) = await stretched(voice.entry, map)
                guard let track = entry.audio else { continue }
                let gain = GainCurve.fades(start: voice.span.start, end: voice.span.end, fadeIn: voice.span.fadeIn, fadeOut: voice.span.fadeOut,
                                           volume: voice.span.volume * (item.isVoice ? document.voice.volume : 1))
                // The sea goes back when the narrator speaks.
                let full = gain.multiplied(by: item.isVoice ? voiceDucking : placeDucking, from: voice.span.start, to: voice.span.end)
                try mixer.add(track, sourceEnd: entry.audioEnd, map: placed,
                              start: voice.span.start, gain: full)
            }
        }

        // Inserts
        var overlays: [TimelineBuild.Overlay] = []
        for clip in document.overlaysInOrder where clip.start < edl.duration && clip.needsFilm != true {
            if clip.effect != nil {
                overlays.append(.init(clip: clip, trackID: nil, imageURL: nil, geometry: SourceGeometry(naturalWidth: 1, naturalHeight: 1)))
                continue
            }
            guard let item = document.media[clip.mediaID], !item.isMissing else { continue }
            let url = AppFolders.media.appendingPathComponent(item.fileName)
            if item.kind == .image {
                overlays.append(.init(clip: clip, trackID: nil, imageURL: url,
                                      geometry: SourceGeometry(naturalWidth: item.width, naturalHeight: item.height)))
                continue
            }
            let entry = try await cache.entry(for: url)
            guard let source = entry.video else { continue }
            var clip = clip
            clip.duration = min(clip.duration, (entry.videoEnd - clip.sourceStart) / clip.speed.rate, edl.duration - clip.start)
            guard clip.duration > 0.01, let track = try video.insert(source, sourceEnd: entry.videoEnd, map: clip.map, at: clip.start) else { continue }
            overlays.append(.init(clip: clip, trackID: track.trackID, imageURL: nil, geometry: entry.geometry))
            guard clip.volume > 0 else { continue }
            let span = VoiceSpan(clipID: clip.id, mediaID: clip.mediaID, map: clip.map, start: clip.start, fadeIn: 0.2, fadeOut: 0.25, volume: clip.volume)
            for sound in try await voiceSources(for: item, span: span, document: document, requiresMastering: requiresMastering) {
                let (entry, placed) = await stretched(sound.entry, sound.span.map.shifted(bySource: sound.offset))
                guard let track = entry.audio else { continue }
                let gain = GainCurve.fades(start: sound.span.start, end: sound.span.end, fadeIn: sound.span.fadeIn, fadeOut: sound.span.fadeOut, volume: sound.span.volume * (item.isVoice ? document.voice.volume : 1))
                try mixer.add(track, sourceEnd: entry.audioEnd, map: placed, start: sound.span.start,
                              gain: gain.multiplied(by: item.isVoice ? voiceDucking : placeDucking, from: sound.span.start, to: sound.span.end))
            }
        }

        // Music, ambient, SFX
        let curves: [AudioLane: GainCurve] = [.music: ducking(document.ducking.musicReductionDB, below: speech),
                                              .ambient: ducking(document.ducking.ambientReductionDB, below: speech), .sfx: GainCurve(constant: 1), .narration: GainCurve(constant: 1)]
        for clip in document.audioClips where clip.start < edl.duration && clip.volume > 0 {
            guard var url = AudioLibraryManager.url(for: clip.asset) else { continue }
            if clip.lane == .narration, document.voice.masteringEnabled {
                let (preset, settings) = document.voice.treatment(.commentary)
                if requiresMastering { url = (try? await AudioMasteringEngine.shared.master(url, preset: preset, settings: settings)) ?? url } else {
                    url = AudioMasteringEngine.finishedURL(for: url, preset: preset, settings: settings) ?? url
                }
            }
            guard let entry = try? await cache.entry(for: url),
                  let track = entry.audio, let curve = curves[clip.lane] else { continue }
            // Only a song that is repeated needs to know its bars.
            let isRepeated = clip.lane == .music && clip.loops && (clip.duration ?? edl.duration - clip.start) > entry.audioEnd - clip.sourceStart
            let seam = isRepeated ? await AudioAnalyzer.shared.seam(of: url) : nil
            try mixer.add(clip, source: track, sourceDuration: entry.audioEnd, filmDuration: edl.duration, seam: seam, ducking: curve)
        }
        return TimelineBuild(composition: composition, audioMix: mixer.audioMix, segments: segments, overlays: overlays, duration: edl.duration)
    }

    private static func speech(of item: MediaItem) async -> [TimeSpan] {
        // The place around the shot does not push the music back.
        guard item.isVoice else { return [] }
        let camera = item.hasAudio ? try? await AudioAnalyzer.shared.speech(in: AppFolders.media.appendingPathComponent(item.fileName)) : nil
        // The replaced track is cleaner than the camera sound, so prefer it where it was running.
        if let link = item.externalAudio,
           let spans = try? await AudioAnalyzer.shared.speech(in: AppFolders.media.appendingPathComponent(link.fileName)) {
            return TimeSpan.union(spans.map { TimeSpan(start: link.cameraTime(of: $0.start), end: link.cameraTime(of: $0.end)) }
                + (camera ?? []).flatMap { $0.subtracting([link.covered]) })
        }
        return camera ?? SilenceDetector.speech(from: item.transcript)
    }

    /// A speed curve is worked into a file of its own; everything else goes to the timeline as it is.
    private static func stretched(_ entry: MediaAssetCache.Entry, _ map: TimeMap) async -> (MediaAssetCache.Entry, TimeMap) {
        guard entry.audio != nil, VoiceStretch.isNeeded(for: map),
              let file = try? await VoiceStretch.shared.file(for: entry.asset.url, map: map), let ready = try? await MediaAssetCache.shared.entry(for: file) else { return (entry, map) }
        return (ready, TimeMap(sourceStart: 0, duration: map.duration, rate: 1))
    }

    private struct VoiceSource {
        var entry: MediaAssetCache.Entry
        var offset: Double
        var span: VoiceSpan
    }

    private static func voiceSources(for item: MediaItem, span: VoiceSpan, document: ProjectDocument, requiresMastering: Bool) async throws -> [VoiceSource] {
        let cache = MediaAssetCache.shared
        func load(_ url: URL, isRecorder: Bool = false) async throws -> MediaAssetCache.Entry {
            let voice = document.voice
            let (preset, settings) = voice.treatment(isRecorder ? .recorder : .camera)
            // The sea or a street raised to the loudness of a voice would drown it.
            guard voice.masteringEnabled, item.isVoice else { return try await cache.entry(for: url) }
            if requiresMastering {
                return try await cache.entry(for: AudioMasteringEngine.shared.master(url, preset: preset, settings: settings))
            }
            return try await cache.entry(for: AudioMasteringEngine.finishedURL(for: url, preset: preset, settings: settings) ?? url)
        }
        let camera = AppFolders.media.appendingPathComponent(item.fileName)
        guard let link = item.externalAudio else { return item.hasAudio ? [VoiceSource(entry: try await load(camera), offset: 0, span: span)] : [] }
        let recorder = try await load(AppFolders.media.appendingPathComponent(link.fileName), isRecorder: true)
        let covered = TimeSpan(start: link.cameraTime(of: 0), end: link.cameraTime(of: recorder.audioEnd))
        // Outside of the external recording the camera sound takes over.
        var sources: [VoiceSource] = []
        for part in span.divided(by: covered, hasCameraSound: item.hasAudio) {
            let offset = part.usesRecorder ? link.offset(at: (part.span.sourceStart + part.span.sourceEnd) / 2) : 0
            sources.append(VoiceSource(entry: part.usesRecorder ? recorder : try await load(camera), offset: offset, span: part.span))
        }
        return sources
    }

    /// Voice files that still have to be mastered for this project.
    static func pendingMastering(_ document: ProjectDocument) -> [(url: URL, kind: VoiceKind)] {
        voiceFiles(document).filter { file in
            let (preset, settings) = document.voice.treatment(file.kind)
            guard let ready = AudioMasteringEngine.finishedURL(for: file.url, preset: preset, settings: settings) else { return true }
            AudioMasteringEngine.touch(ready)
            return false
        }
    }

    /// Mastered voices the project uses now, ready or not
    static func masteredFiles(_ document: ProjectDocument) -> Set<URL> {
        Set(voiceFiles(document).map { file in
            let (preset, settings) = document.voice.treatment(file.kind)
            return AudioMasteringEngine.targetURL(for: file.url, preset: preset, settings: settings)
        })
    }

    private static func voiceFiles(_ document: ProjectDocument) -> [(url: URL, kind: VoiceKind)] {
        guard document.voice.masteringEnabled else { return [] }
        let used = document.heardMedia
        var files = document.audioClips.filter { $0.lane == .narration }.compactMap { AudioLibraryManager.url(for: $0.asset) }.map { (url: $0, kind: VoiceKind.commentary) }
        for item in document.media.values where used.contains(item.id) && !item.isMissing && item.isVoice {
            let item = item.playable
            if let link = item.externalAudio { files.append((AppFolders.media.appendingPathComponent(link.fileName), .recorder)) }
            if item.hasAudio, item.externalAudio.map({ $0.covered.start > 0.05 || $0.covered.end < item.duration - 0.05 }) ?? true { files.append((AppFolders.media.appendingPathComponent(item.fileName), .camera)) }
        }
        return files
    }

    // MARK: Rendering description

    static func snapshot(_ document: ProjectDocument, cut: CutFilm? = nil, build: TimelineBuild, lut: CubeLUT?, options: RenderOptions) -> RenderSnapshot {
        // Without the track of the commentaries other words are written.
        let known = document.lanes?.off.isEmpty ?? true ? cut : nil
        let document = document.shown
        var snapshot = RenderSnapshot()
        let clips = Dictionary(document.clips.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        snapshot.segments = build.segments.map { segment in
            var segment = segment
            if let live = clips[segment.timeline.clipID] {
                segment.fitsWholeFrame = live.fitsWholeFrame
                segment.geometry.crop = live.crop
                segment.geometry.isMirrored = live.isMirrored == true
                // A crop chosen by hand wins over the automatic one.
                if live.crop != nil { segment.reframePath = [] }
                segment.transform = live.transform
                segment.cutout = live.cutout
                segment.backdrop = live.backdrop
                segment.color = live.color
                segment.look = live.look?.scaled(live.lookIntensity ?? 1)
                segment.lut = live.look?.lutFileName.flatMap { LUTCache.shared.table($0) }
                segment.stabilizer = StabilizerCache.shared.path(for: live.stabilization)
                segment.backdropURL = live.backdrop.pictureID.flatMap { document.media[$0] }.map { AppFolders.media.appendingPathComponent($0.fileName) }
            }
            return segment
        }
        // Layout and frame come from the live document: they need no new tracks.
        let current = Dictionary(document.overlays.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        snapshot.overlays = build.overlays.map { overlay in
            var clip = overlay.clip
            var geometry = overlay.geometry
            if let live = current[clip.id] {
                clip.layout = live.layout
                clip.frame = live.frame
                clip.transform = live.transform
                clip.cutout = live.cutout
                clip.crop = live.crop
                clip.color = live.color
                clip.tint = live.tint
                clip.colors = live.colors
                clip.chart = live.chart
                clip.effect = live.effect
                clip.writing = live.writing
                geometry.crop = live.crop
                geometry.isMirrored = live.isMirrored == true
            }
            return RenderSnapshot.Overlay(clip: clip, trackID: overlay.trackID, imageURL: overlay.imageURL, geometry: geometry,
                                          appliesLook: overlay.trackID != nil && clip.frame.appliesLook, isLog: document.media[clip.mediaID]?.isLog == true)
        }
        let cut = known ?? CutFilm(document)
        snapshot.captions = document.captionsVisible ? cut.cues : []
        snapshot.captionStyle = document.captionStyle
        if document.captionStyle.backing == CaptionStyle.automaticBacking { snapshot.clearCaptions = document.clearCaptions(among: snapshot.captions, edl: cut.edl) }
        snapshot.shade = document.shadeColor
        snapshot.captionTransform = TransformTrack(base: document.captionTransform ?? .identity)
        snapshot.titles = document.titles.map { RenderSnapshot.Text(cue: $0.cue, style: $0.style, transform: $0.transform, loop: $0.loop ?? .none, countsUp: $0.countsUp == true, card: $0.plate?.overlay) }
        snapshot.look = document.look.scaled(document.lookIntensity)
        snapshot.lut = lut
        snapshot.motion = MotionEvaluator(settings: document.motion)
        snapshot.aspect = document.aspect
        snapshot.showsOriginal = options.showsOriginal
        snapshot.compareSplit = options.compareSplit
        snapshot.isFinal = options.isFinal
        (snapshot.ends, snapshot.duration) = (document.ends ?? FilmEnds(), build.duration)
        return snapshot
    }

    static func videoComposition(build: TimelineBuild, snapshot: RenderSnapshot, frameRate: Int, scale: Double, isMaster: Bool = false) -> AVVideoComposition {
        let composition = AVMutableVideoComposition()
        composition.customVideoCompositorClass = isMaster ? MasterFrameProcessor.self : FrameProcessor.self
        composition.frameDuration = CMTime(value: 1, timescale: CMTimeScale(max(1, frameRate)))
        composition.renderSize = CGSize(width: Double(snapshot.aspect.canvasWidth) * scale, height: Double(snapshot.aspect.canvasHeight) * scale)
        composition.colorPrimaries = AVVideoColorPrimaries_ITU_R_709_2
        composition.colorTransferFunction = AVVideoTransferFunction_ITU_R_709_2
        composition.colorYCbCrMatrix = AVVideoYCbCrMatrix_ITU_R_709_2

        // One instruction per combination of tracks: only the videos on screen are decoded.
        let end = CMTime.timeline(build.duration)
        var edges: Set<CMTimeValue> = [0, end.value]
        for segment in snapshot.segments {
            edges.insert(CMTime.timeline(segment.timeline.start).value)
            edges.insert(CMTime.timeline(segment.timeline.end).value)
        }
        for overlay in snapshot.overlays where overlay.trackID != nil {
            edges.insert(CMTime.timeline(overlay.clip.start).value)
            edges.insert(CMTime.timeline(overlay.clip.end).value)
        }
        let times = edges.filter { $0 >= 0 && $0 <= end.value }.sorted()
        composition.instructions = zip(times, times.dropFirst()).map { from, to in
            let middle = Double(from + to) / 2 / 90_000
            var tracks = snapshot.activeSegments(at: middle).map(\.trackID).filter { $0 != kCMPersistentTrackID_Invalid }
            tracks += snapshot.overlays.filter { middle >= $0.clip.start && middle < $0.clip.end }.compactMap(\.trackID)
            let range = CMTimeRange(start: CMTime(value: from, timescale: 90_000), end: CMTime(value: to, timescale: 90_000))
            return KadrInstruction(timeRange: range, trackIDs: tracks, snapshot: snapshot)
        }
        return composition
    }
}
