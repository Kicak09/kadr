import Photos
import SwiftUI

struct ExportSheet: View {
    @Environment(AppState.self) private var state
    @Environment(\.dismiss) private var dismiss
    @State private var settings = ExportSettings()
    @State private var finished: URL?
    @State private var note: String?

    var body: some View {
        NavigationStack {
            Form {
                if let job = state.job {
                    Section(job.title) {
                        ProgressView(value: job.progress ?? 0)
                        Button(L.Common.cancel, role: .cancel) { state.cancelJob() }
                    }
                }
                if let finished {
                    Section(L.Export.ready) {
                        Text(finished.lastPathComponent).font(.footnote)
                        ShareLink(item: finished) { Label(L.Common.share, systemImage: "square.and.arrow.up") }
                        Button { saveToPhotos(finished) } label: { Label(L.Export.saveToPhotos, systemImage: "photo.badge.arrow.down") }
                        if let note { Text(note).font(.footnote).foregroundStyle(StudioTheme.secondary) }
                    }
                }
                Section(L.Export.video) {
                    Picker(L.Export.codec, selection: $settings.codec) {
                        Text(L.Export.hevc).tag(ExportSettings.Codec.hevc)
                        Text(L.Export.h264).tag(ExportSettings.Codec.h264)
                    }
                    Picker(L.Export.resolution, selection: $settings.is4K) {
                        Text("1080p").tag(false)
                        Text("4K").tag(true)
                    }
                    Picker(L.Export.frameRate, selection: state.binding(\.frameRate)) {
                        ForEach([24, 25, 30, 60], id: \.self) { Text("\($0)").tag($0) }
                    }
                    ParameterSlider(title: L.Export.quality, value: $settings.quality, range: 6...40, neutral: 16) { String(format: "%.0f", $0) }
                    Button(L.Export.start) {
                        (finished, note) = (nil, nil)
                        state.exportVideo(settings) { finished = $0 }
                    }
                    .disabled(state.job != nil)
                }
                Section(L.Export.files) {
                    textRow(L.Export.srt, "srt")
                    textRow(L.Export.vtt, "vtt")
                    textRow(L.Export.fcpxml, "fcpxml")
                }
                Section {
                    Button(L.Export.passthrough) {
                        (finished, note) = (nil, nil)
                        state.exportPassthrough { finished = $0 }
                    }
                    .disabled(state.job != nil)
                } footer: { Text(L.Export.passthroughHint) }
                if let message = state.message { Section { Text(message).foregroundStyle(StudioTheme.danger) } }
            }
            .scrollContentBackground(.hidden)
            .background(StudioTheme.panel)
            .navigationTitle(L.Export.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button(L.Common.done) { dismiss() } } }
        }
        .onAppear { state.message = nil }
        .onDisappear { state.message = nil }
    }

    /// The file is written when the button is pressed, then appears in the section above.
    private func textRow(_ title: String, _ type: String) -> some View {
        Button(title) {
            note = nil
            finished = state.exportText(type)
        }
        .disabled(type != "fcpxml" && !state.document.media.values.contains { !$0.transcript.isEmpty })
    }

    private func saveToPhotos(_ url: URL) {
        Task {
            guard await PHPhotoLibrary.requestAuthorization(for: .addOnly) == .authorized else {
                note = L.Export.photosDenied
                return
            }
            do {
                try await PhotoSaver.save(url)
                note = L.Export.savedToPhotos
            } catch { note = error.localizedDescription }
        }
    }
}

private enum PhotoSaver {
    /// Outside of the main actor, because Photos runs the change block on its own queue.
    nonisolated static func save(_ url: URL) async throws {
        try await PHPhotoLibrary.shared().performChanges { PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: url) }
    }
}
