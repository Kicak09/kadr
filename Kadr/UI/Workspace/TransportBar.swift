import PhotosUI
import SwiftUI

/// Between picture and timeline: adding and cutting on the left, playback in the middle, view on the right.
struct TransportBar: View {
    let isWide: Bool
    var isUpright = false

    var body: some View {
        VStack(spacing: 0) {
            if isUpright {
                HStack(spacing: 0) {
                    EditTools(isWide: true)
                    Spacer(minLength: 0)
                    ZoomTools(isNamed: true)
                }
                .frame(height: 50)
                StudioTheme.separator.frame(height: 1)
                HStack(spacing: 0) {
                    Playback()
                    Spacer(minLength: 0)
                    ViewTools(isNamed: true)
                }
                .frame(height: 50)
            } else {
                HStack(spacing: 0) {
                    EditTools(isWide: isWide).frame(maxWidth: .infinity, alignment: .leading)
                    Playback()
                    HStack(spacing: 0) {
                        ViewTools(isNamed: isWide)
                        if isWide { ZoomTools(isNamed: false) }
                    }
                    .frame(maxWidth: .infinity, alignment: .trailing)
                }
                .frame(height: 50)
            }
        }
        .padding(.horizontal, 8)
        .background(StudioTheme.bar)
        .overlay(alignment: .top) { StudioTheme.separator.frame(height: 1) }
        .overlay(alignment: .bottom) { StudioTheme.separator.frame(height: 1) }
    }
}

private struct ViewTools: View {
    let isNamed: Bool
    @Environment(AppState.self) private var state

