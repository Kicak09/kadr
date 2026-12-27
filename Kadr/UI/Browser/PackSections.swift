import SwiftUI
import UniformTypeIdentifiers

/// Everything from one pack at a time. The packs stand in one row that moves sideways, so the content is seen at once.
struct PackBrowser: View {
    let gallery: LookGallery
    @Environment(AppState.self) private var state

    var body: some View {
        @Bindable var state = state
        VStack(spacing: 0) {
            PackRow()
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    if state.document.titles.contains(where: { $0.isFromTemplate == true }) || state.document.overlays.contains(where: { $0.isFromTemplate == true }) {
                        Button { state.sheet = .templateTexts } label: { Label(L.Templates.reopen, systemImage: "rectangle.and.pencil.and.ellipsis").frame(maxWidth: .infinity) }.buttonStyle(.studio)
                    }
                    if let pack = state.openPack {
                        PackHead(pack: pack)
                        PackSections(pack: pack, gallery: gallery).id(pack.id)
                    }
                    StudioTheme.separator.frame(height: 1).padding(.top, 10)
                    ToggleRow(title: L.Colors.auto, isOn: $state.matchesFilm)
                    if !state.document.clips.isEmpty {
                        SaveTemplateButton(suggestion: state.document.name, title: L.Templates.save) { state.saveFilmTemplate(named: $0) }
                    }
                    Button { state.exportOwnPack() } label: { Label(L.Packs.prepare, systemImage: "shippingbox").frame(maxWidth: .infinity) }.buttonStyle(.studio)
                    if let file = state.ownPackFile {
                        ShareLink(item: file) { Label(L.Packs.share, systemImage: "square.and.arrow.up").frame(maxWidth: .infinity) }.buttonStyle(.studio)
                    }
                    RestoreButtons()
                    PackListLink().buttonStyle(.studio)
                    Text(L.Packs.hint).font(StudioTheme.ui(12)).foregroundStyle(StudioTheme.secondary)
                }
                .padding(10)
            }
            // Another pack starts at its top.
            .id(state.openPack?.id)
        }
    }
}

private struct PackRow: View {
    @Environment(AppState.self) private var state

    var body: some View {
        let open = state.openPack?.id
        ScrollViewReader { reader in
            ScrollView(.horizontal) {
                HStack(spacing: 4) {
                    PackImportButton().buttonStyle(.studio).fixedSize()
                    ForEach(state.packs) { pack in
                        Button(pack.name) { state.openPackID = pack.id }.buttonStyle(.studio(active: pack.id == open)).id(pack.id)
                            .accessibilityAddTraits(pack.id == open ? .isSelected : [])
                    }
                }
                .padding(.horizontal, 10)
            }
            .scrollIndicators(.hidden)
            // The first pack would push the import out of sight.
            .onAppear { if let open, open != state.packs.first?.id { reader.scrollTo(open, anchor: .center) } }
            .onChange(of: open) { if let open { withAnimation(StudioTheme.spring) { reader.scrollTo(open, anchor: .center) } } }
        }
        .frame(height: 48)
        .overlay(alignment: .bottom) { StudioTheme.separator.frame(height: 1) }
    }
}

/// Name of the open pack and what can be done with all of it
private struct PackHead: View {
    let pack: AssetPack
    @State private var deleted: AssetPack?

    var body: some View {
        HStack(alignment: .top, spacing: 4) {
            VStack(alignment: .leading, spacing: 2) {
                Text(pack.name).font(StudioTheme.ui(15, weight: .semibold)).foregroundStyle(StudioTheme.text)
                Text(pack.about).font(StudioTheme.ui(12)).foregroundStyle(StudioTheme.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading).padding(.top, 6)
            Menu {
                Button(L.Packs.deleteThis, systemImage: "trash", role: .destructive) { deleted = pack }
            } label: { Image(systemName: "ellipsis").frame(width: 44, height: 44).contentShape(Rectangle()) }
                .menuStyle(.button).buttonStyle(.plain).foregroundStyle(StudioTheme.text).accessibilityLabel(L.Common.more)
        }
        .modifier(PackDeletion(pack: $deleted))
    }
}

/// Asks before a pack goes, with everything that would change.
private struct PackDeletion: ViewModifier {
    @Binding var pack: AssetPack?
    @Environment(AppState.self) private var state
    @State private var consequences: String?

