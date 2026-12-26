import CoreGraphics
import Foundation

enum TimelineLane: Int, CaseIterable, Identifiable {
    case titles, captions, overlays, video, voice, narration, music, ambient, sfx
    var id: Int { rawValue }

    var baseHeight: CGFloat {
        switch self {
        case .video: 56
        case .overlays: 36
        case .voice: 36
        case .titles, .captions, .sfx, .narration: 23
        case .music, .ambient: 27
        }
    }

    var title: String {
        switch self {
        case .titles: L.Timeline.titles
        case .captions: L.Captions.title
        case .overlays: L.Timeline.overlays
        case .video: L.Timeline.video
        case .voice: L.Audio.voice
        case .narration: L.Audio.narration
        case .music: L.Timeline.music
        case .ambient: L.Timeline.ambient
        case .sfx: L.Timeline.sfx
        }
    }

    /// Track number, as on every editing desk: text, video, audio.
    var code: String {
        switch self {
        case .titles: "T1"
        case .captions: "T2"
        case .overlays: "V2"
        case .video: "V1"
        case .voice: "A1"
        case .narration: "A2"
        case .music: "A3"
        case .ambient: "A4"
        case .sfx: "A5"
        }
    }

    init(_ lane: AudioLane) {
        self = switch lane {
        case .music: .music
        case .ambient: .ambient
        case .sfx: .sfx
        case .narration: .narration
        }
    }
}

/// A selectable bar on the timeline.
struct TimelineBar: Identifiable {
    var id: UUID
    var lane: TimelineLane
    var selection: TimelineSelection
    var start: Double
    var end: Double
    var title: String
}

/// Time to points and back. The playhead stays in the middle and the film moves under it.
struct TimelineLayout {
    static let rulerHeight: CGFloat = 21
    static let gap: CGFloat = 1

    var size: CGSize
    var headerWidth: CGFloat
    var pointsPerSecond: Double
    var currentTime: Double

    var playheadX: CGFloat { headerWidth + (size.width - headerWidth) / 2 }
    var visible: TimeSpan { TimeSpan(start: time(at: headerWidth), end: time(at: size.width)) }

    func x(_ time: Double) -> CGFloat { playheadX + CGFloat((time - currentTime) * pointsPerSecond) }
    func time(at x: CGFloat) -> Double { currentTime + Double(x - playheadX) / pointsPerSecond }

    private var heightScale: CGFloat {
        let total = TimelineLane.allCases.reduce(0) { $0 + $1.baseHeight }
        let free = size.height - Self.rulerHeight - Self.gap * CGFloat(TimelineLane.allCases.count + 1)
        return min(max(free / total, 0.62), 1.35)
    }

    func rows() -> [(lane: TimelineLane, y: CGFloat, height: CGFloat)] {
        var y = Self.rulerHeight + Self.gap
        return TimelineLane.allCases.map { lane in
            let height = lane.baseHeight * heightScale
            defer { y += height + Self.gap }
            return (lane, y, height)
        }
    }

    func row(_ lane: TimelineLane) -> (y: CGFloat, height: CGFloat) {
        let row = rows()[lane.rawValue]
        return (row.y, row.height)
    }

    func rect(_ bar: TimelineBar) -> CGRect {
        let row = row(bar.lane)
        return CGRect(x: x(bar.start), y: row.y, width: max(4, CGFloat((bar.end - bar.start) * pointsPerSecond)), height: row.height)
    }
}

extension ProjectDocument {
    func timelineBars(edl: EditDecisionList, audioLength: (AudioClip) -> Double) -> [TimelineBar] {
        var bars: [TimelineBar] = clips.compactMap { clip in
            let pieces = edl.segments.filter { $0.clipID == clip.id }
            guard let first = pieces.first, let last = pieces.last else { return nil }
            return TimelineBar(id: clip.id, lane: .video, selection: .clip(clip.id), start: first.start, end: last.end, title: Self.label(media[clip.mediaID]?.title, clip.speed))
        }
        bars += overlays.map { TimelineBar(id: $0.id, lane: .overlays, selection: .overlay($0.id), start: $0.start, end: $0.end, title: Self.label(media[$0.mediaID]?.title, $0.speed)) }
        bars += titles.map { TimelineBar(id: $0.id, lane: .titles, selection: .title($0.id), start: $0.start, end: $0.start + $0.duration, title: $0.text.replacingOccurrences(of: "\n", with: " / ")) }
        bars += audioClips.map { clip in
            let length = audioLength(clip)
            let end = clip.duration.map { clip.start + $0 } ?? (clip.loops ? edl.duration : min(clip.start + length, max(edl.duration, clip.start + 0.1)))
            return TimelineBar(id: clip.id, lane: TimelineLane(clip.lane), selection: .audio(clip.id), start: clip.start, end: max(end, clip.start + 0.1), title: clip.asset.title)
        }
        return bars
    }

    /// Changed speed stands in front of the name, so it is visible on short clips too.
    private static func label(_ title: String?, _ speed: ClipSpeed) -> String {
        guard !speed.isNormal else { return title ?? "" }
        return (speed.curve.isEmpty ? SpeedSlider.text(speed.rate) : "∿") + "  " + (title ?? "")
    }
}
