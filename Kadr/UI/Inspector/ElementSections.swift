import SwiftUI

/// Colours that occur in the film and the user's own ones.
struct FilmSwatches: View {
    @Binding var color: RGBAColor
    @Environment(AppState.self) private var state

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if !state.filmColors.isEmpty {
                row(L.Colors.fromFilm, state.filmColors + [.white, RGBAColor(hex: 0x111111)])
            }
            HStack(alignment: .top) {
                row(L.Colors.mine, state.ownColors)
                Button { state.toggleOwnColor(color) } label: { Image(systemName: state.ownColors.contains(color) ? "minus.circle" : "plus.circle") }
                    .buttonStyle(.tool).accessibilityLabel(L.Colors.keep)
            }
        }
        .task(id: state.filmColorsKey) { await state.loadFilmColors() }
    }

    private func row(_ title: String, _ colors: [RGBAColor]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(StudioTheme.ui(12)).foregroundStyle(StudioTheme.secondary)
            // As many rows as it takes: the panel does not grow with the colours.
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 36), spacing: 0)], alignment: .leading, spacing: 0) {
                ForEach(colors, id: \.self) { swatch in
                    Button { color = swatch } label: {
                        Circle().fill(Color(swatch)).frame(width: 28, height: 28)
                            .overlay { Circle().strokeBorder(swatch == color ? StudioTheme.accent : StudioTheme.separator, lineWidth: swatch == color ? 3 : 1) }
                            .frame(width: 36, height: 44).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(title): \(L.Colors.name(swatch))")
                    .accessibilityAddTraits(swatch == color ? .isSelected : [])
                }
            }
        }
    }
}

/// Asks for a name and saves something into the pack "Moje".
struct SaveTemplateButton: View {
    let suggestion: String
    var title = L.Packs.saveTemplate
    let save: (String) -> Void
    @State private var isNaming = false
    @State private var name = ""

    var body: some View {
        Button { name = String(suggestion.prefix(28)); isNaming = true } label: { Label(title, systemImage: "square.and.arrow.down").frame(maxWidth: .infinity) }
            .buttonStyle(.studio)
            .alert(L.Packs.name, isPresented: $isNaming) {
                TextField(L.Packs.name, text: $name)
                Button(L.Common.save) {
                    let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !trimmed.isEmpty { save(trimmed) }
                }
                Button(L.Common.cancel, role: .cancel) {}
            }
    }
}

struct MatchFilmButton: View {
    @Environment(AppState.self) private var state

    var body: some View {
        Button { state.matchSelectionToFilm() } label: { Label(L.Colors.match, systemImage: "eyedropper.halffull").frame(maxWidth: .infinity) }
            .buttonStyle(.studio).disabled(state.document.clips.isEmpty)
    }
}

/// What the drawn object does by itself: a battery charges, a switch switches.
struct ObjectMotionSection: View {
    let clip: OverlayClip
    let motion: ObjectMotion
    @Environment(AppState.self) private var state

    private func bind<Value: Equatable>(_ path: WritableKeyPath<ObjectMotion, Value>, plays: Bool = true) -> Binding<Value> {
        Binding(get: { motion[keyPath: path] }, set: { value in
            guard motion[keyPath: path] != value else { return }
            state.edit("\(clip.id)-object-\(String(describing: path))") { $0.overlays.update(clip.id) { $0.object?[keyPath: path] = value } }
            if plays { show() }
        })
    }

    private func show() { state.playElement(from: clip.start, seconds: min(clip.duration, motion.play == .whole ? clip.duration : max(1.5, min(motion.length * 2, 5)))) }

    var body: some View {
        InspectorSection(title: L.Graphics.motion) {
            ToggleRow(title: L.Animation.title, isOn: bind(\.isOn, plays: !motion.isOn))
            if motion.isOn {
                MenuRow(title: L.Graphics.play, selection: bind(\.play), options: ObjectMotion.Play.allCases, label: L.Graphics.playName)
                Segments(selection: bind(\.isReversed), options: [false, true], label: { isReversed in
                    if let ways = motion.ways, ways.count == 2 { ways[isReversed ? 1 : 0] } else { isReversed ? L.Graphics.backwards : L.Graphics.forwards }
                })
                if motion.play != .whole {
                    ParameterSlider(title: L.Graphics.speed, value: bind(\.speed, plays: false), range: 0.25...2, neutral: 1, format: ParameterSlider.percent)
                }
                Button(action: show) { Label(L.Animation.play, systemImage: "play").frame(maxWidth: .infinity) }.buttonStyle(.studio)
            } else {
                ParameterSlider(title: L.Graphics.held, value: Binding(get: { motion.held ?? motion.rest ?? 1 }, set: { bind(\.held, plays: false).wrappedValue = $0 }), range: 0...1, neutral: motion.rest ?? 1, format: ParameterSlider.percent)
            }
        }
    }
}

/// Entrance, movement and exit of a shape or picture.
struct ElementAnimationSection: View {
    let clip: OverlayClip
    @Environment(AppState.self) private var state

    private func bind<Value: Equatable>(_ path: WritableKeyPath<ElementAnimation, Value>, plays: Bool = true) -> Binding<Value> {
        Binding(get: { clip.motion[keyPath: path] }, set: { value in
            guard clip.motion[keyPath: path] != value else { return }
            state.edit("\(clip.id)-animation-\(String(describing: path))") { document in
                document.overlays.update(clip.id) { clip in
                    var motion = clip.motion
                    motion[keyPath: path] = value
                    clip.animation = motion
                }
            }
            if plays { state.playElement(from: clip.start) }
        })
    }

