import Foundation

/// One small upright picture of a video or photo, already in ordinary colours
enum FrameGrabber {
    static func picture(of item: MediaItem, at time: Double, maximumSize: Int) async throws -> Unchecked<CGImage> {
        try await picture(at: AppFolders.media.appendingPathComponent(item.fileName), isImage: item.kind == .image, time: time, maximumSize: maximumSize)
    }

    static func picture(at url: URL, isImage: Bool, time: Double, maximumSize: Int) async throws -> Unchecked<CGImage> {
        let data = try await Host.ask("grab", ["file": url.path, "isImage": isImage, "time": time, "side": maximumSize])
        guard data.count > 8 else { throw KadrError.cannotReadFrames }
        // Width and height in front of the pixels
        let size = data.prefix(8).withUnsafeBytes { ($0.loadUnaligned(as: UInt32.self), $0.loadUnaligned(fromByteOffset: 4, as: UInt32.self)) }
        return Unchecked(CGImage(width: Int(size.0), height: Int(size.1), bytes: [UInt8](data.dropFirst(8))))
    }
}

struct AutoLookAnalyzer: Sendable {
    static let frameCount = 6

    func analyze(url: URL, range: TimeSpan, colorFormat: SourceColorFormat, isCinematic: Bool, isLog: Bool = false) async throws -> AutoLookProposal {
        var pixels: [SIMD3<Float>] = []
        for index in 0..<Self.frameCount {
            try Task.checkCancellation()
            let position = range.start + range.duration * (Double(index) + 0.5) / Double(Self.frameCount)
            guard let frame = try? await FrameGrabber.picture(at: url, isImage: false, time: position, maximumSize: 384) else { continue }
            pixels += Self.linearPixels(of: frame.value)
        }
        guard let statistics = LookStatistics(linearPixels: pixels) else { throw KadrError.cannotReadFrames }
        return LookAdvisor.propose(statistics: statistics, colorFormat: colorFormat, isCinematic: isCinematic)
    }

    private static let linear: [Float] = (0..<256).map { let v = Float($0) / 255; return v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }

    static func linearPixels(of image: CGImage) -> [SIMD3<Float>] {
        let bytes = image.pixels
        return stride(from: 0, to: bytes.count - 3, by: 8).map { SIMD3(linear[Int(bytes[$0 + 2])], linear[Int(bytes[$0 + 1])], linear[Int(bytes[$0])]) }
    }
}

/// Moving drawings are only played in the film; lists show them at rest.
actor DrawingPlayer {
    static func open(_ url: URL, maximumSize: Int) async -> DrawingPlayer? { nil }
    func frame(_ number: Int) -> Unchecked<CGImage>? { nil }
}

/// Cards in the list of looks: one small frame, graded by the renderer of the film. The window reads the result.
actor LookThumbnailer {
    /// By the number of a film of its own
    nonisolated(unsafe) private(set) static var snapshots: [Int32: RenderSnapshot] = [:]

    @MainActor static func keep(_ look: LookParameters, width: Double, height: Double) -> Int32 {
        var snapshot = RenderSnapshot()
        snapshot.look = look
        snapshot.lut = look.lutFileName.flatMap(LUTCache.shared.table)
        snapshot.segments = [RenderSnapshot.Segment(
            timeline: TimelineSegment(index: 0, clipID: UUID(), mediaID: UUID(), map: TimeMap(sourceStart: 0, sourceEnd: 1), start: 0, transition: ClipTransition(), isClipStart: true),
            trackID: 1, geometry: SourceGeometry(naturalWidth: width, naturalHeight: height), fitsWholeFrame: false, reframePath: [], cutout: Cutout(), backdrop: Backdrop(), color: nil, isLog: false)]
        // All cards share one number, so they also share one pipeline.
        snapshots[-1] = snapshot
        return -1
    }


    static let shared = LookThumbnailer()
    func render(_ image: Unchecked<CGImage>, look: LookParameters, width: Int = 288, height: Int = 192, cutout: Cutout = Cutout(), backdrop: Backdrop = Backdrop(), color: ClipColor? = nil, isLog: Bool = false) -> Unchecked<CGImage>? { nil }
}

/// Pictures go to the folder "Kadr" among the pictures of the user, films to the one among the films.
enum PhotoSaver {
    static func store(_ url: URL, isPicture: Bool = false) async -> String? {
        do {
            var url = url
            if isPicture {
                // The person looks for a cover by the name of the film.
                let named = url.deletingLastPathComponent().appendingPathComponent(AppFolders.fileName(await Session.shared.state.document.name) + ", klatka").appendingPathExtension("png")
                try? FileManager.default.removeItem(at: named)
                try FileManager.default.moveItem(at: url, to: named)
                url = named
            }
            _ = try await Host.ask("keepFile", ["file": url.path, "isPicture": isPicture])
            return nil
        } catch { return error.localizedDescription }
    }
}

// MARK: Only the sound of a recording

/// The picture is copied bit by bit. The sound is that of a film which holds nothing but this recording, whole and uncut: so an outside microphone, its drift and the treated voice come along by themselves.
enum PassthroughRemuxer {
    static func remux(item: MediaItem, voice: VoiceSettings, to url: URL) async throws {
        guard item.kind == .video else { throw KadrError.noVideoTrack }
        guard item.playable == item else { throw KadrError.missingFile(L.Browser.recorderSound(item.title)) }
        var item = item
        (item.pauseCuts, item.transcript) = ([], [])
        var film = ProjectDocument(name: item.title, recipe: .essay)
        (film.media, film.voice, film.audioClips, film.titles, film.captionsVisible, film.ends) = ([item.id: item], voice, [], [], false, nil)
        film.clips = [VideoClip(mediaID: item.id, sourceStart: 0, sourceEnd: item.duration)]
        let build = try await CompositionBuilder.build(film, requiresMastering: true)
        guard build.composition.tracks.contains(where: { $0.mediaType == .audio && !$0.plan.isEmpty }) else { throw KadrError.noAudioTrack }
        try? FileManager.default.removeItem(at: url)
        _ = try await withTaskCancellationHandler {
            try await Host.ask("remux", ["from": AppFolders.media.appendingPathComponent(item.fileName).path, "file": url.path, "duration": build.duration, "plan": try Plan(build).object])
        } onCancel: { Host.log("cancel-export") }
        try Task.checkCancellation()
    }
}
