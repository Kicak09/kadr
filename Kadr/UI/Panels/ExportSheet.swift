import Photos
import SwiftUI

struct ExportSheet: View {
    @Environment(AppState.self) private var state
    @Environment(\.dismiss) private var dismiss
    @State private var settings = ExportSettings.remembered
    @State private var chapterNote: String?
    /// Files that were there before; what is finished now comes first.
    @State private var older: Set<UUID> = []

    var body: some View {
        StudioSheet(title: L.Export.title, done: (L.Common.done, { dismiss() }), onlyCloses: true) {
            StudioForm {
                if let job = state.job {
                    StudioSection(job.title) {
                        if let progress = job.progress { ProgressView(value: progress) } else { ProgressView() }
                        if !job.detail.isEmpty { Text(job.detail).font(StudioTheme.ui(13)).foregroundStyle(StudioTheme.secondary) }
                        if job.title == L.Jobs.exporting { Text(L.Export.keepOpen).font(StudioTheme.ui(13)).foregroundStyle(StudioTheme.secondary) }
                        Button(L.Common.cancel, role: .cancel) { state.cancelJob() }.buttonStyle(.studio)
                    }
                }
                if let job = state.importJob {
                    StudioSection(L.Jobs.importFirst) {
                        ProgressView(value: job.progress ?? 0)
                        Text("\(job.title) \(job.detail)").font(StudioTheme.ui(13)).foregroundStyle(StudioTheme.secondary)
                    }
                }
                if let message = state.message { Section { Label(message, systemImage: "exclamationmark.triangle").foregroundStyle(StudioTheme.danger); if message == L.Export.photosDenied { OpenSettingsButton() } } }
                files(state.finished.filter { !older.contains($0.id) }, L.Export.ready)
                if state.exportsSeries { series(isFirst: true) } else { ExportChecks() }
                StudioSection(L.Export.video) {
                    MenuRow(title: L.Export.codec, selection: $settings.codec, options: [ExportSettings.Codec.hevc, .h264] + (VideoExporter.canWriteMaster || settings.codec == .master ? [.master] : [])) { codec in
                        switch codec {
                        case .hevc: L.Export.hevc
                        case .h264: L.Export.h264
                        case .master: L.Export.master
                        }
                    }
                    MenuRow(title: L.Export.resolution, selection: $settings.is4K, options: [false, true]) { $0 ? "4K" : "1080p" }
                    MenuRow(title: L.Export.frameRate, selection: state.binding(\.frameRate), options: [24, 25, 30, 60]) { "\($0)" }
                    let jerky = state.document.jerkyRates
                    if !jerky.isEmpty { Text(L.Timeline.jerkyRates(jerky.map(String.init).joined(separator: ", "))).font(StudioTheme.ui(13)).foregroundStyle(StudioTheme.secondary) }
                    if settings.codec != .master { ParameterSlider(title: L.Export.quality, value: $settings.quality, range: 6...40, neutral: 16) { String(format: "%.0f", $0) } }
                    if CompositionBuilder.masteredFiles(state.document).isEmpty {
                        ToggleRow(title: L.Export.levelsSound, isOn: Binding(get: { settings.levelsSound == true }, set: { settings.levelsSound = $0 }))
                    }
                    ToggleRow(title: L.Export.savesToPhotos, isOn: Binding(get: { settings.savesToPhotos == true }, set: { settings.savesToPhotos = $0 }))
                    Text(L.Export.size(ByteCountFormatter.string(fromByteCount: settings.size(of: state.document), countStyle: .file))).font(StudioTheme.ui(13)).foregroundStyle(StudioTheme.secondary)
                    // With several films the list of the open one is not shown.
                    let waiting = state.exportsSeries ? state.document.overlays.filter { $0.needsFilm == true }.count : 0
                    if waiting > 0 { Label(L.Export.waiting(waiting), systemImage: "exclamationmark.triangle").font(StudioTheme.ui(13)).foregroundStyle(StudioTheme.accent) }
                    let start = Button {
                        ExportSettings.remembered = settings
                        state.exportVideo(settings)
                    } label: { Text(state.exportsSeries ? L.Export.startOpen : L.Export.start).frame(maxWidth: .infinity) }.disabled(state.isWorking)
                    if state.exportsSeries { start.buttonStyle(.studio) } else { start.buttonStyle(.studioPrimary) }
                }
                files(state.finished.filter { older.contains($0.id) }, L.Export.earlier)
                if !state.exportsSeries, state.projectList.count > 1 { series(isFirst: false) }
                if !state.document.clips.isEmpty { PublishingSection() }
                StudioSection(L.Export.files) {
                    textRow(L.Export.srt, "srt")
                    textRow(L.Export.vtt, "vtt")
                    TranslationRow()
                    textRow(L.Export.fcpxml, "fcpxml")
                    Text(L.Export.fcpxmlHint).font(StudioTheme.ui(13)).foregroundStyle(StudioTheme.secondary)
                    if state.document.chapterTitles.count > 1 {
                        Button(L.Export.chapters) { UIPasteboard.general.string = state.document.chapters; chapterNote = state.document.chapterProblem ?? L.Export.chaptersCopied }.buttonStyle(.studio)
                        Text(state.document.chapters).font(.footnote.monospacedDigit()).foregroundStyle(StudioTheme.secondary).lineLimit(8)
                        if let chapterNote { Text(chapterNote).font(StudioTheme.ui(13)).foregroundStyle(StudioTheme.secondary) }
                    }
                }
                StudioSection(L.Travel.title) {
                    Button(L.Travel.save) { state.saveAsFile() }.buttonStyle(.studio).disabled(state.isWorking || state.document.clips.isEmpty)
                    Text(L.Travel.hint).font(StudioTheme.ui(13)).foregroundStyle(StudioTheme.secondary)
                }
                Section {
                    Button(L.Export.passthrough) {
                        state.exportPassthrough()
                    }
                    .buttonStyle(.studio)
                    .disabled(state.isWorking)
                } footer: { Text(L.Export.passthroughHint) }
            }
        }
        .onAppear {
            state.message = nil
            older = Set(state.finished.map(\.id))
            // The first export keeps the size of the footage.
            if !ExportSettings.hasRemembered, let main = state.document.clips.first.flatMap({ state.document.media[$0.mediaID] }), max(main.width, main.height) >= 3000 { settings.is4K = true }
        }
        .onDisappear { (state.message, state.exportsSeries) = (nil, false) }
    }

