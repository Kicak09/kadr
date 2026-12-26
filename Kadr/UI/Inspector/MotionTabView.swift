import SwiftUI

struct MotionTabView: View {
    @Environment(AppState.self) private var state

    var body: some View {
        let motion = state.document.motion
        InspectorSection(title: L.Motion.zoom) {
            Segments(selection: state.binding(\.motion.zoomMode), options: [.none, .punchIn, .breathing]) { mode in
                switch mode {
                case .none: L.Motion.none
                case .punchIn: L.Motion.punchIn
                case .breathing: L.Motion.breathing
                }
            }
            if motion.zoomMode != .none {
                ParameterSlider(title: L.Motion.amount, value: state.binding(\.motion.zoomAmount), range: 1...1.25, neutral: 1.05, format: ParameterSlider.percent)
            }
            if motion.zoomMode == .punchIn {
                Stepper(value: state.binding(\.motion.punchEvery), in: 1...6) { Text("\(L.Motion.every): \(motion.punchEvery)").font(StudioTheme.ui(13)) }
            }
        }
        InspectorSection(title: L.Motion.spring, startsClosed: true) {
            MenuRow(title: L.Motion.spring, selection: state.binding(\.motion.spring), options: SpringPreset.allCases, label: \.title)
            SpringGraph(solver: motion.spring.solver).frame(height: 70)
        }
        InspectorSection(title: L.Motion.curve, hint: L.Motion.curveHint, startsClosed: true) {
            BezierCurveEditor(curve: state.binding(\.motion.curve)).aspectRatio(1.4, contentMode: .fit)
            Button { state.edit { $0.motion.curve = .cinematic } } label: { Text(L.Common.reset).frame(maxWidth: .infinity) }.buttonStyle(.studio).disabled(motion.curve == .cinematic)
        }
        InspectorSection(title: L.Motion.transitions) {
            MenuRow(title: L.Timeline.transition, selection: state.binding(\.motion.defaultTransition.kind), options: TransitionKind.allCases) { kind in
                kind == .whipPan || kind == .gentleZoom ? "\(L.Motion.transition(kind)) (\(L.Motion.optional))" : L.Motion.transition(kind)
            }
            if motion.defaultTransition.kind != .cut {
                ParameterSlider(title: L.Timeline.transitionLength, value: state.binding(\.motion.defaultTransition.duration), range: 0.15...1.5, neutral: 0.5, format: ParameterSlider.seconds)
            }
            Button { applyToAll() } label: { Text(L.Motion.applyToAll).frame(maxWidth: .infinity) }.buttonStyle(.studio).disabled(state.document.clips.count < 2)
        }
        InspectorSection(title: L.Motion.reframe, hint: L.Motion.reframeHint) {
            Button { state.autoReframe() } label: { Text(L.Motion.reframe).frame(maxWidth: .infinity) }.buttonStyle(.studio).disabled(state.document.clips.isEmpty)
            Button { state.chooseObject(for: .reframe) } label: { Text(L.Tracking.reframe).frame(maxWidth: .infinity) }.buttonStyle(.studio)
                .disabled(state.document.clips.isEmpty || state.job != nil)
            if let item = state.currentVideo, !item.reframePath.isEmpty {
                Button { state.edit { $0.media[item.id]?.reframePath = [] } } label: { Text(L.Common.reset).frame(maxWidth: .infinity) }.buttonStyle(.studio)
            }
        }
    }

    private func applyToAll() {
        state.edit { document in
            document.editTimeline { document in
                for index in document.clips.indices.dropFirst() { document.clips[index].transition = document.motion.defaultTransition }
            }
        }
    }
}

private struct SpringGraph: View {
    let solver: SpringSolver

    var body: some View {
        Canvas { context, size in
            func y(_ value: Double) -> CGFloat { size.height * (1 - CGFloat(value) * 0.78) }
            var target = Path()
            target.move(to: CGPoint(x: 0, y: y(1)))
            target.addLine(to: CGPoint(x: size.width, y: y(1)))
            context.stroke(target, with: .color(StudioTheme.separator), lineWidth: 1)
            var path = Path()
            path.move(to: CGPoint(x: 0, y: y(0)))
            for step in 1...120 {
                let time = Double(step) / 120 * 1.6
                path.addLine(to: CGPoint(x: size.width * CGFloat(step) / 120, y: y(solver.value(at: time))))
            }
            context.stroke(path, with: .color(StudioTheme.accent), style: StrokeStyle(lineWidth: 2, lineCap: .round))
        }
        .accessibilityHidden(true)
    }
}

