import SwiftUI

/// Speed of a clip on the main track: one value or a curve.
struct SpeedSection: View {
    let clip: VideoClip
    @Environment(AppState.self) private var state
    @State private var activePoint: Int?

    var body: some View {
        let item = state.document.media[clip.mediaID]
        let map = clip.map
        InspectorSection(title: L.Speed.title, startsClosed: true) {
            SpeedSlider(rate: Binding(get: { clip.speed.rate }, set: { rate in set { $0.rate = rate } }))
            Segments(selection: Binding(get: { clip.speed.curve.isEmpty ? clip.speed.rate : 0 }, set: { rate in set { $0 = ClipSpeed(rate: rate) } }),
                     options: [0.5, 1, 1.5, 2]) { SpeedSlider.text($0) }
            MenuRow(title: L.Speed.curve, selection: Binding(get: { shape }, set: { shape in
                activePoint = nil
                if let shape { set { $0.curve = shape.points } }
            }), options: SpeedShape.allCases.map(Optional.some) + (shape == nil ? [nil] : [])) { $0.map(L.Speed.shape) ?? L.Speed.custom }
            if !clip.speed.curve.isEmpty {
                SpeedCurveEditor(points: Binding(get: { clip.speed.curve }, set: { points in set { $0.curve = points } }), active: $activePoint, playhead: playhead)
                    .frame(height: 120)
                HStack(spacing: 8) {
                    Button { addPoint() } label: { Text(L.Speed.addPoint).frame(maxWidth: .infinity) }.disabled(clip.speed.curve.count >= 12)
                    Button { removePoint() } label: { Text(L.Speed.removePoint).frame(maxWidth: .infinity) }
                        .disabled(activePoint.map { $0 == 0 || $0 >= clip.speed.curve.count - 1 } ?? true)
                }
                .buttonStyle(.studio)
            }
            if !clip.speed.isNormal {
                Text(L.Speed.length(clip.sourceEnd - clip.sourceStart, map.duration)).font(StudioTheme.ui(12)).foregroundStyle(StudioTheme.secondary)
            }
            // Slow motion repeats frames when the recording has too few of them.
            if let item, item.frameRate * map.slowestRate < Double(state.document.frameRate) * 0.9, map.slowestRate < 0.95 {
                Text(L.Speed.fewFrames(Int(item.frameRate.rounded()))).font(StudioTheme.ui(12)).foregroundStyle(StudioTheme.accent)
            }
        }
    }

    private var shape: SpeedShape? { SpeedShape.allCases.first { $0.points == clip.speed.curve } }

    /// Share of the clip under the playhead.
    private var playhead: Double {
        guard clip.sourceEnd > clip.sourceStart else { return 0 }
        return min(max((state.transformTime - clip.sourceStart) / (clip.sourceEnd - clip.sourceStart), 0), 1)
    }

    private func set(_ change: (inout ClipSpeed) -> Void) {
        var speed = state.document.clips.first { $0.id == clip.id }?.speed ?? clip.speed
        change(&speed)
        state.setSpeed(speed, of: clip.id)
    }

    private func addPoint() {
        let position = min(max(playhead, 0.03), 0.97)
        let rate = ClipSpeed(rate: 1, curve: clip.speed.curve).rate(at: position)
        guard clip.speed.curve.allSatisfy({ abs($0.position - position) > 0.02 }) else { return }
        let index = clip.speed.curve.firstIndex { $0.position > position } ?? clip.speed.curve.count - 1
        set { $0.curve.insert(SpeedPoint(position: position, rate: rate), at: index) }
        activePoint = index
    }

    private func removePoint() {
        guard let index = activePoint, index > 0, index < clip.speed.curve.count - 1 else { return }
        set { $0.curve.remove(at: index) }
        activePoint = nil
    }
}

/// 0.1x to 10x on a logarithmic scale, so 1x lies in the middle.
struct SpeedSlider: View {
    @Binding var rate: Double

