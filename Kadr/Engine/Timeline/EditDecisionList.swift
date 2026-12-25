import Foundation

/// A continuous piece of source video on the final timeline.
struct TimelineSegment: Sendable, Equatable {
    var index: Int
    var clipID: UUID
    var mediaID: UUID
    var sourceStart: Double
    var sourceEnd: Double
    /// Start on the timeline. During a transition it overlaps the previous segment.
    var start: Double
    var transition: ClipTransition
    var isClipStart: Bool

    var duration: Double { sourceEnd - sourceStart }
    var end: Double { start + duration }
}

/// A continuous piece of the voice track, with J/L-cut offsets applied.
struct VoiceSpan: Sendable, Equatable {
    var clipID: UUID
    var mediaID: UUID
    var sourceStart: Double
    var sourceEnd: Double
    var start: Double
    var fadeIn: Double
    var fadeOut: Double
    var volume: Double

    var duration: Double { sourceEnd - sourceStart }
    var end: Double { start + duration }
}

struct SourcePosition: Sendable, Equatable {
    var mediaID: UUID
    var clipID: UUID
    var time: Double
}

/// Non-destructive edit: turns clips and cuts into segments and converts between time bases.
struct EditDecisionList: Sendable, Equatable {
    /// Leftovers shorter than this would only flicker.
    static let minimumSegment = 0.08
    /// Click-free fade at hard audio cuts.
    static let declick = 0.010

    let segments: [TimelineSegment]
    let duration: Double
    private let clips: [VideoClip]
    private let mediaDurations: [UUID: Double]

    init(clips: [VideoClip], media: [UUID: MediaItem]) {
        var result: [TimelineSegment] = []
        for clip in clips {
            guard let item = media[clip.mediaID] else { continue }
            let kept = TimeSpan(start: clip.sourceStart, end: clip.sourceEnd)
                .subtracting(item.effectiveCuts)
                .filter { $0.duration >= Self.minimumSegment }
            for (offset, span) in kept.enumerated() {
                var transition = ClipTransition(kind: .cut, duration: 0)
                var start = result.last?.end ?? 0
                if offset == 0, let previous = result.last, clip.transition.kind != .cut {
                    // Leave the previous segment its own head transition, plus some still image.
                    let available = min((previous.duration - previous.transition.duration) * 0.9, span.duration * 0.45)
                    let length = min(clip.transition.duration, available)
                    if length >= 0.06 {
                        transition = ClipTransition(kind: clip.transition.kind, duration: length)
                        start -= length
                    }
                }
                result.append(TimelineSegment(
                    index: result.count, clipID: clip.id, mediaID: clip.mediaID,
                    sourceStart: span.start, sourceEnd: span.end, start: start,
                    transition: transition, isClipStart: offset == 0))
            }
        }
        segments = result
        duration = result.last?.end ?? 0
        self.clips = clips
        mediaDurations = media.mapValues(\.duration)
    }

    // MARK: Conversions

    /// The segment on screen. In a transition this is the incoming one.
    func segment(at time: Double) -> TimelineSegment? {
        guard !segments.isEmpty else { return nil }
        var low = 0
        var high = segments.count - 1
        while low < high {
            let middle = (low + high + 1) / 2
            if segments[middle].start <= time { low = middle } else { high = middle - 1 }
        }
        let found = segments[low]
        return time < found.end + 1e-6 ? found : nil
    }

    func source(at time: Double) -> SourcePosition? {
        guard let segment = segment(at: min(max(time, 0), duration)) else { return nil }
        let offset = min(max(0, time - segment.start), segment.duration)
        return SourcePosition(mediaID: segment.mediaID, clipID: segment.clipID, time: segment.sourceStart + offset)
    }

    /// Timeline time of a source moment. A moment that was cut out maps to the next kept frame.
    func timelineTime(of position: SourcePosition) -> Double? {
        let sameClip = segments.filter { $0.clipID == position.clipID }
        let candidates = sameClip.isEmpty ? segments.filter { $0.mediaID == position.mediaID } : sameClip
        for segment in candidates {
            if position.time < segment.sourceStart { return segment.start }
            if position.time < segment.sourceEnd { return segment.start + position.time - segment.sourceStart }
        }
        return candidates.last?.end
    }

    /// Keeps an item attached to the picture it was placed on after the edit has changed.
    func remap(_ time: Double, to other: EditDecisionList) -> Double {
        guard let position = source(at: time) else {
            // After the end of the film: keep the distance to the end.
            return max(0, time - duration + other.duration)
        }
        return other.timelineTime(of: position) ?? min(time, other.duration)
    }

    // MARK: Voice

    func voiceSpans() -> [VoiceSpan] {
        var spans: [VoiceSpan] = []
        let clipsByID = Dictionary(clips.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        for segment in segments {
            let clip = clipsByID[segment.clipID]
            let fade = segment.transition.kind == .cut ? Self.declick : segment.transition.duration
            var span = VoiceSpan(clipID: segment.clipID, mediaID: segment.mediaID,
                                 sourceStart: segment.sourceStart, sourceEnd: segment.sourceEnd,
                                 start: segment.start, fadeIn: fade, fadeOut: Self.declick,
                                 volume: clip?.volume ?? 1)
            if let last = spans.indices.last {
                spans[last].fadeOut = fade
                if segment.isClipStart, let offset = clip?.audioOffset, offset != 0 {
                    let shift = clampedOffset(offset, previous: spans[last], next: span)
                    spans[last].sourceEnd += shift
                    span.sourceStart += shift
                    span.start += shift
                }
            }
            spans.append(span)
        }
        return spans
    }

    private func clampedOffset(_ offset: Double, previous: VoiceSpan, next: VoiceSpan) -> Double {
        if offset < 0 {
            // J-cut: the next voice needs earlier source material, the previous one gets shorter.
            return -min(-offset, next.sourceStart, previous.duration * 0.8)
        }
        // L-cut: the previous voice needs later source material, the next one gets shorter.
        let handle = max(0, (mediaDurations[previous.mediaID] ?? 0) - previous.sourceEnd)
        return min(offset, handle, next.duration * 0.8)
    }

    // MARK: Captions

    /// Words that survived the edit, in timeline time.
    func captionWords(media: [UUID: MediaItem]) -> [CaptionWord] {
        segments.flatMap { segment -> [CaptionWord] in
            guard let transcript = media[segment.mediaID]?.transcript else { return [] }
            return transcript.compactMap { word in
                let middle = (word.start + word.end) / 2
                guard !word.isCut, middle >= segment.sourceStart, middle < segment.sourceEnd else { return nil }
                let start = segment.start + max(0, word.start - segment.sourceStart)
                let end = segment.start + min(segment.duration, word.end - segment.sourceStart)
                return CaptionWord(id: word.id, text: word.text, start: start, end: max(end, start + 0.04),
                                   isEmphasized: word.isEmphasized)
            }
        }
    }
}
