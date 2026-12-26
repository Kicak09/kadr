import PhotosUI
import SwiftUI

/// Which part of the recording a shot shows, and another recording in its place.
struct ShotSource: View {
    let clip: VideoClip
    @Environment(AppState.self) private var state
    @State private var picked: PhotosPickerItem?
    @State private var isPicking = false

    var body: some View {
        let length = clip.sourceEnd - clip.sourceStart
        let whole = state.document.media[clip.mediaID]?.duration ?? clip.sourceEnd
        if whole - length > 0.1 {
            ParameterSlider(title: L.Timeline.slip, value: Binding(get: { state.document.clips.first { $0.id == clip.id }?.sourceStart ?? clip.sourceStart }, set: { state.slip(clip, to: $0) }),
                            range: 0...(whole - length)) { TimeFormat.short($0) }
            FrameSteps(title: L.Timeline.slip) { frames in state.slip(clip, to: min(max(0, clip.sourceStart + Double(frames) / Double(max(1, state.document.frameRate))), whole - length)) }
            Text(L.Timeline.slipHint).font(StudioTheme.ui(11)).foregroundStyle(StudioTheme.secondary)
        }
        FrameSteps(title: L.Timeline.edgeStart) { state.stepEdge(of: clip.id, isStart: true, frames: $0) }
        FrameSteps(title: L.Timeline.edgeEnd) { state.stepEdge(of: clip.id, isStart: false, frames: $0) }
        Menu {
            Button(L.Common.fromPhotos, systemImage: "photo.on.rectangle") { isPicking = true }
            ForEach(others) { item in Button(item.title, systemImage: "film") { state.replaceClip(clip.id, withMedia: item.id) } }
        } label: { Label(L.Timeline.replace, systemImage: "arrow.triangle.2.circlepath").frame(maxWidth: .infinity) }
            .menuStyle(.button).buttonStyle(.studio)
            .photosPicker(isPresented: $isPicking, selection: $picked, matching: .videos, preferredItemEncoding: .current)
            .onChange(of: picked) { _, item in
                if let item { state.replaceClip(clip.id, with: item) }
                picked = nil
            }
    }

    private var others: [MediaItem] {
        let overlays = Set(state.document.overlays.filter { $0.blend != nil }.map(\.mediaID))
        return state.document.media.values.filter { $0.kind == .video && $0.id != clip.mediaID && !overlays.contains($0.id) }.sorted { $0.title < $1.title }
    }
}

/// One frame back or forward, for an exact cut without a steady hand.
struct FrameSteps: View {
    let title: String
    let step: (Int) -> Void

    var body: some View {
        HStack(spacing: 6) {
            Text(title).font(StudioTheme.ui(12)).foregroundStyle(StudioTheme.secondary).lineLimit(1).minimumScaleFactor(0.75)
                .frame(width: min(StudioTheme.scaled(58), 80), alignment: .leading)
            button(-10, "−10")
            button(-1, "−1")
            button(1, "+1")
            button(10, "+10")
        }
    }

    private func button(_ frames: Int, _ text: String) -> some View {
        Button { step(frames) } label: { Text(text).font(StudioTheme.number(12)).frame(maxWidth: .infinity).padding(.horizontal, -7) }
            .buttonStyle(.studio).buttonRepeatBehavior(.enabled)
            .accessibilityLabel("\(title), \(abs(frames)) \(frames < 0 ? L.Timeline.frameEarlier : L.Timeline.frameLater)")
    }
}

/// Another picture in the place of an insert, and which part of its film is seen.
struct InsertSource: View {
    let clip: OverlayClip
    @Environment(AppState.self) private var state

    var body: some View {
        ReplaceInsertButton(clip: clip)
        FrameSteps(title: L.Timeline.edgeStart) { state.stepInsertEdge(of: clip.id, isStart: true, frames: $0) }
        FrameSteps(title: L.Timeline.edgeEnd) { state.stepInsertEdge(of: clip.id, isStart: false, frames: $0) }
        InsertSlip(clip: clip)
    }
}

/// Which moment of a film over the shot is seen.
struct InsertSlip: View {
    let clip: OverlayClip
    @Environment(AppState.self) private var state

    var body: some View {
        if clip.needsFilm != true, let item = state.document.media[clip.mediaID], item.kind == .video {
            let spare = item.duration - clip.duration * clip.speed.rate
            if spare > 0.1 {
                ParameterSlider(title: L.Timeline.slip, value: Binding(get: { state.document.overlays.first { $0.id == clip.id }?.sourceStart ?? clip.sourceStart }, set: { state.slipInsert(clip.id, to: $0) }),
                                range: 0...spare) { TimeFormat.short($0) }
            }
        }
    }
}

