import SwiftUI

/// The film below the playhead. A wide piece of it is drawn once and pushed along, so a step of the playhead costs next to nothing.
struct MovingTracks: View {
    let content: TimelineContent
    let layout: TimelineLayout
    let selection: TimelineSelection?
    let picked: Set<UUID>
    let cache: TimelineMediaCache
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        let window = layout.window
        ZStack(alignment: .topLeading) {
            TimelineCanvas(content: content, layout: window.layout, selection: selection, picked: picked, cache: cache, revision: cache.revision).equatable()
                .frame(width: window.layout.size.width, height: layout.size.height)
                // On whole pixels the names stay sharp.
                .offset(x: (window.x * displayScale).rounded() / displayScale)
            PinnedNames(content: content, layout: layout, selection: selection, picked: picked)
        }
        .frame(width: layout.size.width, height: layout.size.height, alignment: .topLeading)
        .accessibilityHidden(true)
    }
}

/// It never moves.
struct Playhead: View {
    var body: some View {
        ZStack(alignment: .top) {
            StudioTheme.playhead.frame(width: 1.5)
            Path { path in path.addLines([CGPoint(x: 0, y: 0), CGPoint(x: 12, y: 0), CGPoint(x: 6, y: 9)]) }.fill(StudioTheme.playhead).frame(width: 12, height: 9)
        }
        .frame(width: 12)
        .allowsHitTesting(false).accessibilityHidden(true)
    }
}

extension TimelineLayout {
    /// Where the name of a bar begins. The handle of a chosen neighbour and the bow tie of a transition push it to the right.
    fileprivate func nameX(_ bar: TimelineBar, in content: TimelineContent, chosen: TimelineBar?) -> CGFloat {
        let rect = rect(bar)
        var x = rect.minX
        if let chosen, chosen.lane == bar.lane, chosen.line == bar.line, chosen.id != bar.id {
            let handle = self.rect(chosen).maxX + 12
            if handle > rect.minX, handle < rect.minX + 70 { x = handle }
        }
        if case .clip(let id) = bar.selection, let first = content.pieces[id]?.first, first.start > 0.01, first.transition.kind != .cut { x = max(x, rect.minX + CGFloat(first.transition.duration * pointsPerSecond)) }
        return x + 5
    }
}

/// Names whose beginning has left the screen stay at its edge.
private struct PinnedNames: View {
    let content: TimelineContent
    let layout: TimelineLayout
    let selection: TimelineSelection?
    let picked: Set<UUID>

    var body: some View {
        let chosen = content.bars.first { $0.selection == selection }
        let edge = layout.time(at: layout.headerWidth)
        let bars = content.bars.filter { $0.start < edge + 1 && $0.end > edge && layout.nameX($0, in: content, chosen: chosen) < layout.headerWidth + 5 && !content.document.isOff($0.lane.code) }
        Canvas { context, _ in
            for bar in bars {
                let rect = layout.rect(bar)
                var inner = context
                inner.clip(to: Path(CGRect(x: 0, y: TimelineLayout.rulerHeight, width: layout.size.width, height: layout.size.height)))
                inner.clip(to: Path(CGRect(x: layout.headerWidth, y: rect.minY, width: max(0, rect.maxX - layout.headerWidth), height: rect.height)))
                let isPicture = bar.lane == .video || bar.lane == .overlays
                let name = inner.resolve(Text(bar.title).font(StudioTheme.ui(10.5, weight: .medium)).foregroundStyle(StudioTheme.text))
                let width = name.measure(in: CGSize(width: 1000, height: 100)).width
                let height = isPicture ? min(14, rect.height) : rect.height
                // It covers the name that is just leaving, but not the frame of a chosen bar.
                let inset: CGFloat = bar.selection == selection || picked.contains(bar.id) ? 1 : 0
                inner.fill(Path(CGRect(x: layout.headerWidth, y: rect.minY + inset, width: width + 10, height: height - 2 * inset)), with: .color(isPicture ? StudioTheme.separator : StudioTheme.track(bar.lane).fill))
                inner.draw(name, at: CGPoint(x: layout.headerWidth + 5, y: rect.minY + height / 2), anchor: .leading)
            }
        }
    }
}

private struct TimelineCanvas: View, Equatable {
    let content: TimelineContent
    let layout: TimelineLayout
    let selection: TimelineSelection?
    let picked: Set<UUID>
    let cache: TimelineMediaCache
    /// Pictures and waves that have arrived
    let revision: Int

    private var document: ProjectDocument { content.document }
    private var edl: EditDecisionList { content.edl }

    nonisolated static func == (left: Self, right: Self) -> Bool {
        left.content.revision == right.content.revision && left.content.bars == right.content.bars && left.layout == right.layout && left.selection == right.selection && left.picked == right.picked && left.revision == right.revision
    }

    var body: some View {
        Canvas { context, _ in
            let chosen = content.bars.first { $0.selection == selection }
            cache.startRound()
            drawRows(context)
            drawVoice(context)
            drawCues(context)
            for bar in content.bars { draw(bar, chosen, context) }
            drawSwitchedOff(context)
            drawCuts(context)
            drawKeys(context)
            if let chosen { drawHandles(chosen, context) }
            // Rows that were pushed up go below the ruler.
            drawRuler(context)
            drawMarkers(context)
        }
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
        for row in layout.rows where document.isOff(row.lane.code) {
            context.fill(Path(CGRect(x: layout.headerWidth, y: row.y, width: layout.size.width, height: row.height)), with: .color(StudioTheme.background.opacity(0.72)))
        }
    }

