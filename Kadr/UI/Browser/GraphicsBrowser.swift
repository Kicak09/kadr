import SwiftUI
import UniformTypeIdentifiers

/// All graphics of all packs in one place, by what they show. Style and pack are only a filter.
struct GraphicsBrowser: View {
    @Environment(AppState.self) private var state
    @State private var isImporting = false
    private static let top = "top"
    /// The quiet drawings of one line, which suit nearly every film
    private static let calmLook = "spokojne linie"

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 4) {
                Segments(selection: Binding(get: { state.panels.graphicShelf }, set: { (state.panels.graphicShelf, state.panels.graphicCategory, state.panels.graphicLook) = ($0, nil, nil) }), options: GraphicShelf.allCases, label: L.Graphics.shelf)
                filter
            }
            .padding(.leading, 10).padding(.trailing, 4).padding(.top, 6)
            if state.panels.graphicShelf == .used { UsedElementsView() } else { library }
        }
    }

    @ViewBuilder private var library: some View {
        let items = GraphicItem.all(in: state.packs, pack: state.panels.graphicPack, movingOnly: state.panels.showsMovingOnly, shelf: state.panels.graphicShelf, look: state.panels.graphicLook)
        let groups = Dictionary(grouping: items, by: \.category)
        let present = GraphicCategory.sorted(groups.keys)
        let chosen = state.panels.graphicCategory.flatMap { groups[$0] == nil ? nil : $0 }
        let count = state.panels.graphicShelf == .everyday ? 9 : 6
        let calm = state.panels.graphicShelf == .pictures && state.panels.graphicLook == nil ? items.filter { $0.graphic.look == Self.calmLook } : []
        ScrollViewReader { reader in
            VStack(spacing: 0) {
                ScrollView {
                    // The groups move away with the cards: in a low panel the drawings need every point.
                    CategoryRow(present: present, chosen: Binding(get: { chosen }, set: { state.panels.graphicCategory = $0 }), filters: filters).id(Self.top)
                    LazyVStack(alignment: .leading, spacing: 8) {
                        if items.isEmpty {
                            Text(L.Graphics.none).font(StudioTheme.ui(12)).foregroundStyle(StudioTheme.secondary).padding(.vertical, 20)
                        }
                        if let chosen {
                            GraphicGrid(items: groups[chosen] ?? [])
                        } else if state.panels.graphicLook != nil {
                            // Few enough to be seen whole. The groups are one tap away.
                            GraphicGrid(items: items).padding(.top, 8)
                        } else {
                            // The first thing on the shelf, before everything that is louder.
                            if !calm.isEmpty {
                                GraphicHeader(title: Self.named(Self.calmLook))
                                GraphicGrid(items: Array(calm.prefix(9)))
                                if calm.count > 9 { all(calm.count) { state.panels.graphicLook = Self.calmLook } }
                            }
                            let recent = state.recentGraphics.compactMap { id in items.first { $0.id == id } }
                            if !recent.isEmpty {
                                GraphicHeader(title: L.Graphics.recent)
                                GraphicGrid(items: Array(recent.prefix(6)))
                            }
                            ForEach(present) { category in
                                let found = groups[category] ?? []
                                // Nothing stands on the shelf twice.
                                let others = calm.isEmpty ? found : found.filter { $0.graphic.look != Self.calmLook }
                                GraphicHeader(title: L.Graphics.category(category))
                                GraphicGrid(items: Array(others.prefix(count)))
                                if found.count > count { all(found.count) { state.panels.graphicCategory = category } }
                            }
                        }
                    }
                    .padding(.horizontal, 10).padding(.bottom, 10)
                }
            }
            .onChange(of: [state.panels.graphicCategory?.rawValue, state.panels.graphicLook, state.panels.graphicPack]) { reader.scrollTo(Self.top, anchor: .top) }
        }
    }

    /// What narrows the library now. Each one can be taken away with a tap.
    private var filters: [GraphicFilter] {
        var filters: [GraphicFilter] = []
        if let id = state.panels.graphicPack, let pack = state.packs.first(where: { $0.id == id }) {
            filters.append(GraphicFilter(name: pack.name) { state.panels.graphicPack = nil })
        }
        if let look = state.panels.graphicLook { filters.append(GraphicFilter(name: Self.named(look)) { state.panels.graphicLook = nil }) }
        if state.panels.showsMovingOnly { filters.append(GraphicFilter(name: L.Graphics.moving) { state.panels.showsMovingOnly = false }) }
        return filters
    }

    private func all(_ count: Int, _ open: @escaping () -> Void) -> some View {
        Button(action: open) { Text(L.Graphics.showAll(count)).frame(maxWidth: .infinity) }.buttonStyle(.studio)
    }

    /// Style, pack and movement behind one button. What is chosen also stands in the row of groups.
    private var filter: some View {
        let isOn = state.panels.graphicLook != nil || state.panels.graphicPack != nil || state.panels.showsMovingOnly
        return Menu {
            if isOn {
                Button(L.Graphics.clearFilter, systemImage: "xmark") { (state.panels.graphicLook, state.panels.graphicPack, state.panels.showsMovingOnly) = (nil, nil, false) }
            }
            if !looks.isEmpty {
                Section(L.Graphics.look) { ForEach(looks, id: \.self) { look in Toggle(Self.named(look), isOn: chosen(look, \.graphicLook)) } }
            }
            Toggle(L.Graphics.moving, isOn: Binding(get: { state.panels.showsMovingOnly }, set: { state.panels.showsMovingOnly = $0 }))
            Toggle(L.Colors.auto, isOn: Binding(get: { state.matchesFilm }, set: { state.matchesFilm = $0 }))
            Menu(L.Graphics.allPacks) {
                ForEach(state.packs.filter { !$0.visibleGraphics.isEmpty }) { pack in Toggle(pack.name, isOn: chosen(pack.id, \.graphicPack)) }
            }
            // Here instead of a bar of their own: the row of drawings above the timeline needs every point.
            Section {
                Button(L.Graphics.pick, systemImage: "checklist") { state.panels.pickedGraphics = [] }
                Button(L.Packs.importFile, systemImage: "shippingbox") { isImporting = true }
            }
        } label: {
            Image(systemName: "line.3.horizontal.decrease").font(StudioTheme.ui(15)).frame(width: 40, height: 44)
                .overlay(alignment: .topTrailing) { if isOn { Circle().fill(StudioTheme.accent).frame(width: 8, height: 8).padding(6) } }
        }
        .menuStyle(.button).buttonStyle(.tool)
        .fileImporter(isPresented: $isImporting, allowedContentTypes: [.kadrPack, .zip], allowsMultipleSelection: true) { result in
            if case .success(let urls) = result, !urls.isEmpty { state.importPacks(urls) }
        }
        // What is already in the film is always shown whole.
        .disabled(state.panels.graphicShelf == .used)
        .accessibilityLabel(L.Graphics.filter)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    /// One of several, or none after a second tap
    private func chosen(_ value: String, _ path: WritableKeyPath<PanelState, String?>) -> Binding<Bool> {
        Binding(get: { state.panels[keyPath: path] == value }, set: { state.panels[keyPath: path] = $0 ? value : nil })
    }

    private static func named(_ look: String) -> String { look.prefix(1).uppercased() + look.dropFirst() }

    /// Styles of this shelf in the order of the packs, the calm one first
    private var looks: [String] {
        var known: [String] = []
        for item in GraphicItem.all(in: state.packs, shelf: state.panels.graphicShelf) { if let look = item.graphic.look, !known.contains(look) { known.append(look) } }
        return known.filter { $0 == Self.calmLook } + known.filter { $0 != Self.calmLook }
    }
}

