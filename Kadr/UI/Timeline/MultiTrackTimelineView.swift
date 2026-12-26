import SwiftUI

struct MultiTrackTimelineView: View {
    @Environment(AppState.self) private var state
    private let cache = TimelineMediaCache.shared
    @State private var pinchStart = 60.0
    @AppStorage("usesPencil") private var usesPencil = false
    @State private var drag: DragState?
    @State private var lift: Lifted?
    @State private var popup: Popup?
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
        enum Kind { case transition(UUID), element, empty }
        var id = UUID()
        var kind: Kind
        var place: CGRect
    }

    /// What the current pan does.
    private struct DragState {
        enum Kind { case scrub, move(TimelineBar), trimStart(TimelineBar), trimEnd(TimelineBar) }
        var kind: Kind
        var startTime: Double
        var base: ProjectDocument
        var key = UUID().uuidString
        var last: CGFloat = 0
        /// Seconds the film has moved on below the finger
        var scroll = 0.0
        /// Where the finger is, and how wide the timeline is
        var place: CGFloat = 0
        var width: CGFloat = 0
        var isPencil = false
        /// Picked up by a long press; it has not moved yet.
        var isHeld = false
        var bar: TimelineBar? { switch kind { case .scrub: nil; case .move(let bar), .trimStart(let bar), .trimEnd(let bar): bar } }
        var isTrimming: Bool { switch kind { case .trimStart, .trimEnd: true; case .scrub, .move: false } }
    }

    var body: some View {
        VStack(spacing: 0) {
            if state.isPicking { PickBar() } else { CameraBar() }
            GeometryReader { proxy in
                let edl = state.edl
                let cues = state.captionCues
                let bars = state.document.timelineBars(edl: edl, audioLength: audioLength)
                let layout = TimelineLayout(size: proxy.size, headerWidth: 96, pointsPerSecond: lift == nil ? pointsPerSecond : min(pointsPerSecond, Double(proxy.size.width - 156) / max(edl.duration, 0.1)),
                                            currentTime: lift != nil ? edl.duration / 2 : drag.flatMap { $0.bar == nil ? nil : $0.startTime + $0.scroll } ?? state.preview.currentTime,
                                            used: state.document.timelineLanes(bars, hasCaptions: !cues.isEmpty))
                ZStack(alignment: .topLeading) {
                    TimelineCanvas(document: state.document, edl: edl, bars: bars, cues: cues, layout: layout, selection: state.selection, picked: state.picked, cache: cache, revision: cache.revision)
                    TimelineGestureSurface(
                        onTap: { tap($0, layout, bars) },
                        onPan: { phase, isPencil in pan(phase, isPencil, layout, bars) },
                        onPinch: { scale, isStart in
                            if isStart { pinchStart = pointsPerSecond }
                            state.setTimelineZoom(pinchStart * scale)
                        },
                        onLift: { phase in lift(phase, layout, bars) })
                    if let lift { liftedShot(lift, layout, bars) }
                    if let drag { bubble(drag, layout, bars) }
                    TimelineHeaders(layout: layout)
                    if isVoiceOverOn { spokenBars(bars, layout) }
                }
                .clipped()
                .popover(item: $popup, attachmentAnchor: .rect(.rect(popup?.place ?? .zero)), arrowEdge: .bottom) { popup in
                    switch popup.kind {
                    case .transition(let id): transition(id)
                    case .element: actions { ElementActions { self.popup = nil } }
                    case .empty: actions { PlaceActions { self.popup = nil } }
                    }
                }
                .accessibilityElement(children: .contain)
                .accessibilityLabel(L.Bar.timeline)
            }
            FilmStrip()
        }
    }

    private var pointsPerSecond: Double { state.pointsPerSecond }

    /// Length of the sound file from its waveform; a second until it is known.
    private func audioLength(_ clip: AudioClip) -> Double {
        let count = cache.waveform(AudioLibraryManager.url(for: clip.asset)).count
        return count == 0 ? 1 : max(0.1, Double(count) * 0.01 - clip.sourceStart)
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
        move(bar, by: Double(step) * 0.5, DragState(kind: .move(bar), startTime: state.preview.currentTime, base: state.document))
    }

    // MARK: Moving a shot

    private func lift(_ phase: TimelineGestureSurface.Lift, _ layout: TimelineLayout, _ bars: [TimelineBar]) {
        switch phase {
        case .began(let point):
            guard point.x > layout.headerWidth, point.y > TimelineLayout.rulerHeight else { return }
            if state.isPicking, bar(at: point, layout, bars) == nil { return }
            guard let bar = bars.first(where: { $0.lane == .video && layout.rect($0).contains(point) }) else { return hold(point, layout, bars) }
            guard !state.isPicking, !state.document.isLocked(bar.lane.code), state.document.clips.count > 1, let index = state.document.clips.firstIndex(where: { $0.id == bar.id }) else { return }
            state.preview.pause()
            state.selection = bar.selection
            lift = Lifted(id: bar.id, from: index, to: index, point: point)
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        case .moved(let point):
            if var drag, drag.bar != nil {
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
            if let drag, let bar = drag.bar {
                if drag.isHeld, !state.isPicking { popup = Popup(kind: .element, place: layout.rect(bar).intersection(CGRect(origin: .zero, size: layout.size))) }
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
    private func hold(_ point: CGPoint, _ layout: TimelineLayout, _ bars: [TimelineBar]) {
        guard let bar = bar(at: point, layout, bars) else {
            let captions = layout.row(.captions)
            if point.y >= captions.y, point.y < captions.y + captions.height { return }
            state.preview.pause()
            popup = Popup(kind: .empty, place: CGRect(x: point.x - 1, y: point.y - 1, width: 2, height: 2))
            return
        }
        if case .clip = bar.selection { return }
        state.preview.pause()
        if state.isPicking { if !state.picked.contains(bar.id) { state.togglePick(bar.id) } } else { state.selection = bar.selection }
        state.isDragging = true
        var held = DragState(kind: .move(bar), startTime: state.preview.currentTime, base: state.document)
        (held.last, held.place, held.width, held.isHeld) = (point.x, point.x, layout.size.width, true)
        drag = held
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }

    private func actions(@ViewBuilder _ content: () -> some View) -> some View {
        VStack(spacing: 6) { content() }
            .padding(12).frame(width: 290).background(StudioTheme.panel).environment(state)
            .presentationCompactAdaptation(.popover)
    }

    /// How long it is now, or where it begins, beside the finger
    @ViewBuilder private func bubble(_ drag: DragState, _ layout: TimelineLayout, _ bars: [TimelineBar]) -> some View {
        if let id = drag.bar?.id, !drag.isHeld, let bar = bars.first(where: { $0.id == id }) {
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
        // First what lies under the finger, then what lies next to it.
        let exact = hits(0)
        return exact.isEmpty ? hits(38) : exact
    }

    private func tap(_ point: CGPoint, _ layout: TimelineLayout, _ bars: [TimelineBar]) {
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
        if let joint = joint(at: point, layout) {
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
        guard point.y >= row.y, point.y < row.y + row.height else { return nil }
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

    @ViewBuilder private func transition(_ id: UUID) -> some View {
        if let index = state.document.clips.firstIndex(where: { $0.id == id }) {
            VStack(alignment: .leading, spacing: 4) { TransitionRows(clip: state.document.clips[index], index: index) }
                .padding(12).frame(width: 300).background(StudioTheme.panel).environment(state)
                .presentationCompactAdaptation(.popover)
        }
    }

    private func pan(_ phase: TimelineGestureSurface.Phase, _ isPencil: Bool, _ layout: TimelineLayout, _ bars: [TimelineBar]) {
        switch phase {
        case .began(let point):
            state.preview.pause()
            if isPencil, !usesPencil { usesPencil = true }
            state.isDragging = true
            var new = DragState(kind: dragKind(at: point, layout, bars), startTime: state.preview.currentTime, base: state.document)
            (new.place, new.width, new.isPencil) = (point.x, layout.size.width, isPencil)
            drag = new
        case .moved(let x, let place):
            guard var drag else { return }
            if drag.bar == nil {
                let step = Double(x - drag.last) / pointsPerSecond * (isPencil ? 0.25 : 1)
                drag.startTime = min(max(0, drag.startTime - step), state.preview.duration)
                let rate = Double(state.document.frameRate)
                state.preview.seek(to: isPencil ? (drag.startTime * rate).rounded() / rate : drag.startTime)
                drag.last = x
                self.drag = drag
            } else {
                drag.place = place
                self.drag = drag
                apply(x)
            }
        case .ended: finishDrag()
        }
    }

    /// Moves or trims to where the finger is now.
    private func apply(_ way: CGFloat) {
        guard let drag else { return }
        let seconds = Double(way) / pointsPerSecond * (drag.isPencil && drag.isTrimming ? 0.25 : 1) + drag.scroll
        switch drag.kind {
        case .scrub: return
        case .move(let bar): move(bar, by: seconds, drag)
        case .trimStart(let bar): trim(bar, isStart: true, by: seconds, drag)
        case .trimEnd(let bar): trim(bar, isStart: false, by: seconds, drag)
        }
        scrollAtEdge(way)
    }

    /// Points per second at which the film moves on: the nearer to the edge, the faster.
    private static func scrollSpeed(_ drag: DragState, _ way: CGFloat) -> Double {
        let zone = 80.0
        let (left, right) = (Double(drag.place) - 96, Double(drag.width - drag.place))
        // Something that was taken near the edge only pulls when it is taken further out.
        if right < zone, way > 6 { return min(1, (zone - right) / zone) * 900 }
        return left < zone && way < -6 ? -min(1, (zone - left) / zone) * 900 : 0
    }

    /// A long frame does not end at the edge of the screen: held there, the finger pulls the film along.
    private func scrollAtEdge(_ way: CGFloat) {
        guard scroller == nil, let drag, Self.scrollSpeed(drag, way) != 0 else { return }
        let beginning = drag.place - way
        scroller = Task {
            while !Task.isCancelled, var drag = self.drag, drag.bar != nil {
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
        // Carried or stretched out of sight, the element takes the playhead along.
        guard let last, last.scroll != 0, let span = state.selectedSpan else { return }
        switch last.kind {
        case .trimEnd: state.preview.showAfterBuild(max(span.start, min(span.end, state.edl.duration) - 0.05))
        case .trimStart: state.preview.showAfterBuild(span.start)
        case .move, .scrub: state.reveal(span, atRest: true)
        }
    }

    private func dragKind(at point: CGPoint, _ layout: TimelineLayout, _ bars: [TimelineBar]) -> DragState.Kind {
        if state.isPicking {
            // Every chosen element takes the others along. Shots stay where they are.
            guard let bar = self.bars(at: point, layout, bars).last(where: { state.picked.contains($0.id) && $0.lane != .video }) else { return .scrub }
            return .move(bar)
        }
        guard let selected = bars.first(where: { $0.selection == state.selection }) else { return .scrub }
        let rect = layout.rect(selected)
        guard point.y >= rect.minY - 6, point.y <= rect.maxY + 6 else { return .scrub }
        // Handles stick out, so short bars can still be moved by their middle.
        let inside = min(18, rect.width / 4)
        if point.x > rect.minX - 32, point.x < rect.minX + inside { return .trimStart(selected) }
        if point.x < rect.maxX + 32, point.x > rect.maxX - inside { return .trimEnd(selected) }
        if case .clip = selected.selection { return .scrub }
        return rect.contains(point) ? .move(selected) : .scrub
    }

    /// Snaps to the playhead, cuts and markers within 8 points, otherwise to whole frames.
    private func snapped(_ time: Double, _ drag: DragState, except own: Double? = nil, joints: [Double] = []) -> Double {
        // The film before the gesture: its cuts do not move away while the finger moves.
        var targets: [Double] = [0, drag.startTime]
        // The visible cut lies in the middle of a transition.
        targets += drag.base.edl.segments.map { $0.start + $0.transition.duration / 2 }
        targets += drag.base.markers.map(\.time)
        targets.append(drag.base.edl.duration)
        // Frame, text and picture that belong together begin and end together.
        let id = drag.bar?.id
        for clip in drag.base.overlays where clip.id != id { targets += [clip.start, clip.end] }
        for title in drag.base.titles where title.id != id { targets += [title.start, title.start + title.duration] }
        if let own { targets.removeAll { abs($0 - own) <= 0.001 } }
        targets.removeAll { joints.contains($0) }
        let rate = Double(max(1, state.document.frameRate))
        let nearest: Double = targets.min { abs($0 - time) < abs($1 - time) } ?? 0
        return abs(nearest - time) * pointsPerSecond < 8 ? nearest : (time * rate).rounded() / rate
    }

    private func move(_ bar: TimelineBar, by seconds: Double, _ drag: DragState) {
        let start = max(0, snapped(bar.start + seconds, drag))
        if state.isPicking {
            let ids = state.picked
            state.edit(drag.key) { document in
                document = drag.base
                document.shift(ids, by: start - bar.start)
            }
            return
        }
        state.edit(drag.key) { document in
            switch bar.selection {
            case .overlay(let id): document.overlays.update(id) { $0.start = start }
            case .title(let id): document.titles.update(id) { $0.start = start }
            case .audio(let id): document.audioClips.update(id) { $0.start = start; $0.isAutomatic = false }
            case .clip, .captions: break
            }
        }
    }

    private func trim(_ bar: TimelineBar, isStart: Bool, by seconds: Double, _ drag: DragState) {
        let origin = isStart ? bar.start : bar.end
        // Beside a transition the bar reaches further than the shot; what snaps is the shot itself.
        var handle = 0.0
        var joints: [Double] = []
        if case .clip(let id) = bar.selection {
            let pieces = drag.base.edl.segments.filter { $0.clipID == id }
            let next = pieces.last.flatMap { last in drag.base.edl.segments.first { $0.start > last.start && $0.clipID != id } }
            joints = [isStart ? pieces.first : next].compactMap { $0 }.map { $0.start + $0.transition.duration / 2 }
            handle = isStart ? pieces.first?.head ?? 0 : -(pieces.last?.tail ?? 0)
        }
        let edge = snapped(origin + handle + seconds, drag, except: origin + handle, joints: joints) - handle
        let start = isStart ? min(max(0, edge), bar.end - 0.15) : bar.start
        let end = isStart ? bar.end : max(edge, bar.start + 0.15)
        let shift = start - bar.start
        state.edit(drag.key) { document in
            switch bar.selection {
            case .clip(let id):
                let seconds = edge - origin
                // Always from the state before the gesture, so inserts return when the trim is undone by hand.
                document = drag.base
                document.moveEdge(of: id, isStart: isStart, by: seconds)
            case .overlay(let id):
                guard let original = drag.base.overlays.first(where: { $0.id == id }), let item = drag.base.media[original.mediaID] else { return }
                document.overlays.update(id) { clip in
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
                    clip.transform = original.transform
                    clip.transform.shiftKeys(by: original.start - clip.start)
                }
            case .title(let id):
                guard let original = drag.base.titles.first(where: { $0.id == id }) else { return }
                document.titles.update(id) { title in
                    title.start = start
                    title.duration = end - start
                    title.transform = original.transform
                    title.transform.shiftKeys(by: original.start - start)
                }
            case .audio(let id):
                guard let original = drag.base.audioClips.first(where: { $0.id == id }) else { return }
                let room = state.soundRoom(original)
                document.audioClips.update(id) { clip in
                    let head = max(shift, -original.sourceStart)
                    (clip.sourceStart, clip.start, clip.loopStart) = (original.sourceStart, original.start, original.loopStart)
                    clip.moveStart(by: head)
                    clip.duration = max(0.1, min(end, original.start + room) - clip.start)
                    clip.isAutomatic = false
                }
            case .captions: break
            }
        }
        // The preview shows the frame at the new edge as soon as the film is ready again.
        guard let new = state.document.timelineBars(edl: state.edl, audioLength: audioLength).first(where: { $0.id == bar.id }) else { return }
        // Behind a transition the shot itself begins later than its bar.
        let pieces = state.edl.segments.filter { bar.selection == .clip($0.clipID) }
        let (head, tail) = (pieces.first?.head ?? 0, pieces.last?.tail ?? 0)
        state.preview.showAfterBuild(isStart ? new.start + head : max(new.start, new.end - tail - 1 / Double(max(1, state.document.frameRate))))
    }
}

/// The whole film in one thin strip. A finger on it goes to any place at once, however long the film is.
struct FilmStrip: View {
    /// Under the words it is the only way through the film, so it is taller and has a handle.
    var isLarge = false
    @Environment(AppState.self) private var state

    var body: some View {
        let edl = state.edl
        let length = max(edl.duration, 0.1)
        let time = state.preview.currentTime
        let inserts = state.document.overlays.map { TimeSpan(start: $0.start, end: $0.end) }
        let window = 500 / state.pointsPerSecond
        let markers = state.document.markers.filter { $0.isBeat != true }.map(\.time) + state.document.titles.filter { $0.isChapter == true }.map(\.start)
        GeometryReader { proxy in
            Canvas { context, size in
                let scale = size.width / length
                for (index, segment) in edl.segments.enumerated() {
                    let rect = CGRect(x: segment.start * scale, y: 7, width: max(1, (segment.end - segment.start) * scale - 0.5), height: size.height - 10)
                    context.fill(Path(rect), with: .color(index.isMultiple(of: 2) ? StudioTheme.raised : StudioTheme.secondary.opacity(0.35)))
                }
                for insert in inserts { context.fill(Path(CGRect(x: insert.start * scale, y: 3, width: max(2, insert.duration * scale), height: 3)), with: .color(StudioTheme.secondary)) }
                for marker in markers { context.fill(Path(CGRect(x: marker * scale, y: 3, width: 2, height: size.height - 6)), with: .color(StudioTheme.text)) }
                let shown = CGRect(x: max(0, (time - window) * scale), y: 1, width: min(size.width, 2 * window * scale), height: size.height - 2)
                if !isLarge { context.stroke(Path(shown), with: .color(StudioTheme.text.opacity(0.35)), lineWidth: 1) }
                let place = min(time * scale, size.width - 2)
                context.fill(Path(CGRect(x: place, y: 0, width: 2, height: size.height)), with: .color(StudioTheme.playhead))
                if isLarge { context.fill(Path(roundedRect: CGRect(x: min(max(0, place - 6), size.width - 14), y: 10, width: 14, height: size.height - 20), cornerRadius: 3), with: .color(StudioTheme.playhead)) }
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { value in
                if state.preview.isPlaying { state.preview.pause() }
                state.preview.seek(to: min(max(0, value.location.x / max(proxy.size.width, 1)), 1) * edl.duration)
            }.onEnded { _ in state.followText() })
        }
        .frame(height: isLarge ? 44 : 26)
        .background(StudioTheme.bar)
        .overlay(alignment: isLarge ? .bottom : .top) { StudioTheme.separator.frame(height: 1) }
        .accessibilityElement()
        .accessibilityLabel(L.Timeline.overview)
        .accessibilityValue(TimeFormat.short(time))
        .accessibilityAdjustableAction { state.preview.seek(to: time + ($0 == .increment ? 10 : -10)) }
    }
}

// MARK: - Drawing

private struct TimelineCanvas: View {
    let document: ProjectDocument
    let edl: EditDecisionList
    let bars: [TimelineBar]
    let cues: [CaptionCue]
    let layout: TimelineLayout
    let selection: TimelineSelection?
    let picked: Set<UUID>
    let cache: TimelineMediaCache
    let revision: Int

    var body: some View {
        Canvas { context, _ in
            drawRuler(context)
            drawRows(context)
            drawVoice(context)
            drawCues(context)
            for bar in bars { draw(bar, context) }
            drawSwitchedOff(context)
            drawCuts(context)
            drawMarkers(context)
            drawKeys(context)
            if let bar = bars.first(where: { $0.selection == selection }) { drawHandles(bar, context) }
            drawPlayhead(context)
        }
        .accessibilityHidden(true)
    }

    private func drawPlayhead(_ context: GraphicsContext) {
        let x = layout.playheadX
        context.fill(Path(CGRect(x: x - 0.75, y: 0, width: 1.5, height: layout.size.height)), with: .color(StudioTheme.playhead))
        var head = Path()
        head.move(to: CGPoint(x: x - 6, y: 0))
        head.addLine(to: CGPoint(x: x + 6, y: 0))
        head.addLine(to: CGPoint(x: x, y: 9))
        head.closeSubpath()
        context.fill(head, with: .color(StudioTheme.playhead))
    }

    private func drawRuler(_ context: GraphicsContext) {
        context.fill(Path(CGRect(x: 0, y: 0, width: layout.size.width, height: TimelineLayout.rulerHeight)), with: .color(StudioTheme.bar))
        let steps = [0.5, 1, 2, 5, 10, 15, 30, 60, 120]
        let step = steps.first { $0 * layout.pointsPerSecond >= 70 } ?? 300
        let visible = layout.visible
        var time = max(0, (visible.start / step).rounded(.down) * step)
        while time <= min(visible.end, edl.duration + step) {
            let x = layout.x(time)
            context.fill(Path(CGRect(x: x, y: 0, width: 1, height: TimelineLayout.rulerHeight)), with: .color(StudioTheme.hairline))
            for part in 1..<5 {
                context.fill(Path(CGRect(x: x + CGFloat(Double(part) * step / 5 * layout.pointsPerSecond), y: TimelineLayout.rulerHeight - 4, width: 1, height: 4)), with: .color(StudioTheme.hairline))
            }
            let label = step < 1 ? TimeFormat.short(time) : TimeFormat.ruler(time)
            context.draw(Text(label).font(StudioTheme.number(10)).foregroundStyle(StudioTheme.secondary), at: CGPoint(x: x + 5, y: 9), anchor: .leading)
            time += step
        }
    }

    /// Tracks that are not in the film now
    private func drawSwitchedOff(_ context: GraphicsContext) {
        for row in layout.rows() where document.isOff(row.lane.code) {
            context.fill(Path(CGRect(x: layout.headerWidth, y: row.y, width: layout.size.width, height: row.height)), with: .color(StudioTheme.background.opacity(0.72)))
        }
    }

    private func drawRows(_ context: GraphicsContext) {
        for row in layout.rows() {
            context.fill(Path(CGRect(x: layout.headerWidth, y: row.y, width: layout.size.width, height: row.height)), with: .color(Color(hex: 0x1A1A1A)))
            if row.lane == .overlays, document.overlays.isEmpty {
                context.draw(Text(L.Timeline.overlaysLong + ". " + L.Timeline.overlaysHint).font(StudioTheme.ui(11)).foregroundStyle(StudioTheme.secondary.opacity(0.7)),
                             at: CGPoint(x: layout.headerWidth + 12, y: row.y + row.height / 2), anchor: .leading)
            }
        }
    }

    /// Phrases of the captions. They belong to the words, so they are moved by cutting the text.
    private func drawCues(_ context: GraphicsContext) {
        let row = layout.row(.captions)
        let colors = StudioTheme.track(.captions)
        for cue in cues where cue.end > layout.visible.start && cue.start < layout.visible.end {
            let rect = CGRect(x: layout.x(cue.start), y: row.y + 1, width: max(3, CGFloat((cue.end - cue.start) * layout.pointsPerSecond) - 1), height: row.height - 2)
            let shape = Path(roundedRect: rect, cornerRadius: 2)
            context.fill(shape, with: .color(colors.fill))
            guard rect.width > 24 else { continue }
            var inner = context
            inner.clip(to: shape)
            inner.draw(Text(cue.text).font(StudioTheme.ui(10.5)).foregroundStyle(StudioTheme.text), at: CGPoint(x: max(rect.minX, layout.headerWidth) + 5, y: rect.midY), anchor: .leading)
        }
    }

    private func draw(_ bar: TimelineBar, _ context: GraphicsContext) {
        let rect = layout.rect(bar)
        guard rect.maxX > layout.headerWidth, rect.minX < layout.size.width else { return }
        let shape = Path(roundedRect: rect, cornerRadius: 2)
        let colors = StudioTheme.track(bar.lane)
        context.fill(shape, with: .color(colors.fill))
        var inner = context
        inner.clip(to: shape)
        switch bar.selection {
        case .clip:
            for segment in edl.segments where segment.clipID == bar.id {
                drawPictures(segment.mediaID, map: segment.map, start: segment.start, end: segment.end, rect, inner)
            }
        case .overlay(let id):
            if let clip = document.overlays.first(where: { $0.id == id }) {
                drawPictures(clip.mediaID, map: clip.map, start: clip.start, end: clip.end, rect, inner)
            }
        case .audio(let id):
            if let clip = document.audioClips.first(where: { $0.id == id }) {
                let wave = cache.waveform(AudioLibraryManager.url(for: clip.asset))
                drawWave(wave, map: TimeMap(sourceStart: clip.sourceStart, duration: 1, rate: 1), loops: clip.loops, rect, inner, colors.detail.opacity(0.8))
            }
        case .title, .captions: break
        }
        let isPicture = bar.lane == .video || bar.lane == .overlays
        // A white drawing would run through its own name.
        let isDrawing: Bool = if case .overlay(let id) = bar.selection { document.overlays.first { $0.id == id }?.isGraphic == true } else { false }
        // The name of a film sits on a dark strip, so it stays readable on every picture.
        if isPicture { inner.fill(Path(CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: 14)), with: .color(.black.opacity(isDrawing ? 0.9 : 0.55))) }
        let name = inner.resolve(Text(bar.title).font(StudioTheme.ui(10.5, weight: .medium)).foregroundStyle(StudioTheme.text))
        // The handle of the chosen neighbour stands on the beginning of this one.
        let handle = bars.first { $0.selection == selection && $0.lane == bar.lane && $0.id != bar.id }.map { layout.rect($0).maxX + 12 } ?? 0
        // Nor does the name stand below the bow tie of a transition.
        var lead = 0.0
        if case .clip(let id) = bar.selection, let segment = edl.segments.first(where: { $0.clipID == id && $0.isClipStart }), segment.start > 0.01, segment.transition.kind != .cut { lead = segment.transition.duration * layout.pointsPerSecond }
        let isBehindHandle = handle > rect.minX && handle < rect.minX + 70
        let place = CGPoint(x: max(isBehindHandle ? handle : rect.minX, rect.minX + CGFloat(lead), layout.headerWidth) + 5, y: isPicture ? rect.minY + 7 : rect.midY)
        if case .audio = bar.selection {
            // The wave does not run through the letters.
            let size = name.measure(in: CGSize(width: 1000, height: rect.height))
            inner.fill(Path(CGRect(x: place.x - 5, y: rect.minY, width: size.width + 10, height: rect.height)), with: .color(colors.fill.opacity(0.9)))
        }
        inner.draw(name, at: place, anchor: .leading)
        if bar.selection == selection || picked.contains(bar.id) { context.stroke(shape, with: .color(StudioTheme.accent), lineWidth: 2) }
    }

    private func drawPictures(_ mediaID: UUID, map: TimeMap, start: Double, end: Double, _ rect: CGRect, _ context: GraphicsContext) {
        guard let item = document.media[mediaID] else { return }
        let ratio = item.height > 0 ? min(max(item.width / item.height, 0.4), 2.4) : 1
        let width = rect.height * ratio
        let left = layout.x(start)
        let right = layout.x(end)
        guard width > 2, right > layout.headerWidth, left < layout.size.width else { return }
        var clipped = context
        clipped.clip(to: Path(CGRect(x: left, y: rect.minY, width: right - left, height: rect.height)))
        var x = left + max(0, ((layout.headerWidth - left) / width).rounded(.down)) * width
        while x < min(right, layout.size.width) {
            let time = max(0, map.source(at: Double(x - left) / layout.pointsPerSecond))
            if let image = cache.thumbnail(item, at: time) {
                clipped.draw(Image(decorative: image, scale: 1), in: CGRect(x: x, y: rect.minY, width: width, height: rect.height))
            }
            x += width
        }
    }

    private func drawVoice(_ context: GraphicsContext) {
        let row = layout.row(.voice)
        for span in edl.voiceSpans() {
            guard let item = document.media[span.mediaID], span.end > layout.visible.start, span.start < layout.visible.end else { continue }
            let source = TranscriptEngine.audioSource(of: item)
            let rect = CGRect(x: layout.x(span.start), y: row.y, width: CGFloat(span.duration * layout.pointsPerSecond), height: row.height)
            let colors = StudioTheme.track(.voice)
            context.fill(Path(roundedRect: rect, cornerRadius: 2), with: .color(colors.fill))
            drawWave(cache.waveform(source.url), map: span.map.shifted(bySource: source.offset), loops: false, rect, context, colors.detail)
        }
    }

    private func drawWave(_ wave: [Float], map: TimeMap, loops: Bool, _ rect: CGRect, _ context: GraphicsContext, _ color: Color) {
        guard !wave.isEmpty else { return }
        let left = max(rect.minX, layout.headerWidth)
        let right = min(rect.maxX, layout.size.width)
        guard right > left else { return }
        // Bars are fixed to the sound, not to the screen, so they do not flicker while scrolling.
        let step: CGFloat = 3
        var x = rect.minX + ((left - rect.minX) / step).rounded(.down) * step
        let window = max(1, Int(Double(step) / layout.pointsPerSecond * 100))
        var path = Path()
        while x < right {
            var index = Int(map.source(at: Double(x - rect.minX) / layout.pointsPerSecond) * 100)
            if loops { index %= wave.count }
            if index >= 0, index < wave.count {
                let level = wave[index..<min(index + window, wave.count)].max() ?? 0
                let height = max(1.5, CGFloat(level) * rect.height * 0.86)
                path.addRect(CGRect(x: x, y: rect.midY - height / 2, width: 2, height: height))
            }
            x += step
        }
        context.fill(path, with: .color(color))
    }

    /// Thin red seams where words or pauses were removed; a bow tie marks transitions.
    private func drawCuts(_ context: GraphicsContext) {
        let row = layout.row(.video)
        for segment in edl.segments.dropFirst() {
            let x = layout.x(segment.start)
            guard x > layout.headerWidth, x < layout.size.width else { continue }
            if segment.transition.kind != .cut {
                let width = CGFloat(segment.transition.duration * layout.pointsPerSecond)
                let box = CGRect(x: x, y: row.y, width: width, height: row.height)
                context.fill(Path(box), with: .color(StudioTheme.background.opacity(0.35)))
                // Two triangles that meet: one picture goes, the other one comes.
                var tie = Path()
                tie.addLines([CGPoint(x: box.minX, y: box.minY), CGPoint(x: box.midX, y: box.midY), CGPoint(x: box.minX, y: box.maxY)])
                tie.closeSubpath()
                tie.addLines([CGPoint(x: box.maxX, y: box.minY), CGPoint(x: box.midX, y: box.midY), CGPoint(x: box.maxX, y: box.maxY)])
                tie.closeSubpath()
                context.fill(tie, with: .color(StudioTheme.cream.opacity(0.3)))
                context.stroke(tie, with: .color(StudioTheme.cream.opacity(0.8)), lineWidth: 1)
            } else {
                context.fill(Path(CGRect(x: x - 0.5, y: row.y, width: segment.isClipStart ? 3 : 1, height: row.height)),
                             with: .color(segment.isClipStart ? StudioTheme.separator : StudioTheme.danger.opacity(0.8)))
            }
        }
    }

    private func drawMarkers(_ context: GraphicsContext) {
        for marker in document.markers {
            let x = layout.x(marker.time)
            guard x > layout.headerWidth, x < layout.size.width else { continue }
            var path = Path()
            path.move(to: CGPoint(x: x - 4, y: 14))
            path.addLine(to: CGPoint(x: x + 4, y: 14))
            path.addLine(to: CGPoint(x: x, y: 21))
            path.closeSubpath()
            context.fill(path, with: .color(StudioTheme.accent))
        }
    }

    /// Keyframes as diamonds on the lower edge of their bar.
    private func drawKeys(_ context: GraphicsContext) {
        for bar in bars {
            let times: [Double] = switch bar.selection {
            case .clip(let id):
                document.clips.first { $0.id == id }.map { clip in
                    clip.transform.keys.compactMap { edl.timelineTime(of: SourcePosition(mediaID: clip.mediaID, clipID: id, time: $0.time)) }
                } ?? []
            case .overlay(let id): document.overlays.first { $0.id == id }?.transform.keys.map { $0.time + bar.start } ?? []
            case .title(let id): document.titles.first { $0.id == id }?.transform.keys.map { $0.time + bar.start } ?? []
            case .audio, .captions: []
            }
            let rect = layout.rect(bar)
            for time in times {
                // Keys at the edges stay clear of the handles of the chosen bar.
                let room: CGFloat = bar.selection == selection && rect.width > 50 ? 15 : 0
                let center = CGPoint(x: min(max(layout.x(time), rect.minX + room), rect.maxX - room), y: rect.maxY - 6)
                guard center.x > layout.headerWidth, center.x < layout.size.width else { continue }
                var diamond = Path()
                diamond.move(to: CGPoint(x: center.x, y: center.y - 5))
                diamond.addLine(to: CGPoint(x: center.x + 5, y: center.y))
                diamond.addLine(to: CGPoint(x: center.x, y: center.y + 5))
                diamond.addLine(to: CGPoint(x: center.x - 5, y: center.y))
                diamond.closeSubpath()
                context.fill(diamond, with: .color(bar.selection == selection ? StudioTheme.accent : StudioTheme.text))
                context.stroke(diamond, with: .color(StudioTheme.separator), lineWidth: 1)
            }
        }
    }

    private func drawHandles(_ bar: TimelineBar, _ context: GraphicsContext) {
        let rect = layout.rect(bar)
        for x in [rect.minX - 12, rect.maxX] {
            let handle = CGRect(x: x, y: rect.minY, width: 12, height: rect.height)
            context.fill(Path(roundedRect: handle, cornerRadius: 3), with: .color(StudioTheme.accent))
            context.fill(Path(CGRect(x: handle.midX - 0.75, y: handle.midY - 6, width: 1.5, height: 12)), with: .color(StudioTheme.separator))
        }
    }
}
