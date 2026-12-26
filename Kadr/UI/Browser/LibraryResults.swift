import SwiftUI

/// Everything in the app and in the packs that matches the search.
struct LibraryResults: View {
    let query: String
    let gallery: LookGallery
    @Environment(AppState.self) private var state

    private struct Found<Value>: Identifiable {
        var id: String
        var value: Value
        var pack: AssetPack
    }

    var body: some View {
        let search = LibrarySearch(query)
        let titles = found(search, \.titles, L.Packs.titles) { ($0.id, [$0.name, $0.text] + ($0.tags ?? [])) }
        let graphics = found(search, \.visibleGraphics, L.Packs.graphics) { ($0.id, [$0.name] + ($0.tags ?? [])) }
        let effects = found(search, \.effects, L.Packs.effects) { ($0.id, [$0.name]) }
        let looks = found(search, \.looks, L.Packs.looks) { ($0.id, [$0.name]) }
        let builtIn = LookPreset.allCases.filter { search.matches([L.Color.lookName($0), L.Packs.looks]) }
        let styles = state.recipes.filter { search.matches([$0.name, $0.summary, L.Packs.styles]) }
        let sounds = state.audioLibrary.sounds.filter { search.matches([$0.asset.title, $0.category, $0.mood ?? "", L.Audio.lane($0.lane)]) }
        let templates = state.packs.map { pack in (pack: pack, found: pack.templates.filter { search.matches([$0.name, $0.about, pack.name, L.Templates.title]) }) }.filter { !$0.found.isEmpty }
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 8) {
                if templates.isEmpty, titles.isEmpty, graphics.isEmpty, effects.isEmpty, looks.isEmpty, builtIn.isEmpty, styles.isEmpty, sounds.isEmpty {
                    Text(L.Search.none).font(StudioTheme.ui(12)).foregroundStyle(StudioTheme.secondary).padding(.vertical, 20)
                }
                if !templates.isEmpty {
                    header(L.Templates.title)
                    ForEach(templates, id: \.pack.id) { TemplateList(pack: $0.pack, templates: $0.found) }
                }
                section(L.Packs.titles, titles.isEmpty) { ForEach(titles) { TitleCard(title: $0.value) } }
                section(L.Packs.graphics, graphics.isEmpty) { ForEach(graphics) { GraphicCard(graphic: $0.value, pack: $0.pack) } }
                section(L.Packs.looks, looks.isEmpty && builtIn.isEmpty) {
                    ForEach(builtIn) { look in card(L.Color.lookName(look), gallery.pictures[look.rawValue]) { state.edit { $0.look = look.parameters; $0.lookIntensity = 1 } } }
                    ForEach(looks) { item in
                        card(item.value.name, gallery.pictures[PackSections.pictureID(item.value, item.pack)]) { state.edit { $0.look = item.value.look; $0.lookIntensity = 1 } }
                    }
                }
                section(L.Packs.effects, effects.isEmpty) { ForEach(effects) { EffectCard(effect: $0.value, pack: $0.pack) } }
                section(L.Packs.styles, styles.isEmpty) {
                    ForEach(styles) { recipe in card(recipe.name, gallery.pictures["recipe-" + recipe.id]) { state.applyRecipe(recipe) } }
                }
                if !sounds.isEmpty {
                    header(L.Search.sounds)
                    ForEach(sounds.prefix(40)) { sound in SoundRow(sound: sound) }
                }
            }
            .padding(10)
        }
    }

    private func found<Value>(_ search: LibrarySearch, _ list: KeyPath<AssetPack, [Value]>, _ kind: String, _ describe: (Value) -> (id: String, fields: [String])) -> [Found<Value>] {
        state.packs.flatMap { pack in
            pack[keyPath: list].compactMap { value in
                let (id, fields) = describe(value)
                return search.matches(fields + [pack.name, kind]) ? Found(id: "\(pack.id)-\(id)", value: value, pack: pack) : nil
            }
        }
    }

    private func card(_ name: String, _ picture: CGImage?, _ action: @escaping () -> Void) -> some View {
        Button(action: action) { BrowserCard(image: picture, title: name) { EmptyView() } }.buttonStyle(.plain)
    }

    @ViewBuilder private func section<Content: View>(_ title: String, _ isEmpty: Bool, @ViewBuilder _ content: () -> Content) -> some View {
        if !isEmpty {
            header(title)
            CardGrid(content: content)
        }
    }

    private func header(_ title: String) -> some View {
        Text(title).font(StudioTheme.ui(13, weight: .semibold)).foregroundStyle(StudioTheme.text).padding(.top, 6)
    }
}

struct LibrarySearchField: View {
    @Binding var query: String

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass").font(StudioTheme.ui(13)).foregroundStyle(StudioTheme.secondary)
            TextField(L.Search.prompt, text: $query, prompt: Text(L.Search.prompt).foregroundStyle(StudioTheme.secondary)).textFieldStyle(.plain).font(StudioTheme.ui(13)).submitLabel(.done).autocorrectionDisabled()
            if !query.isEmpty {
                Button { query = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(StudioTheme.secondary).frame(width: 32, height: 32).contentShape(Rectangle()) }
                    .buttonStyle(.plain).accessibilityLabel(L.Common.delete)
            }
        }
        .padding(.horizontal, 8).frame(height: 36)
        .background(StudioTheme.well, in: RoundedRectangle(cornerRadius: StudioTheme.radius))
        .padding(.horizontal, 10).padding(.vertical, 6)
    }
}
