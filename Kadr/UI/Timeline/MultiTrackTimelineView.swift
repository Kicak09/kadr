import SwiftUI

struct MultiTrackTimelineView: View {
    @Environment(AppState.self) private var state
    private let cache = TimelineMediaCache.shared
    @State private var pinchStart = 60.0
    @AppStorage("usesPencil") private var usesPencil = false
    @State private var drag: DragState?
    @State private var scrub: Scrub?
    @State private var lift: Lifted?
    @State private var popup: Popup?
    /// How far the rows are pushed up, when the film has more tracks than there is room for
    @State private var scroll: CGFloat = 0
    /// The push at which a finger began to move the rows
    @State private var scrollStart: CGFloat?
    /// Moves the film on while a finger holds something at the edge of the screen
    @State private var scroller: Task<Void, Never>?
    @Environment(\.accessibilityVoiceOverEnabled) private var isVoiceOverOn

    /// A shot in the hand on its way to a new place. The whole film is in view meanwhile.
    private struct Lifted {
        var id: UUID
        var from: Int
        var to: Int
        var point: CGPoint
    }

    /// What lies beside a cut that was tapped, or an element or empty place that was held
    private struct Popup: Identifiable {
        enum Kind { case transition(UUID), pause(SpokenPause), words(Set<UUID>, of: UUID), element, empty }
        var id = UUID()
        var kind: Kind
        var place: CGRect
    }

    /// The film below a moving finger. A class, because no view has to be made anew for it.
    private final class Scrub {
        var time: Double
        var last: CGFloat = 0
        init(time: Double) { self.time = time }
    }

    /// An element or an edge below the finger
    private struct DragState {
        enum Kind { case move, trimStart, trimEnd }
        var kind: Kind
        var bar: TimelineBar
        var startTime: Double
        var gesture: EditGesture
        /// Moments it holds on to, in the film before the gesture: its cuts do not move away while the finger moves.
        var targets: [Double] = []
        /// The one it holds on to now
        var target: Double?
        /// Beside a transition the bar reaches further than the shot; what snaps is the shot itself.
        var handle = 0.0
        /// Rows do not get lower again before the finger is up.
        var lines: [TimelineLane: Int]
        /// Where everything stood, and what is carried: no two bars change places below the finger.
        var rows: [UUID: Int]
        var moving: Set<UUID>
        /// The strip does not come or go meanwhile.
        var hasStrip: Bool
        var last: CGFloat = 0
        /// Seconds the film has moved on below the finger
        var scroll = 0.0
        /// Where the finger is, and how wide the timeline is
        var place: CGFloat = 0
        var width: CGFloat = 0
        var isPencil = false
        /// Picked up by a long press; it has not moved yet.
        var isHeld = false
        var isTrimming: Bool { kind != .move }
    }

    /// Nothing here reads the playhead: while the film runs only the views inside of `AtPlayhead` are made anew.
    var body: some View {
        VStack(spacing: 0) {
            if state.isPicking { PickBar() } else { CameraBar() }
            GeometryReader { proxy in
                let content = held(state.timelineContent)
                let still = still(content)
                let hasStrip = drag?.hasStrip ?? needsStrip(content, proxy.size.width)
                let size = CGSize(width: proxy.size.width, height: max(0, proxy.size.height - (hasStrip ? FilmStrip.low : 0)))
                let layout = layout(size, content, still)
                let now = { layout.at(still ?? state.preview.currentTime) }
                VStack(spacing: 0) {
                    ZStack(alignment: .topLeading) {
                        AtPlayhead(still: still) { time in
                            MovingTracks(content: content, layout: layout.at(time), selection: state.selection, picked: state.picked, cache: cache)
                        }
                        if content.document.overlays.isEmpty, layout.row(.overlays).y > TimelineLayout.rulerHeight { overlaysHint(layout) }
                        if lift == nil { Playhead().offset(x: layout.playheadX - 6) }
                        TimelineGestureSurface(
                            onTap: { tap($0, now(), content) },
                            onPan: { phase, isPencil in pan(phase, isPencil, now(), content) },
                            onPinch: { scale, isStart in
                                if isStart { pinchStart = pointsPerSecond }
                                state.setTimelineZoom(pinchStart * scale)
                            },
                            onLift: { phase in lift(phase, now(), content) })
                        if let lift { liftedShot(lift, layout, content.bars) }
                        if let drag { bubble(drag, layout, content.bars) }
                        TimelineHeaders(layout: layout)
                        if layout.overflow > 0 { scrollMark(layout) }
                        if isVoiceOverOn { AtPlayhead(still: still) { time in spokenBars(content.bars, layout.at(time)) } }
                    }
                    .frame(width: size.width, height: size.height)
                    .clipped()
                    // What was chosen or added elsewhere is seen at once.
                    .onChange(of: state.selection) { _, chosen in show(chosen, layout, content) }
                    .popover(item: $popup, attachmentAnchor: .rect(.rect(popup?.place ?? .zero)), arrowEdge: .bottom) { popup in
                        switch popup.kind {
                        case .transition(let id): transition(id)
                        case .pause(let pause): actions { cutPause(pause) }
                        case .words(let ids, let media): actions { cutWords(ids, media) }
                        case .element: actions { ElementActions { self.popup = nil } }
                        case .empty: actions { PlaceActions { self.popup = nil } }
                        }
                    }
                    .accessibilityElement(children: .contain)
                    .accessibilityLabel(L.Bar.timeline)
                    if hasStrip { FilmStrip() }
                }
            }
        }
    }