    func body(content: Content) -> some View {
        let asked = pack
        content
            .task(id: asked?.id) {
                guard let asked else { return }
                let text = await state.consequences(of: asked)
                if !Task.isCancelled { consequences = text }
            }
            .confirmationDialog(asked.map { $0.id == PackLibrary.ownID ? L.Packs.deleteOwn : L.Packs.deleteQuestion($0.name) } ?? "",
                                isPresented: Binding(get: { consequences != nil }, set: { if !$0 { (consequences, pack) = (nil, nil) } }), titleVisibility: .visible) {
                Button(L.Packs.deleteThis, role: .destructive) { if let asked { state.deletePack(asked) } }
            } message: { Text(consequences ?? "") }
    }
}

/// Brings back what was deleted. Not there when nothing is missing.
private struct RestoreButtons: View {
    @Environment(AppState.self) private var state

    var body: some View {
        let (graphics, packs) = (state.removedCount, state.missingPacks.count)
        if graphics > 0 { Button { state.restoreGraphics() } label: { Label(L.Graphics.restore(graphics), systemImage: "arrow.uturn.backward").frame(maxWidth: .infinity) }.buttonStyle(.studio) }
        if packs > 0 { Button { state.restorePacks() } label: { Label(L.Packs.restore(packs), systemImage: "arrow.uturn.backward").frame(maxWidth: .infinity) }.buttonStyle(.studio).disabled(state.job != nil) }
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
        VStack(alignment: .leading, spacing: 8) { content }
            .alert(L.Packs.rename, isPresented: Binding(get: { renamed != nil }, set: { if !$0 { renamed = nil } })) {
                TextField(L.Packs.name, text: $newName)
                Button(L.Common.save) { if let renamed, !newName.isEmpty { state.changeOwn(renamed, name: newName) } }
                Button(L.Common.cancel, role: .cancel) {}
            }
            .confirmationDialog(L.Packs.deleteItem(newName), isPresented: Binding(get: { removed != nil }, set: { if !$0 { removed = nil } }), titleVisibility: .visible) {
                Button(L.Common.delete, role: .destructive) { if let removed { state.changeOwn(removed, name: nil) } }
            }
    }

