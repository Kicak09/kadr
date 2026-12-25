import PhotosUI
import SwiftUI

struct MultiTrackTimelineView: View {
    @Environment(AppState.self) private var state
    @State private var cache = TimelineMediaCache()
    @State private var pointsPerSecond = 60.0
    @State private var pinchStart = 60.0
    @State private var drag: DragState?

    /// What the current pan does.
    private struct DragState {
        enum Kind { case scrub, move(TimelineBar), trimStart(TimelineBar), trimEnd(TimelineBar) }
        var kind: Kind
        var startTime: Double
        var base: ProjectDocument
        var key = UUID().uuidString
        var last: CGFloat = 0
    }

    var body: some View {
        VStack(spacing: 0) {
            TimelineToolbar(zoom: { factor in pointsPerSecond = Self.clampZoom(pointsPerSecond * factor) })
            GeometryReader { proxy in
                let edl = state.edl
                let bars = state.document.timelineBars(edl: edl, audioLength: audioLength)
                let layout = TimelineLayout(size: proxy.size, headerWidth: 92, pointsPerSecond: pointsPerSecond, currentTime: state.preview.currentTime)
                ZStack(alignment: .topLeading) {
                    TimelineCanvas(document: state.document, edl: edl, bars: bars, layout: layout, selection: state.selection, cache: cache, revision: cache.revision)
                    TimelineGestureSurface(
                        onTap: { tap($0, layout, bars) },
                        onPan: { phase, isPencil in pan(phase, isPencil, layout, bars) },
                        onPinch: { scale, isStart in
                            if isStart { pinchStart = pointsPerSecond }
                            pointsPerSecond = Self.clampZoom(pinchStart * scale)
                        })
                    TimelineHeaders(layout: layout)
                }
                .clipped()
                .accessibilityElement(children: .contain)
                .accessibilityLabel(L.Bar.timeline)
                .accessibilityValue(TimeFormat.short(state.preview.currentTime))
                .accessibilityAdjustableAction { direction in
                    state.preview.seek(to: state.preview.currentTime + (direction == .increment ? 1 : -1))
                }
            }
        }
    }

    private static func clampZoom(_ value: Double) -> Double { min(max(value, 6), 400) }

    /// Length of the sound file from its waveform; a second until it is known.
    private func audioLength(_ clip: AudioClip) -> Double {
        let count = cache.waveform(AudioLibraryManager.url(for: clip.asset)).count
        return count == 0 ? 1 : max(0.1, Double(count) * 0.01 - clip.sourceStart)
    }

    // MARK: Gestures

    private func bar(at point: CGPoint, _ layout: TimelineLayout, _ bars: [TimelineBar]) -> TimelineBar? {
        // The selected bar wins, then short bars get a wider target.
        let hits = bars.filter { layout.rect($0).insetBy(dx: -max(0, (30 - layout.rect($0).width) / 2), dy: -1).contains(point) }
        return hits.first { $0.selection == state.selection } ?? hits.last
    }

    private func tap(_ point: CGPoint, _ layout: TimelineLayout, _ bars: [TimelineBar]) {
        guard point.x > layout.headerWidth else { return }
        if point.y < TimelineLayout.rulerHeight {
            state.preview.seek(to: layout.time(at: point.x))
            return
        }
        let hit = bar(at: point, layout, bars)
        state.selection = hit?.selection == state.selection ? nil : hit?.selection
    }