    private func held(_ content: TimelineContent) -> TimelineContent {
        drag.map { content.holding($0.rows, moving: $0.moving) } ?? content
    }

    /// The strip shows the way through a long film. At "Całość" and nearer everything is on the timeline itself.
    private func needsStrip(_ content: TimelineContent, _ width: CGFloat) -> Bool {
        let length = content.edl.duration * pointsPerSecond
        return length > max(Double(width - TimelineLayout.header) / 2, 2 * state.fittingRoom + 1)
    }

    private func show(_ chosen: TimelineSelection?, _ layout: TimelineLayout, _ content: TimelineContent) {
        guard layout.overflow > 0, drag == nil, let bar = content.bars.first(where: { $0.selection == chosen }) else { return }
        scroll = layout.scroll(showing: bar)
    }

    /// There is more above or below.
    private func scrollMark(_ layout: TimelineLayout) -> some View {
        let top = TimelineLayout.rulerHeight + 2
        let room = layout.size.height - top - 2
        let part = max(20, room * layout.size.height / layout.wholeHeight)
        let place = top + (room - part) * layout.scroll / layout.overflow
        return Capsule().fill(StudioTheme.secondary.opacity(0.7)).frame(width: 4, height: part)
            .offset(x: layout.size.width - 7, y: place)
            .allowsHitTesting(false).accessibilityHidden(true)
    }

    private var pointsPerSecond: Double { state.pointsPerSecond }

    /// Where the film stands while something is in the hand; otherwise it follows the playhead.
    private func still(_ content: TimelineContent) -> Double? {
        lift != nil ? content.edl.duration / 2 : drag.map { $0.startTime + $0.scroll }
    }

    private func layout(_ size: CGSize, _ content: TimelineContent, _ still: Double?) -> TimelineLayout {
        // A shot in the hand sees all the places it can go to.
        let zoom = lift == nil ? pointsPerSecond : min(pointsPerSecond, Double(size.width - TimelineLayout.header - 60) / max(content.edl.duration, 0.1))
        let lines = content.lines.merging(drag?.lines ?? [:]) { max($0, $1) }
        return TimelineLayout(size: size, headerWidth: TimelineLayout.header, pointsPerSecond: zoom, currentTime: still ?? 0, lines: lines, scroll: scroll)
    }

    private func overlaysHint(_ layout: TimelineLayout) -> some View {
        let row = layout.row(.overlays)
        return Text(L.Timeline.overlaysLong + ". " + L.Timeline.overlaysHint).font(StudioTheme.ui(11)).foregroundStyle(StudioTheme.secondary.opacity(0.7)).lineLimit(1)
            .frame(width: max(0, layout.size.width - layout.headerWidth - 24), height: row.height, alignment: .leading)
            .offset(x: layout.headerWidth + 12, y: row.y)
            .allowsHitTesting(false).accessibilityHidden(true)
    }

    // MARK: VoiceOver

