import Foundation

/// A continuous piece of source video on the final timeline.
struct TimelineSegment: Sendable, Equatable {
    var index: Int
    var clipID: UUID
    var mediaID: UUID
    /// From local time to source time, with speed changes.
    var map: TimeMap
    /// Start on the timeline. During a transition it overlaps the previous segment.
    var start: Double
    var transition: ClipTransition
    var isClipStart: Bool
    /// Trimmed picture that is only seen inside of the transitions, in timeline seconds
    var head = 0.0
    var tail = 0.0

    /// What the shot keeps. The trimmed picture under a transition does not belong to it.
    var sourceStart: Double { head > 0 ? map.source(at: head) : map.sourceStart }
    var sourceEnd: Double { tail > 0 ? map.source(at: map.duration - tail) : map.sourceEnd }
    var duration: Double { map.duration }
    var end: Double { start + duration }
}

/// A continuous piece of the voice track, with J/L-cut offsets applied.
struct VoiceSpan: Sendable, Equatable {
    var clipID: UUID
    var mediaID: UUID
    var map: TimeMap
    var start: Double
    var fadeIn: Double
    var fadeOut: Double
    var volume: Double

    var sourceStart: Double { map.sourceStart }
    var sourceEnd: Double { map.sourceEnd }
    var duration: Double { map.duration }
    var end: Double { start + duration }
}

extension VoiceSpan {
    /// Divides the span where a separate recorder begins or stops.
    /// - Parameter recorder: part of the camera time in which the recorder was running
    func divided(by recorder: TimeSpan, hasCameraSound: Bool, overlap: Double = 0.04) -> [(span: VoiceSpan, usesRecorder: Bool)] {
        let from = min(max(0, map.time(ofSource: recorder.start)), duration)
        let to = min(max(0, map.time(ofSource: recorder.end)), duration)
        if from <= 0.001, to >= duration - 0.05 { return [(self, true)] }
        guard to - from > 0.3 else { return hasCameraSound ? [(self, false)] : [] }
        func part(_ a: Double, _ b: Double, _ fadeIn: Double, _ fadeOut: Double) -> VoiceSpan {
            var part = self
            (part.map, part.start, part.fadeIn, part.fadeOut) = (map.window(a, b), start + a, fadeIn, fadeOut)
            return part
        }
        let startsLate = from > overlap
        let stopsEarly = to < duration - overlap
        var parts = [(span: part(from, to, startsLate ? overlap : fadeIn, stopsEarly ? overlap : fadeOut), usesRecorder: true)]
        if hasCameraSound, startsLate { parts.insert((part(0, from + overlap, fadeIn, overlap), false), at: 0) }
        if hasCameraSound, stopsEarly { parts.append((part(to - overlap, duration, overlap, fadeOut), false)) }
        return parts
    }
}

struct SourcePosition: Codable, Sendable, Equatable {
    var mediaID: UUID
    var clipID: UUID
    var time: Double
}

/// Non-destructive edit: turns clips and cuts into segments and converts between time bases.
/// The words of a recording that stay, in order of time
private struct SpokenParts {
    private let spans: [TimeSpan]
    private let longest: Double

    init(_ words: [TranscriptWord]) {
        spans = words.filter { !$0.isCut }.map { TimeSpan(start: $0.start, end: $0.end) }.sorted { $0.start < $1.start }
        longest = spans.map(\.duration).max() ?? 0
    }

    func isHeard(in span: TimeSpan) -> Bool {
        var (low, high) = (0, spans.count)
        while low < high {
            let middle = (low + high) / 2
            if spans[middle].start >= span.start - longest { high = middle } else { low = middle + 1 }
        }
        while low < spans.count, spans[low].start < span.end {
            if min(spans[low].end, span.end) - max(spans[low].start, span.start) > 0.03 { return true }
            low += 1
        }
        return false
    }
}

/// Which pieces belong to a shot. It follows from the pieces, so two films are never compared by it.
private struct ShotIndex: Sendable, Equatable {
    private var pieces: [UUID: [Int]] = [:]

    init(_ segments: [TimelineSegment]) {
        for (place, segment) in segments.enumerated() { pieces[segment.clipID, default: []].append(place) }
    }

    subscript(_ clip: UUID) -> [Int] { pieces[clip] ?? [] }
    func contains(_ clip: UUID) -> Bool { pieces[clip] != nil }
    static func == (_: ShotIndex, _: ShotIndex) -> Bool { true }
}

