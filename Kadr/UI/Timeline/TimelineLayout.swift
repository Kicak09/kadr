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

    /// What the track holds, beside its name
    var symbol: String {
        switch self {
        case .titles: "textformat"
        case .captions: "captions.bubble"
        case .effects: "drop"
        case .overlays: "square.on.square"
        case .video: "film"
        case .voice: "waveform"
        case .narration: "mic"
        case .music: "music.note"
        case .ambient: "leaf"
        case .sfx: "speaker.wave.2"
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

    /// The same while something is in the hand: nothing changes its row, and what is carried only steps aside where its row is taken.
    /// - Parameter rows: where everything stood when the finger came down
    func stacked(keeping rows: [UUID: Int], moving: Set<UUID>) -> [TimelineBar] {
        var result = self
        for lane in TimelineLane.allCases where lane.mostLines > 1 {
            let own = indices.filter { self[$0].lane == lane }
            var placed = own.filter { rows[self[$0].id] != nil && !moving.contains(self[$0].id) }
            for index in placed { result[index].line = rows[self[index].id] ?? 0 }
            let others = own.filter { !placed.contains($0) }
            for index in others {
                let bar = self[index]
                let near = placed.filter { self[$0].start < bar.end - 0.02 && self[$0].end > bar.start + 0.02 }
                let taken = Set(near.map { result[$0].line })
                let wanted = rows[bar.id] ?? 0
                let free = (0..<lane.mostLines).first { !taken.contains($0) }
                result[index].line = taken.contains(wanted) ? free ?? wanted : wanted
                placed.append(index)
            }
            result.divide(own)
        }
        return result
    }

    /// Gives everything that hangs together in time the same number of rows.
    private mutating func divide(_ own: [Int]) {
        var (group, end): ([Int], Double) = ([], -.infinity)
        func close(_ bars: inout [TimelineBar]) {
            let lines = (group.map { bars[$0].line }.max() ?? 0) + 1
            for index in group { bars[index].lines = lines }
            group = []
        }
        for index in own.sorted(by: { self[$0].start < self[$1].start }) {
            if end <= self[index].start + 0.02 { close(&self) }
            group.append(index)
            end = Swift.max(end, self[index].end)
        }
        close(&self)
    }
}

/// Everything the timeline draws, made once for every change of the film. The playhead only moves above it.
struct TimelineContent {
    /// Tells one version from the next without comparing the films
    var revision: Int
    let document: ProjectDocument
    let edl: EditDecisionList
    let cues: [CaptionCue]
    private(set) var bars: [TimelineBar]
    let voice: [VoiceSpan]
    /// Pieces of every shot
    let pieces: [UUID: [TimelineSegment]]
    let overlays: [UUID: OverlayClip]
    let sounds: [UUID: AudioClip]
    /// Moments of the keyframes on the timeline
    let keys: [UUID: [Double]]
    /// Tracks with something in them, and the rows each of them needs
    private(set) var lines: [TimelineLane: Int]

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
        lines = [.video: 1, .overlays: 1, .voice: 1]
        if !cues.isEmpty { lines[.captions] = 1 }
        countLines()
    }

    private mutating func countLines() {
        for bar in bars { lines[bar.lane] = max(lines[bar.lane] ?? 1, bar.lines) }
    }

    /// As long as something is in the hand
    func holding(_ rows: [UUID: Int], moving: Set<UUID>) -> TimelineContent {
        var content = self
        content.bars = bars.stacked(keeping: rows, moving: moving)
        content.countLines()
        return content
    }
}

/// Only what is seen on the timeline. Two equal ones are the same picture, so nothing has to be drawn again.
struct TimelineDrawing: Equatable {
    private struct Insert: Equatable {
        var mediaID: UUID
        var map: TimeMap
        var start: Double
        var duration: Double
        var isEffect: Bool
        var isGraphic: Bool
        var needsLight: Bool
        var isInk: Bool?
        var tint: RGBAColor?
        var colors: ElementColors?
        var chart: ChartSpec?
        var writing: InkDrawing?
    }

    private struct Sound: Equatable {
        var asset: AudioAssetRef
        var sourceStart: Double
        var loops: Bool
    }

    private let bars: [TimelineBar]
    private let lines: [TimelineLane: Int]
    private let segments: [TimelineSegment]
    private let voice: [VoiceSpan]
    private let cues: [CaptionCue]
    private let keys: [UUID: [Double]]
    private let inserts: [Insert]
    private let sounds: [UUID: Sound]
    private let markers: [TimelineMarker]
    private let chapters: [Double]
    private let off: Set<String>
    private let media: [UUID: MediaItem]