/// Two handles in a unit square, easy to draw with a Pencil. The thin line is the velocity.
struct BezierCurveEditor: View {
    @Binding var curve: CubicBezierCurve
    @State private var active: Int?

    private static let inset: CGFloat = 18
    /// Vertical range −0.25...1.25, so slight overshoot is possible.
    private static let overshoot = 0.25

    var body: some View {
        GeometryReader { proxy in
            let area = CGRect(origin: .zero, size: proxy.size).insetBy(dx: Self.inset, dy: Self.inset)
            ZStack {
                Canvas { context, _ in draw(context, area) }
                handle(0, area)
                handle(1, area)
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { drag in
                    let first = point(curve.x1, curve.y1, area)
                    let second = point(curve.x2, curve.y2, area)
                    let index = active ?? (distance(drag.startLocation, first) <= distance(drag.startLocation, second) ? 0 : 1)
                    active = index
                    set(index, drag.location, area)
                }
                .onEnded { _ in active = nil })
        }
        .background(StudioTheme.background, in: RoundedRectangle(cornerRadius: StudioTheme.radius))
    }

    private func distance(_ a: CGPoint, _ b: CGPoint) -> CGFloat { hypot(a.x - b.x, a.y - b.y) }

    private func point(_ x: Double, _ y: Double, _ area: CGRect) -> CGPoint {
        let height = 1 + 2 * Self.overshoot
        return CGPoint(x: area.minX + area.width * CGFloat(x), y: area.maxY - area.height * CGFloat((y + Self.overshoot) / height))
    }

    private func set(_ index: Int, _ location: CGPoint, _ area: CGRect) {
        let x = min(max(Double((location.x - area.minX) / area.width), 0), 1)
        let y = min(max(Double((area.maxY - location.y) / area.height) * (1 + 2 * Self.overshoot) - Self.overshoot, -Self.overshoot), 1 + Self.overshoot)
        curve = index == 0 ? CubicBezierCurve(x, y, curve.x2, curve.y2) : CubicBezierCurve(curve.x1, curve.y1, x, y)
    }

    private func handle(_ index: Int, _ area: CGRect) -> some View {
        let (x, y) = index == 0 ? (curve.x1, curve.y1) : (curve.x2, curve.y2)
        return Circle()
            .fill(StudioTheme.cream)
            .frame(width: 16, height: 16)
            .scaleEffect(active == index ? 1.3 : 1)
            .position(point(x, y, area))
            .accessibilityElement()
            .accessibilityLabel("\(L.Motion.curve) \(index + 1)")
            .accessibilityValue(String(format: "%.2f, %.2f", x, y))
            .accessibilityAdjustableAction { direction in
                let step = direction == .increment ? 0.05 : -0.05
                curve = index == 0 ? CubicBezierCurve(curve.x1 + step, curve.y1, curve.x2, curve.y2) : CubicBezierCurve(curve.x1, curve.y1, curve.x2 + step, curve.y2)
            }
    }

    private func draw(_ context: GraphicsContext, _ area: CGRect) {
        for value in [0.0, 0.5, 1.0] {
            var line = Path()
            line.move(to: point(0, value, area))
            line.addLine(to: point(1, value, area))
            line.move(to: point(value, 0, area))
            line.addLine(to: point(value, 1, area))
            context.stroke(line, with: .color(StudioTheme.separator), lineWidth: 1)
        }
        var arms = Path()
        arms.move(to: point(0, 0, area))
        arms.addLine(to: point(curve.x1, curve.y1, area))
        arms.move(to: point(1, 1, area))
        arms.addLine(to: point(curve.x2, curve.y2, area))
        context.stroke(arms, with: .color(StudioTheme.cream.opacity(0.6)), lineWidth: 1)

        let samples = (0...80).map { Double($0) / 80 }
        let velocities = samples.map { max(0, curve.velocity(at: $0)) }
        let fastest = max(velocities.max() ?? 1, 0.01)
        var speed = Path()
        speed.addLines(zip(samples, velocities).map { point($0, $1 / fastest * 0.9, area) })
        context.stroke(speed, with: .color(StudioTheme.secondary.opacity(0.6)), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))

        var path = Path()
        path.move(to: point(0, 0, area))
        path.addCurve(to: point(1, 1, area), control1: point(curve.x1, curve.y1, area), control2: point(curve.x2, curve.y2, area))
        context.stroke(path, with: .color(StudioTheme.accent), style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
    }
}