    private func pan(_ phase: TimelineGestureSurface.Phase, _ isPencil: Bool, _ layout: TimelineLayout, _ bars: [TimelineBar]) {
        switch phase {
        case .began(let point):
            state.preview.pause()
            drag = DragState(kind: dragKind(at: point, layout, bars), startTime: state.preview.currentTime, base: state.document)
        case .moved(let x):
            guard var drag else { return }
            switch drag.kind {
            case .scrub:
                let step = Double(x - drag.last) / pointsPerSecond * (isPencil ? 0.25 : 1)
                drag.startTime = min(max(0, drag.startTime - step), state.preview.duration)
                let rate = Double(state.document.frameRate)
                state.preview.seek(to: isPencil ? (drag.startTime * rate).rounded() / rate : drag.startTime)
            case .move(let bar): move(bar, by: Double(x) / pointsPerSecond, drag)
            case .trimStart(let bar): trim(bar, isStart: true, by: Double(x) / pointsPerSecond, drag)
            case .trimEnd(let bar): trim(bar, isStart: false, by: Double(x) / pointsPerSecond, drag)
            }
            drag.last = x
            self.drag = drag
        case .ended: drag = nil
        }
    }

    private func dragKind(at point: CGPoint, _ layout: TimelineLayout, _ bars: [TimelineBar]) -> DragState.Kind {
        guard let selected = bars.first(where: { $0.selection == state.selection }) else { return .scrub }
        let rect = layout.rect(selected)
        guard point.y >= rect.minY - 6, point.y <= rect.maxY + 6 else { return .scrub }
        // Handles stick out, so short bars can still be moved by their middle.
        let inside = min(14, rect.width / 4)
        if point.x > rect.minX - 22, point.x < rect.minX + inside { return .trimStart(selected) }
        if point.x < rect.maxX + 22, point.x > rect.maxX - inside { return .trimEnd(selected) }
        if case .clip = selected.selection { return .scrub }
        return rect.contains(point) ? .move(selected) : .scrub
    }

    /// Snaps to the playhead, cuts and markers within 8 points.
    private func snapped(_ time: Double) -> Double {
        let targets = [0, state.preview.currentTime] + state.edl.segments.map(\.start) + state.document.markers.map(\.time)
        guard let nearest = targets.min(by: { abs($0 - time) < abs($1 - time) }), abs(nearest - time) * pointsPerSecond < 8 else { return time }
        return nearest
    }

    private func move(_ bar: TimelineBar, by seconds: Double, _ drag: DragState) {
        let start = max(0, snapped(bar.start + seconds))
        state.edit(drag.key) { document in
            switch bar.selection {
            case .overlay(let id): document.overlays.update(id) { $0.start = start }
            case .title(let id): document.titles.update(id) { $0.start = start }
            case .audio(let id): document.audioClips.update(id) { $0.start = start; $0.isAutomatic = false }
            case .clip: break
            }
        }
    }

    private func trim(_ bar: TimelineBar, isStart: Bool, by seconds: Double, _ drag: DragState) {
        let edge = snapped((isStart ? bar.start : bar.end) + seconds)
        let start = isStart ? min(max(0, edge), bar.end - 0.15) : bar.start
        let end = isStart ? bar.end : max(edge, bar.start + 0.15)
        let shift = start - bar.start
        state.edit(drag.key) { document in
            switch bar.selection {
            case .clip(let id):
                guard let original = drag.base.clips.first(where: { $0.id == id }), let item = drag.base.media[original.mediaID] else { return }
                // Always from the state before the gesture, so inserts return when the trim is undone by hand.
                document = drag.base
                document.editTimeline { document in
                    document.clips.update(id) { clip in
                        if isStart {
                            clip.sourceStart = min(max(0, original.sourceStart + seconds), original.sourceEnd - 0.2)
                        } else {
                            clip.sourceEnd = max(min(item.duration, original.sourceEnd + seconds), original.sourceStart + 0.2)
                        }
                    }
                }
            case .overlay(let id):
                guard let original = drag.base.overlays.first(where: { $0.id == id }), let item = drag.base.media[original.mediaID] else { return }
                document.overlays.update(id) { clip in
                    if item.kind == .video {
                        let head = max(shift, -original.sourceStart)
                        clip.sourceStart = original.sourceStart + head
                        clip.start = original.start + head
                        clip.duration = min(end - clip.start, item.duration - clip.sourceStart)
                    } else {
                        clip.start = start
                        clip.duration = end - start
                    }
                }
            case .title(let id): document.titles.update(id) { $0.start = start; $0.duration = end - start }
            case .audio(let id):
                guard let original = drag.base.audioClips.first(where: { $0.id == id }) else { return }
                document.audioClips.update(id) { clip in
                    let head = max(shift, -original.sourceStart)
                    clip.sourceStart = original.sourceStart + head
                    clip.start = original.start + head
                    clip.duration = end - clip.start
                    clip.isAutomatic = false
                }
            }
        }
    }
}

