import SwiftUI

/// Everything in the app and in the packs that matches the search.
struct LibraryResults: View {
    let query: String
    let gallery: LookGallery
    @Environment(AppState.self) private var state
    @State private var showsAllSounds = false

    private struct Found<Value>: Identifiable {
        var id: String
        var value: Value
        var pack: AssetPack
    }

    var body: some View {
        let search = LibrarySearch(query)
        let titles = found(search, \.titles, L.Packs.titles) { ($0.id, [$0.name, $0.text] + ($0.tags ?? [])) }
        let graphics = GraphicItem.all(in: state.packs).filter { $0.matches(search) }
        let effects = found(search, \.effects, L.Packs.effects) { ($0.id, [$0.name]) }
        let looks = found(search, \.looks, L.Packs.looks) { ($0.id, [$0.name]) }
        let builtIn = LookPreset.allCases.filter { search.matches([L.Color.lookName($0), L.Packs.looks]) }
        let styles = state.recipes.filter { search.matches([$0.name, $0.summary, L.Packs.styles]) }
        let sounds = state.audioLibrary.sounds.filter { $0.matches(search) }
        let functions = AppFunction.all.filter { $0.name != query && search.matches([$0.name, $0.words]) }
        let templates = state.packs.map { pack in (pack: pack, found: pack.templates.filter { search.matches([$0.name, $0.about, pack.name, L.Templates.title]) }) }.filter { !$0.found.isEmpty }
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 8) {
                if functions.isEmpty, templates.isEmpty, titles.isEmpty, graphics.isEmpty, effects.isEmpty, looks.isEmpty, builtIn.isEmpty, styles.isEmpty, sounds.isEmpty {
                    Text(L.Search.none).font(StudioTheme.ui(12)).foregroundStyle(StudioTheme.secondary).padding(.vertical, 20)
                }
                if state.browserTab == .graphics { drawings(graphics) }
                if !functions.isEmpty {
                    GraphicHeader(title: L.Search.functions)
                    ForEach(functions, id: \.name) { function in
                        Button { function.open(state) } label: { Label(function.name, systemImage: function.symbol).frame(maxWidth: .infinity, alignment: .leading) }.buttonStyle(.studio)
                    }
                }
                if !templates.isEmpty {
                    GraphicHeader(title: L.Templates.title)
                    ForEach(templates, id: \.pack.id) { TemplateList(pack: $0.pack, templates: $0.found) }
                }
                section(L.Packs.titles, titles.isEmpty) { ForEach(titles) { TitleCard(title: $0.value) } }
                if state.browserTab != .graphics { drawings(graphics) }
                section(L.Packs.looks, looks.isEmpty && builtIn.isEmpty) {
                    ForEach(builtIn) { look in card(L.Color.lookName(look), gallery.pictures[look.rawValue]) { state.choose(look: look.parameters) } }
                    ForEach(looks) { item in
                        card(item.value.name, gallery.pictures[PackSections.pictureID(item.value, item.pack)]) { state.choose(look: item.value.look) }
                    }
                }
                section(L.Packs.effects, effects.isEmpty) { ForEach(effects) { EffectCard(effect: $0.value, pack: $0.pack) } }
                section(L.Packs.styles, styles.isEmpty) {
                    ForEach(styles) { recipe in card(recipe.name, gallery.pictures["recipe-" + recipe.id]) { state.applyRecipe(recipe) } }
                }
                if !sounds.isEmpty {
                    GraphicHeader(title: L.Search.sounds)
                    UnderVoiceSwitch()
                    ForEach(sounds.prefix(showsAllSounds ? .max : 40)) { sound in SoundRow(sound: sound) }
                    if sounds.count > 40, !showsAllSounds {
                        Button { showsAllSounds = true } label: { Text(L.Graphics.showAll(sounds.count)).frame(maxWidth: .infinity) }.buttonStyle(.studio)
                    }
                }
            }
            .padding(10)
        }
        .onChange(of: query) { showsAllSounds = false }
        .onDisappear { state.stopListening() }
    }

    private func found<Value>(_ search: LibrarySearch, _ list: KeyPath<AssetPack, [Value]>, _ kind: String, _ describe: (Value) -> (id: String, fields: [String])) -> [Found<Value>] {
        state.packs.flatMap { pack in
            pack[keyPath: list].compactMap { value in
                let (id, fields) = describe(value)
                return search.matches(fields + [pack.name, kind]) ? Found(id: "\(pack.id)-\(id)", value: value, pack: pack) : nil
            }
        }
    }

    @ViewBuilder private func drawings(_ items: [GraphicItem]) -> some View {
        if !items.isEmpty {
            GraphicHeader(title: "\(L.Packs.graphics) (\(items.count))")
            GraphicGrid(items: items)
        }
    }

    private func card(_ name: String, _ picture: CGImage?, _ action: @escaping () -> Void) -> some View {
        Button(action: action) { BrowserCard(image: picture, title: name) { EmptyView() } }.buttonStyle(.plain)
    }

    @ViewBuilder private func section<Content: View>(_ title: String, _ isEmpty: Bool, @ViewBuilder _ content: () -> Content) -> some View {
        if !isEmpty {
            GraphicHeader(title: title)
            CardGrid(content: content)
        }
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

/// Something the app can do, found by the words people look for, with the way to its place
@MainActor
private struct AppFunction {
    let name: String
    let words: String
    let symbol: String
    let open: (AppState) -> Void

    static var all: [AppFunction] {
        /// Settings of the shot under the playhead, opened at the ones that were asked for
        func shot(_ section: String?) -> (AppState) -> Void {
            { state in
                state.page = .edit
                guard let id = state.edl.source(at: state.preview.currentTime)?.clipID else { state.message = L.Errors.emptyTimeline; return }
                state.selection = .clip(id)
                state.wantedSection = section
            }
        }
        func film(_ page: WorkspacePage, _ tab: InspectorTab, _ section: String? = nil) -> (AppState) -> Void {
            { state in
                // Without a film its settings are not on the screen.
                guard !state.document.clips.isEmpty else { state.message = L.Errors.emptyTimeline; return }
                state.page = page; state.selection = nil; state.inspectorTab = tab; state.wantedSection = section; state.reveal(.settings)
            }
        }
        return [
            AppFunction(name: L.Speed.title, words: L.Search.speedWords, symbol: "speedometer", open: shot(L.Speed.title)),
            AppFunction(name: L.Tracking.stabilization, words: L.Search.steadyWords, symbol: "gyroscope", open: shot(L.Tracking.stabilization)),
            AppFunction(name: L.Cutout.title, words: L.Search.cutoutWords, symbol: "person.crop.rectangle", open: shot(L.Cutout.title)),
            AppFunction(name: L.Timeline.transition, words: L.Search.transitionWords, symbol: "arrow.right.arrow.left", open: film(.edit, .motion, L.Motion.transitions)),
            AppFunction(name: L.Effects.title, words: L.Effects.words, symbol: "drop", open: { $0.showBrowser(.looks); $0.wantedSection = L.Effects.title }),
            AppFunction(name: L.Effects.freeze, words: L.Effects.frameWords, symbol: "pause.rectangle", open: { $0.freezeFrame() }),
            AppFunction(name: L.Effects.saveFrame, words: L.Effects.frameWords, symbol: "photo.badge.arrow.down", open: { $0.saveFrame(withWords: true) }),
            AppFunction(name: L.Effects.ends, words: L.Effects.endsWords, symbol: "circle.lefthalf.filled", open: film(.edit, .motion, L.Effects.ends)),
            AppFunction(name: L.Crop.title, words: L.Search.cropWords, symbol: "crop") { $0.beginCrop() },
            AppFunction(name: L.Captions.title, words: L.Search.captionWords, symbol: "captions.bubble", open: film(.text, .captions, L.Captions.title)),
            AppFunction(name: L.Transcript.pauses, words: L.Search.pauseWords, symbol: "scissors", open: { $0.page = .text }),
            AppFunction(name: L.Audio.ducking, words: L.Search.duckingWords, symbol: "speaker.wave.1", open: film(.sound, .audio, L.Audio.ducking)),
            AppFunction(name: L.Audio.voice, words: L.Search.voiceWords, symbol: "waveform", open: film(.sound, .audio, L.Audio.voice)),
            AppFunction(name: L.Audio.narration, words: L.Search.narrationWords, symbol: "mic", open: film(.sound, .audio, L.Audio.narration)),
            AppFunction(name: L.Cameras.title, words: L.Search.cameraWords, symbol: "video.badge.plus", open: { $0.say(L.Search.cameraPlace) }),
            AppFunction(name: L.Desk.pickSeveral, words: L.Search.pickWords, symbol: "checklist", open: { $0.beginPicking() }),
            AppFunction(name: L.Hues.title, words: L.Search.hueWords, symbol: "paintpalette", open: film(.color, .color, L.Hues.title)),
            AppFunction(name: L.Languages.title, words: L.Search.languageWords, symbol: "globe", open: { $0.sheet = .export }),
            AppFunction(name: L.Travel.title, words: L.Search.travelWords, symbol: "externaldrive", open: { $0.sheet = .settings }),
            AppFunction(name: L.Audio.external, words: L.Search.externalWords, symbol: "mic.badge.plus", open: film(.sound, .audio, L.Audio.external)),
            AppFunction(name: L.Audio.beats, words: L.Search.beatWords, symbol: "metronome", open: film(.sound, .audio, L.Audio.beats)),
            AppFunction(name: L.Motion.reframe, words: L.Search.reframeWords, symbol: "person.fill.viewfinder", open: film(.edit, .motion, L.Motion.reframe)),
            AppFunction(name: L.Color.shotLook, words: L.Search.shotColorWords, symbol: "camera.filters") { state in
                shot(nil)(state)
                state.panels.looksOnShot = true
                state.showBrowser(.looks)
            },
            AppFunction(name: L.Color.basic, words: L.Search.colorWords, symbol: "slider.horizontal.3", open: film(.color, .color, L.Color.basic)),
            AppFunction(name: L.Highlights.title, words: L.Search.reelWords, symbol: "rectangle.portrait", open: { $0.page = .reel }),
            AppFunction(name: L.Timeline.music, words: L.Search.musicWords, symbol: "music.note", open: { $0.panels.soundShelf = .music; $0.showBrowser(.sounds) }),
            AppFunction(name: L.Audio.autoSFX, words: L.Search.effectWords, symbol: "bolt", open: film(.sound, .audio, L.Audio.autoSFX)),
            AppFunction(name: L.Timeline.shapes, words: L.Search.shapeWords, symbol: "arrow.up.right", open: { $0.openGraphics() }),
            AppFunction(name: L.Templates.title, words: L.Search.templateWords, symbol: "rectangle.stack", open: { $0.openTemplates() }),
            AppFunction(name: L.Transform.title, words: L.Search.transformWords, symbol: "arrow.up.and.down.and.arrow.left.and.right", open: shot(L.Transform.title)),
            AppFunction(name: L.Timeline.shotColor, words: L.Search.shotColorWords, symbol: "camera.filters", open: shot(L.Timeline.shotColor)),
            AppFunction(name: L.Takes.title, words: L.Search.takeWords, symbol: "repeat", open: { $0.page = .text; $0.sheet = .takes }),
            AppFunction(name: L.Export.title, words: L.Search.exportWords, symbol: "square.and.arrow.up", open: { $0.sheet = .export })
        ]
    }
}
