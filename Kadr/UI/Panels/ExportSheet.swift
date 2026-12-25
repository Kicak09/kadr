import Photos
import SwiftUI

struct ExportSheet: View {
    @Environment(AppState.self) private var state
    @Environment(\.dismiss) private var dismiss
    @State private var settings = ExportSettings.remembered
    @State private var note: String?
    @State private var chapterNote: String?
    @State private var chosen: Set<UUID> = []

    var body: some View {
        NavigationStack {
            Form {
                if let job = state.job {
                    Section(job.title) {
                        ProgressView(value: job.progress ?? 0)
                        Text(L.Export.keepOpen).font(.footnote).foregroundStyle(StudioTheme.secondary)
                        Button(L.Common.cancel, role: .cancel) { state.cancelJob() }
                    }
                }
                if let finished = state.finishedExport {
                    Section(L.Export.ready) {
                        Text(finished.lastPathComponent).font(.footnote)
                        ShareLink(item: finished) { Label(L.Common.share, systemImage: "square.and.arrow.up") }
                        Button { Task { note = await PhotoSaver.store(finished) } } label: { Label(L.Export.saveToPhotos, systemImage: "photo.badge.arrow.down") }
                        if let loudness = state.finishedLoudness { Text(L.Export.loudness(loudness)).font(.footnote).foregroundStyle(StudioTheme.secondary) }
                        if state.finishedExports.count > 1 {
                            ShareLink(items: state.finishedExports) { Label(L.Common.share + " (\(state.finishedExports.count))", systemImage: "square.and.arrow.up.on.square") }
                            Button(L.Export.saveAll(state.finishedExports.count)) {
                                Task { for file in state.finishedExports { note = await PhotoSaver.store(file) } }
                            }
                        }
                        if let note { Text(note).font(.footnote).foregroundStyle(StudioTheme.secondary) }
                    }
                }
                Section(L.Export.video) {
                    Picker(L.Export.codec, selection: $settings.codec) {
                        Text(L.Export.hevc).tag(ExportSettings.Codec.hevc)
                        Text(L.Export.h264).tag(ExportSettings.Codec.h264)
                        Text(L.Export.master).tag(ExportSettings.Codec.master)
                    }
                    Picker(L.Export.resolution, selection: $settings.is4K) {
                        Text("1080p").tag(false)
                        Text("4K").tag(true)
                    }
                    Picker(L.Export.frameRate, selection: state.binding(\.frameRate)) {
                        ForEach([24, 25, 30, 60], id: \.self) { Text("\($0)").tag($0) }
                    }
                    if settings.codec != .master { ParameterSlider(title: L.Export.quality, value: $settings.quality, range: 6...40, neutral: 16) { String(format: "%.0f", $0) } }
                    Text(L.Export.size(ByteCountFormatter.string(fromByteCount: settings.size(of: state.document), countStyle: .file))).font(.footnote).foregroundStyle(StudioTheme.secondary)
                    Button(L.Export.start) {
                        note = nil
                        ExportSettings.remembered = settings
                        state.exportVideo(settings) { _ in }
                    }
                    .disabled(state.job != nil)
                }
                if state.projectList.count > 1 {
                    Section(L.Export.several) {
                        ForEach(state.projectList.prefix(12)) { film in
                            Button { if chosen.remove(film.id) == nil { chosen.insert(film.id) } } label: {
                                HStack {
                                    Image(systemName: chosen.contains(film.id) ? "checkmark.square.fill" : "square").foregroundStyle(StudioTheme.accent)
                                    Text(film.name).foregroundStyle(StudioTheme.text)
                                    Spacer()
                                    Text(TimeFormat.ruler(film.duration)).font(StudioTheme.number(12)).foregroundStyle(StudioTheme.secondary)
                                }
                            }
                            .accessibilityAddTraits(chosen.contains(film.id) ? .isSelected : [])
                        }
                        Button(L.Export.startSeveral(chosen.count)) {
                            note = nil
                            ExportSettings.remembered = settings
                            state.exportProjects(state.projectList.map(\.id).filter(chosen.contains), settings)
                        }
                        .disabled(chosen.isEmpty || state.job != nil)
                    }
                }
                Section(L.Export.files) {
                    textRow(L.Export.srt, "srt")
                    textRow(L.Export.vtt, "vtt")
                    textRow(L.Export.fcpxml, "fcpxml")
                    if state.document.titles.count > 1 {
                        Button(L.Export.chapters) { UIPasteboard.general.string = state.document.chapters; chapterNote = L.Export.chaptersCopied }
                        if let chapterNote { Text(chapterNote).font(.footnote).foregroundStyle(StudioTheme.secondary) }
                    }
                }
                Section {
                    Button(L.Export.passthrough) {
                        note = nil
                        state.exportPassthrough { _ in }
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
        .onAppear { state.message = nil; chosen = state.newReels }
        .onDisappear { state.message = nil }
    }

    /// The file is written when the button is pressed, then appears in the section above.
    private func textRow(_ title: String, _ type: String) -> some View {
        Button(title) {
            note = nil
            state.finishedExport = state.exportText(type)
        }
        .disabled(type != "fcpxml" && !state.document.media.values.contains { !$0.transcript.isEmpty })
    }
}

enum PhotoSaver {
    /// - Returns: what to tell the user
    @MainActor static func store(_ url: URL) async -> String {
        guard await PHPhotoLibrary.requestAuthorization(for: .addOnly) == .authorized else { return L.Export.photosDenied }
        do {
            try await save(url)
            return L.Export.savedToPhotos
        } catch { return error.localizedDescription }
    }

    /// Outside of the main actor, because Photos runs the change block on its own queue.
    nonisolated static func save(_ url: URL) async throws {
        try await PHPhotoLibrary.shared().performChanges { PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: url) }
    }
}

extension ExportSettings {
    /// The last choice, so a series always comes out the same.
    static var remembered: ExportSettings {
        get { UserDefaults.standard.data(forKey: "export.settings").flatMap { try? JSONDecoder().decode(ExportSettings.self, from: $0) } ?? ExportSettings() }
        set { UserDefaults.standard.set(try? JSONEncoder().encode(newValue), forKey: "export.settings") }
    }
}