    private func drawRows(_ context: GraphicsContext) {
        for row in layout.rows {
            context.fill(Path(CGRect(x: layout.headerWidth, y: row.y, width: layout.size.width, height: row.height)), with: .color(Color(hex: 0x1A1A1A)))
        }
    }

    /// Phrases of the captions. They belong to the words, so they are moved by cutting the text.
    private func drawCues(_ context: GraphicsContext) {
        let row = layout.row(.captions)
        let colors = StudioTheme.track(.captions)
        for cue in content.cues where cue.end > layout.visible.start && cue.start < layout.visible.end {
            let rect = CGRect(x: layout.x(cue.start), y: row.y + 1, width: max(3, CGFloat((cue.end - cue.start) * layout.pointsPerSecond) - 1), height: row.height - 2)
            let shape = Path(roundedRect: rect, cornerRadius: 2)
            context.fill(shape, with: .color(colors.fill))
            guard rect.width > 24 else { continue }
            var inner = context
            inner.clip(to: shape)
            inner.draw(Text(cue.text).font(StudioTheme.ui(10.5)).foregroundStyle(StudioTheme.text), at: CGPoint(x: max(rect.minX, layout.headerWidth) + 5, y: rect.midY), anchor: .leading)
        }
    }

    private func draw(_ bar: TimelineBar, _ chosen: TimelineBar?, _ context: GraphicsContext) {
        let rect = layout.rect(bar)
        guard rect.maxX > layout.headerWidth, rect.minX < layout.size.width else { return }
        let shape = Path(roundedRect: rect, cornerRadius: 2)
        let colors = StudioTheme.track(bar.lane)
        context.fill(shape, with: .color(colors.fill))
        var inner = context
        inner.clip(to: shape)
        var isDrawing = false
        switch bar.selection {
        case .clip(let id):
            for segment in content.pieces[id] ?? [] { drawPictures(segment.mediaID, map: segment.map, start: segment.start, end: segment.end, rect, inner) }
        case .overlay(let id):
            if let clip = content.overlays[id], clip.effect == nil {
                isDrawing = clip.isGraphic == true
                // Dark lines need a light ground, as they have in the film.
                if clip.isInk == true || clip.blend == .multiply { inner.fill(Path(rect), with: .color(StudioTheme.secondary)) }
                drawPictures(clip.mediaID, map: clip.map, start: clip.start, end: clip.end, rect, inner, paint: TimelineMediaCache.Paint(clip))
            }
        case .audio(let id):
            if let clip = content.sounds[id] {
                let wave = cache.waveform(AudioLibraryManager.url(for: clip.asset))
                drawWave(wave, map: TimeMap(sourceStart: clip.sourceStart, duration: 1, rate: 1), loops: clip.loops, rect, inner, colors.detail.opacity(0.8))
            }
        case .title, .captions: break
        }
        let isPicture = bar.lane == .video || bar.lane == .overlays
        // The name of a film sits on a dark strip, so it stays readable on every picture. A white drawing would run through its own name.
        let strip = min(14, rect.height)
        if isPicture { inner.fill(Path(CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: strip)), with: .color(.black.opacity(isDrawing ? 0.9 : 0.55))) }
        let name = inner.resolve(Text(bar.title).font(StudioTheme.ui(10.5, weight: .medium)).foregroundStyle(StudioTheme.text))
        let place = CGPoint(x: layout.nameX(bar, in: content, chosen: chosen), y: isPicture ? rect.minY + strip / 2 : rect.midY)
        if case .audio = bar.selection {
            // The wave does not run through the letters.
            let size = name.measure(in: CGSize(width: 1000, height: 100))
            inner.fill(Path(CGRect(x: place.x - 5, y: rect.minY, width: size.width + 10, height: rect.height)), with: .color(colors.fill.opacity(0.9)))
        }
        inner.draw(name, at: place, anchor: .leading)
        if bar.id == chosen?.id || picked.contains(bar.id) { context.stroke(shape, with: .color(StudioTheme.accent), lineWidth: 2) }
    }

    private func drawPictures(_ mediaID: UUID, map: TimeMap, start: Double, end: Double, _ rect: CGRect, _ context: GraphicsContext, paint: TimelineMediaCache.Paint? = nil) {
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
            if let image = cache.thumbnail(item, at: time, paint: paint, isPassing: true) {
                clipped.draw(Image(decorative: image, scale: 1), in: CGRect(x: x, y: rect.minY, width: width, height: rect.height))
            }
            x += width
        }
    }

    private func drawVoice(_ context: GraphicsContext) {
        let row = layout.row(.voice)
        for span in content.voice {
            guard let item = document.media[span.mediaID], span.end > layout.visible.start, span.start < layout.visible.end else { continue }
            let source = TranscriptEngine.audioSource(of: item.playable)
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
        for bar in content.bars {
            guard let times = content.keys[bar.id] else { continue }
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