struct EditDecisionList: Sendable, Equatable {
    /// Leftovers shorter than this would only flicker.
    static let minimumSegment = 0.08
    /// The rest of two shortened pauses with nothing said in it is a flash, not a shot.
    static let minimumSilentPiece = 0.3
    /// Click-free fade at hard audio cuts.
    static let declick = 0.010

    let segments: [TimelineSegment]
    let duration: Double
    private let shots: ShotIndex
    private let clips: [VideoClip]
    private let mediaDurations: [UUID: Double]
    /// Recordings in which nobody speaks
    private let places: Set<UUID>
    /// Recordings whose recorder runs faster or slower: every piece has its own offset
    private let drifting: Set<UUID>

    /// - Parameter usesHandles: transitions first use the picture that was trimmed away, so the film loses nothing
    init(clips: [VideoClip], media: [UUID: MediaItem], usesHandles: Bool = true) {
        var result: [TimelineSegment] = []
        // Many shots of one recording share its cuts, which take a walk through every word.
        var cuts: [UUID: [TimeSpan]] = [:]
        var spoken: [UUID: SpokenParts] = [:]
        for clip in clips {
            guard let item = media[clip.mediaID] else { continue }
            let removed = cuts[clip.mediaID] ?? TimeSpan.union(item.effectiveCuts)
            cuts[clip.mediaID] = removed
            let pieces = clip.sourceRange.subtracting(joined: removed)
            let kept = pieces.enumerated().filter { index, span in
                guard span.duration >= Self.minimumSegment else { return false }
                guard span.duration < Self.minimumSilentPiece, index > 0, index < pieces.count - 1, !item.transcript.isEmpty else { return true }
                let words = spoken[clip.mediaID] ?? SpokenParts(item.transcript)
                spoken[clip.mediaID] = words
                return words.isHeard(in: span)
            }.map(\.element)
            for (offset, span) in kept.enumerated() {
                var transition = ClipTransition(kind: .cut, duration: 0)
                var start = result.last?.end ?? 0
                var head = 0.0
                var map = clip.speed.map(span, in: clip.sourceRange)
                if offset == 0, let previous = result.last, clip.transition.kind != .cut {
                    // Leave the previous segment its own head transition, plus some still image.
                    let room = max(0, (previous.duration - previous.transition.duration) * 0.9)
                    let own = map.duration
                    if usesHandles, clip.transition.duration >= 0.06, let before = clips.first(where: { $0.id == previous.clipID }), before.speed.curve.isEmpty, clip.speed.curve.isEmpty {
                        // The picture is often a few frames shorter than the sound, so the very end stays out of it.
                        let spare = (media[previous.mediaID]?.duration ?? 0) - 0.1 - previous.sourceEnd
                        let half = clip.transition.duration / 2
                        // The other shot has to be long enough to lie below it.
                        let tail = min(half, max(0, spare / previous.map.tailRate), map.duration * 0.45)
                        head = min(half, span.start / map.headRate, room)
                        if tail < 0.06 { result[result.count - 1].tail = 0 } else {
                            result[result.count - 1].map = previous.map.window(0, previous.duration + tail)
                            result[result.count - 1].tail = tail
                            start += tail
                        }
                        if head < 0.06 { head = 0 } else { map = map.window(-head, map.duration) }
                    }
                    // What is missing comes out of the shots themselves.
                    let tail = result[result.count - 1].tail
                    let available = head + tail + max(0, min(room - head, own * 0.45 - tail))
                    let length = min(clip.transition.duration, available)
                    if length >= 0.06 {
                        transition = ClipTransition(kind: clip.transition.kind, duration: length)
                        start -= length
                    }
                }
                result.append(TimelineSegment(
                    index: result.count, clipID: clip.id, mediaID: clip.mediaID,
                    map: map, start: start,
                    transition: transition, isClipStart: offset == 0, head: head))
            }
        }
        segments = result
        shots = ShotIndex(result)
        duration = result.last?.end ?? 0
        self.clips = clips
        mediaDurations = media.mapValues(\.duration)
        places = Set(media.values.filter { !$0.isVoice }.map(\.id))
        drifting = Set(media.values.filter { ($0.externalAudio?.drift ?? 0) != 0 }.map(\.id))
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
        return SourcePosition(mediaID: segment.mediaID, clipID: segment.clipID, time: segment.map.source(at: offset))
    }

