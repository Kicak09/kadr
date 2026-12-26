import SwiftUI
import UniformTypeIdentifiers

/// Everything from one pack at a time; a chip for each pack.
struct PackBrowser: View {
    let gallery: LookGallery
    @Environment(AppState.self) private var state

    var body: some View {
        @Bindable var state = state
        ScrollViewReader { reader in
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                if !state.document.clips.isEmpty {
                    SaveTemplateButton(suggestion: state.document.name, title: L.Templates.save) { state.saveFilmTemplate(named: $0) }
                }
                if state.document.titles.contains(where: { $0.isFromTemplate == true }) || state.document.overlays.contains(where: { $0.isFromTemplate == true }) {
                    Button { state.sheet = .templateTexts } label: { Label(L.Templates.reopen, systemImage: "rectangle.and.pencil.and.ellipsis").frame(maxWidth: .infinity) }.buttonStyle(.studio)
                }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 6)], spacing: 6) {
                    ForEach(state.packs) { pack in
                        let isOpen = pack.id == state.openPack?.id
                        Button { state.openPackID = pack.id } label: {
                            Text(pack.name).font(StudioTheme.ui(12, weight: .medium)).lineLimit(1).minimumScaleFactor(0.7)
                                .padding(.horizontal, 6)
                                .frame(maxWidth: .infinity, minHeight: 34)
                                .foregroundStyle(isOpen ? StudioTheme.text : StudioTheme.secondary)
                                .background(isOpen ? StudioTheme.raised : StudioTheme.well, in: RoundedRectangle(cornerRadius: StudioTheme.radius))
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(isOpen ? .isSelected : [])
                    }
                }
                ToggleRow(title: L.Colors.auto, isOn: $state.matchesFilm)
                if let pack = state.openPack { PackSections(pack: pack, gallery: gallery).id(pack.id) }
                PackImportButton().buttonStyle(.studio).padding(.top, 8)
                PackListLink().buttonStyle(.studio)
                Button { state.exportOwnPack() } label: { Label(L.Packs.prepare, systemImage: "shippingbox").frame(maxWidth: .infinity) }.buttonStyle(.studio)
                if let file = state.ownPackFile {
                    ShareLink(item: file) { Label(L.Packs.share, systemImage: "square.and.arrow.up").frame(maxWidth: .infinity) }.buttonStyle(.studio)
                }
                Text(L.Packs.hint).font(StudioTheme.ui(12)).foregroundStyle(StudioTheme.secondary)
            }
            .padding(10)
        }
        .task(id: state.wantsGraphics) {
            guard state.wantsGraphics else { return }
            // The pack that was just opened has to be laid out first.
            try? await Task.sleep(for: .milliseconds(150))
            withAnimation(StudioTheme.spring) { reader.scrollTo("packGraphics", anchor: .top) }
            state.wantsGraphics = false
        }
        }
    }
}

struct PackSections: View {
    let pack: AssetPack
    let gallery: LookGallery
    @Environment(AppState.self) private var state
    @State private var renamed: AppState.OwnItem?
    @State private var newName = ""
    @State private var removed: AppState.OwnItem?