struct GraphicHeader: View {
    let title: String

    var body: some View {
        Text(title).font(StudioTheme.ui(13, weight: .semibold)).foregroundStyle(StudioTheme.text).frame(maxWidth: .infinity, alignment: .leading).padding(.top, 6)
            .accessibilityAddTraits(.isHeader)
    }
}

extension GraphicItem {
    @MainActor func matches(_ search: LibrarySearch) -> Bool {
        search.matches([graphic.name, pack.name, L.Packs.graphics, L.Graphics.category(category)] + (graphic.tags ?? []) + (motion?.ways ?? []))
    }
}

/// A pack, a style or movement that the library is narrowed to
struct GraphicFilter: Identifiable {
    let name: String
    let remove: () -> Void
    var id: String { "filter." + name }
}

/// One row of words that moves sideways
struct CategoryRow: View {
    let present: [GraphicCategory]
    @Binding var chosen: GraphicCategory?
    var filters: [GraphicFilter] = []

    var body: some View {
        ScrollViewReader { reader in
            ScrollView(.horizontal) {
                HStack(spacing: 4) {
                    ForEach(filters) { removable($0) }
                    chip(L.Graphics.all, nil)
                    ForEach(present) { chip(L.Graphics.category($0), $0) }
                }
                .padding(.horizontal, 10)
            }
            .scrollIndicators(.hidden)
            .onChange(of: chosen) { withAnimation(StudioTheme.spring) { reader.scrollTo(chosen?.rawValue ?? "all", anchor: .center) } }
            .onChange(of: filters.first?.id, initial: true) { _, first in if let first { reader.scrollTo(first, anchor: .leading) } }
        }
        .frame(height: 48)
        .overlay(alignment: .bottom) { StudioTheme.separator.frame(height: 1) }
    }