extension Array where Element: Identifiable {
    mutating func update(_ id: Element.ID, _ change: (inout Element) -> Void) {
        guard let index = firstIndex(where: { $0.id == id }) else { return }
        change(&self[index])
    }
}

// MARK: - Toolbar

private struct TimelineToolbar: View {
    @Environment(AppState.self) private var state
    let zoom: (Double) -> Void

    @State private var picked: [PhotosPickerItem] = []
    @State private var target = AppState.ImportTarget.mainTrack
    @State private var isPickingPhotos = false
    @State private var isPickingFiles = false
    @State private var isAddingTitle = false
    @State private var titleText = ""

    var body: some View {
        HStack(spacing: 6) {
            Menu {
                Button(L.Common.fromPhotos, systemImage: "photo.on.rectangle") { target = .mainTrack; isPickingPhotos = true }
                Button(L.Common.fromFiles, systemImage: "folder") { target = .mainTrack; isPickingFiles = true }
            } label: { Label(L.Timeline.addVideo, systemImage: "plus") }
            Menu {
                Section(L.Timeline.overlaysLong) {
                    Button(L.Common.fromPhotos, systemImage: "photo.on.rectangle") { target = .overlay; isPickingPhotos = true }
                    Button(L.Common.fromFiles, systemImage: "folder") { target = .overlay; isPickingFiles = true }
                }
            } label: { Label(L.Timeline.addOverlay, systemImage: "rectangle.on.rectangle") }
            .disabled(state.document.clips.isEmpty)
            Button { titleText = ""; isAddingTitle = true } label: { Label(L.Timeline.addTitle, systemImage: "textformat") }
                .disabled(state.document.clips.isEmpty)
            Button { state.sheet = .audioLibrary } label: { Label(L.Timeline.addSound, systemImage: "music.note") }

            Spacer(minLength: 4)

            icon("scissors", L.Timeline.split) { state.splitAtPlayhead() }.disabled(state.document.clips.isEmpty)
            icon("trash", L.Timeline.cut) { state.deleteSelection() }.disabled(state.selection == nil)
            icon("bookmark", L.Timeline.marker) { state.addMarker() }.disabled(state.document.clips.isEmpty)
            icon("minus.magnifyingglass", L.Timeline.zoomOut) { zoom(0.7) }
            icon("plus.magnifyingglass", L.Timeline.zoomIn) { zoom(1.4) }
        }
        .buttonStyle(.studio)
        .menuStyle(.button)
        .padding(.horizontal, 10)
        .frame(height: 48)
        .photosPicker(isPresented: $isPickingPhotos, selection: $picked, matching: isOverlay ? .any(of: [.videos, .images]) : .videos, preferredItemEncoding: .current)
        .onChange(of: picked) { _, items in
            state.importPhotos(items, to: target)
            picked = []
        }
        .fileImporter(isPresented: $isPickingFiles, allowedContentTypes: isOverlay ? [.movie, .image] : [.movie], allowsMultipleSelection: true) { result in
            if case .success(let urls) = result { state.importFiles(urls, to: target) }
        }
        .alert(L.Timeline.addTitle, isPresented: $isAddingTitle) {
            TextField(L.Timeline.titleText, text: $titleText)
            Button(L.Common.add) { add(behind: false) }
            Button(L.Timeline.titleBehind) { add(behind: true) }
            Button(L.Common.cancel, role: .cancel) {}
        }
    }