/// Brings one shot in line with the others. The look of the film stays above it.
struct ShotColorSection: View {
    let clip: VideoClip
    @Environment(AppState.self) private var state

    var body: some View {
        ClipColorSection(id: clip.id, title: L.Timeline.shotColor, matchTitle: L.Timeline.matchPrevious,
                         color: { $0.clips.first { $0.id == clip.id }?.color }, set: { document, color in document.clips.update(clip.id) { $0.color = color } },
                         match: state.document.clips.count > 1 ? { state.matchColor(of: clip.id) } : nil,
                         others: state.otherShots(than: clip.id), matchOther: { state.matchColor(of: clip.id, to: $0) },
                         sameRecording: state.document.clips.contains { $0.id != clip.id && $0.mediaID == clip.mediaID } ? { state.edit { document in
                             let color = document.clips.first { $0.id == clip.id }?.color
                             for index in document.clips.indices where document.clips[index].mediaID == clip.mediaID { document.clips[index].color = color }
                         } } : nil)
    }
}

/// The same for a picture or film above the shots.
struct InsertColorSection: View {
    let clip: OverlayClip
    @Environment(AppState.self) private var state

    var body: some View {
        ClipColorSection(id: clip.id, title: L.Timeline.insertColor, matchTitle: L.Timeline.matchBelow,
                         color: { $0.overlays.first { $0.id == clip.id }?.color }, set: { document, color in document.overlays.update(clip.id) { $0.color = color } },
                         match: { state.matchColor(ofInsert: clip.id) })
    }
}

private struct ClipColorSection: View {
    let id: UUID
    let title: String
    let matchTitle: String
    let color: (ProjectDocument) -> ClipColor?
    let set: (inout ProjectDocument, ClipColor?) -> Void
    var match: (() -> Void)?
    var others: [(id: UUID, name: String)] = []
    var matchOther: (UUID) -> Void = { _ in }
    var sameRecording: (() -> Void)?
    @Environment(AppState.self) private var state

    var body: some View {
        InspectorSection(title: title, startsClosed: state.page != .color) {
            ScopeView()
            if let match {
                Button { match() } label: { Label(matchTitle, systemImage: "eyedropper.halffull").frame(maxWidth: .infinity) }.buttonStyle(.studio)
            }
            if others.count > 1 {
                Menu { ForEach(others, id: \.id) { other in Button(other.name) { matchOther(other.id) } } } label: { Text(L.Timeline.matchChosen).frame(maxWidth: .infinity) }
                    .menuStyle(.button).buttonStyle(.studio)
            }
            if let sameRecording, color(state.document) != nil {
                Button { sameRecording() } label: { Label(L.Timeline.sameRecording, systemImage: "square.on.square").frame(maxWidth: .infinity) }.buttonStyle(.studio)
            }
            ParameterSlider(title: L.Color.exposure, value: bind(\.exposure), range: -2...2, neutral: 0) { String(format: "%+.2f", $0) }
            ParameterSlider(title: L.Color.contrast, value: bind(\.contrast), range: 0.6...1.6, neutral: 1, isCentered: true) { String(format: "%+.0f", ($0 - 1) * 100) }
            ParameterSlider(title: L.Color.highlights, value: bind(\.highlights), range: -1...1, neutral: 0) { String(format: "%+.0f", $0 * 100) }
            ParameterSlider(title: L.Color.shadows, value: bind(\.shadows), range: -1...1, neutral: 0) { String(format: "%+.0f", $0 * 100) }
            ParameterSlider(title: L.Color.temperature, value: bind(\.temperature), range: -1...1, neutral: 0) { String(format: "%+.0f", $0 * 100) }
            ParameterSlider(title: L.Color.tint, value: bind(\.tint), range: -1...1, neutral: 0) { String(format: "%+.0f", $0 * 100) }
            ParameterSlider(title: L.Color.saturation, value: bind(\.saturation), range: 0...2, neutral: 1, isCentered: true) { String(format: "%+.0f", ($0 - 1) * 100) }
            if color(state.document) != nil {
                Button { state.edit { set(&$0, nil) } } label: { Text(L.Common.reset).frame(maxWidth: .infinity) }.buttonStyle(.studio)
            }
        }
    }

    private func bind(_ path: WritableKeyPath<ClipColor, Double>) -> Binding<Double> {
        Binding(get: { (color(state.document) ?? ClipColor())[keyPath: path] }, set: { value in
            state.edit("shot-color-\(id)-\(String(describing: path))") { document in
                var new = color(document) ?? ClipColor()
                new[keyPath: path] = value
                set(&document, new == ClipColor() ? nil : new)
            }
        })
    }
}