    /// The bars are drawn, so VoiceOver gets an element for each one, and the ruler moves the film.
    private func spokenBars(_ bars: [TimelineBar], _ layout: TimelineLayout) -> some View {
        ZStack(alignment: .topLeading) {
            Color.clear.frame(width: layout.size.width, height: TimelineLayout.rulerHeight)
                .accessibilityElement()
                .accessibilityLabel(L.Bar.timeline)
                .accessibilityValue(TimeFormat.short(state.preview.currentTime))
                .accessibilityAdjustableAction { state.preview.seek(to: state.preview.currentTime + ($0 == .increment ? 1 : -1)) }
            ForEach(bars.filter { $0.end > layout.visible.start && $0.start < layout.visible.end }) { bar in
                let rect = layout.rect(bar)
                Color.clear.frame(width: max(30, rect.width), height: rect.height).offset(x: rect.minX, y: rect.minY)
                    .accessibilityElement()
                    .accessibilityLabel("\(bar.lane.title): \(bar.title)")
                    .accessibilityValue(L.Timeline.position(TimeFormat.short(bar.start), TimeFormat.short(bar.end)))
                    .accessibilityAddTraits(bar.selection == state.selection ? [.isButton, .isSelected] : .isButton)
                    .accessibilityAction { state.selection = bar.selection; state.preview.seek(to: bar.start) }
                    .accessibilityAction(named: L.Timeline.moveLeft) { nudge(bar, by: -1) }
                    .accessibilityAction(named: L.Timeline.moveRight) { nudge(bar, by: 1) }
                    .accessibilityAction(named: L.Common.delete) { state.selection = bar.selection; state.deleteSelection() }
            }
        }
        .allowsHitTesting(false)
    }

    /// A shot changes places, everything else moves by half a second.
    private func nudge(_ bar: TimelineBar, by step: Int) {
        if case .clip(let id) = bar.selection { state.moveClip(id, by: step); return }
        state.edit { Self.place(bar, at: max(0, bar.start + Double(step) * 0.5), in: &$0) }
    }

    // MARK: Moving a shot

    private func lift(_ phase: TimelineGestureSurface.Lift, _ layout: TimelineLayout, _ content: TimelineContent) {
        let bars = content.bars
        switch phase {
        case .began(let point):
            guard point.x > layout.headerWidth, point.y > TimelineLayout.rulerHeight else { return }
            if state.isPicking, bar(at: point, layout, bars) == nil { return }
            guard let bar = bars.first(where: { $0.lane == .video && layout.rect($0).contains(point) }) else { return hold(point, layout, content) }
            guard !state.isPicking, !state.document.isLocked(bar.lane.code), state.document.clips.count > 1, let index = state.document.clips.firstIndex(where: { $0.id == bar.id }) else { return }
            state.preview.pause()
            state.selection = bar.selection
            lift = Lifted(id: bar.id, from: index, to: index, point: point)
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        case .moved(let point):
            if var drag {
                let way = point.x - drag.last
                if drag.isHeld, abs(way) < 8 { return }
                drag.isHeld = false
                drag.place = point.x
                self.drag = drag
                apply(way)
                return
            }
            guard var current = lift else { return }
            // Its place is behind every other shot whose middle lies to the left of the finger.
            let others = bars.filter { $0.lane == .video && $0.id != current.id }
            let place = others.filter { layout.x(($0.start + $0.end) / 2) < point.x }.count
            if place != current.to { UISelectionFeedbackGenerator().selectionChanged() }
            (current.to, current.point) = (place, point)
            lift = current
        case .ended:
            if let drag {
                if drag.isHeld, !state.isPicking { popup = Popup(kind: .element, place: layout.rect(drag.bar).intersection(CGRect(origin: .zero, size: layout.size))) }
                finishDrag()
            }
            if let lift, lift.to != lift.from { state.moveClip(lift.id, to: lift.to) }
            lift = nil
        case .cancelled:
            lift = nil
            if drag != nil { finishDrag() }
        }
    }

    /// Any insert, title or sound can be picked up at once, without choosing it first. Let go in the same place, it shows what can be done with it.
    private func hold(_ point: CGPoint, _ layout: TimelineLayout, _ content: TimelineContent) {
        guard let bar = bar(at: point, layout, content.bars) else {
            let captions = layout.row(.captions)
            if point.y >= captions.y, point.y < captions.y + captions.height { return }
            state.preview.pause()
            popup = Popup(kind: .empty, place: CGRect(x: point.x - 1, y: point.y - 1, width: 2, height: 2))
            return
        }
        if case .clip = bar.selection { return }
        state.preview.pause()
        if state.isPicking { if !state.picked.contains(bar.id) { state.togglePick(bar.id) } } else { state.selection = bar.selection }
        begin(.move, bar, at: point.x, layout, content)
        drag?.last = point.x
        drag?.isHeld = true
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }

    private func actions(@ViewBuilder _ content: () -> some View) -> some View {
        VStack(spacing: 6) { content() }
            .padding(12).frame(width: 290).background(StudioTheme.panel).environment(state)
            .presentationCompactAdaptation(.popover)
    }

    /// How long it is now, or where it begins, beside the finger
    @ViewBuilder private func bubble(_ drag: DragState, _ layout: TimelineLayout, _ bars: [TimelineBar]) -> some View {
        if !drag.isHeld, let bar = bars.first(where: { $0.id == drag.bar.id }) {
            let rect = layout.rect(bar)
            let text = drag.isTrimming ? TimeFormat.decimal(bar.end - bar.start) + " s" : TimeFormat.short(bar.start)
            Text(text).font(StudioTheme.number(13)).foregroundStyle(StudioTheme.background)
                .padding(.horizontal, 8).frame(height: 26)
                .background(StudioTheme.accent, in: RoundedRectangle(cornerRadius: StudioTheme.radius))
                .offset(x: min(max(drag.place - 30, layout.headerWidth + 4), layout.size.width - 76), y: max(0, rect.minY - 30))
                .allowsHitTesting(false)
        }
    }

    @ViewBuilder private func liftedShot(_ lift: Lifted, _ layout: TimelineLayout, _ bars: [TimelineBar]) -> some View {
        let row = layout.row(.video)
        let others = bars.filter { $0.lane == .video && $0.id != lift.id }.sorted { $0.start < $1.start }
        let edge = lift.to == lift.from ? nil : lift.to < others.count ? others[lift.to].start : others.last?.end
        if let edge {
            StudioTheme.accent.frame(width: 4, height: row.height + 12).offset(x: layout.x(edge) - 2, y: row.y - 6).allowsHitTesting(false)
        }
        Text("\(lift.from + 1) → \(lift.to + 1)").font(StudioTheme.number(13)).foregroundStyle(StudioTheme.background)
            .padding(.horizontal, 10).frame(height: 30)
            .background(StudioTheme.accent, in: RoundedRectangle(cornerRadius: StudioTheme.radius))
            .offset(x: min(lift.point.x - 30, layout.size.width - 80), y: max(0, row.y - 40))
            .allowsHitTesting(false)
    }

    // MARK: Gestures

    private func bar(at point: CGPoint, _ layout: TimelineLayout, _ bars: [TimelineBar]) -> TimelineBar? {
        // The selected bar wins, then short bars get a wider target.
        let hits = self.bars(at: point, layout, bars)
        return hits.first { $0.selection == state.selection } ?? hits.last
    }

    private func bars(at point: CGPoint, _ layout: TimelineLayout, _ bars: [TimelineBar]) -> [TimelineBar] {
        let bars = bars.filter { !state.document.isLocked($0.lane.code) }
        func hits(_ height: CGFloat) -> [TimelineBar] {
            bars.filter { bar in
                let rect = layout.rect(bar)
                return rect.insetBy(dx: -max(0, (30 - rect.width) / 2), dy: -max(1, (height - rect.height) / 2)).contains(point)
            }
        }
        // First what lies under the finger, then what lies next to it, the nearest last.
        let exact = hits(0)
        return exact.isEmpty ? hits(38).sorted { abs(layout.rect($0).midY - point.y) > abs(layout.rect($1).midY - point.y) } : exact
    }