    var body: some View {
        Button { state.isPreviewLarge.toggle() } label: { ToolIcon(symbol: state.isPreviewLarge ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right", name: L.Tool.large, isWide: isNamed) }
            .buttonStyle(.tool(active: state.isPreviewLarge)).accessibilityLabel(L.Preview.large).help(L.Preview.large)
        BeforeAfterCompareView(isNamed: isNamed).disabled(state.document.clips.isEmpty)
        Button { state.showsSafeZones.toggle() } label: { ToolIcon(symbol: "rectangle.dashed", name: L.Tool.zones, isWide: isNamed) }
            .buttonStyle(.tool(active: state.showsSafeZones)).accessibilityLabel(L.Bar.safeZones).disabled(state.document.clips.isEmpty)
    }
}

private struct ZoomTools: View {
    let isNamed: Bool
    @Environment(AppState.self) private var state

    var body: some View {
        Button { state.showWholeTimeline() } label: { ToolIcon(symbol: "arrow.left.and.right.square", name: L.Tool.whole, isWide: isNamed) }.buttonStyle(.tool).accessibilityLabel(L.Timeline.fitAll).help(L.Timeline.fitAll)
        Button { state.zoomTimeline(0.7) } label: { ToolIcon(symbol: "minus.magnifyingglass", name: L.Tool.less, isWide: isNamed) }.buttonStyle(.tool).accessibilityLabel(L.Timeline.zoomOut)
        Button { state.zoomTimeline(1.4) } label: { ToolIcon(symbol: "plus.magnifyingglass", name: L.Tool.more, isWide: isNamed) }.buttonStyle(.tool).accessibilityLabel(L.Timeline.zoomIn)
    }
}

/// Own view: only this part is redrawn while the film runs.
private struct Playback: View {
    @Environment(AppState.self) private var state

    /// A tap goes to the next cut, a longer press shows the chapters and markers.
    private func jump(_ symbol: String, _ direction: Int) -> some View {
        Menu {
            ForEach(state.places, id: \.id) { place in
                Button(L.Timeline.chapterAt(place.name, TimeFormat.short(place.time))) { state.preview.seek(to: place.time) }
            }
        } label: { Image(systemName: symbol) } primaryAction: { state.jumpToCut(direction) }
            .menuStyle(.button).buttonStyle(.tool)
    }

    var body: some View {
        let preview = state.preview
        let rate = state.document.frameRate
        HStack(spacing: 2) {
            jump("backward.end", -1).accessibilityLabel(L.Preview.previousCut)
            step("backward.frame", L.Preview.previousFrame, -1)
            Button { preview.togglePlayback() } label: { Image(systemName: preview.isPlaying ? "pause.fill" : "play.fill").font(StudioTheme.ui(19)).frame(width: 46) }
                .buttonStyle(.tool).accessibilityLabel(L.Preview.play)
            step("forward.frame", L.Preview.nextFrame, 1)
            jump("forward.end", 1).accessibilityLabel(L.Preview.nextCut)
            VStack(alignment: .trailing, spacing: 0) {
                Text(TimeFormat.timecode(preview.currentTime, frameRate: rate)).font(StudioTheme.number(17)).foregroundStyle(StudioTheme.text)
                // Large type needs the room for the tools.
                if StudioTheme.scaled(10) < 12 { Text(TimeFormat.timecode(preview.duration, frameRate: rate)).font(StudioTheme.number(11)).foregroundStyle(StudioTheme.secondary) }
            }
            .padding(.horizontal, 8)
        }
        .fixedSize()
        .disabled(state.document.clips.isEmpty)
    }

    private func step(_ symbol: String, _ label: String, _ frames: Double) -> some View {
        Button { state.preview.seek(to: state.preview.currentTime + frames / Double(state.document.frameRate)) } label: { Image(systemName: symbol) }
            .buttonStyle(.tool).accessibilityLabel(label)
    }
}

/// Icon with its name below, so nothing has to be guessed.
struct ToolIcon: View {
    let symbol: String
    let name: String
    let isWide: Bool

    var body: some View {
        VStack(spacing: 2) {
            Image(systemName: symbol).font(StudioTheme.ui(15)).frame(height: 18)
            if isWide { Text(name).font(StudioTheme.ui(11)).lineLimit(1).minimumScaleFactor(0.8) }
        }
        // Larger letters get more room, as far as the bar has any.
        .frame(width: isWide ? min(58, 48 * StudioTheme.scaled(11) / 11) : 38)
    }
}

private struct EditTools: View {
    let isWide: Bool
    @Environment(AppState.self) private var state
    @State private var picked: [PhotosPickerItem] = []
    @State private var target = AppState.ImportTarget.mainTrack
    @State private var isPickingPhotos = false
    @State private var isPickingFiles = false
    @State private var isAddingTitle = false
    @State private var isPickingCamera = false
    @State private var isPickingCameraFile = false
    @State private var camera: PhotosPickerItem?
    @State private var titleText = ""

    var body: some View {
        let isEmpty = state.document.clips.isEmpty
        HStack(spacing: 0) {
            Menu {
                Section(L.Timeline.toFilm) {
                    Button(L.Common.fromPhotos, systemImage: "photo.on.rectangle") { target = .mainTrack; isPickingPhotos = true }
                    Button(L.Common.fromFiles, systemImage: "folder") { target = .mainTrack; isPickingFiles = true }
                }
                if !isEmpty {
                    Section(L.Timeline.overlaysLong) {
                        Button(L.Common.fromPhotos, systemImage: "photo.on.rectangle") { target = .overlay; isPickingPhotos = true }
                        Button(L.Common.fromFiles, systemImage: "folder") { target = .overlay; isPickingFiles = true }
                    }
                    Section(L.Cameras.title) {
                        Button(L.Cameras.fromPhotos, systemImage: "video.badge.plus") { isPickingCamera = true }
                        Button(L.Cameras.fromFiles, systemImage: "folder") { isPickingCameraFile = true }
                    }
                    Section(L.Effects.title) {
                        Button(L.Effects.blurFilm, systemImage: "drop") { state.addEffect(.blur) }
                        Button(L.Effects.blurBehind, systemImage: "person.and.background.dotted") { state.addEffect(.blur, sparesPerson: true) }
                        Button(L.Effects.cover, systemImage: "checkerboard.rectangle") { state.addEffect(.mosaic) }
                        Button(L.Effects.magnifier, systemImage: "plus.magnifyingglass") { state.addEffect(.magnify) }
                    }
                    Section(L.Effects.moment) {
                        Button(L.Effects.freeze, systemImage: "pause.rectangle") { state.freezeFrame() }
                        Button(L.Effects.saveFrame, systemImage: "photo.badge.arrow.down") { state.saveFrame(withWords: true) }
                        Button(L.Effects.saveClean, systemImage: "photo") { state.saveFrame(withWords: false) }
                    }
                }
            } label: { ToolIcon(symbol: "plus", name: L.Tool.film, isWide: isWide) }
                .accessibilityLabel(L.Preview.addVideo)
            Button { state.openGraphics() } label: { ToolIcon(symbol: "square.on.circle", name: L.Tool.graphic, isWide: isWide) }.accessibilityLabel(L.Packs.graphics)
            Button { titleText = ""; isAddingTitle = true } label: { ToolIcon(symbol: "textformat", name: L.Tool.title, isWide: isWide) }.disabled(isEmpty).accessibilityLabel(L.Timeline.addTitle)
            Button { state.showBrowser(.sounds) } label: { ToolIcon(symbol: "music.note", name: L.Tool.sound, isWide: isWide) }.accessibilityLabel(L.Timeline.addSound)
            StudioTheme.hairline.frame(width: 1, height: 20).padding(.horizontal, 2)
            Button { state.beginCrop() } label: { ToolIcon(symbol: "crop", name: L.Tool.crop, isWide: isWide) }.disabled(isEmpty).accessibilityLabel(L.Crop.title).help(L.Crop.title)
            Button { state.splitAtPlayhead() } label: { ToolIcon(symbol: "scissors", name: L.Tool.split, isWide: isWide) }.disabled(isEmpty).accessibilityLabel(L.Timeline.split).help(L.Timeline.split)
            Button { state.deleteSelection() } label: { ToolIcon(symbol: "trash", name: L.Tool.delete, isWide: isWide) }.disabled(state.selection == nil).accessibilityLabel(L.Timeline.cut).help(L.Timeline.cut)
            // Without a chosen element: everything that stands above the film here.
            Button { if state.selectedElementID == nil { state.copyEverythingHere() } else { state.copySelection() } } label: { ToolIcon(symbol: "doc.on.doc", name: L.Again.copy, isWide: isWide) }
                .disabled(isEmpty).accessibilityLabel(state.selectedElementID == nil ? L.Again.everythingHere : L.Again.copy)
            Button { state.paste() } label: { ToolIcon(symbol: "doc.on.clipboard", name: L.Again.paste, isWide: isWide) }
                .disabled(isEmpty || state.clipboard == nil).accessibilityLabel(L.Again.pasteHere).help(L.Again.pasteHere)
            Button { state.addMarker() } label: { ToolIcon(symbol: "bookmark", name: L.Tool.marker, isWide: isWide) }.disabled(isEmpty).accessibilityLabel(L.Timeline.marker).help(L.Timeline.marker)
        }
        .buttonStyle(.tool)
        .menuStyle(.button)
        .photosPicker(isPresented: $isPickingPhotos, selection: $picked, selectionBehavior: .ordered, matching: isOverlay ? .any(of: [.videos, .images]) : .videos, preferredItemEncoding: .current)
        .onChange(of: picked) { _, items in
            guard !items.isEmpty else { return }
            state.importPhotos(items, to: target)
            picked = []
        }
        .fileImporter(isPresented: $isPickingFiles, allowedContentTypes: isOverlay ? [.movie, .image] : [.movie], allowsMultipleSelection: true) { result in
            if case .success(let urls) = result { state.importFiles(urls, to: target) }
        }
        .background {
            // A view has room for one picker of each kind.
            Color.clear
                .photosPicker(isPresented: $isPickingCamera, selection: $camera, matching: .videos, preferredItemEncoding: .current)
                .fileImporter(isPresented: $isPickingCameraFile, allowedContentTypes: [.movie]) { result in
                    if case .success(let url) = result { state.addCamera { try await MediaImporter.load(url) } }
                }
                .onChange(of: camera) { _, item in
                    guard let item else { return }
                    state.addCamera { try await MediaImporter.load(item) }
                    camera = nil
                }
        }
        .alert(L.Timeline.addTitle, isPresented: $isAddingTitle) {
            TextField(L.Timeline.titleText, text: $titleText)
            Button(L.Common.add) { add(behind: false) }
            Button(L.Timeline.titleBehind) { add(behind: true) }
            Button(L.Common.cancel, role: .cancel) {}
        }
    }

    private var isOverlay: Bool { if case .overlay = target { true } else { false } }

    private func add(behind: Bool) {
        let text = titleText.trimmingCharacters(in: .whitespacesAndNewlines)
        if !text.isEmpty { state.addTitle(text, behindSpeaker: behind) }
    }
}