    var body: some View {
        Text(pack.about).font(StudioTheme.ui(12)).foregroundStyle(StudioTheme.secondary)
            .alert(L.Packs.rename, isPresented: Binding(get: { renamed != nil }, set: { if !$0 { renamed = nil } })) {
                TextField(L.Packs.name, text: $newName)
                Button(L.Common.save) { if let renamed, !newName.isEmpty { state.changeOwn(renamed, name: newName) } }
                Button(L.Common.cancel, role: .cancel) {}
            }
        Color.clear.frame(height: 0)
            .confirmationDialog(L.Packs.deleteItem(newName), isPresented: Binding(get: { removed != nil }, set: { if !$0 { removed = nil } }), titleVisibility: .visible) {
                Button(L.Common.delete, role: .destructive) { if let removed { state.changeOwn(removed, name: nil) } }
            }
        if !pack.templates.isEmpty {
            header(L.Templates.title)
            TemplateList(pack: pack, templates: pack.templates)
        }
        if !pack.titles.isEmpty {
            header(L.Packs.titles)
            CardGrid {
                ForEach(pack.titles) { title in
                    TitleCard(title: title).ownActions(pack.id == PackLibrary.ownID) { ownMenu(.title(title.id), title.name) }
                }
            }
        }
        if !pack.visibleGraphics.isEmpty {
            header(L.Packs.graphics).id("packGraphics")
            CardGrid {
                ForEach(pack.visibleGraphics) { graphic in
                    GraphicCard(graphic: graphic, pack: pack).ownActions(pack.id == PackLibrary.ownID) { ownMenu(.graphic(graphic.id), graphic.name) }
                }
            }
        }
        if !pack.looks.isEmpty {
            header(L.Packs.looks)
            CardGrid {
                ForEach(pack.looks) { look in
                    Button { state.edit { $0.look = look.look; $0.lookIntensity = 1 } } label: {
                        BrowserCard(image: gallery.pictures[Self.pictureID(look, pack)], title: look.name, isActive: state.document.look == look.look) { EmptyView() }
                    }
                    .buttonStyle(.plain)
                    .ownActions(pack.id == PackLibrary.ownID) { ownMenu(.look(look.id), look.name) }
                }
            }
        }
        if !pack.effects.isEmpty {
            header(L.Packs.effects)
            CardGrid {
                ForEach(pack.effects) { effect in
                    EffectCard(effect: effect, pack: pack)
                }
            }
        }
    }

    /// Rename and delete for what the user has saved.
    @ViewBuilder private func ownMenu(_ item: AppState.OwnItem, _ name: String) -> some View {
        if pack.id == PackLibrary.ownID {
            Button(L.Packs.rename, systemImage: "pencil") { (renamed, newName) = (item, name) }
            Button(L.Common.delete, systemImage: "trash", role: .destructive) { (removed, newName) = (item, name) }
        }
    }

    static func pictureID(_ look: AssetPack.Look, _ pack: AssetPack) -> String { "pack-\(pack.id)-\(look.id)" }

    private func header(_ title: String) -> some View {
        Text(title).font(StudioTheme.ui(13, weight: .semibold)).foregroundStyle(StudioTheme.text).frame(maxWidth: .infinity, alignment: .leading).padding(.top, 8)
    }
}

struct TitleCard: View {
    let title: AssetPack.Title
    @Environment(AppState.self) private var state

    var body: some View {
        Button { state.addPackTitle(title) } label: { BrowserCard(image: nil, title: title.name) { TitlePicture(title: title) } }.buttonStyle(.plain)
    }
}

struct GraphicCard: View {
    let graphic: AssetPack.Graphic
    let pack: AssetPack
    @Environment(AppState.self) private var state

    var body: some View {
        Button { state.addGraphic(graphic, of: pack) } label: {
            BrowserCard(image: nil, title: graphic.name) { EffectPicture(url: PackLibrary.effectURL(graphic.file, of: pack), isWhole: true).padding(8) }
        }
        .buttonStyle(.plain)
    }
}

struct EffectCard: View {
    let effect: AssetPack.Effect
    let pack: AssetPack
    @Environment(AppState.self) private var state

    var body: some View {
        Button { state.addEffect(effect, of: pack) } label: {
            BrowserCard(image: nil, title: effect.name) { EffectPicture(url: PackLibrary.effectURL(effect.picture, of: pack)) }
        }
        .buttonStyle(.plain)
    }
}

private struct TitlePicture: View {
    let title: AssetPack.Title

    var body: some View {
        let style = title.style
        Text(style.isUppercase == true ? title.text.uppercased() : title.text)
            .font(FontLibraryManager.shared.swiftUIFont(style, size: 22))
            .foregroundStyle(Color(style.textColor))
            .multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.5)
            .padding(.horizontal, 6)
            .background(style.boxColor.map { Color($0) } ?? .clear)
            .shadow(color: .black.opacity(style.outline == nil ? 0 : 1), radius: 1)
            .rotationEffect(.degrees(title.rotation ?? 0))
            .padding(6)
    }
}

