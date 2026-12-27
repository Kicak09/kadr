import SwiftUI
import UniformTypeIdentifiers

struct CaptionsTabView: View {
    /// A title shows its colours right below its words, and the rest further down.
    enum Part { case all, colours, shape }
    var part = Part.all
    @Environment(AppState.self) private var state
    @State private var isImportingFont = false

    /// Edits the selected title, otherwise the captions.
    private var titleID: UUID? {
        guard case .title(let id) = state.selection, state.document.titles.contains(where: { $0.id == id }) else { return nil }
        return id
    }

    private var style: CaptionStyle {
        titleID.flatMap { id in state.document.titles.first { $0.id == id }?.style } ?? state.document.captionStyle
    }

    private func bind<Value>(_ path: WritableKeyPath<CaptionStyle, Value>) -> Binding<Value> {
        let id = titleID
        return Binding(get: { style[keyPath: path] }, set: { value in
            state.edit("caption-\(String(describing: path))") { document in
                if let id { document.titles.update(id) { $0.style[keyPath: path] = value } } else { document.captionStyle[keyPath: path] = value }
            }
        })
    }

    /// Handwritten letters of a title are written, as long as nobody has chosen another animation.
    private var fontID: Binding<String> {
        let plain = bind(\.fontID)
        guard let id = titleID else { return plain }
        return Binding(get: { plain.wrappedValue }, set: { font in
            let isHandwritten = FontLibraryManager.shared.entries.first { $0.id == font }?.category == .handwritten
            state.edit("caption-font") { document in
                document.titles.update(id) { title in
                    if isHandwritten, title.style.animation == CaptionStyle().animation { title.style.animation = .handwriting }
                    title.style.fontID = font
                }
            }
        })
    }

    /// An animation can only be judged in motion.
    private func playSample() {
        if let id = titleID, let title = state.document.titles.first(where: { $0.id == id }) { return state.playElement(from: title.start) }
        let now = state.preview.currentTime
        if let cue = state.captionCues.first(where: { now < $0.end }) ?? state.captionCues.last { state.playElement(from: cue.start) }
    }

    var body: some View {
        if part != .colours { animation }
        if part != .shape { colours }
        if part != .colours { letters }
    }

    private var animation: some View {
        InspectorSection(title: titleID == nil ? L.Captions.title : L.Captions.editsTitle) {
            if titleID == nil {
                // The text page has its own large button.
                if state.bottomMode != .transcript { CaptionGenerator() }
                CaptionTextField()
                if self.state.document.hidesWords {
                    Button { self.state.edit { $0.hideWords(Set($0.allWords.map(\.id)), false) } } label: { Text(L.Captions.showHidden).frame(maxWidth: .infinity) }.buttonStyle(.studio)
                }
                ToggleRow(title: L.Captions.visible, isOn: state.binding(\.captionsVisible))
                @Bindable var state = state
                ToggleRow(title: L.Bar.safeZones, isOn: $state.showsSafeZones)
            }
            CaptionStylePicker(style: style, selection: bind(\.animation))
            .onChange(of: style.animation) { playSample() }
            if titleID == nil {
                Text(L.Captions.emphasis).font(StudioTheme.ui(12)).foregroundStyle(StudioTheme.secondary)
                Segments(selection: bind(\.emphasis), options: [.activeWord, .keywords]) { $0 == .activeWord ? L.Captions.activeWord : L.Captions.keywords }
            }
        }
    }

    /// Open, because it is what a title gets most often after its words
    private var colours: some View {
        InspectorSection(title: L.Captions.colours) {
            if titleID != nil { MatchFilmButton() }
            FilmSwatches(color: style.boxColor == nil ? bind(\.textColor) : Binding(get: { style.boxColor ?? .butter }, set: { color in bind(\.boxColor).wrappedValue = color; bind(\.textColor).wrappedValue = FilmPalette.ink(on: color) }))
            colorPicker(L.Captions.textColor, bind(\.textColor))
            colorPicker(L.Captions.accentColor, bind(\.accentColor))
            ToggleRow(title: L.Captions.box, isOn: Binding(get: { style.boxColor != nil }, set: { bind(\.boxColor).wrappedValue = $0 ? RGBAColor(hex: 0xFFD400) : nil }))
            if style.boxColor != nil {
                colorPicker(L.Captions.boxColor, Binding(get: { style.boxColor ?? .butter }, set: { bind(\.boxColor).wrappedValue = $0 }))
            }
            ParameterSlider(title: L.Captions.outline, value: Binding(get: { style.outline ?? 0 }, set: { bind(\.outline).wrappedValue = $0 > 0.001 ? $0 : nil }), range: 0...0.12, neutral: 0) { String(format: "%.0f", $0 * 100) }
            ParameterSlider(title: L.Captions.backing, value: Binding(get: { style.backing ?? 0 }, set: { bind(\.backing).wrappedValue = $0 > 0.01 ? $0 : 0 }), range: 0...1, neutral: 0, format: ParameterSlider.percent)
            ParameterSlider(title: L.Captions.shadow, value: bind(\.shadowOpacity), range: 0...1, neutral: 0.35, format: ParameterSlider.percent)
        }
    }

