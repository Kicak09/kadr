import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

/// Left panel: everything that can be put into the film.
struct BrowserPanelView: View {
    @Environment(AppState.self) private var state
    @State private var gallery = LookGallery()

    var body: some View {
        @Bindable var state = state
        VStack(spacing: 0) {
            LibrarySearchField(query: $state.panels.libraryQuery)
            if state.panels.libraryQuery.isEmpty {
                PanelTabs(selection: Binding(get: { state.browserTab == .styles ? .looks : state.browserTab }, set: { state.browserTab = $0 }), options: BrowserTab.tabs, label: L.Browser.tab)
                if state.browserTab == .looks || state.browserTab == .styles {
                    Segments(selection: $state.browserTab, options: [.looks, .styles], label: { $0 == .looks ? L.Browser.onlyLooks : L.Browser.tab($0) }).padding(.horizontal, 10).padding(.top, 8)
                }
                switch state.browserTab {
                case .graphics: GraphicsBrowser()
                case .looks: LookBrowser(gallery: gallery)
                case .styles: StyleBrowser(gallery: gallery)
                case .packs: PackBrowser(gallery: gallery)
                case .media: MediaBrowser()
                case .sounds: SoundBrowser()
                }
            } else {
                LibraryResults(query: state.panels.libraryQuery, gallery: gallery)
            }
            GraphicBar(showsTools: state.browserTab == .graphics && state.panels.graphicShelf != .used && state.panels.libraryQuery.isEmpty)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(StudioTheme.panel)
        .background { GalleryUpdater(gallery: gallery) }
    }
}

/// Follows the playhead without redrawing the cards on every frame.
private struct GalleryUpdater: View {
    let gallery: LookGallery
    @Environment(AppState.self) private var state

    private struct Request: Equatable {
        var frame: LookGallery.Frame
        var recipes: [String]
        var packs: [String]
    }

    var body: some View {
        let request = self.request
        Color.clear.task(id: request) {
            guard let request else { return }
            try? await Task.sleep(for: .milliseconds(350))
            guard !Task.isCancelled else { return }
            let looks = [(id: LookBrowser.neutralID, look: LookParameters.neutral)] + LookPreset.allCases.map { (id: $0.rawValue, look: $0.parameters) }
            let packed = (state.browserTab == .packs ? state.openPack : nil).map { pack in pack.looks.map { (id: PackSections.pictureID($0, pack), look: $0.look) } } ?? []
            await gallery.update(request.frame, looks: looks + packed + state.recipes.map { (id: "recipe-" + $0.id, look: $0.look) })
        }
    }

    private var request: Request? {
        // While the film runs the pictures stand still.
        guard !state.preview.isPlaying else { return nil }
        let position = state.edl.source(at: state.preview.currentTime)
        guard let item = position.flatMap({ state.document.media[$0.mediaID] }) ?? state.currentVideo else { return nil }
        return Request(frame: .init(file: item.fileName, second: Int(position?.time ?? 0), isImage: item.kind == .image, isLog: item.isLog == true), recipes: state.recipes.map(\.id), packs: (state.packs + (state.browserTab == .packs ? [state.openPack].compactMap(\.self) : [])).map { "\($0.id)-\($0.version)" })
    }
}

/// Picture with a name below. The selected card has an amber border.
struct BrowserCard<Overlay: View>: View {
    let image: CGImage?
    let title: String
    var isActive = false
    /// A drawing of dark or light lines needs a grey behind it, and is shown whole.
    var isDrawing = false
    @ViewBuilder var overlay: Overlay

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Color(hex: isDrawing ? 0x4C5055 : 0x2B2B2B)
                .overlay { if let image { Image(decorative: image, scale: 1).resizable().aspectRatio(contentMode: isDrawing ? .fit : .fill).padding(isDrawing ? 8 : 0) } }
                .overlay { overlay }
                .aspectRatio(1.5, contentMode: .fit)
                .clipped()
                .overlay { Rectangle().strokeBorder(isActive ? StudioTheme.accent : StudioTheme.separator, lineWidth: isActive ? 2 : 1) }
            Text(title)
                .font(StudioTheme.ui(12)).foregroundStyle(isActive ? StudioTheme.text : StudioTheme.secondary)
                .lineLimit(1).minimumScaleFactor(0.9)
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityAddTraits(isActive ? [.isSelected, .isButton] : .isButton)
    }
}

