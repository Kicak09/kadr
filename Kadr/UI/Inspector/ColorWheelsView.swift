import SwiftUI

/// Shadows, midtones and highlights. The point moves slower than the finger, for small corrections.
struct ColorWheelsView: View {
    @Environment(AppState.self) private var state

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            WheelControl(title: L.Color.shadows, wheel: state.binding(\.look.shadowWheel))
            WheelControl(title: L.Color.midtones, wheel: state.binding(\.look.midtoneWheel))
            WheelControl(title: L.Color.highlights, wheel: state.binding(\.look.highlightWheel))
        }
    }
}

private struct WheelControl: View {
    let title: String
    @Binding var wheel: ColorWheel
    @State private var start: ColorWheel?
    @State private var levelStart = 0.0

    /// Clockwise from the right, like the angles of `ColorWheel.rgb` seen with y down.
    private static let hues: [Color] = [0xD8494A, 0xA750B6, 0x4B70CC, 0x3FA49C, 0x5EA848, 0xCBA33C, 0xD8494A].map { Color(hex: $0) }

    var body: some View {
        VStack(spacing: 6) {
            GeometryReader { proxy in
                let size = proxy.size.width
                let reach = size / 2 - 11
                ZStack {
                    Circle().strokeBorder(AngularGradient(colors: Self.hues, center: .center), lineWidth: 6)
                    Path { path in
                        path.move(to: CGPoint(x: size * 0.28, y: size / 2))
                        path.addLine(to: CGPoint(x: size * 0.72, y: size / 2))
                        path.move(to: CGPoint(x: size / 2, y: size * 0.28))
                        path.addLine(to: CGPoint(x: size / 2, y: size * 0.72))
                    }
                    .stroke(StudioTheme.hairline, lineWidth: 1)
                    Circle().strokeBorder(StudioTheme.text, lineWidth: 1.5).frame(width: 10, height: 10)
                        .position(x: size / 2 + CGFloat(wheel.x) * reach, y: size / 2 - CGFloat(wheel.y) * reach)
                }
                .contentShape(Circle())
                .gesture(DragGesture(minimumDistance: 1)
                    .onChanged { value in
                        let from = start ?? wheel
                        start = from
                        wheel = from.moved(toX: from.x + Double(value.translation.width / reach) * 0.5, y: from.y - Double(value.translation.height / reach) * 0.5)
                    }
                    .onEnded { _ in start = nil })
                .onTapGesture(count: 2) { wheel = ColorWheel() }
            }
            .aspectRatio(1, contentMode: .fit)
            SliderTrack(position: (wheel.level + 1) / 2, origin: 0.5)
                .overlay {
                    HorizontalPan(onChange: { share, isStart in
                        if isStart { levelStart = wheel.level }
                        wheel.level = min(max(levelStart + share * 2, -1), 1)
                    }, onReset: { wheel.level = 0 })
                }
                .frame(height: 26)
            Text(title).font(StudioTheme.ui(12)).foregroundStyle(wheel.isNeutral ? StudioTheme.secondary : StudioTheme.text)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(String(format: "%+.0f", wheel.level * 100))
        .accessibilityAdjustableAction { direction in wheel.level = min(max(wheel.level + (direction == .increment ? 0.1 : -0.1), -1), 1) }
    }
}

/// Waveform monitor of the picture in the preview.
struct ScopeView: View {
    @Environment(AppState.self) private var state

    var body: some View {
        let scope = state.preview.scope
        StudioTheme.well
            .overlay { if let image = scope.image { Image(decorative: image, scale: 1).resizable().padding(.vertical, 4) } }
            .overlay {
                VStack(spacing: 0) {
                    ForEach([0, 1, 2], id: \.self) { index in
                        StudioTheme.hairline.frame(height: 1)
                        if index < 2 { Spacer(minLength: 0) }
                    }
                }
                .padding(.vertical, 4)
            }
            .frame(height: 78)
            .overlay(alignment: .topTrailing) {
                Button { scope.isParade.toggle() } label: { Text("RGB").font(StudioTheme.number(11)).foregroundStyle(scope.isParade ? StudioTheme.accent : StudioTheme.secondary).padding(8).contentShape(Rectangle()) }
                    .buttonStyle(.plain).accessibilityLabel(L.Color.parade)
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(L.Color.scope)
            .onAppear { scope.isVisible = true }
            .onDisappear { scope.isVisible = false }
    }
}
