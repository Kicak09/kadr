import SwiftUI

/// Steadies a shot filmed by hand.
struct StabilizationSection: View {
    let clip: VideoClip
    @Binding var strength: Double
    @Environment(AppState.self) private var state

    var body: some View {
        InspectorSection(title: L.Tracking.stabilization, startsClosed: true) {
            ToggleRow(title: L.Tracking.stabilize, isOn: Binding(get: { clip.stabilization.isOn }, set: { state.stabilize(clip.id, isOn: $0) }))
            if clip.stabilization.isActive {
                ParameterSlider(title: L.Tracking.strength, value: $strength, range: 0...1, neutral: 0.5, format: ParameterSlider.percent)
                if let path = StabilizerCache.shared.path(for: clip.stabilization) {
                    Text(L.Tracking.crop(Int(((path.zoom - 1) * 100).rounded()))).font(StudioTheme.ui(11)).foregroundStyle(StudioTheme.secondary)
                }
            }
        }
        .disabled(state.job != nil)
    }
}

/// Ties a title or insert to something in the picture.
struct AttachButton: View {
    @Environment(AppState.self) private var state

    var body: some View {
        Menu {
            Button(L.Tracking.position) { state.chooseObject(for: .attach(followsSize: false)) }
            Button(L.Tracking.positionAndSize) { state.chooseObject(for: .attach(followsSize: true)) }
        } label: { Text(L.Tracking.attach).frame(maxWidth: .infinity) }
            .menuStyle(.button)
            .buttonStyle(.studio)
            .disabled(state.job != nil || state.document.clips.isEmpty)
    }
}

/// Draws the box around the object in the preview.
struct ObjectSelectionLayer: View {
    @Environment(AppState.self) private var state
    @State private var box: CGRect?

    var body: some View {
        if state.tracking != nil {
            GeometryReader { proxy in
                ZStack(alignment: .topLeading) {
                    Rectangle().fill(StudioTheme.background.opacity(0.35)).contentShape(Rectangle())
                    if let box {
                        Rectangle().strokeBorder(StudioTheme.accent, lineWidth: 2)
                            .frame(width: box.width, height: box.height)
                            .offset(x: box.minX, y: box.minY)
                    }
                    HStack {
                        Text(L.Tracking.draw).font(StudioTheme.ui(13, weight: .medium))
                        Spacer()
                        Button(L.Common.cancel) { state.tracking = nil }.buttonStyle(.studio)
                    }
                    .padding(10)
                    .background(StudioTheme.panel)
                }
                .gesture(DragGesture(minimumDistance: 8)
                    .onChanged { drag in box = area(drag, proxy.size) }
                    .onEnded { drag in
                        let area = area(drag, proxy.size)
                        box = nil
                        guard area.width > 16, area.height > 16 else { return }
                        state.track(CGRect(x: area.minX / proxy.size.width, y: area.minY / proxy.size.height,
                                           width: area.width / proxy.size.width, height: area.height / proxy.size.height))
                    })
            }
        }
    }

    private func area(_ drag: DragGesture.Value, _ size: CGSize) -> CGRect {
        CGRect(x: min(drag.startLocation.x, drag.location.x), y: min(drag.startLocation.y, drag.location.y),
               width: abs(drag.translation.width), height: abs(drag.translation.height)).intersection(CGRect(origin: .zero, size: size))
    }
}