struct CardGrid<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 12) { content }
    }
}

// MARK: - Looks

/// Colour only.
struct LookBrowser: View {
    static let neutralID = "neutral"
    let gallery: LookGallery
    @Environment(AppState.self) private var state

    var body: some View {
        ScrollViewReader { reader in
        ScrollView {
            LookTarget().padding(.horizontal, 10).padding(.top, 8)
            CardGrid {
                card(Self.neutralID, L.Color.noLook, .neutral)
                ForEach(LookPreset.allCases) { card($0.rawValue, L.Color.lookName($0), $0.parameters) }
            }
            .padding(.horizontal, 10).padding(.top, 4).padding(.bottom, 10)
            // The looks come first, the effects are one tap away.
            InspectorSection(title: L.Effects.title, hint: L.Effects.hint, startsClosed: true) { EffectButtons() }.padding(.bottom, 8)
            if state.selection?.isShot != true {
                Text(L.Color.wholeFilmHint).font(StudioTheme.ui(12)).foregroundStyle(StudioTheme.secondary).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 10).padding(.bottom, 8)
            }
            Button { state.browserTab = .packs } label: { Label(L.Packs.more, systemImage: "shippingbox").frame(maxWidth: .infinity) }
                .buttonStyle(.studio)
                .padding(.horizontal, 10).padding(.bottom, 8)
            Button { state.sheet = .autoLook } label: { Label(L.Bar.autoLook, systemImage: "wand.and.stars").frame(maxWidth: .infinity) }
                .buttonStyle(.studio).disabled(state.document.clips.isEmpty)
                .padding(.horizontal, 10).padding(.bottom, 14)
        }
        .task(id: state.wantedSection) {
            guard state.wantedSection == L.Effects.title else { return }
            try? await Task.sleep(for: .milliseconds(150))
            withAnimation(StudioTheme.spring) { reader.scrollTo("section." + L.Effects.title, anchor: .top) }
        }
        }
    }

    private func card(_ id: String, _ name: String, _ look: LookParameters) -> some View {
        Button { state.choose(look: look) } label: {
            BrowserCard(image: gallery.pictures[id], title: name, isActive: state.chosenLook == look) { EmptyView() }
        }
        .buttonStyle(.plain)
    }
}

/// Whether a card changes the whole film or the chosen shot.
struct LookTarget: View {
    @Environment(AppState.self) private var state

