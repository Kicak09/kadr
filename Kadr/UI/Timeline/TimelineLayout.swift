import Foundation

enum TimelineSelection: Hashable, Sendable {
    case clip(UUID), overlay(UUID), title(UUID), audio(UUID), captions

    var isShot: Bool { if case .clip = self { true } else { false } }
}

enum TimelineLane: Int, CaseIterable, Identifiable {
    case titles, captions, effects, overlays, video, voice, narration, music, ambient, sfx
    var id: Int { rawValue }

    var baseHeight: CGFloat {
        switch self {
        case .video: 62
        case .overlays: 42
        case .voice: 38
        case .titles, .captions, .effects, .sfx, .narration: 30
        case .music, .ambient: 34
        }
    }

    /// Rows a track may be divided into where its elements lie over each other. Shots, words and voices never do.
    var mostLines: Int {
        switch self {
        case .titles, .overlays, .effects, .narration: 3
        case .music, .ambient, .sfx: 2
        case .captions, .video, .voice: 1
        }
    }

    var title: String {
        switch self {
        case .titles: L.Timeline.titles
        case .captions: L.Captions.title
        case .effects: L.Effects.track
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
        case .effects: "FX"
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
struct TimelineBar: Identifiable, Equatable {
    var id: UUID
    var lane: TimelineLane
    var selection: TimelineSelection
    var start: Double
    var end: Double
    var title: String
    /// Its part of the row, counted from above, where elements lie over each other
    var line = 0
    var lines = 1
}

extension Array where Element == TimelineBar {
    /// Elements of one track that overlap in time get rows of their own. One without a neighbour keeps the whole height.
    func stacked() -> [TimelineBar] {
        var result = self
        for lane in TimelineLane.allCases where lane.mostLines > 1 {
            var (group, ends): ([Int], [Double]) = ([], [])
            func close() { for index in group { result[index].lines = ends.count }; (group, ends) = ([], []) }
            for index in indices.filter({ self[$0].lane == lane }).sorted(by: { self[$0].start < self[$1].start }) {
                let bar = self[index]
                // Less than a frame is a meeting, not an overlap.
                if ends.allSatisfy({ $0 <= bar.start + 0.02 }) { close() }
                let line: Int
                if let free = ends.firstIndex(where: { $0 <= bar.start + 0.02 }) { line = free } else if ends.count < lane.mostLines {
                    line = ends.count
                    ends.append(bar.end)
                } else { line = ends.indices.min { ends[$0] < ends[$1] } ?? 0 }
                ends[line] = Swift.max(ends[line], bar.end)
                result[index].line = line
                group.append(index)
            }
            close()
        }
        return result
    }
}

/// Everything the timeline draws, made once for every change of the film. The playhead only moves above it.
struct TimelineContent {
    /// Tells one version from the next without comparing the films
    let revision: Int
    let document: ProjectDocument
    let edl: EditDecisionList
    let cues: [CaptionCue]
    let bars: [TimelineBar]
    let voice: [VoiceSpan]
    /// Pieces of every shot
    let pieces: [UUID: [TimelineSegment]]
    let overlays: [UUID: OverlayClip]
    let sounds: [UUID: AudioClip]
    /// Moments of the keyframes on the timeline
    let keys: [UUID: [Double]]
    /// Tracks with something in them, and the rows each of them needs
    let lines: [TimelineLane: Int]

    /// - Parameter soundLength: how long a sound lasts from its start to the end of its file
    init(revision: Int, document: ProjectDocument, edl: EditDecisionList, cues: [CaptionCue], soundLength: (AudioClip) -> Double) {
        (self.revision, self.document, self.edl, self.cues) = (revision, document, edl, cues)
        voice = edl.voiceSpans()
        let pieces = Dictionary(grouping: edl.segments, by: \.clipID)
        self.pieces = pieces
        overlays = Dictionary(document.overlays.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        sounds = Dictionary(document.audioClips.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let bars = document.timelineBars(pieces: pieces, length: edl.duration, soundLength: soundLength).stacked()
        self.bars = bars
        var keys: [UUID: [Double]] = [:]
        for clip in document.clips where !clip.transform.keys.isEmpty {
            keys[clip.id] = clip.transform.keys.compactMap { edl.timelineTime(of: SourcePosition(mediaID: clip.mediaID, clipID: clip.id, time: $0.time)) }
        }
        for clip in document.overlays where !clip.transform.keys.isEmpty { keys[clip.id] = clip.transform.keys.map { $0.time + clip.start } }
        for title in document.titles where !title.transform.keys.isEmpty { keys[title.id] = title.transform.keys.map { $0.time + title.start } }
        self.keys = keys
        // The picture, its voice and the row for photos are always there, everything else once it is used.
        var lines: [TimelineLane: Int] = [.video: 1, .overlays: 1, .voice: 1]
        if !cues.isEmpty { lines[.captions] = 1 }
        for bar in bars { lines[bar.lane] = max(lines[bar.lane] ?? 1, bar.lines) }
        self.lines = lines
    }
}

/// Time to points and back. The playhead stays in the middle and the film moves under it.
struct TimelineLayout: Equatable {
    struct Row: Equatable {
        var lane: TimelineLane
        var y: CGFloat
        var height: CGFloat
    }

    static let rulerHeight: CGFloat = 21
    static let gap: CGFloat = 1

    private(set) var size: CGSize
    private(set) var headerWidth: CGFloat
    private(set) var pointsPerSecond: Double
    var currentTime: Double
    /// Rows with something in them. An empty one would only take the height of the others.
    let rows: [Row]

    /// - Parameter lines: tracks that are shown, and the rows each of them is divided into
    init(size: CGSize, headerWidth: CGFloat, pointsPerSecond: Double, currentTime: Double, lines: [TimelineLane: Int]) {
        (self.size, self.headerWidth, self.pointsPerSecond, self.currentTime) = (size, headerWidth, pointsPerSecond, currentTime)
        let lanes = TimelineLane.allCases.filter { lines[$0] != nil }
        func wanted(_ lane: TimelineLane) -> CGFloat { lane.baseHeight * (1 + 0.5 * CGFloat((lines[lane] ?? 1) - 1)) }
        let free = size.height - Self.rulerHeight - Self.gap * CGFloat(lanes.count + 1)
        let film = lanes.contains(.video) ? TimelineLane.video.baseHeight : 0
        let others = lanes.reduce(0) { $0 + wanted($1) } - film
        // With plenty of room everything grows; without it the film gives up height first, down to a picture that can still be recognised.
        let isRoomy = free >= others + film
        let shot = isRoomy ? film : min(film, max(free - others, 46))
        let scale = isRoomy ? min(free / max(others + film, 1), 1.4) : min(max((free - shot) / max(others, 1), 0.5), 1)
        var y = Self.rulerHeight + Self.gap
        rows = lanes.map { lane in
            let height = lane == .video ? shot * (isRoomy ? scale : 1) : wanted(lane) * scale
            defer { y += height + Self.gap }
            return Row(lane: lane, y: y, height: height)
        }
    }

    var playheadX: CGFloat { headerWidth + (size.width - headerWidth) / 2 }
    var visible: TimeSpan { TimeSpan(start: time(at: headerWidth), end: time(at: size.width)) }

    func x(_ time: Double) -> CGFloat { playheadX + CGFloat((time - currentTime) * pointsPerSecond) }
    func time(at x: CGFloat) -> Double { currentTime + Double(x - playheadX) / pointsPerSecond }

    func at(_ time: Double) -> TimelineLayout {
        var layout = self
        layout.currentTime = time
        return layout
    }

    /// A piece of the timeline that is wider than the screen and stays the same while the playhead moves a little.
    /// It only has to be pushed to its place, and is drawn again a few times per screen of film.
    /// - Returns: the piece, and where its left edge stands now
    var window: (layout: TimelineLayout, x: CGFloat) {
        let area = max(1, size.width - headerWidth)
        let step = Double(area) / 2 / pointsPerSecond
        var layout = self
        layout.headerWidth = 0
        layout.size.width = area * 1.5 + 40
        layout.currentTime = (currentTime / step).rounded() * step
        return (layout, x(layout.currentTime) - layout.playheadX)
    }

    func row(_ lane: TimelineLane) -> (y: CGFloat, height: CGFloat) { rows.first { $0.lane == lane }.map { ($0.y, $0.height) } ?? (0, 0) }

    func rect(_ bar: TimelineBar) -> CGRect {
        let row = row(bar.lane)
        let height = (row.height - Self.gap * CGFloat(bar.lines - 1)) / CGFloat(bar.lines)
        return CGRect(x: x(bar.start), y: row.y + (height + Self.gap) * CGFloat(bar.line), width: max(4, CGFloat((bar.end - bar.start) * pointsPerSecond)), height: height)
    }
}

extension ProjectDocument {
    fileprivate func timelineBars(pieces: [UUID: [TimelineSegment]], length: Double, soundLength: (AudioClip) -> Double) -> [TimelineBar] {
        var bars: [TimelineBar] = clips.compactMap { clip in
            guard let own = pieces[clip.id], let first = own.first, let last = own.last else { return nil }
            return TimelineBar(id: clip.id, lane: .video, selection: .clip(clip.id), start: first.start, end: last.end, title: (clip.look == nil ? "" : "◐ ") + Self.label(media[clip.mediaID]?.title, clip.speed))
        }
        bars += overlays.map { clip in
            TimelineBar(id: clip.id, lane: clip.effect == nil ? .overlays : .effects, selection: .overlay(clip.id), start: clip.start, end: clip.end, title: clip.effect.map { L.Effects.name($0.kind) } ?? Self.label(shownName(of: clip), clip.speed))
        }
        bars += titles.map { TimelineBar(id: $0.id, lane: .titles, selection: .title($0.id), start: $0.start, end: $0.start + $0.duration, title: $0.text.replacingOccurrences(of: "\n", with: " / ")) }
        bars += audioClips.map { clip in
            let end = clip.duration.map { clip.start + $0 } ?? (clip.loops ? length : min(clip.start + soundLength(clip), max(length, clip.start + 0.1)))
            return TimelineBar(id: clip.id, lane: TimelineLane(clip.lane), selection: .audio(clip.id), start: clip.start, end: max(end, clip.start + 0.1), title: clip.asset.title)
        }
        return bars
    }

    /// Changed speed stands in front of the name, so it is visible on short clips too.
    private static func label(_ title: String?, _ speed: ClipSpeed) -> String {
        guard !speed.isNormal else { return title ?? "" }
        return (speed.curve.isEmpty ? ClipSpeed.text(speed.rate) : "∿") + "  " + (title ?? "")
    }
}