    private func removable(_ filter: GraphicFilter) -> some View {
        Button(action: filter.remove) {
            HStack(spacing: 6) {
                Text(filter.name).font(StudioTheme.ui(12, weight: .semibold)).lineLimit(1)
                Image(systemName: "xmark").font(StudioTheme.ui(10, weight: .semibold))
            }
            .foregroundStyle(StudioTheme.accent)
            .padding(.horizontal, 10).frame(height: 32)
            .background(StudioTheme.raised, in: RoundedRectangle(cornerRadius: StudioTheme.radius))
            .frame(height: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .id(filter.id)
        .accessibilityLabel(L.Graphics.without(filter.name))
    }

    private func chip(_ name: String, _ category: GraphicCategory?) -> some View {
        let isActive = chosen == category
        return Button { chosen = category } label: {
            Text(name).font(StudioTheme.ui(12, weight: isActive ? .semibold : .regular)).lineLimit(1)
                .foregroundStyle(isActive ? StudioTheme.text : StudioTheme.secondary)
                .padding(.horizontal, 10).frame(height: 32)
                .background(isActive ? StudioTheme.raised : StudioTheme.well, in: RoundedRectangle(cornerRadius: StudioTheme.radius))
                .frame(height: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .id(category?.rawValue ?? "all")
        .accessibilityAddTraits(isActive ? .isSelected : [])
    }
}

/// Small square pictures with their names
struct GraphicGrid: View {
    let items: [GraphicItem]
    /// `nil` = as many as the panel has room for
    var columns: Int?
    /// After one was added
    var done: () -> Void = {}
    @Environment(\.panelWidth) private var panelWidth

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: columns ?? DeskLayout.columns(panelWidth, card: 105, least: 3)), spacing: 8) {
            ForEach(items) { GraphicCard(item: $0, done: done) }
        }
    }
}

struct GraphicCard: View {
    let item: GraphicItem
    var done: () -> Void = {}
    @Environment(AppState.self) private var state

    private func add() {
        guard state.panels.pickedGraphics == nil else { state.pick(item); return }
        state.addGraphic(item.graphic, of: item.pack)
        done()
    }

