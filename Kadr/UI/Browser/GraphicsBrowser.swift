import SwiftUI

/// All graphics of all packs in one place, by what they show. A pack is only a filter.
struct GraphicsBrowser: View {
    @Environment(AppState.self) private var state
    private static let top = "top"

    var body: some View {
        VStack(spacing: 0) {
            let used = state.document.usedOverlays.count + state.document.usedTitles.count
            Segments(selection: Binding(get: { state.panels.graphicShelf }, set: { (state.panels.graphicShelf, state.panels.graphicCategory) = ($0, nil) }), options: GraphicShelf.allCases) { L.Graphics.shelf($0, used: used) }
                .padding(.horizontal, 10).padding(.top, 8)
            if state.panels.graphicShelf == .used { UsedElementsView() } else { library }
        }
    }

    @ViewBuilder private var library: some View {
        let items = GraphicItem.all(in: state.packs, pack: state.panels.graphicPack, movingOnly: state.panels.showsMovingOnly, shelf: state.panels.graphicShelf,
                                    look: state.panels.graphicShelf == .everyday ? state.panels.graphicLook : nil)
        let groups = Dictionary(grouping: items, by: \.category)
        let present = GraphicCategory.allCases.filter { groups[$0] != nil }
        let chosen = state.panels.graphicCategory.flatMap { groups[$0] == nil ? nil : $0 }
        let count = state.panels.graphicShelf == .everyday ? 9 : 6
        ScrollViewReader { reader in
            VStack(spacing: 0) {
                CategoryRow(present: present, chosen: chosen)
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 8) {
                        filters.id(Self.top)
                        ToggleRow(title: L.Colors.auto, isOn: Binding(get: { state.matchesFilm }, set: { state.matchesFilm = $0 }))
                        if items.isEmpty {
                            Text(L.Graphics.none).font(StudioTheme.ui(12)).foregroundStyle(StudioTheme.secondary).padding(.vertical, 20)
                        }
                        if let chosen {
                            GraphicGrid(items: groups[chosen] ?? [])
                        } else {
                            let recent = state.recentGraphics.compactMap { id in items.first { $0.id == id } }
                            if !recent.isEmpty {
                                header(L.Graphics.recent)
                                GraphicGrid(items: Array(recent.prefix(6)))
                            }
                            ForEach(present) { category in
                                let all = groups[category] ?? []
                                header(L.Graphics.category(category))
                                GraphicGrid(items: Array(all.prefix(count)))
                                if all.count > count {
                                    Button { state.panels.graphicCategory = category } label: { Text(L.Graphics.showAll(all.count)).frame(maxWidth: .infinity) }.buttonStyle(.studio)
                                }
                            }
                        }
                    }
                    .padding(10)
                }
            }
            .onChange(of: state.panels.graphicCategory) { reader.scrollTo(Self.top, anchor: .top) }
        }
    }

    @ViewBuilder private var filters: some View {
        if state.panels.graphicShelf == .everyday {
            Menu {
                Button(L.Graphics.allLooks) { state.panels.graphicLook = nil }
                ForEach(looks, id: \.self) { look in Button(look.prefix(1).uppercased() + look.dropFirst()) { state.panels.graphicLook = look } }
            } label: {
                Label(state.panels.graphicLook.map { $0.prefix(1).uppercased() + $0.dropFirst() } ?? L.Graphics.allLooks, systemImage: "paintbrush").lineLimit(1).frame(maxWidth: .infinity)
            }
            .buttonStyle(.studio(active: state.panels.graphicLook != nil))
            .accessibilityLabel(L.Graphics.look)
        }
        HStack(spacing: 6) {
            Menu {
                Button(L.Graphics.allPacks) { state.panels.graphicPack = nil }
                ForEach(state.packs.filter { !$0.visibleGraphics.isEmpty }) { pack in Button(pack.name) { state.panels.graphicPack = pack.id } }
            } label: {
                Label(state.packs.first { $0.id == state.panels.graphicPack }?.name ?? L.Graphics.allPacks, systemImage: "chevron.up.chevron.down")
                    .lineLimit(1).minimumScaleFactor(0.75).frame(maxWidth: .infinity)
            }
            .buttonStyle(.studio(active: state.panels.graphicPack != nil))
            .accessibilityLabel(L.Graphics.pack)
            Button { state.panels.showsMovingOnly.toggle() } label: { Label(L.Graphics.moving, systemImage: "play.circle").lineLimit(1).minimumScaleFactor(0.75).frame(maxWidth: .infinity) }
                .buttonStyle(.studio(active: state.panels.showsMovingOnly))
                .accessibilityAddTraits(state.panels.showsMovingOnly ? .isSelected : [])
        }
    }

    /// Styles in the order of the packs, each once
    private var looks: [String] {
        var known: [String] = []
        for look in state.packs.flatMap(\.visibleGraphics).compactMap(\.look) where !known.contains(look) { known.append(look) }
        return known
    }

    private func header(_ title: String) -> some View {
        Text(title).font(StudioTheme.ui(13, weight: .semibold)).foregroundStyle(StudioTheme.text).frame(maxWidth: .infinity, alignment: .leading).padding(.top, 6)
            .accessibilityAddTraits(.isHeader)
    }
}

/// One row of words that moves sideways
private struct CategoryRow: View {
    let present: [GraphicCategory]
    let chosen: GraphicCategory?
    @Environment(AppState.self) private var state

    var body: some View {
        ScrollViewReader { reader in
            ScrollView(.horizontal) {
                HStack(spacing: 4) {
                    chip(L.Graphics.all, nil)
                    ForEach(present) { chip(L.Graphics.category($0), $0) }
                }
                .padding(.horizontal, 10)
            }
            .scrollIndicators(.hidden)
            .onChange(of: chosen) { withAnimation(StudioTheme.spring) { reader.scrollTo(chosen?.rawValue ?? "all", anchor: .center) } }
        }
        .frame(height: 48)
        .overlay(alignment: .bottom) { StudioTheme.separator.frame(height: 1) }
    }