    private func tap(_ point: CGPoint, _ layout: TimelineLayout, _ content: TimelineContent) {
        let bars = content.bars
        guard point.x > layout.headerWidth else { return }
        if point.y < TimelineLayout.rulerHeight {
            state.preview.seek(to: layout.time(at: point.x))
            return
        }
        if state.isPicking {
            if let bar = self.bars(at: point, layout, bars).last { state.togglePick(bar.id) }
            return
        }
        let captions = layout.row(.captions)
        if point.y >= captions.y, point.y < captions.y + captions.height {
            let time = layout.time(at: point.x)
            if let cue = state.captionCues.first(where: { time >= $0.start && time < $0.end }) {
                state.preview.seek(to: cue.start)
                state.selection = .captions
            }
            return
        }
        if let joint = joint(at: point, layout) ?? seam(at: point, layout) {
            state.preview.pause()
            popup = joint
            return
        }
        // Bars can lie on each other: every further tap chooses the one below, the last one lets go.
        let hits = self.bars(at: point, layout, bars)
        let place = hits.lastIndex { $0.selection == state.selection }
        let chosen = place.map { $0 > 0 ? hits[$0 - 1] : nil } ?? hits.last
        state.selection = chosen?.selection
        // The film goes to what was tapped, so it can be seen and changed at once.
        guard let chosen else { return }
        state.reveal(TimeSpan(start: chosen.start, end: chosen.end), atRest: chosen.lane == .titles || chosen.lane == .overlays, tapped: chosen.lane == .sfx ? nil : layout.time(at: point.x))
    }

    /// The cut under the finger. Between short shots a tap means the shots.
    private func joint(at point: CGPoint, _ layout: TimelineLayout) -> Popup? {
        let row = layout.row(.video)
        guard point.y >= row.y, point.y < row.y + row.height, !state.document.isLocked(TimelineLane.video.code) else { return nil }
        let starts = state.edl.segments.filter(\.isClipStart)
        for (index, segment) in starts.enumerated().dropFirst() {
            let before = starts[index - 1]
            let end = index + 1 < starts.count ? starts[index + 1].start : state.edl.duration
            let x = layout.x(segment.start + segment.transition.duration / 2)
            guard abs(point.x - x) < 11, x - layout.x(before.start) > 50, layout.x(end) - x > 40 else { continue }
            return Popup(kind: .transition(segment.clipID), place: CGRect(x: x - 11, y: row.y, width: 22, height: row.height))
        }
        return nil
    }

    /// The red line under the finger: a pause or words that were cut out of a shot. Where lines stand close together a tap means the shot.
    private func seam(at point: CGPoint, _ layout: TimelineLayout) -> Popup? {
        let row = layout.row(.video)
        guard point.y >= row.y, point.y < row.y + row.height, !state.document.isLocked(TimelineLane.video.code) else { return nil }
        let segments = state.edl.segments
        let seams = segments.indices.dropFirst().filter { !segments[$0].isClipStart }
        func way(_ index: Int) -> CGFloat { abs(layout.x(segments[index].start) - point.x) }
        guard let index = seams.min(by: { way($0) < way($1) }), way(index) < 11, seams.allSatisfy({ $0 == index || way($0) > 22 }) else { return nil }
        let place = CGRect(x: layout.x(segments[index].start) - 11, y: row.y, width: 22, height: row.height)
        if let pause = state.pause(atJoint: segments[index].start) { return Popup(kind: .pause(pause), place: place) }
        let gap = TimeSpan(start: segments[index - 1].sourceEnd, end: segments[index].sourceStart)
        let words = state.document.media[segments[index].mediaID]?.transcript.filter { $0.isCut && TimeSpan(start: $0.start, end: $0.end).overlaps(gap) } ?? []
        return words.isEmpty ? nil : Popup(kind: .words(Set(words.map(\.id)), of: segments[index].mediaID), place: place)
    }

    @ViewBuilder private func cutPause(_ pause: SpokenPause) -> some View {
        cutActions(L.Timeline.pauseHere(TimeFormat.decimal(pause.span.duration))) { state.listen(to: pause) } restore: { state.restorePause(pause) }
    }

    @ViewBuilder private func cutWords(_ ids: Set<UUID>, _ media: UUID) -> some View {
        let words = state.document.media[media]?.transcript.filter { ids.contains($0.id) } ?? []
        cutActions(L.Timeline.wordsHere(words.map(\.text).joined(separator: " "))) { if let first = words.first { state.listen(to: first, of: media) } } restore: { state.setWordsCut(false, ids, in: media) }
    }

    /// Listening leaves the choice open, so that it can be made with the sound still in the ear.
    @ViewBuilder private func cutActions(_ name: String, listen: @escaping () -> Void, restore: @escaping () -> Void) -> some View {
        Text(name).font(StudioTheme.ui(13)).foregroundStyle(StudioTheme.text).lineLimit(3).frame(maxWidth: .infinity, alignment: .leading)
        HStack(spacing: 6) {
            Button(action: listen) { Label(L.Timeline.listen, systemImage: "ear").frame(maxWidth: .infinity) }.buttonStyle(.studio)
            Button { popup = nil; restore() } label: { Label(L.Timeline.bringBack, systemImage: "arrow.uturn.backward").frame(maxWidth: .infinity) }.buttonStyle(.studioPrimary)
        }
    }