    @ViewBuilder private var letters: some View {
        InspectorSection(title: L.Captions.font, startsClosed: true) {
            FontPicker(title: L.Captions.font, selection: fontID)
            FontPicker(title: L.Captions.accentFont, selection: bind(\.accentFontID))
            Button { isImportingFont = true } label: { Label(L.Captions.importFont, systemImage: "square.and.arrow.down").frame(maxWidth: .infinity) }.buttonStyle(.studio)
            ParameterSlider(title: L.Captions.size, value: bind(\.size), range: 0.025...0.24, neutral: 0.058) { String(format: "%.1f%%", $0 * 100) }
            ParameterSlider(title: L.Captions.weight, value: bind(\.weight), range: 200...800, neutral: 600) { String(format: "%.0f", $0) }
            ToggleRow(title: L.Captions.italic, isOn: bind(\.italic))
            ToggleRow(title: L.Captions.uppercase, isOn: Binding(get: { style.isUppercase == true }, set: { bind(\.isUppercase).wrappedValue = $0 ? true : nil }))
            ParameterSlider(title: L.Captions.tracking, value: bind(\.tracking), range: -0.05...0.20, neutral: 0) { String(format: "%+.1f%%", $0 * 100) }
            ParameterSlider(title: L.Captions.lineSpacing, value: bind(\.lineSpacing), range: 0.85...1.7, neutral: 1.12) { String(format: "%.2f", $0) }
        }
        .fileImporter(isPresented: $isImportingFont, allowedContentTypes: [.font], allowsMultipleSelection: true) { result in
            if case .success(let urls) = result { state.importFonts(urls) }
        }
        InspectorSection(title: L.Captions.placement, startsClosed: true) {
            ParameterSlider(title: L.Captions.wrap, value: bind(\.wrapWidth), range: 0.4...1, neutral: 0.92, format: ParameterSlider.percent)
            ParameterSlider(title: L.Captions.position, value: bind(\.verticalPosition), range: 0.08...0.92, neutral: 0.70, format: ParameterSlider.percent)
            if titleID == nil {
                CountRow(title: L.Captions.words, value: bind(\.maxWordsPerCue), range: 1...12)
            }
        }
    }

    private func colorPicker(_ title: String, _ color: Binding<RGBAColor>) -> some View { ColorRow(title: title, color: color) }
}

/// Text of the caption under the playhead. Return goes on to the next caption, and the keyboard stays.
private struct CaptionTextField: View {
    @Environment(AppState.self) private var state
    @State private var text = ""
    /// The caption the typed text belongs to
    @State private var editing: CaptionCue?

    private var cue: CaptionCue? {
        guard !state.preview.isPlaying else { return nil }
        let now = state.preview.currentTime
        return state.captionCues.first { now >= $0.start && now < $0.end }
    }

    var body: some View {
        if let cue {
            VStack(alignment: .leading, spacing: 4) {
                Text(L.Captions.fix).font(StudioTheme.ui(12)).foregroundStyle(StudioTheme.secondary)
                RunningField(text: $text, turn: cue.id, onFocus: { if !$0 { save() } }, onReturn: next)
                    .background(StudioTheme.well, in: RoundedRectangle(cornerRadius: StudioTheme.radius))
                    .accessibilityLabel(L.Captions.fix)
            }
            .onAppear { (editing, text) = (cue, cue.text) }
            // Another caption, or none during playback: what was typed belongs to the one before.
            .onChange(of: cue) { old, new in
                if old.id != new.id { save() }
                (editing, text) = (new, new.text)
            }
            .onDisappear { save() }
        }
    }

    private func next() {
        guard let start = (editing ?? cue)?.start else { return }
        save()
        if let following = state.captionCues.first(where: { $0.start > start + 0.01 }) { state.preview.seek(to: following.start + 0.01) }
    }

    private func save() {
        guard let cue = editing, text != cue.text else { return }
        editing = nil
        state.rewriteCaption(cue, as: text)
    }
}
