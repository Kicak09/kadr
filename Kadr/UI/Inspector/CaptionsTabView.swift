import SwiftUI
import UniformTypeIdentifiers

struct CaptionsTabView: View {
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

    var body: some View {
        InspectorSection(title: titleID == nil ? L.Captions.title : L.Captions.editsTitle) {
            if titleID == nil {
                ToggleRow(title: L.Captions.visible, isOn: state.binding(\.captionsVisible))
                @Bindable var state = state
                ToggleRow(title: L.Bar.safeZones, isOn: $state.showsSafeZones)
            }
            Text(L.Captions.sample)
                .font(FontLibraryManager.shared.swiftUIFont(style, size: 28))
                .foregroundStyle(Color(style.textColor))
                .frame(maxWidth: .infinity, minHeight: 60)
                .background(StudioTheme.background, in: RoundedRectangle(cornerRadius: 8))
            MenuRow(title: L.Captions.style, selection: bind(\.animation), options: CaptionAnimationStyle.allCases, label: L.Captions.styleName)
            if titleID == nil {
                Text(L.Captions.emphasis).font(.footnote).foregroundStyle(StudioTheme.secondary)
                Picker(L.Captions.emphasis, selection: bind(\.emphasis)) {
                    Text(L.Captions.activeWord).tag(CaptionEmphasisMode.activeWord)
                    Text(L.Captions.keywords).tag(CaptionEmphasisMode.keywords)
                }
                .pickerStyle(.segmented)
            }
        }
        InspectorSection(title: L.Captions.font) {
            fontMenu(L.Captions.font, bind(\.fontID))
            fontMenu(L.Captions.accentFont, bind(\.accentFontID))
            Button { isImportingFont = true } label: { Label(L.Captions.importFont, systemImage: "square.and.arrow.down").frame(maxWidth: .infinity) }.buttonStyle(.studio)
            ParameterSlider(title: L.Captions.size, value: bind(\.size), range: 0.025...0.24, neutral: 0.058) { String(format: "%.1f%%", $0 * 100) }
            ParameterSlider(title: L.Captions.weight, value: bind(\.weight), range: 200...800, neutral: 600) { String(format: "%.0f", $0) }
            ToggleRow(title: L.Captions.italic, isOn: bind(\.italic))
            ParameterSlider(title: L.Captions.tracking, value: bind(\.tracking), range: -0.05...0.20, neutral: 0) { String(format: "%+.1f%%", $0 * 100) }
            ParameterSlider(title: L.Captions.lineSpacing, value: bind(\.lineSpacing), range: 0.85...1.7, neutral: 1.12) { String(format: "%.2f", $0) }
        }
        .fileImporter(isPresented: $isImportingFont, allowedContentTypes: [.font], allowsMultipleSelection: true) { result in
            if case .success(let urls) = result { state.importFonts(urls) }
        }
        InspectorSection(title: L.Timeline.layout) {
            ParameterSlider(title: L.Captions.wrap, value: bind(\.wrapWidth), range: 0.4...1, neutral: 0.92, format: ParameterSlider.percent)
            ParameterSlider(title: L.Captions.position, value: bind(\.verticalPosition), range: 0.08...0.92, neutral: 0.70, format: ParameterSlider.percent)
            ParameterSlider(title: L.Captions.shadow, value: bind(\.shadowOpacity), range: 0...1, neutral: 0.35, format: ParameterSlider.percent)
            if titleID == nil {
                Stepper(value: bind(\.maxWordsPerCue), in: 1...12) {
                    Text("\(L.Captions.words): \(style.maxWordsPerCue)").font(.footnote)
                }
            }
            colorPicker(L.Captions.textColor, bind(\.textColor))
            colorPicker(L.Captions.accentColor, bind(\.accentColor))
        }
    }

    private func fontMenu(_ title: String, _ selection: Binding<String>) -> some View {
        HStack {
            Text(title).font(.footnote).foregroundStyle(StudioTheme.secondary)
            Spacer()
            Picker(title, selection: selection) {
                ForEach(FontCategory.allCases) { category in
                    let fonts = state.fonts.filter { $0.category == category }
                    if !fonts.isEmpty {
                        Section(L.Captions.category(category)) {
                            ForEach(fonts) { font in Text(font.file == nil ? "\(font.id) (\(L.Captions.missing))" : font.id).tag(font.id) }
                        }
                    }
                }
            }
            .labelsHidden()
        }
    }

    private func colorPicker(_ title: String, _ color: Binding<RGBAColor>) -> some View {
        ColorPicker(title, selection: Binding(get: { Color(color.wrappedValue) }, set: { value in
            var (red, green, blue, alpha) = (CGFloat(0), CGFloat(0), CGFloat(0), CGFloat(0))
            UIColor(value).getRed(&red, green: &green, blue: &blue, alpha: &alpha)
            func unit(_ value: CGFloat) -> Double { Double(min(max(value, 0), 1)) }
            color.wrappedValue = RGBAColor(red: unit(red), green: unit(green), blue: unit(blue), alpha: unit(alpha))
        }))
        .font(.footnote)
    }
}