    var body: some View {
        // The form that this film would get
        let graphic = item.graphic.fitted(to: state.filmAspect.ratio)
        let url = PackLibrary.effectURL(graphic.file, of: item.pack)
        let clip = graphic.clip(of: FilmEffect.mediaID)
        let words = CardWords(graphic.text, clip)
        Button(action: add) {
            VStack(spacing: 3) {
                // Neither the light nor the dark drawings disappear on it.
                Color(hex: 0x4C5055)
                    .overlay { DrawingPicture(url: url, motion: item.motion, maximumSize: 200, words: words, live: clip.live).padding(6) }
                    .overlay(alignment: .bottomTrailing) {
                        if item.moves {
                            Image(systemName: "play.fill").font(.system(size: 8)).foregroundStyle(.white).padding(4).background(.black.opacity(0.55), in: Circle()).padding(3)
                        }
                    }
                    .aspectRatio(1, contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: StudioTheme.radius))
                Text(item.graphic.name).font(StudioTheme.ui(10)).foregroundStyle(StudioTheme.secondary).lineLimit(2, reservesSpace: true).multilineTextAlignment(.center).frame(maxWidth: .infinity)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .modifier(GraphicMark(id: item.id))
        .hoverEffect()
        .accessibilityLabel(item.graphic.name)
        .accessibilityHint(item.moves ? L.Graphics.moves : "")
        .contextMenu {
            Section("\(item.graphic.name) · \(item.pack.name)") {
                Button(L.Graphics.add, systemImage: "plus", action: add)
                ReplaceButton(item: item, done: done)
            }
            GraphicRemoval(item: item)
        } preview: {
            DrawingPicture(url: url, motion: item.motion, maximumSize: 420, repeats: true, words: words, live: clip.live).padding(20).frame(width: 300, height: 300).background(Color(hex: 0x4C5055))
        }
    }
}

/// Reads the film by itself, so that an edit does not draw every card of the library again
private struct ReplaceButton: View {
    let item: GraphicItem
    let done: () -> Void
    @Environment(AppState.self) private var state

    var body: some View {
        if case .overlay(let id) = state.placedSelection, state.document.overlays.contains(where: { $0.id == id && !$0.isInsert }) {
            Button(L.Again.replace, systemImage: "arrow.triangle.2.circlepath") { state.replaceGraphic(id, with: item.graphic, of: item.pack); done() }
        }
    }
}

/// The drawing at rest; one that moves shows it once when it comes into sight, or all the time.
struct DrawingPicture: View {
    let url: URL
    let motion: ObjectMotion?
    let maximumSize: Int
    var repeats = false
    var tint: RGBAColor?
    var colors: ElementColors?
    var crop: CropArea?
    /// Moment of a film; `nil` = a picture
    var videoTime: Double?
    /// Rounding, as a part of the shorter side
    var corners: Double = 0
    var hasBorder = false
    /// Its sample words are written on it.
    var words: CardWords?
    /// Drawn by the app; the file then only says how wide it is.
    var live: LiveDrawing?
    @State private var tone: Double?
    @Environment(AppState.self) private var state
    @Environment(\.accessibilityReduceMotion) private var isCalm
    @State private var still: CGImage?
    @State private var picture: CGImage?
    /// As it was read
    @State private var file: CGImage?

    var body: some View {
        ZStack {
            if let shown = picture ?? still {
                let shape = RoundedRectangle(cornerRadius: corners * 90)
                Image(decorative: shown, scale: 1).resizable().aspectRatio(contentMode: .fit)
                    .clipShape(shape)
                    .overlay { if let words { PlateWords(words: words, ratio: Double(shown.width) / Double(max(1, shown.height))) } }
                    .overlay { if hasBorder { shape.strokeBorder(.white.opacity(0.85), lineWidth: 1.5) } }
            }
        }
            .task(id: Key(url: url, tint: tint, colors: colors, crop: crop, videoTime: videoTime, live: live)) {
                tone = nil
                if let plain = try? await FrameGrabber.picture(at: url, isImage: videoTime == nil, time: videoTime ?? 0, maximumSize: maximumSize).value {
                    file = plain
                    let drawn = await finished(Unchecked(plain), live?.rest)
                    guard !Task.isCancelled else { return }
                    still = drawn
                }
                await play()
                picture = nil
            }
    }

