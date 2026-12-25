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
    }

    struct Overlay: Sendable {
        var clip: OverlayClip
        /// `nil` for images
        var trackID: Int32?
        var imageURL: URL?
        var geometry: SourceGeometry
        var appliesLook: Bool
    }

    struct Text: Sendable {
        var cue: CaptionCue
        var style: CaptionStyle
        var transform = TransformTrack()
    }

    var segments: [Segment] = []
    var overlays: [Overlay] = []
    var captions: [CaptionCue] = []
    var captionStyle = CaptionStyle()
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
            result.append(Text(cue: captions[low], style: captionStyle))
        }
        return result
    }
}
