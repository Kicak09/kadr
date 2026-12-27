import Foundation

/// A single pause in a recording: cut out, or brought back by hand.
struct SpokenPause: Sendable, Equatable, Hashable, Identifiable {
    var mediaID: UUID
    /// The silence that is or was taken out, in the time of the recording
    var span: TimeSpan
    var isCut: Bool
    var id: Double { span.start }
}

extension TimeSpan {
    func overlaps(_ other: TimeSpan) -> Bool { min(end, other.end) - max(start, other.start) > 0.01 }
}

extension MediaItem {
    /// Pauses that were cut and those that were brought back, in their order
    var pauses: [SpokenPause] {
        (pauseCuts.map { SpokenPause(mediaID: id, span: $0, isCut: true) } + (keptPauses ?? []).map { SpokenPause(mediaID: id, span: $0, isCut: false) }).sorted { $0.span.start < $1.span.start }
    }

    /// The cuts a new limit makes. A pause that somebody brought back is not among them.
    func newPauseCuts(_ found: [TimeSpan]) -> [TimeSpan] {
        found.filter { cut in !(keptPauses ?? []).contains { $0.overlaps(cut) } }
    }

    mutating func restorePause(_ span: TimeSpan) {
        let back = pauseCuts.filter { $0.overlaps(span) }
        guard !back.isEmpty else { return }
        pauseCuts.removeAll(where: back.contains)
        keptPauses = TimeSpan.union((keptPauses ?? []) + back)
    }

    mutating func cutPause(_ span: TimeSpan) {
        let again = (keptPauses ?? []).filter { $0.overlaps(span) }
        guard !again.isEmpty else { return }
        pauseCuts = TimeSpan.union(pauseCuts + again)
        let left = (keptPauses ?? []).filter { !again.contains($0) }
        keptPauses = left.isEmpty ? nil : left
    }
}

extension ProjectDocument {
    mutating func setPause(_ pause: SpokenPause, isCut: Bool) {
        editTimeline { document in
            if isCut { document.media[pause.mediaID]?.cutPause(pause.span) } else { document.media[pause.mediaID]?.restorePause(pause.span) }
        }
    }

    /// What a limit would cut out of the shots of the film, for every recording that was listened to
    func pauseCuts(speech: [UUID: [TimeSpan]], settings: PauseSettings) -> [UUID: [TimeSpan]] {
        speech.reduce(into: [:]) { result, entry in
            guard let item = media[entry.key] else { return }
            result[entry.key] = item.newPauseCuts(SilenceDetector.pauseCuts(speech: entry.value, duration: item.duration, settings: settings))
        }
    }

    /// How many of these cuts are seen in the film, and how many seconds they take out of the recordings
    func effect(of cuts: [UUID: [TimeSpan]]) -> (count: Int, seconds: Double) {
        var (count, seconds) = (0, 0.0)
        for (id, spans) in cuts {
            let shots = TimeSpan.union(clips.filter { $0.mediaID == id }.map(\.sourceRange))
            for span in spans {
                let seen = shots.reduce(0) { $0 + max(0, min($1.end, span.end) - max($1.start, span.start)) }
                if seen > 0.04 { (count, seconds) = (count + 1, seconds + seen) }
            }
        }
        return (count, seconds)
    }

    /// The pause that was taken out at a joint of the film. `nil` when nothing would come back there: the cut has another reason.
    func pause(atJoint time: Double, reach: Double = 0.05) -> SpokenPause? {
        let segments = edl.segments
        guard let index = segments.indices.dropFirst().min(by: { abs(segments[$0].start - time) < abs(segments[$1].start - time) }), abs(segments[index].start - time) <= reach else { return nil }
        let (left, right) = (segments[index - 1], segments[index])
        guard left.mediaID == right.mediaID, right.sourceStart > left.sourceEnd else { return nil }
        let gap = TimeSpan(start: left.sourceEnd, end: right.sourceStart)
        guard let span = media[left.mediaID]?.pauseCuts.first(where: { $0.overlaps(gap) }) else { return nil }
        let pause = SpokenPause(mediaID: left.mediaID, span: span, isCut: true)
        var copy = self
        copy.media[pause.mediaID]?.restorePause(span)
        return copy.edl.duration > edl.duration + 0.04 ? pause : nil
    }
}