    /// Timeline time of a source moment. A moment that was cut out maps to the next kept frame.
    func timelineTime(of position: SourcePosition) -> Double? {
        let sameClip = shots[position.clipID].map { segments[$0] }
        let candidates = sameClip.isEmpty ? segments.filter { $0.mediaID == position.mediaID } : sameClip
        for segment in candidates {
            if position.time < segment.sourceStart { return segment.start + max(0, segment.map.time(ofSource: position.time)) }
            if position.time < segment.sourceEnd { return segment.start + segment.map.time(ofSource: position.time) }
        }
        return candidates.last.map { $0.start + min($0.duration, max($0.duration - $0.tail, $0.map.time(ofSource: position.time))) }
    }

    /// Timeline time of a source moment, `nil` when it is cut out.
    /// - Parameter before: the film before the edit. Another shot that already showed the moment there is not its new place.
    func keptTime(of position: SourcePosition, before: EditDecisionList? = nil) -> Double? {
        func shows(_ segment: TimelineSegment) -> Bool { segment.mediaID == position.mediaID && position.time >= segment.map.sourceStart && position.time < segment.map.sourceEnd }
        // Nearly always its own shot still shows it. Only without that are all the others looked through.
        let own = shots[position.clipID].first { shows(segments[$0]) }
        let place = own ?? segments.indices.first { index in
            guard shows(segments[index]) else { return false }
            guard let before else { return true }
            return !before.shots[segments[index].clipID].contains { shows(before.segments[$0]) }
        }
        return place.map { segments[$0].start + segments[$0].map.time(ofSource: position.time) }
    }

    /// Where the film goes on after a cut: in the same shot, or in the next one that is left. `nil` when the shot was gone before.
    func place(after position: SourcePosition, in before: EditDecisionList) -> Double? {
        if shots.contains(position.clipID) { return timelineTime(of: position) }
        guard let gone = before.shots[position.clipID].last.map({ before.segments[$0].start }) else { return nil }
        let next = before.segments.first { segment in segment.start > gone && shots.contains(segment.clipID) }
        return next.flatMap { next in shots[next.clipID].first.map { segments[$0].start } } ?? duration
    }

    /// Keeps an item attached to the picture it was placed on after the edit has changed.
    func remap(_ time: Double, to other: EditDecisionList) -> Double {
        guard let position = source(at: time) else {
            // After the end of the film: keep the distance to the end.
            return max(0, time - duration + other.duration)
        }
        if let kept = other.keptTime(of: position, before: self) { return kept }
        return other.place(after: position, in: self) ?? min(time, other.duration)
    }

    // MARK: Voice