    @ViewBuilder private var content: some View {
        let isOwn = pack.id == PackLibrary.ownID
        if !isOwn, !pack.visibleGraphics.isEmpty {
            GraphicGrid(items: Array(GraphicItem.every(in: [pack]).prefix(6)))
            Button { state.openGraphics(of: pack.id) } label: { Label(L.Graphics.ofPack(pack.visibleGraphics.count), systemImage: "square.on.circle").frame(maxWidth: .infinity) }.buttonStyle(.studio)
        }
        if !pack.templates.isEmpty {
            header(L.Templates.title)
            TemplateList(pack: pack, templates: pack.templates)
        }
        if !pack.titles.isEmpty {
            header(L.Packs.titles)
            CardGrid {
                ForEach(pack.titles) { title in
                    TitleCard(title: title).ownActions(isOwn) { ownMenu(.title(title.id), title.name) }
                }
            }
        }
        if isOwn, !pack.visibleGraphics.isEmpty {
            header(L.Packs.graphics)
            CardGrid {
                ForEach(pack.visibleGraphics) { graphic in
                    Button { state.addGraphic(graphic, of: pack) } label: {
                        BrowserCard(image: nil, title: graphic.name) { EffectPicture(url: PackLibrary.effectURL(graphic.file, of: pack), isWhole: true).padding(8) }
                    }
                    .buttonStyle(.plain)
                    .ownActions(true) { ownMenu(.graphic(graphic.id), graphic.name) }
                }
            }
        }
        if !pack.looks.isEmpty {
            header(L.Packs.looks)
            if case .clip = state.selection { LookTarget() }
            CardGrid {
                ForEach(pack.looks) { look in
                    Button { state.choose(look: look.look) } label: {
                        BrowserCard(image: gallery.pictures[Self.pictureID(look, pack)], title: look.name, isActive: state.chosenLook == look.look) { EmptyView() }
                    }
                    .buttonStyle(.plain)
                    .ownActions(isOwn) { ownMenu(.look(look.id), look.name) }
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
        Button(L.Packs.rename, systemImage: "pencil") { (renamed, newName) = (item, name) }
        Button(L.Common.delete, systemImage: "trash", role: .destructive) { (removed, newName) = (item, name) }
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
    /// After files were chosen
    var done: () -> Void = {}
    @Environment(AppState.self) private var state
    @State private var isPicking = false

    var body: some View {
        Button { isPicking = true } label: { Label(L.Packs.importFile, systemImage: "shippingbox").frame(maxWidth: .infinity) }
            .fileImporter(isPresented: $isPicking, allowedContentTypes: [.kadrPack, .zip], allowsMultipleSelection: true) { result in
                if case .success(let urls) = result, !urls.isEmpty { state.importPacks(urls); done() }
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

    var body: some View {
        StudioSection(L.Packs.title) {
            ForEach(state.packs) { PackSettingsRow(pack: $0) }
            PackImportButton().buttonStyle(.studio)
            RestoreButtons()
            if let job = state.job { HStack(spacing: 10) { ProgressView(); Text(job.title).font(StudioTheme.ui(13)) } }
            if let message = state.message { Text(message).font(StudioTheme.ui(13)).foregroundStyle(StudioTheme.text) }
            PackListLink().buttonStyle(.studio)
        }
    }
}

private struct PackSettingsRow: View {
    let pack: AssetPack
    @State private var deleted: AssetPack?

    var body: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(pack.name).foregroundStyle(StudioTheme.text)
                Text(L.Packs.contents(looks: pack.looks.count, styles: pack.styles.count, titles: pack.titles.count, graphics: pack.visibleGraphics.count, fonts: pack.fonts.count, effects: pack.effects.count, sounds: pack.sounds.count))
                    .font(StudioTheme.ui(12)).foregroundStyle(StudioTheme.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Button { deleted = pack } label: { Image(systemName: "trash").foregroundStyle(StudioTheme.dangerText).frame(width: 44, height: 44).contentShape(Rectangle()) }
                .buttonStyle(.plain).accessibilityLabel(L.Packs.delete(pack.name))
        }
        .modifier(PackDeletion(pack: $deleted))
    }
}

// MARK: - Taking graphics out of the library

/// Lies under the library: loading a pack, choosing several graphics to delete, and one step back after that.
struct GraphicBar: View {
    var showsTools = true
    @Environment(AppState.self) private var state

    var body: some View {
        if let picked = state.panels.pickedGraphics {
            row {
                Button(L.Common.cancel) { state.panels.pickedGraphics = nil }
                Text(L.Graphics.picked(picked.count)).font(StudioTheme.ui(12)).foregroundStyle(StudioTheme.text).lineLimit(1).minimumScaleFactor(0.9).frame(maxWidth: .infinity)
                Button(L.Common.delete, role: .destructive) { state.removePicked() }.disabled(picked.isEmpty)
            }
        } else if let removal = state.panels.removal {
            row {
                Text(removal.text).font(StudioTheme.ui(12)).foregroundStyle(StudioTheme.text).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                // Not "Cofnij": that one belongs to the film.
                Button(L.Timeline.bringBack) { state.undoRemoval() }
            }
        } else if showsTools {
            row {
                PackImportButton()
                Button { state.panels.pickedGraphics = [] } label: { Text(L.Graphics.pick).minimumScaleFactor(0.9).frame(maxWidth: .infinity) }
            }
        }
    }

    private func row(@ViewBuilder _ content: () -> some View) -> some View {
        HStack(spacing: 6, content: content)
            .buttonStyle(.studioCompact).padding(.horizontal, 10).frame(height: 48).background(StudioTheme.panel)
            .overlay(alignment: .top) { StudioTheme.separator.frame(height: 1) }
    }
}

/// Part of the menu of a card. A view of its own, so that nothing is counted before the menu opens.
struct GraphicRemoval: View {
    let item: GraphicItem
    @Environment(AppState.self) private var state

    var body: some View {
        Button(L.Graphics.pick, systemImage: "checklist") { state.panels.pickedGraphics = [item.id] }
        Button(L.Graphics.remove, systemImage: "trash", role: .destructive) { state.removeGraphics([item]) }
        let all = state.graphics(like: item)
        if all.count > 1 { Button(L.Graphics.removeAll(L.Graphics.category(item.category), all.count), systemImage: "trash", role: .destructive) { state.removeGraphics(all) } }
    }
}

/// A ring on every card while several are chosen
struct GraphicMark: ViewModifier {
    let id: String
    @Environment(AppState.self) private var state

    func body(content: Content) -> some View {
        let isPicked = state.panels.pickedGraphics?.contains(id)
        content
            .overlay(alignment: .topLeading) {
                if let isPicked {
                    Image(systemName: isPicked ? "checkmark.circle.fill" : "circle").font(StudioTheme.ui(18)).foregroundStyle(isPicked ? StudioTheme.accent : .white)
                        .background(.black.opacity(0.55), in: Circle()).padding(4).allowsHitTesting(false)
                }
            }
            .accessibilityAddTraits(isPicked == true ? .isSelected : [])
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
