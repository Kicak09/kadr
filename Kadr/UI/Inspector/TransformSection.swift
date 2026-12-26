import SwiftUI

/// Position, size, rotation and opacity of the selected element, with keyframes.
struct TransformSection: View {
    @Environment(AppState.self) private var state

    var body: some View {
        if let track = state.selectedTransform {
            let time = state.transformTime
            let isOnKey = track.key(near: time) != nil
            InspectorSection(title: L.Transform.title, startsClosed: state.selection?.isShot == true) {
                if case .clip = state.selection { ToggleRow(title: L.Transform.byFinger, isOn: Binding(get: { state.dragsShots }, set: { state.dragsShots = $0 })) }
                if state.selection != .captions {
                    HStack(spacing: 4) {
                        Button { state.editTransform { $0.toggleKey(at: time) } } label: {
                            Label(isOnKey ? L.Transform.removeKey : L.Transform.addKey, systemImage: isOnKey ? "diamond.fill" : "diamond").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.studio(on: isOnKey))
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
                    case .clip, .audio, .captions, nil: EmptyView()
                    }
                    BasicActions()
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

/// Turning, mirroring and copying in one row.
private struct BasicActions: View {
    @Environment(AppState.self) private var state

    var body: some View {
        HStack(spacing: 4) {
            Button { state.turnSelection() } label: { Label(L.Transform.turn, systemImage: "rotate.right").frame(maxWidth: .infinity) }
            switch state.selection {
            case .clip, .overlay:
                Button { state.mirrorSelection() } label: { Label(L.Transform.mirror, systemImage: "arrow.left.and.right.righttriangle.left.righttriangle.right").frame(maxWidth: .infinity) }
            default: EmptyView()
            }
        }
        .buttonStyle(.studio)
    }
}