    var body: some View {
        ParameterSlider(title: L.Speed.rate, value: Binding(
            get: { log10(rate) },
            set: { value in
                let raw = pow(10, value)
                // Holds on to the original speed.
                rate = abs(raw - 1) < 0.03 ? 1 : (raw * 100).rounded() / 100
            }), range: -1...1, neutral: 0) { Self.text(pow(10, $0)) }
    }

    nonisolated static func text(_ rate: Double) -> String {
        let rounded = (rate * 100).rounded() / 100
        return (rounded == rounded.rounded() ? String(format: "%.0f", rounded) : String(format: "%.4g", rounded)) + "×"
    }
}

private struct SpeedCurveEditor: View {
    @Binding var points: [SpeedPoint]
    @Binding var active: Int?
    let playhead: Double
    @State private var isDragging = false

    var body: some View {
        GeometryReader { proxy in
            let area = CGRect(origin: .zero, size: proxy.size).insetBy(dx: 10, dy: 10)
            Canvas { context, _ in draw(context, area) }
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0)
                    .onChanged { drag in
                        if !isDragging {
                            isDragging = true
                            active = points.indices.min { distance(points[$0], drag.startLocation, area) < distance(points[$1], drag.startLocation, area) }
                        }
                        if hypot(drag.translation.width, drag.translation.height) > 3 { move(to: drag.location, area) }
                    }
                    .onEnded { _ in isDragging = false })
        }
        .background(StudioTheme.well, in: RoundedRectangle(cornerRadius: StudioTheme.radius))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L.Speed.curve)
    }

    private func place(_ position: Double, _ rate: Double, _ area: CGRect) -> CGPoint {
        CGPoint(x: area.minX + area.width * CGFloat(position), y: area.midY - area.height / 2 * CGFloat(log10(rate)))
    }

    private func distance(_ point: SpeedPoint, _ location: CGPoint, _ area: CGRect) -> CGFloat {
        let place = place(point.position, point.rate, area)
        return hypot(place.x - location.x, place.y - location.y)
    }

    private func move(to location: CGPoint, _ area: CGRect) {
        guard let index = active, points.indices.contains(index) else { return }
        var changed = points
        let height = min(max(Double((area.midY - location.y) / (area.height / 2)), -1), 1)
        changed[index].rate = abs(height) < 0.04 ? 1 : pow(10, height)
        // The ends stay at the ends; the others stay between their neighbours.
        if index > 0, index < points.count - 1 {
            let position = Double((location.x - area.minX) / area.width)
            changed[index].position = min(max(position, points[index - 1].position + 0.02), points[index + 1].position - 0.02)
        }
        points = changed
    }

    private func draw(_ context: GraphicsContext, _ area: CGRect) {
        for rate in [10, 1, 0.1] {
            var line = Path()
            line.move(to: place(0, rate, area))
            line.addLine(to: place(1, rate, area))
            context.stroke(line, with: .color(StudioTheme.hairline), lineWidth: 1)
            context.draw(Text(SpeedSlider.text(rate)).font(StudioTheme.number(9)).foregroundStyle(StudioTheme.secondary),
                         at: CGPoint(x: area.minX, y: place(0, rate, area).y + (rate == 0.1 ? -7 : 7)), anchor: .leading)
        }
        var head = Path()
        head.move(to: place(playhead, 10, area))
        head.addLine(to: place(playhead, 0.1, area))
        context.stroke(head, with: .color(StudioTheme.playhead), lineWidth: 1)
        var path = Path()
        path.addLines(points.map { place($0.position, $0.rate, area) })
        context.stroke(path, with: .color(StudioTheme.text), lineWidth: 1.5)
        for (index, point) in points.enumerated() {
            let center = place(point.position, point.rate, area)
            let size: CGFloat = index == active ? 12 : 8
            context.fill(Path(ellipseIn: CGRect(x: center.x - size / 2, y: center.y - size / 2, width: size, height: size)),
                         with: .color(index == active ? StudioTheme.accent : StudioTheme.text))
        }
    }
}
