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
            Text(L.Timeline.slipHint).font(.caption).foregroundStyle(StudioTheme.secondary)
        }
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

/// Brings one shot in line with the others. The look of the film stays above it.
struct ShotColorSection: View {
    let clip: VideoClip
    @Environment(AppState.self) private var state

    var body: some View {
        InspectorSection(title: L.Timeline.shotColor) {
            if state.document.clips.count > 1 {
                Button { state.matchColor(of: clip.id) } label: { Label(L.Timeline.matchPrevious, systemImage: "eyedropper.halffull").frame(maxWidth: .infinity) }.buttonStyle(.studio)
            }
            ParameterSlider(title: L.Color.exposure, value: bind(\.exposure), range: -2...2, neutral: 0) { String(format: "%+.2f", $0) }
            ParameterSlider(title: L.Color.temperature, value: bind(\.temperature), range: -1...1, neutral: 0) { String(format: "%+.0f", $0 * 100) }
            ParameterSlider(title: L.Color.tint, value: bind(\.tint), range: -1...1, neutral: 0) { String(format: "%+.0f", $0 * 100) }
            ParameterSlider(title: L.Color.contrast, value: bind(\.contrast), range: 0.6...1.6, neutral: 1, format: ParameterSlider.percent)
            ParameterSlider(title: L.Color.saturation, value: bind(\.saturation), range: 0...2, neutral: 1, format: ParameterSlider.percent)
            if clip.color != nil {
                Button { state.edit { $0.clips.update(clip.id) { $0.color = nil } } } label: { Text(L.Common.reset).frame(maxWidth: .infinity) }.buttonStyle(.studio)
            }
        }
    }

    private func bind(_ path: WritableKeyPath<ClipColor, Double>) -> Binding<Double> {
        Binding(get: { (state.document.clips.first { $0.id == clip.id }?.color ?? ClipColor())[keyPath: path] }, set: { value in
            state.edit("shot-color-\(clip.id)-\(String(describing: path))") { document in
                document.clips.update(clip.id) { clip in
                    var color = clip.color ?? ClipColor()
                    color[keyPath: path] = value
                    clip.color = color == ClipColor() ? nil : color
                }
            }
        })
    }
}