    @ViewBuilder private func transition(_ id: UUID) -> some View {
        if let index = state.document.clips.firstIndex(where: { $0.id == id }) {
            VStack(alignment: .leading, spacing: 4) { TransitionRows(clip: state.document.clips[index], index: index) }
                .padding(12).frame(width: 300).background(StudioTheme.panel).environment(state)
                .presentationCompactAdaptation(.popover)
        }
    }

    private func pan(_ phase: TimelineGestureSurface.Phase, _ isPencil: Bool, _ layout: TimelineLayout, _ content: TimelineContent) {
        switch phase {
        case .began(let point, let isUpright):
            if isUpright, layout.overflow > 0 { scrollStart = layout.scroll; return }
            state.preview.pause()
            if isPencil, !usesPencil { usesPencil = true }
            if let (kind, bar) = grip(at: point, layout, content.bars) {
                begin(kind, bar, at: point.x, layout, content)
                drag?.isPencil = isPencil
            } else { scrub = Scrub(time: state.preview.currentTime) }
        case .moved(let way, let place):
            let x = way.x
            if let scrollStart {
                scroll = min(max(0, scrollStart - way.y), layout.overflow)
            } else if let scrub {
                scrub.time = min(max(0, scrub.time - Double(x - scrub.last) / pointsPerSecond * (isPencil ? 0.25 : 1)), state.preview.duration)
                scrub.last = x
                if isPencil {
                    let rate = Double(max(1, state.document.frameRate))
                    state.preview.seek(to: (scrub.time * rate).rounded() / rate)
                } else {
                    // The further out, the more film passes below one point, and the less a few frames matter.
                    state.preview.scrub(to: scrub.time, tolerance: min(6 / pointsPerSecond, 0.25))
                }
            } else {
                drag?.place = place
                apply(x)
            }
        case .ended:
            if scrollStart != nil { scrollStart = nil; return }
            if scrub != nil { state.preview.seek(to: state.preview.currentTime) }
            scrub = nil
            if drag != nil { finishDrag() }
        }
    }

    private func begin(_ kind: DragState.Kind, _ bar: TimelineBar, at x: CGFloat, _ layout: TimelineLayout, _ content: TimelineContent) {
        state.isDragging = true
        var new = DragState(kind: kind, bar: bar, startTime: state.preview.currentTime, gesture: EditGesture(state.document), lines: content.lines,
                            rows: Dictionary(content.bars.map { ($0.id, $0.line) }, uniquingKeysWith: { first, _ in first }),
                            moving: state.isPicking ? state.picked : [bar.id], hasStrip: needsStrip(content, layout.size.width))
        (new.place, new.width) = (x, layout.size.width)
        let film = content.document
        // The visible cut lies in the middle of a transition.
        let cuts = content.edl.segments.map { $0.start + $0.transition.duration / 2 }
        new.targets = [0, new.startTime, content.edl.duration] + cuts + film.markers.map(\.time)
        // Frame, text and picture that belong together begin and end together.
        for other in content.bars where other.id != bar.id && (other.lane == .overlays || other.lane == .effects || other.lane == .titles) { new.targets += [other.start, other.end] }
        if kind != .move {
            var joint: Double?
            if case .clip(let id) = bar.selection, let pieces = content.pieces[id], let first = pieces.first, let last = pieces.last {
                let next = content.edl.segments.first { $0.start > last.start && $0.clipID != id }
                joint = (kind == .trimStart ? first : next).map { $0.start + $0.transition.duration / 2 }
                new.handle = kind == .trimStart ? first.head : -last.tail
            }
            // It does not hold on to the place it comes from.
            let own = (kind == .trimStart ? bar.start : bar.end) + new.handle
            new.targets.removeAll { abs($0 - own) <= 0.001 || $0 == joint }
        }
        drag = new
    }

    /// Moves or trims to where the finger is now.
    private func apply(_ way: CGFloat) {
        guard let drag else { return }
        let seconds = Double(way) / pointsPerSecond * (drag.isPencil && drag.isTrimming ? 0.25 : 1) + drag.scroll
        if drag.isTrimming { trim(by: seconds) } else { move(by: seconds) }
        scrollAtEdge(way)
    }

