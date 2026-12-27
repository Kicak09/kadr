import SwiftUI

/// Every font written in itself. The list stays open, so fonts can be compared in the film.
struct FontPicker: View {
    let title: String
    @Binding var selection: String
    @Environment(AppState.self) private var state
    @State private var isOpen = false

    var body: some View {
        HStack {
            Text(title).font(StudioTheme.ui(12)).foregroundStyle(StudioTheme.secondary)
            Spacer()
            Button { isOpen = true } label: {
                HStack(spacing: 5) {
                    Text(selection).font(FontList.font(selection, 15)).lineLimit(1)
                    Image(systemName: "chevron.up.chevron.down").font(StudioTheme.ui(9)).foregroundStyle(StudioTheme.secondary)
                }
                .foregroundStyle(StudioTheme.text).frame(minHeight: 36).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(title)
            .accessibilityValue(selection)
            .popover(isPresented: $isOpen) { FontList(selection: $selection).frame(width: 340, height: 520).environment(state).preferredColorScheme(.dark) }
        }
    }
}

/// The list in the popover.
struct FontList: View {
    @Binding var selection: String
    @Environment(AppState.self) private var state

    /// The user's own words show best how a font will look.
    private var sample: String {
        let now = state.preview.currentTime
        if case .title(let id) = state.selection, let title = state.document.titles.first(where: { $0.id == id }) { return Self.start(of: title.text) }
        return state.captionCues.first { now < $0.end }.map { Self.start(of: $0.text) } ?? L.Captions.sample
    }

    /// Three words fit in a row of the list, whatever the font.
    private static func start(of text: String) -> String { text.split(whereSeparator: \.isWhitespace).prefix(3).joined(separator: " ") }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                ForEach(FontCategory.allCases) { category in
                    let fonts = state.fonts.filter { $0.category == category }
                    if !fonts.isEmpty {
                        Text(L.Captions.category(category)).font(StudioTheme.ui(12, weight: .semibold)).foregroundStyle(StudioTheme.secondary)
                            .padding(.horizontal, 14).frame(maxWidth: .infinity, minHeight: 28, alignment: .leading).background(StudioTheme.bar)
                        ForEach(fonts) { font in row(font) }
                    }
                }
            }
        }
        .background(StudioTheme.panel)
    }

    private func row(_ font: FontEntry) -> some View {
        let isActive = font.id == selection
        return Button { selection = font.id } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(sample).font(Self.font(font.id, 21)).foregroundStyle(isActive ? StudioTheme.accent : StudioTheme.text).lineLimit(1)
                    Text(font.file == nil ? "\(font.id) (\(L.Captions.missing))" : font.id).font(StudioTheme.ui(11)).foregroundStyle(StudioTheme.secondary)
                }
                Spacer(minLength: 8)
                if isActive { Image(systemName: "checkmark").foregroundStyle(StudioTheme.accent) }
            }
            .padding(.horizontal, 14).padding(.vertical, 8)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .hoverEffect()
        .overlay(alignment: .bottom) { StudioTheme.separator.frame(height: 1) }
        .accessibilityLabel(font.id)
        .accessibilityAddTraits(isActive ? .isSelected : [])
    }

    static func font(_ id: String, _ size: Double) -> Font {
        var style = CaptionStyle()
        (style.fontID, style.weight) = (id, 500)
        return FontLibraryManager.shared.swiftUIFont(style, size: size)
    }
}
