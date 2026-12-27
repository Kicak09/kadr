import SwiftUI
import UniformTypeIdentifiers

struct SettingsSheet: View {
    @Environment(AppState.self) private var state
    @Environment(\.dismiss) private var dismiss
    @State private var fillers = ""
    @State private var isOpeningFile = false
    @State private var projectToDelete: ProjectSummary?
    @State private var modelRevision = 0
    /// `nil` = still counting
    @State private var use: AppState.StorageUse?
    @State private var lookAgain = 0
    @State private var asksAboutDamaged = false
    @State private var asksAboutUndo = false
    @State private var asksAboutModel = false
    @State private var asksAboutExports = false
    @State private var asksAboutVersions = false
    @State private var asksAboutUnused = false

    private static func details(_ project: ProjectSummary) -> String {
        let date = project.modifiedAt.formatted(.dateTime.day().month().hour().minute())
        return "\(TimeFormat.ruler(project.duration)) · \(date) · \(size(project.bytes))"
    }

    private static func day(_ file: URL) -> String {
        let name = file.deletingPathExtension().lastPathComponent
        guard let date = try? Date(name, strategy: .iso8601.year().month().day()) else { return name }
        return date.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(Locale(identifier: "pl_PL")))
    }

    private static func size(_ bytes: Int) -> String { ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file) }

    @ViewBuilder private func actions(_ project: ProjectSummary) -> some View {
        Button(L.Project.duplicate, systemImage: "plus.square.on.square") { state.duplicateProject(project.id); dismiss() }
        if project.id == state.document.id, !state.document.clips.isEmpty { Button(L.Templates.save, systemImage: "rectangle.stack") { state.saveFilmTemplate(named: String(project.name.prefix(28))); dismiss() } }
        if project.id == state.document.id, !state.document.clips.isEmpty { Button(L.Travel.save, systemImage: "square.and.arrow.up") { state.saveAsFile(); dismiss() } }
        versions(project.id, L.Project.versions)
        Button(L.Common.delete, systemImage: "trash", role: .destructive) { projectToDelete = project }
    }

    /// Older days of a film, each one opened as a film of its own.
    private func versions(_ id: UUID, _ title: String) -> some View {
        let files = state.store.versions(of: id)
        return Menu(title) {
            ForEach(files, id: \.self) { file in Button(Self.day(file)) { state.openVersion(file); dismiss() } }
        }
        .disabled(files.isEmpty)
    }

    var body: some View {
        @Bindable var state = state
        StudioSheet(title: L.Settings.title, done: (L.Common.done, { dismiss() }), onlyCloses: true) {
            StudioForm {
                StudioSection(L.Project.list) {
                    Button { state.newProject(); dismiss() } label: { Label(L.Project.new, systemImage: "plus") }.buttonStyle(.studio)
                    if state.packs.contains(where: { !$0.templates.isEmpty }) {
                        Button { state.page = .edit; state.openTemplates(); dismiss() } label: { Label(L.Templates.startFromTemplate, systemImage: "rectangle.stack") }.buttonStyle(.studio)
                    }
                    Button { isOpeningFile = true } label: { Label(L.Travel.open, systemImage: "folder") }.buttonStyle(.studio)
                    ForEach(state.projectList) { project in
                        HStack(spacing: 4) {
                            Button { state.openProject(project.id); dismiss() } label: {
                                HStack(spacing: 12) {
                                    MediaPicture(item: project.picture, time: 0)
                                    VStack(alignment: .leading) {
                                        Text(project.name).foregroundStyle(StudioTheme.text)
                                        Text(Self.details(project)).font(StudioTheme.ui(12)).foregroundStyle(StudioTheme.secondary)
                                    }
                                    Spacer()
                                    if project.id == state.document.id { Image(systemName: "checkmark") }
                                }
                            }
                            .buttonStyle(.plain)
                            Menu { actions(project) } label: { Image(systemName: "ellipsis").frame(width: 44, height: 44).contentShape(Rectangle()) }
                                .menuStyle(.button).buttonStyle(.plain).accessibilityLabel(L.Project.more)
                        }
                        .swipeActions { Button(L.Common.delete) { projectToDelete = project }.tint(StudioTheme.danger) }
                        .contextMenu { actions(project) }
                    }
                }
                StudioSection(L.Project.storage) {
                    if state.isCleaning { HStack(spacing: 8) { ProgressView(); Text(L.Project.cleaning).font(StudioTheme.ui(13)).foregroundStyle(StudioTheme.secondary) } }
                    let damaged = state.damagedProjects
                    if !damaged.isEmpty {
                        Text(L.Project.damaged(damaged.count)).font(StudioTheme.ui(13)).foregroundStyle(StudioTheme.danger)
                        ForEach(damaged, id: \.self) { id in if !state.store.versions(of: id).isEmpty { versions(id, L.Project.olderOfDamaged) } }
                        Button(L.Project.deleteDamaged, role: .destructive) { asksAboutDamaged = true }.buttonStyle(.studio)
                    }
                    if let unused = use?.unused, unused > 0 {
                        Button(L.Project.unused(Self.size(unused)), role: .destructive) { asksAboutUnused = true }.buttonStyle(.studio)
                    } else {
                        Text(use == nil ? L.Project.counting : use?.unused == 0 ? L.Project.allUsed : !damaged.isEmpty ? L.Project.damagedStorage : L.Project.unknownStorage).font(StudioTheme.ui(13)).foregroundStyle(StudioTheme.secondary)
                    }
                    if let ofUndo = use?.undo, ofUndo > 0 { Button(L.Project.undoSize(Self.size(ofUndo)), role: .destructive) { asksAboutUndo = true }.buttonStyle(.studio).disabled(state.isWorking) }
                    if let exported = use?.exports, exported > 0 {
                        ForEach(state.finished.filter { $0.isFilm && !$0.isSaved }) { file in
                            HStack {
                                Text(file.url.lastPathComponent).lineLimit(1)
                                Spacer()
                                Button(L.Export.saveToPhotos, systemImage: "photo.badge.arrow.down") { Task { await state.storeInPhotos(file.id) } }.buttonStyle(.studio)
                            }
                            if let problem = file.problem { Text(problem).font(StudioTheme.ui(13)).foregroundStyle(StudioTheme.danger); if problem == L.Export.photosDenied { OpenSettingsButton() } }
                        }
                        Button(L.Project.exports(Self.size(exported)), role: .destructive) { asksAboutExports = true }.buttonStyle(.studio).disabled(state.isWorking)
                        Text(L.Project.exportsHint).font(StudioTheme.ui(13)).foregroundStyle(StudioTheme.secondary)
                    }
                    if let voices = use?.voices, voices > 0 {
                        Button(L.Project.voices(Self.size(voices)), role: .destructive) { state.deleteVoices(); lookAgain += 1 }.buttonStyle(.studio).disabled(state.isWorking)
                        Text(L.Project.voicesHint).font(StudioTheme.ui(13)).foregroundStyle(StudioTheme.secondary)
                    }
                    if let ofVersions = use?.versions, ofVersions > 0 { Button(L.Project.versionsSize(Self.size(ofVersions)), role: .destructive) { asksAboutVersions = true }.buttonStyle(.studio).disabled(state.isWorking) }
                }
                PackSettings()
                StudioSection(L.Settings.transcription) {
                    MenuRow(title: L.Transcript.model, selection: $state.whisperModel, options: [WhisperModel.accurate, .turbo, .quick]) { model in
                        switch model {
                        case .accurate: L.Transcript.modelAccurate
                        case .turbo: L.Transcript.modelTurbo
                        case .quick: L.Transcript.modelQuick
                        }
                    }
                    // Reading the revision refreshes the row after deleting.
                    let isReady = modelRevision >= 0 && WhisperKitService.downloadedFolder(state.whisperModel) != nil
                    Text(isReady ? L.Transcript.modelReady : L.Transcript.modelNotReady).font(StudioTheme.ui(13)).foregroundStyle(StudioTheme.secondary)
                    if isReady {
                        Button(L.Transcript.modelDelete, role: .destructive) { asksAboutModel = true }.buttonStyle(.studio)
                    }
                    VStack(alignment: .leading) {
                        Text(L.Transcript.fillerList).font(StudioTheme.ui(13)).foregroundStyle(StudioTheme.secondary)
                        TextField(L.Transcript.fillerList, text: $fillers, axis: .vertical).studioField().textInputAutocapitalization(.never).autocorrectionDisabled()
                    }
                }
                Section { Button { state.sheet = .scan } label: { Label(L.Scan.title, systemImage: "waveform.path.ecg") }.buttonStyle(.studio) }
                UpdateSection()
                Section { Button { state.sheet = .licences } label: { Label(L.Licences.title, systemImage: "doc.text") }.buttonStyle(.studio) }
                StudioSection(L.Settings.shortcuts) { Text(L.Settings.shortcutsList).font(StudioTheme.ui(13)) }
                Section { Text(L.Settings.privacy).font(StudioTheme.ui(13)).foregroundStyle(StudioTheme.secondary) }
            }
        }
        .fileImporter(isPresented: $isOpeningFile, allowedContentTypes: [UTType(filenameExtension: FilmArchive.fileExtension) ?? .data, .data]) { result in
            if case .success(let url) = result { state.openFile(url); dismiss() }
        }
        .onAppear {
            state.saveSoon()
            state.reloadProjects()
            fillers = state.document.fillerWords.joined(separator: ", ")
        }
        .task(id: lookAgain) { use = await state.storageUse() }
        .onChange(of: state.isCleaning) { _, isCleaning in if !isCleaning { lookAgain += 1 } }
        .confirmationDialog(L.Project.unusedQuestion, isPresented: $asksAboutUnused, titleVisibility: .visible) {
            Button(L.Common.delete, role: .destructive) {
                state.deleteUnusedFiles()
            }
        }
        .confirmationDialog(L.Project.exportsQuestion(state.finished.filter { $0.isFilm && !$0.isSaved }.count), isPresented: $asksAboutExports, titleVisibility: .visible) {
            Button(L.Common.delete, role: .destructive) {
                state.deleteExports()
                lookAgain += 1
            }
        }
        .confirmationDialog(L.Transcript.modelQuestion(state.whisperModel.megabytes), isPresented: $asksAboutModel, titleVisibility: .visible) {
            Button(L.Common.delete, role: .destructive) {
                WhisperKitService.delete(state.whisperModel)
                modelRevision += 1
            }
        }
        .confirmationDialog(L.Project.undoQuestion, isPresented: $asksAboutUndo, titleVisibility: .visible) {
            Button(L.Common.delete, role: .destructive) { state.forgetUndo() }
        }
        .confirmationDialog(L.Project.deleteDamagedQuestion, isPresented: $asksAboutDamaged, titleVisibility: .visible) {
            Button(L.Common.delete, role: .destructive) {
                state.damagedProjects.forEach(state.deleteDamaged)
                lookAgain += 1
            }
        }
        .confirmationDialog(L.Project.versionsQuestion, isPresented: $asksAboutVersions, titleVisibility: .visible) {
            Button(L.Common.delete, role: .destructive) {
                state.deleteVersions()
            }
        }
        .onChange(of: fillers) { _, text in
            let words = text.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
            state.edit("fillers") { $0.fillerWords = words }
        }
        .confirmationDialog(projectToDelete.map { L.Project.deleteQuestion($0.name, TimeFormat.short($0.duration)) } ?? "", isPresented: Binding(get: { projectToDelete != nil }, set: { if !$0 { projectToDelete = nil } }), titleVisibility: .visible) {
            Button(L.Project.delete, role: .destructive) {
                if let project = projectToDelete { state.deleteProject(project.id) }
                projectToDelete = nil
            }
        }
    }
}

/// Small picture of a recording
struct MediaPicture: View {
    let item: MediaItem?
    let time: Double
    var width: CGFloat = 72
    var height: CGFloat = 46
    private let cache = TimelineMediaCache.shared

    var body: some View {
        StudioTheme.well
            .overlay {
                // Reading the revision redraws the row when the picture is ready.
                if cache.revision >= 0, let item, let image = cache.thumbnail(item, at: time) { Image(decorative: image, scale: 1).resizable().scaledToFill() }
            }
            .frame(width: width, height: height)
            .clipShape(RoundedRectangle(cornerRadius: StudioTheme.radius))
            .accessibilityHidden(true)
    }
}