private struct EffectPicture: View {
    let url: URL
    var isWhole = false
    @State private var picture: CGImage?

    var body: some View {
        ZStack { if let picture { Image(decorative: picture, scale: 1).resizable().aspectRatio(contentMode: isWhole ? .fit : .fill) } }
            .task(id: url) { picture = try? await FrameGrabber.picture(at: url, isImage: true, time: 0, maximumSize: 360).value }
    }
}

struct PackImportButton: View {
    @Environment(AppState.self) private var state
    @State private var isPicking = false

    var body: some View {
        Button { isPicking = true } label: { Label(L.Packs.importFile, systemImage: "shippingbox").frame(maxWidth: .infinity) }
            .fileImporter(isPresented: $isPicking, allowedContentTypes: [.kadrPack, .zip], allowsMultipleSelection: true) { result in
                if case .success(let urls) = result { state.importPacks(urls) }
            }
    }
}

/// Opens the public list of packs in Safari; the app itself sends nothing.
struct PackListLink: View {
    var body: some View {
        if let url = URL(string: "https://github.com/Kicak09/kadr/blob/claude/zen-albattani-rw73gt/Packs/README.md") {
            Link(destination: url) { Label(L.Packs.list, systemImage: "safari").frame(maxWidth: .infinity) }
        }
    }
}

/// List of packs in the settings.
struct PackSettings: View {
    @Environment(AppState.self) private var state
    @State private var packToDelete: AssetPack?

    var body: some View {
        Section(L.Packs.title) {
            ForEach(state.packs) { pack in
                VStack(alignment: .leading, spacing: 2) {
                    Text(pack.name).foregroundStyle(StudioTheme.text)
                    Text(L.Packs.contents(looks: pack.looks.count, styles: pack.styles.count, titles: pack.titles.count, graphics: pack.visibleGraphics.count, fonts: pack.fonts.count, effects: pack.effects.count, sounds: pack.sounds.count))
                        .font(StudioTheme.ui(12)).foregroundStyle(StudioTheme.secondary)
                }
                .swipeActions { Button(L.Common.delete) { packToDelete = pack }.tint(StudioTheme.danger) }
            }
            PackImportButton()
            if let job = state.job { HStack(spacing: 10) { ProgressView(); Text(job.title).font(StudioTheme.ui(13)) } }
            if let message = state.message { Text(message).font(StudioTheme.ui(13)).foregroundStyle(StudioTheme.text) }
            PackListLink()
            Text(L.Packs.settingsHint).font(StudioTheme.ui(13)).foregroundStyle(StudioTheme.secondary)
        }
        .confirmationDialog(packToDelete.map { $0.id == PackLibrary.ownID ? L.Packs.deleteOwn : L.Packs.deleteQuestion($0.name) } ?? "",
                            isPresented: Binding(get: { packToDelete != nil }, set: { if !$0 { packToDelete = nil } }), titleVisibility: .visible) {
            Button(L.Common.delete, role: .destructive) {
                if let packToDelete { state.deletePack(packToDelete) }
                packToDelete = nil
            }
        }
    }
}

extension UTType {
    static let kadrPack = UTType(exportedAs: "pl.kadr.pack", conformingTo: .data)
}

extension View {
    /// Actions behind a visible button, and behind a long press for those who know it.
    @ViewBuilder func ownActions(_ isOwn: Bool, @ViewBuilder _ actions: () -> some View) -> some View {
        if isOwn {
            contextMenu(menuItems: actions).overlay(alignment: .topTrailing) {
                Menu(content: actions) {
                    Image(systemName: "ellipsis").font(StudioTheme.ui(13, weight: .semibold)).foregroundStyle(StudioTheme.text)
                        .frame(width: 34, height: 28).background(StudioTheme.background.opacity(0.75), in: RoundedRectangle(cornerRadius: StudioTheme.radius))
                        .frame(width: 44, height: 44).contentShape(Rectangle())
                }
                .menuStyle(.button).buttonStyle(.plain).accessibilityLabel(L.Common.more)
            }
        } else { self }
    }
}