    init(_ content: TimelineContent) {
        let film = content.document
        (bars, lines, segments, cues, keys) = (content.bars, content.lines, content.edl.segments, content.cues, content.keys)
        voice = content.voice.map { span in
            var span = span
            (span.volume, span.fadeIn, span.fadeOut) = (0, 0, 0)
            return span
        }
        inserts = film.overlays.map { clip in
            Insert(mediaID: clip.mediaID, map: clip.map, start: clip.start, duration: clip.duration, isEffect: clip.effect != nil, isGraphic: clip.isGraphic == true,
                   needsLight: clip.blend == .multiply, isInk: clip.isInk, tint: clip.tint, colors: clip.colors, chart: clip.chart, writing: clip.writing)
        }
        sounds = content.sounds.mapValues { Sound(asset: $0.asset, sourceStart: $0.sourceStart, loops: $0.loops) }
        markers = film.markers
        chapters = film.titles.filter { $0.isChapter == true }.map(\.start)
        off = film.lanes?.off ?? []
        // Names and words stand in the bars and in the captions.
        media = film.media.mapValues { item in
            var item = item
            (item.title, item.transcript, item.reframePath) = ("", [], [])
            (item.pauseCuts, item.joinCuts, item.keptSilences, item.keptPauses) = ([], nil, nil, nil)
            return item
        }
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
    static let header: CGFloat = 80
    /// Lowest row that a finger still finds, also where a track is divided
    static let leastRow: CGFloat = 22
    /// A picture that can still be recognised
    private static let leastFilm: CGFloat = 46

    private(set) var size: CGSize
    private(set) var headerWidth: CGFloat
    private(set) var pointsPerSecond: Double
    var currentTime: Double
    /// Rows with something in them. An empty one would only take the height of the others.
    let rows: [Row]
    /// Height of everything, which can be more than there is room for
    let wholeHeight: CGFloat
    /// How far the rows are pushed up
    let scroll: CGFloat

    /// - Parameters:
    ///   - lines: tracks that are shown, and the rows each of them is divided into
    ///   - scroll: wanted push; it ends where the last row is seen
    init(size: CGSize, headerWidth: CGFloat, pointsPerSecond: Double, currentTime: Double, lines: [TimelineLane: Int], scroll: CGFloat = 0) {
        (self.size, self.headerWidth, self.pointsPerSecond, self.currentTime) = (size, headerWidth, pointsPerSecond, currentTime)
        let lanes = TimelineLane.allCases.filter { lines[$0] != nil }
        func least(_ lane: TimelineLane) -> CGFloat {
            let count = CGFloat(lines[lane] ?? 1)
            return Self.leastRow * count + Self.gap * (count - 1)
        }
        func wanted(_ lane: TimelineLane) -> CGFloat { max(least(lane), lane.baseHeight * (1 + 0.5 * CGFloat((lines[lane] ?? 1) - 1))) }
        let free = size.height - Self.rulerHeight - Self.gap * CGFloat(lanes.count + 1)
        let film = lanes.contains(.video) ? TimelineLane.video.baseHeight : 0
        let others = lanes.reduce(0) { $0 + wanted($1) } - film
        // With plenty of room everything grows; without it the film gives up height first, down to a picture that can still be recognised.
        let isRoomy = free >= others + film
        let shot = isRoomy ? film : min(film, max(free - others, Self.leastFilm))
        func height(_ lane: TimelineLane, _ scale: CGFloat) -> CGFloat { max(least(lane), wanted(lane) * scale) }
        var scale = isRoomy ? min(free / max(others + film, 1), 1.4) : 1
        if !isRoomy {
            // Rows that are as low as they may be leave the rest of the saving to the others.
            var (low, high): (CGFloat, CGFloat) = (0, 1)
            for _ in 0..<12 {
                let middle = (low + high) / 2
                let sum = lanes.reduce(shot) { $1 == .video ? $0 : $0 + height($1, middle) }
                if sum <= free { low = middle } else { high = middle }
            }
            scale = low
        }
        var y = Self.rulerHeight + Self.gap
        var made: [Row] = []
        for lane in lanes {
            let own = lane == .video ? shot * (isRoomy ? scale : 1) : height(lane, scale)
            made.append(Row(lane: lane, y: y, height: own))
            y += own + Self.gap
        }
        let push = min(max(0, scroll), max(0, y - size.height))
        (wholeHeight, self.scroll) = (y, push)
        rows = push == 0 ? made : made.map { Row(lane: $0.lane, y: $0.y - push, height: $0.height) }
    }

    /// How far the rows can be pushed up; less than a point is not worth a movement
    var overflow: CGFloat { wholeHeight - size.height > 1 ? wholeHeight - size.height : 0 }

    /// The push at which a bar is seen whole
    func scroll(showing bar: TimelineBar) -> CGFloat {
        let rect = rect(bar)
        let top = Self.rulerHeight + Self.gap
        if rect.minY < top { return max(0, scroll - (top - rect.minY)) }
        return rect.maxY > size.height ? min(overflow, scroll + rect.maxY - size.height + Self.gap) : scroll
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
