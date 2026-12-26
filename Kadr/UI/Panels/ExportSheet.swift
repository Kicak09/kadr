import Photos
import SwiftUI

struct ExportSheet: View {
    @Environment(AppState.self) private var state
    @Environment(\.dismiss) private var dismiss
    @State private var settings = ExportSettings.remembered
    @State private var chapterNote: String?
    @State private var chosen: Set<UUID> = []

    var body: some View {
        NavigationStack {
            StudioForm {
                if let job = state.job {
                    Section(job.title) {
                        if let progress = job.progress { ProgressView(value: progress) } else { ProgressView() }
                        Text(job.title == L.Jobs.exporting ? L.Export.keepOpen : job.detail).font(.footnote).foregroundStyle(StudioTheme.secondary)
                        Button(L.Common.cancel, role: .cancel) { state.cancelJob() }
                    }
                }
                if let job = state.importJob {
                    Section(L.Jobs.importFirst) {
                        ProgressView(value: job.progress ?? 0)
                        Text("\(job.title) \(job.detail)").font(.footnote).foregroundStyle(StudioTheme.secondary)
                    }
                }
                if let message = state.message { Section { Label(message, systemImage: "exclamationmark.triangle").foregroundStyle(StudioTheme.danger); if message == L.Export.photosDenied { OpenSettingsButton() } } }
                if !state.finished.isEmpty {
                    Section(L.Export.ready) {
                        ForEach(state.finished) { FinishedFileRow(file: $0) }
                        let waiting = state.finished.filter { $0.isFilm && !$0.isSaved }
                        if waiting.count > 1 {
                            Button(L.Export.saveAll(waiting.count)) { state.storeAllInPhotos() }
                            ShareLink(items: waiting.map(\.url)) { Label(L.Common.share + " (\(waiting.count))", systemImage: "square.and.arrow.up.on.square") }
                        }
                    }
                }
                Section(L.Export.video) {
                    Picker(L.Export.codec, selection: $settings.codec) {
                        Text(L.Export.hevc).tag(ExportSettings.Codec.hevc)
                        Text(L.Export.h264).tag(ExportSettings.Codec.h264)
                        if VideoExporter.canWriteMaster || settings.codec == .master { Text(L.Export.master).tag(ExportSettings.Codec.master) }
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
                    Button {
                        ExportSettings.remembered = settings
                        state.exportVideo(settings)
                    } label: { Text(L.Export.start).frame(maxWidth: .infinity) }
                    .buttonStyle(.studioPrimary).disabled(state.isWorking)
                }
                if state.projectList.count > 1 {
                    Section(L.Export.several) {
                        ForEach(state.projectList.prefix(12)) { film in
                            Button { if chosen.remove(film.id) == nil { chosen.insert(film.id) } } label: {
                                HStack {
                                    Image(systemName: chosen.contains(film.id) ? "checkmark.square.fill" : "square").foregroundStyle(chosen.contains(film.id) ? StudioTheme.accent : StudioTheme.edge)
                                    Text(film.name).foregroundStyle(StudioTheme.text)
                                    Spacer()
                                    Text(TimeFormat.ruler(film.duration)).font(StudioTheme.number(12)).foregroundStyle(StudioTheme.secondary)
                                }
                            }
                            .accessibilityAddTraits(chosen.contains(film.id) ? .isSelected : [])
                        }
                        Button {
                            ExportSettings.remembered = settings
                            state.exportProjects(state.projectList.map(\.id).filter(chosen.contains), settings)
                        } label: { Text(L.Export.startSeveral(chosen.count)).frame(maxWidth: .infinity) }
                        .buttonStyle(.studio)
                        .disabled(chosen.isEmpty || state.isWorking)
                    }
                }
                Section(L.Export.files) {
                    textRow(L.Export.srt, "srt")
                    textRow(L.Export.vtt, "vtt")
                    textRow(L.Export.fcpxml, "fcpxml")
                    Text(L.Export.fcpxmlHint).font(.footnote).foregroundStyle(StudioTheme.secondary)
                    if state.document.titles.count > 1 {
                        Button(L.Export.chapters) { UIPasteboard.general.string = state.document.chapters; chapterNote = state.document.chapterProblem ?? L.Export.chaptersCopied }
                        Text(state.document.chapters).font(.footnote.monospacedDigit()).foregroundStyle(StudioTheme.secondary).lineLimit(8)
                        if let chapterNote { Text(chapterNote).font(.footnote).foregroundStyle(StudioTheme.secondary) }
                    }
                }
                Section {
                    Button(L.Export.passthrough) {
                        state.exportPassthrough()
                    }
                    .disabled(state.isWorking)
                } footer: { Text(L.Export.passthroughHint) }
            }
            .navigationTitle(L.Export.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button(L.Common.done) { dismiss() } } }
        }
        .onAppear {
            (state.message, chosen) = (nil, state.newReels)
            // The first export keeps the size of the footage.
            if !ExportSettings.hasRemembered, let main = state.document.clips.first.flatMap({ state.document.media[$0.mediaID] }), max(main.width, main.height) >= 3000 { settings.is4K = true }
        }
        .onDisappear { state.message = nil }
    }

