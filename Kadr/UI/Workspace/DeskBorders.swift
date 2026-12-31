import SwiftUI

private struct PanelWidthKey: EnvironmentKey { static let defaultValue: Double? = nil }

extension EnvironmentValues {
    /// Width of the panel around the cards; `nil` outside the panels of the studio
    var panelWidth: Double? {
        get { self[PanelWidthKey.self] }
        set { self[PanelWidthKey.self] = newValue }
    }
}

/// Which panels are open, and the way back to the usual arrangement
struct LayoutMenu: View {
    let isWide: Bool
    let isUpright: Bool
    @Environment(AppState.self) private var state

    var body: some View {
        Menu {
            // Narrow windows show one panel beside the picture; the button beside this one changes it.
            ForEach(DeskLayout.Part.allCases.filter { isWide || isUpright || $0 != .library }) { part in
                Toggle(L.Bar.part(part), isOn: Binding(get: { state.layout.shows(part) }, set: { isOn in
                    withAnimation(StudioTheme.spring) { state.arrange { if isOn != $0.shows(part) { $0.turn(part) } }; state.isPreviewLarge = false }
                }))
            }
            if isWide, !isUpright {
                Section {
                    Toggle(L.Bar.tallLibrary, isOn: Binding(get: { state.layout.isTall }, set: { isOn in
                        withAnimation(StudioTheme.spring) { state.arrange { $0.isTall = isOn; $0.hidden.remove(.library) }; state.isPreviewLarge = false }
                    }))
                }
            }
            Section { restore }
        } label: { Image(systemName: "rectangle.3.group") }
            .menuStyle(.button).buttonStyle(.tool).accessibilityLabel(L.Bar.windows).help(L.Bar.windows)
        if isWide, !isUpright, !state.layout.isUsual {
            // Only the picture: the bar has no room for the words.
            Button { reset() } label: { Image(systemName: "arrow.counterclockwise") }.buttonStyle(.tool).accessibilityLabel(L.Bar.usualLayout).help(L.Bar.usualLayout)
        }
    }

    private var restore: some View {
        Button(L.Bar.usualLayout, systemImage: "arrow.counterclockwise") { reset() }.disabled(state.layout.isUsual)
    }

    private func reset() { withAnimation(StudioTheme.spring) { state.arrange { $0 = DeskLayout() } } }
}

/// A border that follows the finger. Far enough to the edge the panel goes away, and comes back when the finger does.
struct PanelBorder: View {
    let part: DeskLayout.Part
    let path: WritableKeyPath<DeskLayout, Double?>
    /// Size of the panel now
    let size: Double
    let least: Double
    /// Side of the border on which the panel lies
    let edge: Edge
    /// Width of the whole, when the size is kept as a part of it
    var whole = 1.0
    /// Whether the edge of the screen takes the panel away
    var hides = true
    @Environment(AppState.self) private var state
    @State private var start: (size: Double, before: Double?)? = nil
    @GestureState private var isHeld = false

    private var isUpright: Bool { edge == .leading || edge == .trailing }

    var body: some View {
        Capsule().fill(isHeld ? StudioTheme.accent : StudioTheme.secondary.opacity(0.55))
            .frame(width: isUpright ? 4 : 44, height: isUpright ? 44 : 4)
            .frame(maxWidth: isUpright ? 20 : .infinity, maxHeight: isUpright ? .infinity : 20)
            .contentShape(Rectangle())
            .hoverEffect()
            .gesture(
                DragGesture(minimumDistance: 2, coordinateSpace: .global)
                    .updating($isHeld) { _, held, _ in held = true }
                    .onChanged { value in
                        let from = start ?? (size, state.layout[keyPath: path])
                        start = from
                        let way = isUpright ? value.translation.width : value.translation.height
                        put(from.size + (edge == .leading || edge == .top ? way : -way), from.before)
                    }
            )
            // Also when the system takes the finger away
            .onChange(of: isHeld) { _, held in if !held { start = nil; state.layout.save() } }
            .onTapGesture(count: 2) { withAnimation(StudioTheme.spring) { state.arrange { $0[keyPath: path] = nil } } }
            .accessibilityElement()
            .accessibilityLabel(L.Bar.partSize(part)).accessibilityHint(L.Bar.partSizeHint).accessibilityValue("\(Int(size))")
            .accessibilityAdjustableAction { direction in
                put(max(least, size + (direction == .increment ? 30 : -30)), state.layout[keyPath: path])
                state.layout.save()
            }
    }

    private func put(_ size: Double, _ before: Double?) {
        var layout = state.layout
        layout.drag(part, path, to: hides ? size : max(size, least), least: least, before: before)
        if whole > 1, layout.shows(part), let size = layout[keyPath: path] { layout[keyPath: path] = size / whole }
        // In a narrow window the library stands in the place of the settings.
        if !layout.shows(part), part == .settings { state.showsBrowser = false }
        let isSwitched = layout.hidden != state.layout.hidden
        if layout != state.layout { state.layout = layout }
        // The border itself may go away with its panel.
        if isSwitched { layout.save() }
    }
}

/// What is left of a panel that was put away: a narrow edge that brings it back
struct PanelStrip: View {
    let part: DeskLayout.Part
    let edge: Edge
    @Environment(AppState.self) private var state

    var body: some View {
        let isUpright = edge == .leading || edge == .trailing
        Button { withAnimation(StudioTheme.spring) { state.reveal(part) } } label: {
            HStack(spacing: 6) {
                Image(systemName: isUpright ? "chevron.down" : "chevron.up").font(StudioTheme.ui(10, weight: .semibold))
                    .rotationEffect(.degrees(edge == .leading ? 180 : 0))
                Text(L.Bar.part(part)).font(StudioTheme.ui(11))
            }
            .foregroundStyle(StudioTheme.secondary)
            .fixedSize()
            .rotationEffect(.degrees(isUpright ? 90 : 0))
            .frame(minWidth: 0, maxWidth: isUpright ? DeskLayout.strip : .infinity, minHeight: 0, maxHeight: isUpright ? .infinity : DeskLayout.strip)
            .background(StudioTheme.panel)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .hoverEffect()
        .accessibilityLabel(L.Bar.showPart(part))
    }
}