    private struct Key: Equatable {
        var url: URL
        var tint: RGBAColor?
        var colors: ElementColors?
        var crop: CropArea?
        var videoTime: Double?
        var live: LiveDrawing?
    }

    /// How a picture gets from its file to the screen; worked out away from the main thread
    private struct Finish: Sendable {
        var live: LiveDrawing?
        var crop: CropArea?
        var tint: RGBAColor?
        var colors: ElementColors?
        var tone: Double?

        /// - Parameter phases: moment of a drawing made by the app, which then takes the place of the file
        func picture(_ plain: Unchecked<CGImage>, _ phases: [Double]?) async -> (image: Unchecked<CGImage>, tone: Double?) {
            var image = plain.value
            if let live, let phases { image = live.image(phases, width: image.width, height: image.height) ?? image }
            if let crop, !crop.isFull {
                let (width, height) = (Double(image.width), Double(image.height))
                image = image.cropping(to: CGRect(x: crop.x * width, y: crop.y * height, width: crop.width * width, height: crop.height * height)) ?? image
            }
            if tint == nil, let colors, !colors.isPlain { return (Unchecked(Tinting.apply(colors, to: image) ?? image), tone) }
            guard let tint, let result = Tinting.apply(tint, to: image, tone: tone) else { return (Unchecked(image), tone) }
            return (Unchecked(result.image), result.tone)
        }
    }

    /// Cut out and coloured as in the film
    private func finished(_ plain: Unchecked<CGImage>, _ phases: [Double]? = nil) async -> CGImage {
        let result = await Finish(live: live, crop: crop, tint: tint, colors: colors, tone: tone).picture(plain, phases)
        if !Task.isCancelled { tone = result.tone }
        return result.image.value
    }

    private func play() async {
        if let live { return await play(live) }
        guard let motion, !isCalm else { return }
        // Cards that only pass by while scrolling stay still.
        try? await Task.sleep(for: .seconds(repeats ? 0.05 : 0.5))
        guard !Task.isCancelled, !state.preview.isPlaying || repeats, let player = await DrawingPlayer.open(url, maximumSize: maximumSize) else { return }
        let rate = repeats ? motion.rate : min(motion.rate, 12)
        let step = max(1, Int((motion.rate / rate).rounded()))
        repeat {
            for number in stride(from: 0, to: motion.count, by: step) {
                guard !Task.isCancelled else { return }
                if let next = await player.frame(number) {
                    let drawn = await finished(next)
                    guard !Task.isCancelled else { return }
                    picture = drawn
                }
                try? await Task.sleep(for: .seconds(Double(step) / motion.rate))
            }
            if repeats, motion.play != .loop { try? await Task.sleep(for: .seconds(0.6)) }
        } while repeats && !Task.isCancelled
    }

    private func play(_ live: LiveDrawing) async {
        guard !isCalm, live.length > 0.5 else { return }
        try? await Task.sleep(for: .seconds(repeats ? 0.05 : 0.5))
        guard let file, !Task.isCancelled, !state.preview.isPlaying || repeats else { return }
        let (plain, rate) = (Unchecked(file), repeats ? 30.0 : 15.0)
        repeat {
            for step in 0...Int(live.length * rate) {
                guard !Task.isCancelled else { return }
                let drawn = await finished(plain, live.phases(local: Double(step) / rate, duration: 86_400))
                guard !Task.isCancelled else { return }
                picture = drawn
                try? await Task.sleep(for: .seconds(1 / rate))
            }
            if repeats { try? await Task.sleep(for: .seconds(1.2)) }
        } while repeats && !Task.isCancelled
    }
}