    var body: some View {
        @Bindable var state = state
        VStack(alignment: .leading, spacing: 6) {
            if case .clip(let id) = state.selection, let shot = state.document.clips.first(where: { $0.id == id }) {
                Segments(selection: $state.panels.looksOnShot, options: [false, true]) { $0 ? L.Color.thisShot : L.Color.wholeFilm }
                if state.panels.looksOnShot, shot.look != nil {
                    ParameterSlider(title: L.Color.intensity, value: Binding(get: { shot.lookIntensity ?? 1 }, set: { value in
                        state.edit("shot-look-\(id)") { $0.clips.update(id) { $0.lookIntensity = value } }
                    }), range: 0...1, neutral: 1, format: ParameterSlider.percent)
                }
                if shot.look != nil {
                    Button { state.removeShotLook(id) } label: { Text(L.Color.likeFilm).frame(maxWidth: .infinity) }.buttonStyle(.studio)
                }
            } else {
                Text(L.Color.wholeFilm).font(StudioTheme.ui(13, weight: .semibold)).foregroundStyle(StudioTheme.text)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Styles

/// Complete recipes: colour, fonts, motion, pauses and sound at once.
private struct StyleBrowser: View {
    let gallery: LookGallery
    @Environment(AppState.self) private var state
    @State private var isNaming = false
    @State private var name = ""
    @State private var isImporting = false
    @State private var removed: EditingRecipePreset?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text(L.Presets.hint).font(StudioTheme.ui(12)).foregroundStyle(StudioTheme.secondary)
                CardGrid {
                    ForEach(EditingRecipePreset.builtIn) { card($0) }
                    ForEach(state.packs.flatMap(\.styles)) { card($0) }
                    ForEach(state.userRecipes) { recipe in
                        card(recipe).ownActions(true) {
                            if let url = state.exportRecipe(recipe) { ShareLink(item: url) { Label(L.Common.share, systemImage: "square.and.arrow.up") } }
                            Button(L.Common.delete, systemImage: "trash", role: .destructive) { removed = recipe }
                        }
                    }
                }
                Button { name = ""; isNaming = true } label: { Text(L.Presets.save).frame(maxWidth: .infinity) }.buttonStyle(.studio)
                Button { isImporting = true } label: { Text(L.Presets.importFile).frame(maxWidth: .infinity) }.buttonStyle(.studio)
            }
            .padding(10)
        }
        .confirmationDialog(L.Packs.deleteItem(removed?.name ?? ""), isPresented: Binding(get: { removed != nil }, set: { if !$0 { removed = nil } }), titleVisibility: .visible) {
            Button(L.Common.delete, role: .destructive) { if let removed { state.deleteRecipe(removed) } }
        }
        .alert(L.Presets.name, isPresented: $isNaming) {
            TextField(L.Presets.name, text: $name)
            Button(L.Common.save) {
                let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty { state.saveRecipe(named: trimmed) }
            }
            Button(L.Common.cancel, role: .cancel) {}
        }
        .fileImporter(isPresented: $isImporting, allowedContentTypes: [.kadrPreset, .json]) { result in
            if case .success(let url) = result { state.importRecipe(url) }
        }
    }

    private func card(_ recipe: EditingRecipePreset) -> some View {
        Button { state.applyRecipe(recipe) } label: {
            BrowserCard(image: gallery.pictures["recipe-" + recipe.id], title: recipe.name, isActive: state.document.recipeID == recipe.id) {
                // The caption font of the recipe on the picture, so both are chosen by eye.
                Text(L.Presets.sample)
                    .font(FontLibraryManager.shared.swiftUIFont(recipe.captionStyle, size: 17))
                    .foregroundStyle(Color(recipe.captionStyle.textColor))
                    .shadow(color: .black.opacity(0.7), radius: 3)
                    .lineLimit(1).minimumScaleFactor(0.6)
                    .padding(6)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
            }
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Media

/// Films and photos of this project. A tap offers where to put them.
private struct MediaBrowser: View {
    @Environment(AppState.self) private var state
    @State private var picked: [PhotosPickerItem] = []
    @State private var isPickingFiles = false
    @State private var relinked: UUID?
    /// The same for the sound of a separate recorder
    @State private var soundRelinked: UUID?
    @State private var isRelinking: UUID?
    @State private var picksRelink = false
    @State private var relinkPhoto: PhotosPickerItem?
    private let cache = TimelineMediaCache.shared

    var body: some View {
        // Own films and photos first, drawings from the packs behind them.
        let drawings = Set(state.document.overlays.filter { $0.isGraphic == true }.map(\.mediaID))
        let endings = state.packs.map { "(\($0.name))" }
        let all = state.document.media.values.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
        let isDrawing: (MediaItem) -> Bool = { item in drawings.contains(item.id) || endings.contains { item.title.hasSuffix($0) } }
        let items = all.filter { !isDrawing($0) } + all.filter(isDrawing)
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                PhotosPicker(selection: $picked, selectionBehavior: .ordered, matching: .any(of: [.videos, .images]), preferredItemEncoding: .current) { Label(L.Common.fromPhotos, systemImage: "photo").frame(maxWidth: .infinity) }
                Button { isPickingFiles = true } label: { Label(L.Common.fromFiles, systemImage: "folder").frame(maxWidth: .infinity) }
            }
            .buttonStyle(.studio)
            .padding(10)
            if items.isEmpty {
                Text(L.Browser.noMedia).font(StudioTheme.ui(12)).foregroundStyle(StudioTheme.secondary).multilineTextAlignment(.center)
                    .padding(20).frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    CardGrid { ForEach(items) { card($0, isDrawing: isDrawing($0)) } }.padding(10)
                }
            }
        }
        .onChange(of: picked) { _, items in
            guard !items.isEmpty else { return }
            state.importPhotos(items, to: .library)
            picked = []
        }
        .fileImporter(isPresented: $isPickingFiles, allowedContentTypes: [.movie, .image], allowsMultipleSelection: true) { result in
            if case .success(let urls) = result { state.importFiles(urls, to: .library) }
        }
        .photosPicker(isPresented: $picksRelink, selection: $relinkPhoto, matching: relinksImage ? .images : .videos, preferredItemEncoding: .current)
        .onChange(of: relinkPhoto) { _, photo in
            if let photo, let id = isRelinking { state.relink(id, to: photo) }
            relinkPhoto = nil
        }
        // Two pickers on one view hide each other, so the second one sits on the background.
        .background {
            Color.clear.fileImporter(isPresented: Binding(get: { relinked != nil }, set: { if !$0 { isRelinking = relinked; relinked = nil } }), allowedContentTypes: relinksImage ? [.image] : [.movie]) { result in
                if let id = relinked ?? isRelinking, case .success(let url) = result { state.relink(id, to: url) }
            }
        }
        .background {
            Color.clear.fileImporter(isPresented: Binding(get: { soundRelinked != nil }, set: { if !$0 { (isRelinking, soundRelinked) = (soundRelinked, nil) } }), allowedContentTypes: [.audio, .movie]) { result in
                if let id = soundRelinked ?? isRelinking, case .success(let url) = result { state.relinkSound(of: id, to: url) }
            }
        }
    }

    /// A film can only be replaced by a film.
    private var relinksImage: Bool { (relinked ?? isRelinking).flatMap { state.document.media[$0] }?.kind == .image }

    private func card(_ item: MediaItem, isDrawing: Bool) -> some View {
        let isLost = item.isMissing
        let isMissing = isLost || item.playable != item
        return Menu {
            if isLost {
                Button(L.Browser.relink + ": " + L.Common.fromPhotos, systemImage: "photo.on.rectangle") { isRelinking = item.id; picksRelink = true }
                Button(L.Browser.relink + ": " + L.Common.fromFiles, systemImage: "questionmark.folder") { relinked = item.id }
            } else if isMissing {
                Button(L.Browser.relinkSound, systemImage: "questionmark.folder") { soundRelinked = item.id }
            }
            if item.kind == .video { Button(L.Browser.toMain, systemImage: "film") { state.placeMedia(item.id, at: .mainTrack) } }
            Button(L.Browser.toOverlay, systemImage: "rectangle.on.rectangle") { state.placeMedia(item.id, at: .overlay) }.disabled(state.document.clips.isEmpty)
            if !state.document.isPlaced(item.id) { Button(L.Browser.remove, systemImage: "trash", role: .destructive) { state.removeMedia(item.id) } }
        } label: {
            BrowserCard(image: cache.revision >= 0 ? cache.thumbnail(item, at: 0) : nil, title: isMissing ? L.Browser.missing + ": " + (isLost ? item.title : L.Browser.recorderSound(item.title)) : isDrawing ? item.title.withoutPack : item.title, isDrawing: isDrawing) {
                if isMissing { Image(systemName: "exclamationmark.triangle").font(StudioTheme.ui(20)).foregroundStyle(StudioTheme.danger) } else if item.kind == .video {
                    Text(TimeFormat.ruler(item.duration))
                        .font(StudioTheme.number(10)).foregroundStyle(StudioTheme.text)
                        .padding(.horizontal, 4).padding(.vertical, 2)
                        .background(StudioTheme.well.opacity(0.8))
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                }
            }
        }
        .buttonStyle(.plain)
    }
}

extension FontLibraryManager {
    /// Fonts load from files, so SwiftUI gets the ready CTFont.
    func swiftUIFont(_ style: CaptionStyle, size: Double) -> Font {
        Font(font(style.fontID, weight: style.weight, italic: style.italic, size: size))
    }
}

extension UTType {
    /// Declared in Info.plist.
    static let kadrPreset = UTType(exportedAs: "pl.kadr.preset", conformingTo: .json)
}