    private var isOverlay: Bool { if case .overlay = target { true } else { false } }

    private func add(behind: Bool) {
        let text = titleText.trimmingCharacters(in: .whitespacesAndNewlines)
        if !text.isEmpty { state.addTitle(text, behindSpeaker: behind) }
    }

    private func icon(_ name: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: name) }.accessibilityLabel(label).help(label)
    }
}

// MARK: - Drawing

private struct TimelineHeaders: View {
    let layout: TimelineLayout

    var body: some View {
        ZStack(alignment: .topLeading) {
            StudioTheme.panel.frame(width: layout.headerWidth, height: layout.size.height)
            ForEach(TimelineLane.allCases) { lane in
                let row = layout.row(lane)
                Label(lane.title, systemImage: lane.symbol)
                    .labelStyle(HeaderLabelStyle())
                    .frame(width: layout.headerWidth - 12, height: row.height, alignment: .leading)
                    .offset(x: 10, y: row.y)
            }
        }
        .overlay(alignment: .trailing) { StudioTheme.separator.frame(width: 1) }
        .frame(width: layout.headerWidth)
    }

    private struct HeaderLabelStyle: LabelStyle {
        func makeBody(configuration: Configuration) -> some View {
            HStack(spacing: 6) {
                configuration.icon.frame(width: 16)
                configuration.title.lineLimit(1).minimumScaleFactor(0.8)
            }
            .font(.caption)
            .foregroundStyle(StudioTheme.secondary)
        }
    }
}

private struct TimelineCanvas: View {
    let document: ProjectDocument
    let edl: EditDecisionList
    let bars: [TimelineBar]
    let layout: TimelineLayout
    let selection: TimelineSelection?
    let cache: TimelineMediaCache
    let revision: Int

    var body: some View {
        Canvas { context, _ in
            drawRuler(context)
            drawRows(context)
            drawVoice(context)
            for bar in bars { draw(bar, context) }
            drawCuts(context)
            drawMarkers(context)
            if let bar = bars.first(where: { $0.selection == selection }) { drawHandles(bar, context) }
            var line = Path()
            line.move(to: CGPoint(x: layout.playheadX, y: 0))
            line.addLine(to: CGPoint(x: layout.playheadX, y: layout.size.height))
            context.stroke(line, with: .color(StudioTheme.text), lineWidth: 1.5)
        }
        .accessibilityHidden(true)
    }

    private func drawRuler(_ context: GraphicsContext) {
        let steps = [0.5, 1, 2, 5, 10, 15, 30, 60, 120]
        let step = steps.first { $0 * layout.pointsPerSecond >= 64 } ?? 300
        let visible = layout.visible
        var time = max(0, (visible.start / step).rounded(.down) * step)
        while time <= min(visible.end, edl.duration + step) {
            let x = layout.x(time)
            context.fill(Path(CGRect(x: x, y: 14, width: 1, height: 8)), with: .color(StudioTheme.separator))
            context.draw(Text(TimeFormat.short(time)).font(.system(size: 10)).monospacedDigit().foregroundStyle(StudioTheme.secondary), at: CGPoint(x: x + 4, y: 8), anchor: .leading)
            time += step
        }
    }

    private func drawRows(_ context: GraphicsContext) {
        for row in layout.rows() {
            context.fill(Path(CGRect(x: layout.headerWidth, y: row.y, width: layout.size.width, height: row.height)), with: .color(StudioTheme.background.opacity(0.5)))
            if row.lane == .overlays, document.overlays.isEmpty {
                context.draw(Text(L.Timeline.overlaysLong + ". " + L.Timeline.overlaysHint).font(.caption).foregroundStyle(StudioTheme.secondary),
                             at: CGPoint(x: layout.headerWidth + 12, y: row.y + row.height / 2), anchor: .leading)
            }
        }
    }