    var body: some View {
        InspectorSection(title: L.Animation.outer) {
            MenuRow(title: L.Animation.entrance, selection: bind(\.entrance), options: ElementMove.allCases, label: L.Animation.move)
            MenuRow(title: L.Animation.loop, selection: bind(\.loop), options: ElementLoop.allCases, label: L.Animation.loopName)
            MenuRow(title: L.Animation.exit, selection: bind(\.exit, plays: false), options: ElementMove.allCases, label: L.Animation.move)
            ParameterSlider(title: L.Animation.length, value: bind(\.length, plays: false), range: 0.1...2, neutral: 0.5, format: ParameterSlider.seconds)
            if clip.motion.loop != .none {
                ParameterSlider(title: L.Animation.strength, value: bind(\.strength, plays: false), range: 0.2...3, neutral: 1, format: ParameterSlider.percent)
            }
            HStack {
                Button { state.playElement(from: clip.start) } label: { Label(L.Animation.play, systemImage: "play").frame(maxWidth: .infinity) }
                Button { state.edit { $0.overlays.update(clip.id) { $0.animation = .off } } } label: { Text(L.Animation.off).frame(maxWidth: .infinity) }.disabled(clip.motion == .off)
            }
            .buttonStyle(.studio)
        }
    }
}

/// Every drawing and title of the film at once
struct MatchEverythingButton: View {
    @Environment(AppState.self) private var state

    var body: some View {
        Button { Task { await state.matchEverything() } } label: { Label(L.Colors.matchAll, systemImage: "paintpalette").frame(maxWidth: .infinity) }
            .buttonStyle(.studio).disabled(state.document.clips.isEmpty)
    }
}

struct ElementColorSection: View {
    let clip: OverlayClip
    /// Without the button when it stands above already
    var matches = true
    @Environment(AppState.self) private var state
    /// Colours as drawn
    @State private var drawn: [RGBAColor] = []
    /// Which of them is being changed
    @State private var chosen = 0

    private var tint: Binding<RGBAColor> {
        Binding(get: { clip.tint ?? .amber }, set: { value in state.edit("\(clip.id)-tint") { $0.overlays.update(clip.id) { $0.tint = value } } })
    }

    private var shown: [RGBAColor] { clip.colors?.to ?? drawn }

    private var single: Binding<RGBAColor> {
        let index = min(chosen, max(0, shown.count - 1))
        return Binding(get: { shown.indices.contains(index) ? shown[index] : .white }, set: { value in
            var colors = clip.colors ?? ElementColors(drawn)
            guard colors.to.indices.contains(index), colors.to[index] != value else { return }
            colors.to[index] = value
            let fresh = colors
            state.edit("\(clip.id)-color-\(index)") { $0.overlays.update(clip.id) { ($0.colors, $0.tint) = (fresh, nil) } }
        })
    }

    var body: some View {
        InspectorSection(title: L.Colors.title) {
            if matches { MatchFilmButton() }
            if shown.count > 1 {
                if clip.tint == nil {
                    Text(L.Colors.each).font(StudioTheme.ui(12)).foregroundStyle(StudioTheme.secondary)
                    parts
                    FilmSwatches(color: single)
                    ColorRow(title: L.Colors.chosen, color: single)
                } else {
                    FilmSwatches(color: tint)
                    ColorRow(title: L.Colors.title, color: tint)
                }
                oneColor(L.Colors.one)
            } else {
                FilmSwatches(color: tint)
                oneColor(L.Colors.own)
                if clip.tint != nil { ColorRow(title: L.Colors.title, color: tint) }
            }
            if clip.tint != nil || clip.colors != nil {
                Button { state.edit { $0.overlays.update(clip.id) { ($0.colors, $0.tint) = (nil, nil) } } } label: { Label(L.Colors.original, systemImage: "arrow.uturn.backward").frame(maxWidth: .infinity) }.buttonStyle(.studio)
            }
            MatchEverythingButton()
            SaveTemplateButton(suggestion: state.document.shownName(of: clip)) { state.saveTemplate(clip, named: $0) }
        }
        .task(id: clip.colorSource) {
            chosen = 0
            drawn = await state.colors(of: clip)
        }
    }

    private func oneColor(_ title: String) -> some View {
        ToggleRow(title: title, isOn: Binding(get: { clip.tint != nil }, set: { isOn in
            state.edit { $0.overlays.update(clip.id) { $0.tint = isOn ? .amber : nil } }
        }))
    }

    /// The colours of the drawing; a tap picks the one to change.
    private var parts: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 44), spacing: 0)], alignment: .leading, spacing: 0) {
            ForEach(shown.indices, id: \.self) { index in
                Button { chosen = index } label: {
                    RoundedRectangle(cornerRadius: 6).fill(Color(shown[index])).frame(width: 36, height: 36)
                        .overlay { RoundedRectangle(cornerRadius: 6).strokeBorder(index == chosen ? StudioTheme.accent : StudioTheme.separator, lineWidth: index == chosen ? 3 : 1) }
                        .frame(width: 44, height: 44).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(L.Colors.chosen): \(L.Colors.name(shown[index]))")
                .accessibilityAddTraits(index == chosen ? .isSelected : [])
            }
        }
    }
}