    /// Several films one after another. Opened from the reels, this is what the sheet is for.
    private func series(isFirst: Bool) -> some View {
        let films = state.projectList
        let chosen = films.map(\.id).filter(state.exportChoice.contains)
        // The chosen ones are always on the list, however old they are.
        let shown = films.filter { state.exportChoice.contains($0.id) } + films.filter { !state.exportChoice.contains($0.id) }.prefix(isFirst ? 0 : 12)
        return StudioSection(L.Export.several) {
            ForEach(shown) { film in
                ToggleRow(title: "\(film.name)  \(TimeFormat.ruler(film.duration))", isOn: state.isExported(film.id))
            }
            let start = Button {
                ExportSettings.remembered = settings
                state.exportProjects(chosen, settings)
            } label: { Text(L.Export.startSeveral(chosen.count)).frame(maxWidth: .infinity) }.disabled(chosen.isEmpty || state.isWorking)
            if isFirst { start.buttonStyle(.studioPrimary) } else { start.buttonStyle(.studio) }
        }
    }

    @ViewBuilder private func files(_ files: [FinishedFile], _ title: String) -> some View {
        if !files.isEmpty {
            StudioSection(title) {
                ForEach(files) { FinishedFileRow(file: $0, isNew: title == L.Export.ready) }
                let waiting = files.filter { $0.isFilm && !$0.isSaved }
                if waiting.count > 1 {
                    Button(L.Export.saveAll(waiting.count)) { state.storeAllInPhotos() }.buttonStyle(.studio)
                    ShareLink(items: waiting.map(\.url)) { Label(L.Common.share + " (\(waiting.count))", systemImage: "square.and.arrow.up.on.square") }.buttonStyle(.studio)
                }
            }
        }
    }

    /// The file is written when the button is pressed, then appears in the section above.
    private func textRow(_ title: String, _ type: String) -> some View {
        Button(title) {
            state.exportText(type)
        }
        .buttonStyle(.studio)
        .disabled(type != "fcpxml" && !state.document.hasWords)
    }
}

/// One finished file: stays in the list until it is put away, and says whether it is in Photos.
private struct FinishedFileRow: View {
    let file: FinishedFile
    /// Finished while this sheet was open: saving it is the next step.
    let isNew: Bool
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
                    if file.isSaved { Label(L.Export.savedToPhotos, systemImage: "checkmark.circle.fill").font(StudioTheme.ui(13)).foregroundStyle(StudioTheme.secondary) } else {
                        Button { Task { await state.storeInPhotos(file.id) } } label: { Label(L.Export.saveToPhotos, systemImage: "photo.badge.arrow.down") }.buttonStyle(isNew ? .studioPrimary : .studio)
                    }
                }
                ShareLink(item: file.url) { Label(L.Common.share, systemImage: "square.and.arrow.up") }.buttonStyle(.studio)
            }
            if let problem = file.problem { Text(problem).font(StudioTheme.ui(13)).foregroundStyle(StudioTheme.danger); if problem == L.Export.photosDenied { OpenSettingsButton() } }
            if let loudness = file.loudness { Text(L.Export.loudness(loudness)).font(StudioTheme.ui(13)).foregroundStyle(StudioTheme.secondary) }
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
    @MainActor static func store(_ url: URL, isPicture: Bool = false) async -> String? {
        guard await PHPhotoLibrary.requestAuthorization(for: .addOnly) == .authorized else { return L.Export.photosDenied }
        do {
            try await save(url, isPicture: isPicture)
            return nil
        } catch { return L.Errors.plain(error) }
    }

    /// Outside of the main actor, because Photos runs the change block on its own queue.
    nonisolated static func save(_ url: URL, isPicture: Bool = false) async throws {
        try await PHPhotoLibrary.shared().performChanges {
            if isPicture { PHAssetChangeRequest.creationRequestForAssetFromImage(atFileURL: url) } else { PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: url) }
        }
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
