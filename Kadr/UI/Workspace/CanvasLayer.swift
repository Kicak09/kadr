import SwiftUI

/// Direct work in the picture: tap to pick, drag to move, pinch or pull the handle to resize and turn.
struct CanvasLayer: View {
    @Environment(AppState.self) private var state
    /// Said once on this iPad
    @AppStorage("hint.dragsShots") private var hasHinted = false
    @State private var start: FrameTransform?
    @State private var key = ""
    @State private var isCenteredX = false
    @State private var isCenteredY = false
    /// Distance and angle between the middle and the finger when the handle was taken
    @State private var grip: (distance: Double, angle: Double)?

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            let element = state.preview.isPlaying ? nil : state.canvasElements.first { $0.selection == state.selection }
            ZStack(alignment: .topLeading) {
                Rectangle().fill(Color.white.opacity(0.001))
                    .gesture(DragGesture(minimumDistance: 6)
                        .onChanged { drag in move(drag, size) }
                        .onEnded { _ in finish() })
                    .simultaneousGesture(SpatialTapGesture().onEnded { tap in
                        state.preview.pause()
                        state.tapCanvas(CGPoint(x: tap.location.x / size.width, y: tap.location.y / size.height))
                    })
                    .simultaneousGesture(MagnifyGesture()
                        .onChanged { pinch in change { value, start in value.scale = min(max(start.scale * Double(pinch.magnification), 0.1), 4) } }
                        .onEnded { _ in finish() })
                    .simultaneousGesture(RotateGesture(minimumAngleDelta: .degrees(6))
                        .onChanged { turn in change { value, start in value.rotation = Self.straightened(start.rotation + turn.rotation.degrees) } }
                        .onEnded { _ in finish() })
                guides(size)
                if let element {
                    outline(element, size)
                    // What one finger may not move has no handle for it either.
                    if !element.isFilm || state.dragsShots { handle(element, size) }
                    leaderPoint(size)
                }
            }
        }
        .accessibilityHidden(true)
    }

    private func outline(_ element: CanvasElement, _ size: CGSize) -> some View {
        let corners = element.corners.map { CGPoint(x: $0.x * size.width, y: $0.y * size.height) }
        return Path { path in
            path.addLines(corners)
            path.closeSubpath()
        }
        .stroke(StudioTheme.accent, lineWidth: 2)
        // A shot may be larger than the picture; its frame stays off the panels.
        .clipped()
        .allowsHitTesting(false)
    }

    /// Always inside of the picture, even when the corner is not.
    private func handle(_ element: CanvasElement, _ size: CGSize) -> some View {
        let corner = element.corners[2]
        let place = CGPoint(x: min(max(corner.x * size.width, 10), size.width - 10), y: min(max(corner.y * size.height, 10), size.height - 10))
        let middle = CGPoint(x: element.center.x * size.width, y: element.center.y * size.height)
        return Circle().fill(StudioTheme.accent).frame(width: 14, height: 14)
            .overlay { Circle().strokeBorder(StudioTheme.background, lineWidth: 2) }
            .frame(width: 44, height: 44).contentShape(Rectangle())
            .position(place)
            .gesture(DragGesture(minimumDistance: 1, coordinateSpace: .named("canvas"))
                .onChanged { drag in
                    let (x, y) = (Double(drag.location.x - middle.x), Double(drag.location.y - middle.y))
                    let now = (distance: max((x * x + y * y).squareRoot(), 1), angle: atan2(y, x) * 180 / .pi)
                    let first = grip ?? now
                    if grip == nil { grip = now }
                    change { value, start in
                        value.scale = min(max(start.scale * now.distance / first.distance, 0.1), 4)
                        value.rotation = Self.straightened(start.rotation + now.angle - first.angle)
                    }
                }
                .onEnded { _ in finish() })
    }

    /// The end of a line from a title: it is put on the object with a finger.
    @ViewBuilder private func leaderPoint(_ size: CGSize) -> some View {
        if case .title(let id) = state.selection, let leader = state.document.titles.first(where: { $0.id == id })?.style.leader {
            ZStack {
                Circle().strokeBorder(StudioTheme.accent, lineWidth: 2).frame(width: 22, height: 22)
                Circle().fill(StudioTheme.accent).frame(width: 6, height: 6)
            }
            .frame(width: 44, height: 44).contentShape(Rectangle())
            .position(x: leader.x * size.width, y: leader.y * size.height)
            .gesture(DragGesture(minimumDistance: 1, coordinateSpace: .named("canvas")).onChanged { drag in
                state.edit("leader-\(id)") { document in
                    document.titles.update(id) { $0.style.leader = CalloutLeader(x: min(max(Double(drag.location.x / size.width), 0), 1), y: min(max(Double(drag.location.y / size.height), 0), 1)) }
                }
            })
        }
    }

    @ViewBuilder private func guides(_ size: CGSize) -> some View {
        if isCenteredX { Rectangle().fill(StudioTheme.playhead).frame(width: 1, height: size.height).offset(x: size.width / 2).allowsHitTesting(false) }
        if isCenteredY { Rectangle().fill(StudioTheme.playhead).frame(width: size.width, height: 1).offset(y: size.height / 2).allowsHitTesting(false) }
    }

    private func move(_ drag: DragGesture.Value, _ size: CGSize) {
        if start == nil {
            let point = CGPoint(x: drag.startLocation.x / size.width, y: drag.startLocation.y / size.height)
            let elements = state.canvasElements
            let isOnSelected = elements.first { $0.selection == state.selection }?.contains(point) ?? false
            // Moving something else selects it at once. The film below has to be picked with a tap first.
            let isFilmSelected = if case .clip = state.selection { true } else { false }
            if !isOnSelected || isFilmSelected, let hit = elements.first(where: { $0.contains(point) }), !hit.isFilm { state.selection = hit.selection }
        }
        guard let element = state.canvasElements.first(where: { $0.selection == state.selection }) else { return }
        // One finger does not reframe the film by accident; two fingers and the settings always do.
        guard !element.isFilm || state.dragsShots else {
            if !hasHinted { (hasHinted, state.message) = (true, L.Transform.fingerHint) }
            return
        }
        // Where the middle lies without any shift.
        let rest = CGPoint(x: element.center.x - element.transform.x, y: element.center.y - element.transform.y)
        change { value, start in
            (value.x, isCenteredX) = Self.snapped(start.x + Double(drag.translation.width / size.width), rest: Double(rest.x))
            (value.y, isCenteredY) = Self.snapped(start.y + Double(drag.translation.height / size.height), rest: Double(rest.y))
        }
    }

    /// Rests in the middle of the picture.
    private static func snapped(_ shift: Double, rest: Double) -> (Double, Bool) {
        abs(rest + shift - 0.5) < 0.012 ? (0.5 - rest, true) : (shift, false)
    }

    /// Rests at right angles.
    private static func straightened(_ angle: Double) -> Double {
        let straight = (angle / 90).rounded() * 90
        let value = abs(angle - straight) < 3 ? straight : angle
        return value > 180 ? value - 360 : value < -180 ? value + 360 : value
    }

    private func change(_ edit: (inout FrameTransform, FrameTransform) -> Void) {
        if start == nil {
            guard let track = state.selectedTransform else { return }
            state.preview.pause()
            start = track.value(at: state.transformTime)
            key = UUID().uuidString
        }
        guard let start else { return }
        state.placeSelection(key) { edit(&$0, start) }
    }

    private func finish() {
        start = nil
        grip = nil
        isCenteredX = false
        isCenteredY = false
    }
}

private extension CanvasElement {
    var isFilm: Bool { if case .clip = selection { true } else { false } }
}
