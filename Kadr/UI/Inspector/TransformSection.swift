import SwiftUI

/// Position, size, rotation and opacity of the selected element, with keyframes.
struct TransformSection: View {
    @Environment(AppState.self) private var state

    var body: some View {
        if let track = state.selectedTransform {
            let time = state.transformTime
            let isOnKey = track.key(near: time) != nil
            InspectorSection(title: L.Transform.title) {
                HStack(spacing: 4) {
                    Button { state.editTransform { $0.toggleKey(at: time) } } label: {
                        Label(isOnKey ? L.Transform.removeKey : L.Transform.addKey, systemImage: isOnKey ? "diamond.fill" : "diamond").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.studio(active: isOnKey))
                    Button { state.seekToKey(forward: false) } label: { Image(systemName: "chevron.left") }.buttonStyle(.tool).accessibilityLabel(L.Transform.previousKey)
                    Button { state.seekToKey(forward: true) } label: { Image(systemName: "chevron.right") }.buttonStyle(.tool).accessibilityLabel(L.Transform.nextKey)
                }
                Menu {
                    ForEach(CameraMove.allCases) { move in Button(L.Transform.move(move)) { state.applyCameraMove(move) } }
                } label: { Text(L.Transform.moves).frame(maxWidth: .infinity) }
                    .menuStyle(.button)
                    .buttonStyle(.studio)
                switch state.selection {
                case .overlay, .title: AttachButton()
                case .clip, .audio, nil: EmptyView()
                }
                ParameterSlider(title: L.Transform.scale, value: bind(\.scale, track, time), range: 0.1...4, neutral: 1, isCentered: true, format: ParameterSlider.percent)
                ParameterSlider(title: L.Transform.x, value: bind(\.x, track, time), range: -1...1, neutral: 0)
                ParameterSlider(title: L.Transform.y, value: bind(\.y, track, time), range: -1...1, neutral: 0)
                ParameterSlider(title: L.Transform.rotation, value: bind(\.rotation, track, time), range: -180...180, neutral: 0) { String(format: "%.0f°", $0) }
                ParameterSlider(title: L.Transform.opacity, value: bind(\.opacity, track, time), range: 0...1, neutral: 1, format: ParameterSlider.percent)
                if track.keys.count > 1 {
                    ToggleRow(title: L.Transform.linear, isOn: Binding(get: { track.isLinear }, set: { value in state.editTransform { $0.isLinear = value } }))
                }
                if !track.isNeutral { Button { state.editTransform { $0 = TransformTrack() } } label: { Text(L.Common.reset).frame(maxWidth: .infinity) }.buttonStyle(.studio) }
            }
        }
    }

    private func bind(_ path: WritableKeyPath<FrameTransform, Double>, _ track: TransformTrack, _ time: Double) -> Binding<Double> {
        Binding(get: { track.value(at: time)[keyPath: path] }, set: { value in state.placeSelection("transform-\(String(describing: path))") { $0[keyPath: path] = value } })
    }
}

/// One finger moves the selected element in the preview, two fingers resize and turn it.
struct TransformGestureLayer: View {
    @Environment(AppState.self) private var state
    @State private var start: FrameTransform?
    @State private var key = ""

    var body: some View {
        if let track = state.selectedTransform {
            GeometryReader { proxy in
                Rectangle().fill(.clear)
                    .overlay { Rectangle().strokeBorder(StudioTheme.accent, lineWidth: 1) }
                    .contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance: 4)
                        .onChanged { drag in
                            change(track) { value, start in
                                value.x = snapped(start.x + Double(drag.translation.width / proxy.size.width))
                                value.y = snapped(start.y + Double(drag.translation.height / proxy.size.height))
                            }
                        }
                        .onEnded { _ in start = nil })
                    .simultaneousGesture(MagnifyGesture()
                        .onChanged { pinch in change(track) { value, start in value.scale = min(max(start.scale * Double(pinch.magnification), 0.1), 4) } }
                        .onEnded { _ in start = nil })
                    .simultaneousGesture(RotateGesture(minimumAngleDelta: .degrees(6))
                        .onChanged { turn in
                            change(track) { value, start in
                                let angle = start.rotation + turn.rotation.degrees
                                // Rests at right angles.
                                let straight = (angle / 90).rounded() * 90
                                value.rotation = abs(angle - straight) < 3 ? straight : angle
                            }
                        }
                        .onEnded { _ in start = nil })
            }
            .accessibilityHidden(true)
        }
    }

    /// Rests in the middle.
    private func snapped(_ value: Double) -> Double { abs(value) < 0.012 ? 0 : value }

    private func change(_ track: TransformTrack, _ edit: (inout FrameTransform, FrameTransform) -> Void) {
        if start == nil {
            state.preview.pause()
            start = track.value(at: state.transformTime)
            key = UUID().uuidString
        }
        guard let start else { return }
        state.placeSelection(key) { edit(&$0, start) }
    }
}