    /// Points per second at which the film moves on: the nearer to the edge, the faster.
    private static func scrollSpeed(_ drag: DragState, _ way: CGFloat) -> Double {
        let zone = 80.0
        let (left, right) = (Double(drag.place) - Double(TimelineLayout.header), Double(drag.width - drag.place))
        // Something that was taken near the edge only pulls when it is taken further out.
        if right < zone, way > 6 { return min(1, (zone - right) / zone) * 900 }
        return left < zone && way < -6 ? -min(1, (zone - left) / zone) * 900 : 0
    }

    /// A long frame does not end at the edge of the screen: held there, the finger pulls the film along.
    private func scrollAtEdge(_ way: CGFloat) {
        guard scroller == nil, let drag, Self.scrollSpeed(drag, way) != 0 else { return }
        let beginning = drag.place - way
        scroller = Task {
            while !Task.isCancelled, var drag = self.drag {
                let speed = Self.scrollSpeed(drag, drag.place - beginning)
                guard speed != 0 else { break }
                let goal = drag.startTime + drag.scroll + speed / 30 / pointsPerSecond
                let scroll = min(max(0, goal), max(state.edl.duration, drag.startTime)) - drag.startTime
                if abs(scroll - drag.scroll) > 0.0001 {
                    drag.scroll = scroll
                    self.drag = drag
                    apply(drag.place - beginning)
                }
                try? await Task.sleep(for: .milliseconds(33))
            }
            scroller = nil
        }
    }

    private func finishDrag() {
        scroller?.cancel()
        scroller = nil
        let last = drag
        drag = nil
        state.isDragging = false
        guard let last else { return }
        if last.isTrimming {
            state.preview.endEdge()
            // Below the finger a picture close to the edge was enough.
            if !isFilm(last.bar) { state.preview.showAfterBuild(state.preview.currentTime) }
        }
        // Carried or stretched out of sight, the element takes the playhead along.
        guard last.scroll != 0, let span = state.selectedSpan else { return }
        switch last.kind {
        case .trimEnd: state.preview.showAfterBuild(max(span.start, min(span.end, state.edl.duration) - 0.05))
        case .trimStart: state.preview.showAfterBuild(span.start)
        case .move: state.reveal(span, atRest: true)
        }
    }

    /// What a finger takes hold of; `nil` = the film itself
    private func grip(at point: CGPoint, _ layout: TimelineLayout, _ bars: [TimelineBar]) -> (DragState.Kind, TimelineBar)? {
        guard point.y > TimelineLayout.rulerHeight else { return nil }
        if state.isPicking {
            // Every chosen element takes the others along. Shots stay where they are.
            return self.bars(at: point, layout, bars).last { state.picked.contains($0.id) && $0.lane != .video }.map { (.move, $0) }
        }
        guard let selected = bars.first(where: { $0.selection == state.selection }) else { return nil }
        let rect = layout.rect(selected)
        // As high as a fingertip, however low the row is
        let reach = max(6, (38 - rect.height) / 2)
        guard point.y >= rect.minY - reach, point.y <= rect.maxY + reach else { return nil }
        // Handles stick out, so short bars can still be moved by their middle.
        let inside = min(18, rect.width / 4)
        if point.x > rect.minX - 32, point.x < rect.minX + inside { return (.trimStart, selected) }
        if point.x < rect.maxX + 32, point.x > rect.maxX - inside { return (.trimEnd, selected) }
        if case .clip = selected.selection { return nil }
        return rect.contains(point) ? (.move, selected) : nil
    }

    /// Snaps to the playhead, cuts and markers within 8 points, otherwise to whole frames. The finger feels where it holds on.
    private func snapped(_ time: Double, _ drag: inout DragState) -> Double {
        let rate = Double(max(1, state.document.frameRate))
        let target = drag.targets.min { abs($0 - time) < abs($1 - time) }.flatMap { abs($0 - time) * pointsPerSecond < 8 ? $0 : nil }
        if let target, target != drag.target { UISelectionFeedbackGenerator().selectionChanged() }
        drag.target = target
        return target ?? (time * rate).rounded() / rate
    }

