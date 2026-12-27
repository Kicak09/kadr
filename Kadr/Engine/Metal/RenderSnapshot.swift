import Foundation

/// Immutable description of everything a frame needs. Built on the main actor, read on the render queue.
struct RenderSnapshot: Sendable {
    struct Segment: Sendable {
        var timeline: TimelineSegment
        var trackID: Int32
        var geometry: SourceGeometry
        var fitsWholeFrame: Bool
        var reframePath: [ReframeKey]
        var transform = TransformTrack()
        var cutout = Cutout()
        var backdrop = Backdrop()
        var backdropURL: URL?
        var stabilizer: StabilizedPath?
        var color: ClipColor?
        /// Instead of the look of the film
        var look: LookParameters?
        var lut: CubeLUT?
        var isLog = false

        /// Canvas position to texture position: once for the visible area, and once with the steadied sampling.
        struct Placement {
            var frame: FrameTransform
            var uv: Affine2D
            var steady: Affine2D
            var texture: Affine2D { uv.then(steady) }
        }

        func placement(at time: Double, aspect: Double, region: CGRect = CGRect(x: 0, y: 0, width: 1, height: 1), motion: MotionEvaluator, showsOriginal: Bool = false) -> Placement {
            let local = max(0, time - timeline.start)
            let source = timeline.map.source(at: local)
            let frame = showsOriginal ? FrameTransform.identity : transform.value(at: source)
            let zoom = showsOriginal ? 1 : motion.zoom(segmentIndex: timeline.index, local: local, duration: timeline.duration)
            let uv = geometry.textureTransform(aspect: aspect * region.width / region.height, fits: fitsWholeFrame, zoom: zoom,
                                               focus: MotionEvaluator.focus(in: reframePath, at: source))
            // Canvas point -> point inside the region left for the main track -> texture.
            let placed = frame.matrix(aspect: aspect).inverse
                .then(.translation(-region.minX, -region.minY)).then(.scale(1 / region.width, 1 / region.height)).then(uv)
            return Placement(frame: frame, uv: placed, steady: showsOriginal ? .identity : stabilizer?.texture(at: source) ?? .identity)
        }
    }

    struct Overlay: Sendable {
        var clip: OverlayClip
        /// `nil` for images
        var trackID: Int32?
        var imageURL: URL?
        var geometry: SourceGeometry
        var appliesLook: Bool
        var isLog = false
    }

    struct Text: Sendable {
        var cue: CaptionCue
        var style: CaptionStyle
        var transform = TransformTrack()
        var loop = ElementLoop.none
        var countsUp = false
        /// The drawing on which the words are written
        var card: UUID?
    }

    var segments: [Segment] = []
    var overlays: [Overlay] = []
    var captions: [CaptionCue] = []
    var captionStyle = CaptionStyle()
    /// Captions that need no automatic shade
    var clearCaptions: Set<UUID> = []
    /// Colour of the soft patch behind texts
    var shade: RGBAColor?
    var captionTransform = TransformTrack()
    var titles: [Text] = []
    var look = LookParameters.neutral
    var lut: CubeLUT?
    var motion = MotionEvaluator(settings: MotionSettings())
    var aspect = AspectPreset.reels
    /// Shows the untouched source (hold "Przed").
    var showsOriginal = false
    /// Before/after border, 0...1
    var compareSplit: Double?
    /// Finer person masks, too slow for playback
    var isFinal = false
    var ends = FilmEnds()
    var duration = 0.0

    func activeSegments(at time: Double) -> [Segment] {
        guard !segments.isEmpty else { return [] }
        var low = 0
        var high = segments.count - 1
        while low < high {
            let middle = (low + high + 1) / 2
            if segments[middle].timeline.start <= time { low = middle } else { high = middle - 1 }
        }
        let current = segments[low]
        if low > 0, current.timeline.transition.kind != .cut, time < segments[low - 1].timeline.end {
            return [segments[low - 1], current]
        }
        return [current]
    }

    /// All visible text, back to front.
    func texts(at time: Double) -> [Text] {
        var result = titles.filter { time >= $0.cue.start && time < $0.cue.end }
        var low = 0
        var high = captions.count
        while low < high {
            let middle = (low + high) / 2
            if captions[middle].end <= time { low = middle + 1 } else { high = middle }
        }
        if low < captions.count, captions[low].start <= time {
            var style = captionStyle
            if clearCaptions.contains(captions[low].id) { style.backing = nil }
            result.append(Text(cue: captions[low], style: style, transform: captionTransform))
        }
        return result
    }
}