    private func draw(_ bar: TimelineBar, _ context: GraphicsContext) {
        let rect = layout.rect(bar)
        guard rect.maxX > layout.headerWidth, rect.minX < layout.size.width else { return }
        let shape = Path(roundedRect: rect, cornerRadius: 5)
        let tint = switch bar.lane {
        case .titles: StudioTheme.cream
        case .video, .overlays: StudioTheme.raised
        default: StudioTheme.accent
        }
        context.fill(shape, with: .color(tint.opacity(bar.lane == .video || bar.lane == .overlays ? 1 : 0.16)))
        var inner = context
        inner.clip(to: shape)
        switch bar.selection {
        case .clip:
            for segment in edl.segments where segment.clipID == bar.id {
                drawPictures(segment.mediaID, sourceStart: segment.sourceStart, start: segment.start, end: segment.end, rect, inner)
            }
        case .overlay(let id):
            if let clip = document.overlays.first(where: { $0.id == id }) {
                drawPictures(clip.mediaID, sourceStart: clip.sourceStart, start: clip.start, end: clip.end, rect, inner)
            }
        case .audio(let id):
            if let clip = document.audioClips.first(where: { $0.id == id }) {
                let wave = cache.waveform(AudioLibraryManager.url(for: clip.asset))
                drawWave(wave, sourceStart: clip.sourceStart, loops: clip.loops, start: bar.start, end: bar.end, rect, inner, StudioTheme.accent.opacity(0.55))
            }
        case .title: break
        }
        if bar.selection != selection || bar.lane != .video {
            let text = Text(bar.title).font(.caption2.weight(.medium)).foregroundStyle(StudioTheme.text)
            var label = inner
            if bar.lane == .overlays || bar.lane == .video { label.addFilter(.shadow(color: .black, radius: 2)) }
            label.draw(text, at: CGPoint(x: max(rect.minX, layout.headerWidth) + 7, y: bar.lane == .video ? rect.maxY - 9 : rect.midY), anchor: .leading)
        }
        if bar.selection == selection { context.stroke(shape, with: .color(StudioTheme.accent), lineWidth: 2) }
    }

    private func drawPictures(_ mediaID: UUID, sourceStart: Double, start: Double, end: Double, _ rect: CGRect, _ context: GraphicsContext) {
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
            let time = sourceStart + Double(x - left) / layout.pointsPerSecond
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
            context.fill(Path(roundedRect: rect, cornerRadius: 3), with: .color(StudioTheme.cream.opacity(0.10)))
            drawWave(cache.waveform(source.url), sourceStart: span.sourceStart + source.offset, loops: false, start: span.start, end: span.end, rect, context, StudioTheme.cream.opacity(0.75))
        }
    }

    private func drawWave(_ wave: [Float], sourceStart: Double, loops: Bool, start: Double, end: Double, _ rect: CGRect, _ context: GraphicsContext, _ color: Color) {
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
            var index = Int((sourceStart + Double(x - rect.minX) / layout.pointsPerSecond) * 100)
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
                context.fill(Path(CGRect(x: x, y: row.y, width: width, height: row.height)), with: .color(StudioTheme.cream.opacity(0.35)))
            } else {
                context.fill(Path(CGRect(x: x - 0.5, y: row.y, width: segment.isClipStart ? 3 : 1, height: row.height)),
                             with: .color(segment.isClipStart ? StudioTheme.background : StudioTheme.danger.opacity(0.8)))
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

    private func drawHandles(_ bar: TimelineBar, _ context: GraphicsContext) {
        let rect = layout.rect(bar)
        for x in [rect.minX - 8, rect.maxX] {
            let handle = CGRect(x: x, y: rect.minY, width: 8, height: rect.height)
            context.fill(Path(roundedRect: handle, cornerRadius: 3), with: .color(StudioTheme.accent))
            context.fill(Path(CGRect(x: handle.midX - 0.75, y: handle.midY - 6, width: 1.5, height: 12)), with: .color(StudioTheme.background))
        }
    }
}