    func voiceSpans() -> [VoiceSpan] {
        var spans: [VoiceSpan] = []
        let clipsByID = Dictionary(clips.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        /// The sound of a place goes on under the whole transition. A voice ends where its shot was cut.
        func goesOn(_ side: Int, into index: Int) -> Bool {
            guard segments.indices.contains(index), index > 0, segments[index].transition.kind != .cut, (clipsByID[segments[index].clipID]?.audioOffset ?? 0) == 0 else { return false }
            return places.contains(segments[side].mediaID)
        }
        for (index, segment) in segments.enumerated() {
            let clip = clipsByID[segment.clipID]
            // Only the picture uses what was trimmed away.
            let head = goesOn(index, into: index) ? 0 : segment.head
            let tail = goesOn(index, into: index + 1) ? 0 : segment.tail
            var span = VoiceSpan(clipID: segment.clipID, mediaID: segment.mediaID,
                                 map: head > 0 || tail > 0 ? segment.map.window(head, segment.duration - tail) : segment.map,
                                 start: segment.start + head, fadeIn: Self.declick, fadeOut: Self.declick,
                                 volume: clip?.volume ?? 1)
            if let last = spans.indices.last {
                var (fadeOut, fadeIn) = (Self.declick, Self.declick)
                if segment.transition.kind != .cut {
                    let before = segments[index - 1]
                    // Each side fades over what the other one shows without its handle.
                    fadeOut = max(Self.declick * 3, spans[last].end - segment.start - (goesOn(index - 1, into: index) ? 0 : segment.head))
                    fadeIn = max(Self.declick * 3, before.end - (goesOn(index, into: index) ? 0 : before.tail) - span.start)
                }
                let continues = spans[last].mediaID == span.mediaID && abs(spans[last].sourceEnd - span.sourceStart) < 0.0005 && abs(spans[last].end - span.start) < 0.0005
                    // Two stretched pieces do not meet in the same wave.
                    && spans[last].map.isRealTime && span.map.isRealTime && !drifting.contains(span.mediaID) && spans[last].volume == span.volume && (clip?.audioOffset ?? 0) == 0
                // A split shot is still one recording: no dip in the middle of a word.
                if continues { (fadeOut, fadeIn) = (0, 0) }
                span.fadeIn = fadeIn
                spans[last].fadeOut = fadeOut
                if segment.isClipStart, let offset = clip?.audioOffset, offset != 0 {
                    let shift = clampedOffset(offset, previous: spans[last], next: span)
                    spans[last].map = spans[last].map.window(0, spans[last].duration + shift)
                    span.map = span.map.window(shift, span.duration)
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
            return -min(-offset, next.sourceStart / next.map.headRate, previous.duration * 0.8)
        }
        // L-cut: the previous voice needs later source material, the next one gets shorter.
        let handle = max(0, (mediaDurations[previous.mediaID] ?? 0) - previous.sourceEnd)
        return min(offset, handle / previous.map.tailRate, next.duration * 0.8)
    }

    // MARK: Captions

    /// Words that survived the edit, in timeline time.
    func captionWords(media: [UUID: MediaItem]) -> [CaptionWord] {
        var spoken: [UUID: SpokenWords] = [:]
        return segments.flatMap { segment -> [CaptionWord] in
            guard let transcript = media[segment.mediaID]?.transcript else { return [] }
            let words = spoken[segment.mediaID] ?? SpokenWords(transcript)
            spoken[segment.mediaID] = words
            return words.within(segment.sourceStart, segment.sourceEnd).map { word in
                let start = segment.start + max(0, segment.map.time(ofSource: word.start))
                let end = segment.start + min(segment.duration, segment.map.time(ofSource: word.end))
                return CaptionWord(id: word.id, text: word.text, start: start, end: max(end, start + 0.04),
                                   isEmphasized: word.isEmphasized)
            }
        }
    }

    /// The words of a recording that are written, ready to be looked up by time
    private struct SpokenWords {
        private let words: [TranscriptWord]
        private let middles: [Double]
        private let isInOrder: Bool

        init(_ transcript: [TranscriptWord]) {
            words = transcript.filter { !$0.isCut && $0.isHidden != true }
            let middles = words.map { ($0.start + $0.end) / 2 }
            self.middles = middles
            isInOrder = !zip(middles, middles.dropFirst()).contains { $0 > $1 }
        }

        func within(_ start: Double, _ end: Double) -> [TranscriptWord] {
            guard isInOrder else { return words.indices.filter { middles[$0] >= start && middles[$0] < end }.map { words[$0] } }
            /// The first word that does not lie before this moment
            func first(from time: Double) -> Int {
                var (low, high) = (0, middles.count)
                while low < high {
                    let middle = (low + high) / 2
                    if middles[middle] < time { low = middle + 1 } else { high = middle }
                }
                return low
            }
            let from = first(from: start)
            return Array(words[from..<max(from, first(from: end))])
        }
    }
}

/// The cuts of the last few states of a film. One edit asks for those before and after it many times, and each answer takes a walk through all shots.
///
/// States of one film share their shots and recordings in memory, so asking whether they are the same costs next to nothing.
final class CutMemo: @unchecked Sendable {
    static let shared = CutMemo()

    private struct Known {
        var clips: [VideoClip]
        var media: [UUID: MediaItem]
        var usesHandles: Bool
        var edl: EditDecisionList
    }

    private let lock = NSLock()
    /// The newest stand at the end.
    private var known: [Known] = []
    private var count = 0
    /// How many lists had to be worked out
    var made: Int { lock.withLock { count } }

    func edl(clips: [VideoClip], media: [UUID: MediaItem], usesHandles: Bool) -> EditDecisionList {
        func isSame(_ state: Known) -> Bool { state.usesHandles == usesHandles && state.clips == clips && state.media == media }
        if let state = lock.withLock({ known }).last(where: isSame) { return state.edl }
        let edl = EditDecisionList(clips: clips, media: media, usesHandles: usesHandles)
        lock.withLock {
            count += 1
            known.append(Known(clips: clips, media: media, usesHandles: usesHandles, edl: edl))
            if known.count > 4 { known.removeFirst() }
        }
        return edl
    }
}

/// What follows from the cuts of a film: worked out once per change and handed on.
struct CutFilm: Sendable {
    var edl: EditDecisionList
    var cues: [CaptionCue]
}

extension CutFilm {
    init(_ document: ProjectDocument) {
        let edl = document.edl
        self.init(edl: edl, cues: document.captionsVisible ? document.captionCues(using: edl) : [])
    }
}
