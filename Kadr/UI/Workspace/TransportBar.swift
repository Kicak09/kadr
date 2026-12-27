import PhotosUI
import SwiftUI

/// Between picture and timeline: adding and cutting on the left, playback in the middle, view on the right.
struct TransportBar: View {
    let plan: BarPlan

    /// What fits into this width with the letters of this iPad
    @MainActor static func plan(_ width: CGFloat, _ state: AppState) -> BarPlan {
        .fitting(width: Double(width), scale: Double(StudioTheme.scaled(11) / 11), hasHours: state.preview.duration >= 3600, comparesColours: state.page == .color || state.renderOptions.compareSplit != nil)
    }

    var body: some View {
        VStack(spacing: 0) {
            if plan.scrolls {
                ScrollView(.horizontal) {
                    HStack(spacing: 0) { EditTools(room: nil, hasTrims: true); ViewTools(room: nil, hasCompare: true); ZoomTools(room: nil) }
                }
                .scrollIndicators(.hidden)
                .frame(height: 50)
                StudioTheme.separator.frame(height: 1)
                Playback().frame(height: 50)
            } else if plan.rows == 2 {
                HStack(spacing: 0) {
                    EditTools(room: plan.editing, hasTrims: plan.hasTrims)
                    Spacer(minLength: 0)
                    ZoomTools(room: plan.zooming)
                }
                .frame(height: 50)
                StudioTheme.separator.frame(height: 1)
                HStack(spacing: 0) {
                    Playback()
                    Spacer(minLength: 0)
                    ViewTools(room: plan.viewing, hasCompare: plan.hasCompare)
                }
                .frame(height: 50)
            } else {
                // Each part takes the room its names need, the rest lies between them.
                HStack(spacing: 0) {
                    EditTools(room: plan.editing, hasTrims: plan.hasTrims)
                    Spacer(minLength: 0)
                    Playback()
                    Spacer(minLength: 0)
                    ViewTools(room: plan.viewing, hasCompare: plan.hasCompare)
                    ZoomTools(room: nil)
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
    /// Room for a tool with its name; `nil` = only the picture
    let room: Double?
    let hasCompare: Bool
    @Environment(AppState.self) private var state

    var body: some View {
        @Bindable var state = state
        let icon = ToolIcon(symbol: state.isPreviewLarge ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right", name: L.Tool.large, room: room)
        if hasCompare {
            Button { state.isPreviewLarge.toggle() } label: { icon }
                .buttonStyle(.tool(active: state.isPreviewLarge)).accessibilityLabel(L.Preview.large).help(L.Preview.large)
            BeforeAfterCompareView(room: room).disabled(state.document.clips.isEmpty)
            Button { state.showsSafeZones.toggle() } label: { ToolIcon(symbol: "rectangle.dashed", name: L.Tool.zones, room: room) }
                .buttonStyle(.tool(active: state.showsSafeZones)).accessibilityLabel(L.Bar.safeZones).disabled(state.document.clips.isEmpty)
        } else {
            // A longer press shows the rest. Comparing has its place on the page "Kolor", the zones in the panel of the captions.
            Menu {
                Toggle(isOn: $state.showsSafeZones) { Label(L.Bar.safeZones, systemImage: "rectangle.dashed") }
                Button(L.Preview.compare, systemImage: "square.split.2x1") { state.setCompareSplit(0.5) }
            } label: { icon } primaryAction: { state.isPreviewLarge.toggle() }
                .menuStyle(.button).buttonStyle(.tool(active: state.isPreviewLarge || state.showsSafeZones)).accessibilityLabel(L.Preview.large).help(L.Preview.large)
        }
    }
}

private struct ZoomTools: View {
    let room: Double?
    @Environment(AppState.self) private var state

    var body: some View {
        Group {
            Button { state.showWholeTimeline() } label: { ToolIcon(symbol: "arrow.left.and.right.square", name: L.Tool.whole, room: room) }.buttonStyle(.tool).accessibilityLabel(L.Timeline.fitAll).help(L.Timeline.fitAll)
            Button { state.zoomTimeline(0.7) } label: { ToolIcon(symbol: "minus.magnifyingglass", name: L.Tool.less, room: room) }.buttonStyle(.tool).accessibilityLabel(L.Timeline.zoomOut)
            Button { state.zoomTimeline(1.4) } label: { ToolIcon(symbol: "plus.magnifyingglass", name: L.Tool.more, room: room) }.buttonStyle(.tool).accessibilityLabel(L.Timeline.zoomIn)
        }
        // On the pages without the timeline there is nothing to zoom.
        .disabled(state.document.clips.isEmpty || !state.showsTimeline)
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
            // A commentary is spoken to the film as it is.
            Button { preview.tempo = preview.tempo.next } label: { Text(preview.tempo.name).font(StudioTheme.number(14)).lineLimit(1).minimumScaleFactor(0.7).frame(width: 44) }
                .buttonStyle(.tool(active: preview.tempo != .normal)).disabled(preview.isRecording).accessibilityLabel(L.Preview.tempo(preview.tempo.name)).help(L.Preview.tempo(preview.tempo.name))
            step("forward.frame", L.Preview.nextFrame, 1)
            jump("forward.end", 1).accessibilityLabel(L.Preview.nextCut)
            VStack(alignment: .trailing, spacing: 0) {
                Text(TimeFormat.timecode(preview.currentTime, frameRate: rate)).font(StudioTheme.number(17)).foregroundStyle(StudioTheme.text)
                // Large type needs the room for the tools.
                if StudioTheme.scaled(10) < 12 { Text(TimeFormat.timecode(preview.duration, frameRate: rate)).font(StudioTheme.number(11)).foregroundStyle(StudioTheme.secondary) }
            }
            .padding(.horizontal, 5)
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
    /// `nil` = without the name
    let room: Double?

    var body: some View {
        VStack(spacing: 2) {
            Image(systemName: symbol).font(StudioTheme.ui(15)).frame(height: 18)
            // A long name makes its tool wider, so that two names never touch.
            if room != nil { Text(name).font(StudioTheme.ui(11)).lineLimit(1).fixedSize().padding(.horizontal, 3) }
        }
        .frame(minWidth: room.map { CGFloat($0) } ?? CGFloat(BarPlan.icon))
    }
}

private struct EditTools: View {
    let room: Double?
    let hasTrims: Bool
    @Environment(AppState.self) private var state
    @State private var picked: [PhotosPickerItem] = []
    @State private var target = AppState.ImportTarget.mainTrack
    @State private var isPickingPhotos = false
    @State private var isPickingFiles = false
    @State private var isAddingTitle = false
    @State private var isAddingGraphic = false
    @State private var isAddingSound = false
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
                    Section(L.Ink.writing) {
                        Button(L.Ink.write, systemImage: "pencil.and.scribble") { state.beginInk() }
                        Button(L.Ink.newBoard, systemImage: "rectangle.and.pencil.and.ellipsis") { state.beginInk(board: InkBoard()) }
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
            } label: { ToolIcon(symbol: "plus", name: L.Tool.film, room: room) }
                .accessibilityLabel(L.Preview.addVideo)
            Button { isAddingGraphic = true } label: { ToolIcon(symbol: "square.on.circle", name: L.Tool.graphic, room: room) }.disabled(isEmpty).accessibilityLabel(L.Packs.graphics)
                .popover(isPresented: $isAddingGraphic) { GraphicPicker { isAddingGraphic = false }.environment(state) }
            Button { titleText = ""; isAddingTitle = true } label: { ToolIcon(symbol: "textformat", name: L.Tool.title, room: room) }.disabled(isEmpty).accessibilityLabel(L.Timeline.addTitle)
            Button { isAddingSound = true } label: { ToolIcon(symbol: "music.note", name: L.Tool.sound, room: room) }.disabled(isEmpty).accessibilityLabel(L.Timeline.addSound)
                .popover(isPresented: $isAddingSound) { SoundPicker { isAddingSound = false }.environment(state) }
            StudioTheme.hairline.frame(width: 1, height: 20).padding(.horizontal, 2)
            Button { state.beginCrop() } label: { ToolIcon(symbol: "crop", name: L.Tool.crop, room: room) }.disabled(isEmpty).accessibilityLabel(L.Crop.title).help(L.Crop.title)
            if hasTrims {
                Button { state.splitAtPlayhead() } label: { ToolIcon(symbol: "scissors", name: L.Tool.split, room: room) }.disabled(isEmpty).accessibilityLabel(L.Timeline.split).help(L.Timeline.split)
                Button { state.trimHere(isStart: true) } label: { ToolIcon(symbol: "arrow.right.to.line", name: L.Timeline.trimBefore, room: room) }.disabled(isEmpty).accessibilityLabel(L.Timeline.trimBeforeKey).help(L.Timeline.trimBeforeKey)
                Button { state.trimHere(isStart: false) } label: { ToolIcon(symbol: "arrow.left.to.line", name: L.Timeline.trimAfter, room: room) }.disabled(isEmpty).accessibilityLabel(L.Timeline.trimAfterKey).help(L.Timeline.trimAfterKey)
            } else {
                // A tap divides, a longer press offers the other two cuts.
                Menu {
                    Button(L.Timeline.trimBeforeKey, systemImage: "arrow.right.to.line") { state.trimHere(isStart: true) }
                    Button(L.Timeline.trimAfterKey, systemImage: "arrow.left.to.line") { state.trimHere(isStart: false) }
                } label: { ToolIcon(symbol: "scissors", name: L.Tool.split, room: room) } primaryAction: { state.splitAtPlayhead() }
                    .disabled(isEmpty).accessibilityLabel(L.Timeline.split).help(L.Timeline.split)
            }
            Button { state.deleteSelection() } label: { ToolIcon(symbol: "trash", name: L.Tool.delete, room: room) }.disabled(state.selection == nil).accessibilityLabel(L.Timeline.cut).help(L.Timeline.cut)
            // Without a chosen element: everything that stands above the film here.
            Button { if state.selectedElementID == nil { state.copyEverythingHere() } else { state.copySelection() } } label: { ToolIcon(symbol: "doc.on.doc", name: L.Again.copy, room: room) }
                .disabled(isEmpty).accessibilityLabel(state.selectedElementID == nil ? L.Again.everythingHere : L.Again.copy)
            Button { state.paste() } label: { ToolIcon(symbol: "doc.on.clipboard", name: L.Again.paste, room: room) }
                .disabled(isEmpty || state.clipboard == nil).accessibilityLabel(L.Again.pasteHere).help(L.Again.pasteHere)
            Button { state.addMarker() } label: { ToolIcon(symbol: "bookmark", name: L.Tool.marker, room: room) }.disabled(isEmpty).accessibilityLabel(L.Timeline.marker).help(L.Timeline.marker)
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