    /// The file is written when the button is pressed, then appears in the section above.
    private func textRow(_ title: String, _ type: String) -> some View {
        Button(title) {
            state.exportText(type)
        }
        .disabled(type != "fcpxml" && !state.document.hasWords)
    }
}

/// One finished file: stays in the list until it is put away, and says whether it is in Photos.
private struct FinishedFileRow: View {
    let file: FinishedFile
    @Environment(AppState.self) private var state
    @State private var asks = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(file.url.lastPathComponent).font(StudioTheme.ui(14, weight: .medium)).lineLimit(1)
                Spacer()
                Button { if file.isFilm, !file.isSaved { asks = true } else { state.deleteFinished(file.id) } } label: { Image(systemName: "trash").frame(width: 44, height: 40) }
                    .foregroundStyle(StudioTheme.secondary).accessibilityLabel(L.Export.putAway(file.url.lastPathComponent))
            }
            HStack(spacing: 10) {
                if file.isFilm {
                    if file.isSaved { Label(L.Export.savedToPhotos, systemImage: "checkmark.circle.fill").font(.footnote).foregroundStyle(StudioTheme.secondary) } else {
                        Button { Task { await state.storeInPhotos(file.id) } } label: { Label(L.Export.saveToPhotos, systemImage: "photo.badge.arrow.down") }.buttonStyle(.studioPrimary)
                    }
                }
                ShareLink(item: file.url) { Label(L.Common.share, systemImage: "square.and.arrow.up") }.buttonStyle(.studio)
            }
            if let problem = file.problem { Text(problem).font(.footnote).foregroundStyle(StudioTheme.danger); if problem == L.Export.photosDenied { OpenSettingsButton() } }
            if let loudness = file.loudness { Text(L.Export.loudness(loudness)).font(.footnote).foregroundStyle(StudioTheme.secondary) }
        }
        .buttonStyle(.borderless)
        .padding(.vertical, 4)
        .confirmationDialog(L.Export.deleteUnsaved(file.url.lastPathComponent), isPresented: $asks, titleVisibility: .visible) {
            Button(L.Common.delete, role: .destructive) { state.deleteFinished(file.id) }
        }
    }
}

enum PhotoSaver {
    /// - Returns: what went wrong, `nil` when the film is in Photos
    @MainActor static func store(_ url: URL) async -> String? {
        guard await PHPhotoLibrary.requestAuthorization(for: .addOnly) == .authorized else { return L.Export.photosDenied }
        do {
            try await save(url)
            return nil
        } catch { return error.localizedDescription }
    }

    /// Outside of the main actor, because Photos runs the change block on its own queue.
    nonisolated static func save(_ url: URL) async throws {
        try await PHPhotoLibrary.shared().performChanges { PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: url) }
    }
}

extension ExportSettings {
    /// The last choice, so a series always comes out the same.
    static var hasRemembered: Bool { UserDefaults.standard.data(forKey: "export.settings") != nil }
    static var remembered: ExportSettings {
        get { UserDefaults.standard.data(forKey: "export.settings").flatMap { try? JSONDecoder().decode(ExportSettings.self, from: $0) } ?? ExportSettings() }
        set { UserDefaults.standard.set(try? JSONEncoder().encode(newValue), forKey: "export.settings") }
    }
}