    private static func place(_ bar: TimelineBar, at start: Double, in film: inout ProjectDocument) {
        switch bar.selection {
        case .overlay(let id): film.overlays.update(id) { $0.start = start }
        case .title(let id): film.titles.update(id) { $0.start = start }
        case .audio(let id): film.audioClips.update(id) { $0.start = start; $0.isAutomatic = false }
        case .clip, .captions: break
        }
    }

    private func move(by seconds: Double) {
        guard var drag else { return }
        let bar = drag.bar
        let start = max(0, snapped(bar.start + seconds, &drag))
        let ids = state.isPicking ? state.picked : []
        state.edit(&drag.gesture) { film in
            if ids.isEmpty { Self.place(bar, at: start, in: &film) } else { film.shift(ids, by: start - bar.start) }
        }
        self.drag = drag
    }

    private func trim(by seconds: Double) {
        guard var drag else { return }
        let (bar, isStart) = (drag.bar, drag.kind == .trimStart)
        let origin = isStart ? bar.start : bar.end
        let edge = snapped(origin + drag.handle + seconds, &drag) - drag.handle
        let start = isStart ? min(max(0, edge), bar.end - 0.15) : bar.start
        let end = isStart ? bar.end : max(edge, bar.start + 0.15)
        let shift = start - bar.start
        state.edit(&drag.gesture) { film in
            switch bar.selection {
            case .clip(let id): film.moveEdge(of: id, isStart: isStart, by: edge - origin)
            case .overlay(let id):
                guard let original = film.overlays.first(where: { $0.id == id }), let item = film.media[original.mediaID] else { return }
                film.overlays.update(id) { clip in
                    if item.kind == .video {
                        let rate = original.speed.rate
                        let head = max(shift, -original.sourceStart / rate)
                        clip.sourceStart = original.sourceStart + head * rate
                        clip.start = original.start + head
                        clip.duration = min(end - clip.start, (item.duration - clip.sourceStart) / rate)
                    } else {
                        clip.start = start
                        clip.duration = end - start
                    }
                    clip.transform.shiftKeys(by: original.start - clip.start)
                }
            case .title(let id):
                film.titles.update(id) { title in
                    title.transform.shiftKeys(by: title.start - start)
                    title.start = start
                    title.duration = end - start
                }
            case .audio(let id):
                guard let original = film.audioClips.first(where: { $0.id == id }) else { return }
                let room = state.soundRoom(original)
                film.audioClips.update(id) { clip in
                    clip.moveStart(by: max(shift, -original.sourceStart))
                    clip.duration = max(0.1, min(end, original.start + room) - clip.start)
                    clip.isAutomatic = false
                }
            case .captions: break
            }
        }
        self.drag = drag
        showEdge(of: bar, isStart)
    }

    /// The picture at the new edge while the finger moves; new tracks are only made once it rests.
    private func showEdge(of bar: TimelineBar, _ isStart: Bool) {
        let content = state.timelineContent
        let frame = 1 / Double(max(1, content.document.frameRate))
        if case .clip(let id) = bar.selection {
            guard let pieces = content.pieces[id], let first = pieces.first, let last = pieces.last else { return }
            state.preview.showEdge(of: first.mediaID, at: isStart ? first.sourceStart : max(last.map.sourceStart, last.sourceEnd - frame))
            // Behind a transition the shot itself begins later than its bar.
            state.preview.showAfterBuild(isStart ? first.start + first.head : max(first.start, last.end - last.tail - frame))
            return
        }
        guard let new = content.bars.first(where: { $0.id == bar.id }) else { return }
        let time = isStart ? new.start : max(new.start, new.end - frame)
        if isFilm(bar), let clip = content.overlays[bar.id] {
            state.preview.showEdge(of: clip.mediaID, at: clip.map.source(at: time - clip.start))
            state.preview.showAfterBuild(time)
        } else {
            // Nothing in the film below has changed its place, so the old tracks can show it.
            state.preview.scrub(to: time, tolerance: 0.1)
        }
    }

    /// A shot or a filmed insert: its edge is a frame of a recording
    private func isFilm(_ bar: TimelineBar) -> Bool {
        switch bar.selection {
        case .clip: true
        case .overlay(let id): state.document.overlays.first { $0.id == id }.map { $0.effect == nil && state.document.media[$0.mediaID]?.kind == .video } ?? false
        case .title, .audio, .captions: false
        }
    }
}