    private func chip(_ name: String, _ category: GraphicCategory?) -> some View {
        let isActive = chosen == category
        return Button { state.panels.graphicCategory = category } label: {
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

/// Small square pictures without names: the drawing says what it is.
struct GraphicGrid: View {
    let items: [GraphicItem]

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 64), spacing: 6)], spacing: 6) {
            ForEach(items) { GraphicCard(item: $0) }
        }
    }
}

struct GraphicCard: View {
    let item: GraphicItem
    @Environment(AppState.self) private var state

    var body: some View {
        let url = PackLibrary.effectURL(item.graphic.file, of: item.pack)
        Button { state.addGraphic(item.graphic, of: item.pack) } label: {
            // Neither the light nor the dark drawings disappear on it.
            Color(hex: 0x4C5055)
                .overlay { DrawingPicture(url: url, motion: item.motion, maximumSize: 160, words: item.graphic.text).padding(6) }
                .overlay(alignment: .bottomTrailing) {
                    if item.motion != nil {
                        Image(systemName: "play.fill").font(.system(size: 8)).foregroundStyle(.white).padding(4).background(.black.opacity(0.55), in: Circle()).padding(3)
                    }
                }
                .aspectRatio(1, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: StudioTheme.radius))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .hoverEffect()
        .accessibilityLabel(item.graphic.name)
        .accessibilityHint(item.motion == nil ? "" : L.Graphics.moves)
        .contextMenu {
            Section("\(item.graphic.name) · \(item.pack.name)") {
                Button(L.Graphics.add, systemImage: "plus") { state.addGraphic(item.graphic, of: item.pack) }
                if case .overlay(let id) = state.placedSelection, state.document.overlays.contains(where: { $0.id == id && !$0.isInsert }) {
                    Button(L.Again.replace, systemImage: "arrow.triangle.2.circlepath") { state.replaceGraphic(id, with: item.graphic, of: item.pack) }
                }
            }
        } preview: {
            DrawingPicture(url: url, motion: item.motion, maximumSize: 420, repeats: true, words: item.graphic.text).padding(20).frame(width: 300, height: 300).background(Color(hex: 0x4C5055))
        }
    }
}

/// Shows what the letters of a card look like.
private struct PlateWords: View {
    let words: PlateText

    var body: some View {
        GeometryReader { place in
            let (width, height) = (place.size.width * words.area.width, place.size.height * words.area.height)
            let isLeading = words.style.side == .leading
            Text(words.sample).font(FontLibraryManager.shared.swiftUIFont(words.style, size: 60)).foregroundStyle(Color(words.style.textColor))
                .multilineTextAlignment(isLeading ? .leading : .center).minimumScaleFactor(0.02)
                .frame(width: width, height: height, alignment: isLeading ? .leading : .center)
                .position(CGPoint(x: place.size.width * words.area.x + width / 2, y: place.size.height * words.area.y + height / 2))
        }
        .allowsHitTesting(false)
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
    /// Written on it, small
    var words: PlateText?
    @State private var tone: Double?
    @Environment(AppState.self) private var state
    @Environment(\.accessibilityReduceMotion) private var isCalm
    @State private var still: CGImage?
    @State private var picture: CGImage?

    var body: some View {
        ZStack {
            if let shown = picture ?? still {
                let shape = RoundedRectangle(cornerRadius: corners * 90)
                Image(decorative: shown, scale: 1).resizable().aspectRatio(contentMode: .fit)
                    .clipShape(shape)
                    .overlay { if let words { PlateWords(words: words) } }
                    .overlay { if hasBorder { shape.strokeBorder(.white.opacity(0.85), lineWidth: 1.5) } }
            }
        }
            .task(id: Key(url: url, tint: tint, colors: colors, crop: crop, videoTime: videoTime)) {
                tone = nil
                if let plain = try? await FrameGrabber.picture(at: url, isImage: videoTime == nil, time: videoTime ?? 0, maximumSize: maximumSize).value { still = finished(plain) }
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
    }

    /// Cut out and coloured as in the film
    private func finished(_ plain: CGImage) -> CGImage {
        var image = plain
        if let crop, !crop.isFull {
            let (width, height) = (Double(image.width), Double(image.height))
            image = image.cropping(to: CGRect(x: crop.x * width, y: crop.y * height, width: crop.width * width, height: crop.height * height)) ?? image
        }
        if tint == nil, let colors, !colors.isPlain { return Tinting.apply(colors, to: image) ?? image }
        guard let tint, let result = Tinting.apply(tint, to: image, tone: tone) else { return image }
        tone = result.tone
        return result.image
    }

    private func play() async {
        guard let motion, !isCalm else { return }
        // Cards that only pass by while scrolling stay still.
        try? await Task.sleep(for: .seconds(repeats ? 0.05 : 0.5))
        guard !Task.isCancelled, !state.preview.isPlaying || repeats, let player = await DrawingPlayer.open(url, maximumSize: maximumSize) else { return }
        let rate = repeats ? motion.rate : min(motion.rate, 12)
        let step = max(1, Int((motion.rate / rate).rounded()))
        repeat {
            for number in stride(from: 0, to: motion.count, by: step) {
                guard !Task.isCancelled else { return }
                if let next = await player.frame(number) { picture = finished(next.value) }
                try? await Task.sleep(for: .seconds(Double(step) / motion.rate))
            }
            if repeats, motion.play != .loop { try? await Task.sleep(for: .seconds(0.6)) }
        } while repeats && !Task.isCancelled
    }
}
