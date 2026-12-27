import SwiftUI

/// What is already in the film, as it was finally designed. One tap puts a copy at the playhead.
struct UsedElementsView: View {
    @Environment(AppState.self) private var state

    var body: some View {
        let graphics = state.document.usedOverlays
        let titles = state.document.usedTitles
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                Text(graphics.isEmpty && titles.isEmpty ? L.Again.usedNone : L.Again.usedHint).font(StudioTheme.ui(12)).foregroundStyle(StudioTheme.secondary)
                if !graphics.isEmpty || !titles.isEmpty { MatchEverythingButton() }
                if !graphics.isEmpty {
                    header(L.Again.usedGraphics)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 88), spacing: 6)], spacing: 6) { ForEach(graphics) { UsedOverlayCard(element: $0) } }
                }
                if !titles.isEmpty {
                    header(L.Again.usedTitles)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 88), spacing: 6)], spacing: 6) { ForEach(titles) { UsedTitleCard(element: $0) } }
                }
            }
            .padding(10)
        }
    }

    private func header(_ title: String) -> some View {
        Text(title).font(StudioTheme.ui(13, weight: .semibold)).foregroundStyle(StudioTheme.text).frame(maxWidth: .infinity, alignment: .leading).padding(.top, 4)
            .accessibilityAddTraits(.isHeader)
    }
}

private struct UsedOverlayCard: View {
    let element: UsedElement
    @Environment(AppState.self) private var state

    var body: some View {
        if let clip = element.elements.overlays.first, let item = element.elements.media.first {
            let name = clip.isInsert ? element.name : element.name.withoutPack
            Button { state.put(element.elements, at: [state.preview.currentTime]) } label: {
                VStack(alignment: .leading, spacing: 4) {
                    Color(hex: 0x4C5055)
                        .overlay { ElementPicture(clip: clip, item: item, maximumSize: 220, words: element.words).padding(8) }
                        .overlay(alignment: .topTrailing) { UsedCount(count: element.count) }
                        .aspectRatio(1.2, contentMode: .fit)
                        .clipShape(RoundedRectangle(cornerRadius: StudioTheme.radius))
                    Text(name).font(StudioTheme.ui(11)).foregroundStyle(StudioTheme.secondary).lineLimit(1)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .hoverEffect()
            .accessibilityLabel(name)
            .accessibilityHint(L.Again.pasteHere)
            .contextMenu {
                UsedActions(element: element)
                if item.kind == .image { Button(L.Again.save, systemImage: "square.and.arrow.down") { state.saveTemplate(clip, named: name) } }
            } preview: {
                ElementPicture(clip: clip, item: item, maximumSize: 420, repeats: true, words: element.words).padding(24).frame(width: 300, height: 300).background(Color(hex: 0x4C5055))
            }
        }
    }
}

private struct UsedTitleCard: View {
    let element: UsedElement
    @Environment(AppState.self) private var state

    var body: some View {
        if let title = element.elements.titles.first {
            let look = AssetPack.Title(id: title.id.uuidString, name: element.name, text: title.text, style: title.style, rotation: title.transform.base.rotation)
            Button { state.put(element.elements, at: [state.preview.currentTime]) } label: {
                BrowserCard(image: nil, title: element.name) { TitlePicture(title: look) }
                    .overlay(alignment: .topTrailing) { UsedCount(count: element.count) }
            }
            .buttonStyle(.plain)
            .hoverEffect()
            .accessibilityHint(L.Again.pasteHere)
            .contextMenu {
                UsedActions(element: element)
                Button(L.Again.save, systemImage: "square.and.arrow.down") { state.saveTemplate(title, named: String(element.name.prefix(28))) }
            }
        }
    }
}

private struct UsedActions: View {
    let element: UsedElement
    @Environment(AppState.self) private var state

    var body: some View {
        Button(L.Again.pasteHere, systemImage: "doc.on.clipboard") { state.put(element.elements, at: [state.preview.currentTime]) }
        Button(L.Again.show, systemImage: "arrow.right.to.line") { state.find(element) }
        if !state.pastePlaces.isEmpty {
            Button(L.Again.atMarkers(state.pastePlaces.count), systemImage: "bookmark") { state.put(element.elements, at: state.pastePlaces) }
        }
    }
}

private struct UsedCount: View {
    let count: Int

    var body: some View {
        if count > 1 {
            Text(L.Again.times(count)).font(StudioTheme.number(10)).foregroundStyle(.white)
                .padding(.horizontal, 5).frame(height: 18).background(.black.opacity(0.55), in: Capsule()).padding(4)
        }
    }
}

/// An insert with its colour, frame, crop and entrance
struct ElementPicture: View {
    let clip: OverlayClip
    let item: MediaItem
    let maximumSize: Int
    var repeats = false
    var words: PlateText?
    @Environment(\.accessibilityReduceMotion) private var isCalm
    /// When the entrance began; `nil` = at rest
    @State private var began: Date?

    var body: some View {
        GeometryReader { place in
            TimelineView(.animation(minimumInterval: 1 / 30, paused: began == nil)) { context in
                let pose = pose(at: context.date)
                let size = place.size
                let seen = part(pose, of: size)
                picture
                    .frame(width: size.width, height: size.height)
                    .scaleEffect(max(0.001, pose.scale)).rotationEffect(.degrees(pose.rotation)).opacity(pose.opacity)
                    .mask { Rectangle().frame(width: seen.width, height: seen.height).position(CGPoint(x: seen.midX, y: seen.midY)) }
                    .offset(x: pose.x * size.width, y: pose.y * size.height)
            }
        }
        .task(id: clip) {
            guard !isCalm, let animation = clip.animation, animation.entrance != .none else { return }
            try? await Task.sleep(for: .seconds(repeats ? 0.1 : 0.6))
            repeat {
                guard !Task.isCancelled else { break }
                began = Date()
                try? await Task.sleep(for: .seconds(animation.length + (repeats ? 1.6 : 0.2)))
            } while repeats && !Task.isCancelled
            began = nil
        }
    }

    private var picture: some View {
        DrawingPicture(url: AppFolders.media.appendingPathComponent(item.fileName), motion: clip.object?.isOn == false ? nil : clip.object, maximumSize: maximumSize, repeats: repeats,
                       tint: clip.tint, colors: clip.colors, crop: clip.crop, videoTime: item.kind == .video ? clip.sourceStart + 0.3 : nil, corners: clip.isInsert ? clip.frame.cornerRadius : 0, hasBorder: clip.isInsert && clip.frame.hasBorder, words: CardWords(words, clip), live: clip.live)
            .rotation3DEffect(.degrees(clip.isMirrored == true ? 180 : 0), axis: (x: 0, y: 1, z: 0))
    }

    private func pose(at date: Date) -> ElementPose {
        guard let began, let animation = clip.animation else { return ElementPose() }
        // Far from its end, so only the entrance is seen.
        return animation.pose(local: max(0, date.timeIntervalSince(began)), duration: 60, spring: MotionSettings().spring.solver)
    }

    /// The part that is already drawn
    private func part(_ pose: ElementPose, of size: CGSize) -> CGRect {
        switch pose.reveal {
        case .none, .around: CGRect(origin: .zero, size: size)
        case .right: CGRect(x: 0, y: 0, width: size.width * pose.drawn, height: size.height)
        case .left: CGRect(x: size.width * (1 - pose.drawn), y: 0, width: size.width * pose.drawn, height: size.height)
        case .up: CGRect(x: 0, y: size.height * (1 - pose.drawn), width: size.width, height: size.height * pose.drawn)
        }
    }
}
