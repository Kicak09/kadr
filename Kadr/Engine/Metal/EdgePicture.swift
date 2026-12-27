import AVFoundation
import CoreVideo

/// Frames of a recording while its edge is trimmed: much sooner there than new tracks, and with the crop, the place and the colours of the shot.
actor EdgePictures {
    static let shared = EdgePictures()

    private var pipeline: RenderPipeline?
    /// Opening a recording takes longer than one of its frames. The ones used last stand at the end.
    private var generators: [(url: URL, generator: Unchecked<AVAssetImageGenerator>)] = []

    /// - Parameters:
    ///   - time: in the recording
    ///   - tolerance: seconds by which the frame may miss the moment
    func picture(of mediaID: UUID, at time: Double, in film: ProjectDocument, lut: CubeLUT?, tolerance: Double) async -> Unchecked<CVPixelBuffer>? {
        guard let context = MetalContext.shared, let item = film.media[mediaID], item.kind == .video, !item.isMissing else { return nil }
        let generator = generator(AppFolders.media.appendingPathComponent(item.fileName))
        guard let raw = try? await Self.frame(generator, at: max(0, time), tolerance: tolerance), !Task.isCancelled else { return nil }
        let image = item.isLog == true ? AppleLog.converted(raw.value) ?? raw.value : raw.value
        let (width, height) = (film.aspect.canvasWidth / 4 * 2, film.aspect.canvasHeight / 4 * 2)
        guard let source = LookThumbnailer.buffer(width: image.width, height: image.height), let output = LookThumbnailer.buffer(width: width, height: height) else { return nil }
        LookThumbnailer.withCanvas(source) { $0.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height)) }
        do {
            let pipeline = try self.pipeline ?? RenderPipeline(context: context)
            self.pipeline = pipeline
            let snapshot = Self.snapshot(of: item, at: time, in: film, lut: lut, width: image.width, height: image.height)
            try pipeline.render(snapshot: snapshot, time: 0, frameIndex: 1, output: output) { _ in source }
        } catch { return nil }
        return Unchecked(output)
    }

    /// One shot that begins with this frame and looks like the one it belongs to. An insert is shown whole.
    static func snapshot(of item: MediaItem, at time: Double, in film: ProjectDocument, lut: CubeLUT?, width: Int, height: Int) -> RenderSnapshot {
        func distance(_ clip: VideoClip) -> Double { max(clip.sourceStart - time, time - clip.sourceEnd, 0) }
        let clip = film.clips.filter { $0.mediaID == item.id }.min { distance($0) < distance($1) }
        var geometry = SourceGeometry(naturalWidth: Double(width), naturalHeight: Double(height))
        geometry.crop = clip?.crop
        geometry.isMirrored = clip?.isMirrored == true
        var segment = RenderSnapshot.Segment(
            timeline: TimelineSegment(index: 0, clipID: clip?.id ?? item.id, mediaID: item.id, map: TimeMap(sourceStart: time, sourceEnd: time + 1), start: 0, transition: ClipTransition(), isClipStart: true),
            trackID: 1, geometry: geometry, fitsWholeFrame: clip?.fitsWholeFrame ?? true, reframePath: clip?.crop == nil ? item.reframePath : [])
        var snapshot = RenderSnapshot()
        if let clip {
            segment.transform = clip.transform
            segment.color = clip.color
            segment.look = clip.look?.scaled(clip.lookIntensity ?? 1)
            segment.lut = clip.look?.lutFileName.flatMap { LUTCache.shared.table($0) }
            snapshot.look = film.look.scaled(film.lookIntensity)
            snapshot.lut = lut
        }
        snapshot.segments = [segment]
        snapshot.aspect = film.aspect
        snapshot.duration = 1
        return snapshot
    }

    private func generator(_ url: URL) -> Unchecked<AVAssetImageGenerator> {
        if let index = generators.firstIndex(where: { $0.url == url }) {
            let known = generators.remove(at: index)
            generators.append(known)
            return known.generator
        }
        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 960, height: 960)
        generators.append((url, Unchecked(generator)))
        if generators.count > 3 { generators.removeFirst() }
        return generators[generators.count - 1].generator
    }

    private nonisolated static func frame(_ generator: Unchecked<AVAssetImageGenerator>, at time: Double, tolerance: Double) async throws -> Unchecked<CGImage> {
        let room = CMTime(seconds: tolerance, preferredTimescale: 600)
        generator.value.requestedTimeToleranceBefore = room
        generator.value.requestedTimeToleranceAfter = room
        return Unchecked(try await generator.value.image(at: CMTime(seconds: time, preferredTimescale: 600)).image)
    }
}
