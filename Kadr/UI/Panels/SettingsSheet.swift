import SwiftUI

struct SettingsSheet: View {
    @Environment(AppState.self) private var state
    @Environment(\.dismiss) private var dismiss
    @State private var fillers = ""
    @State private var projectToDelete: AppState.ProjectSummary?
    @State private var modelRevision = 0
    @State private var damaged = 0
    @State private var unused = 0
    @State private var asksAboutUnused = false

    private static func details(_ project: AppState.ProjectSummary) -> String {
        let date = project.modifiedAt.formatted(.dateTime.day().month().hour().minute())
        return "\(TimeFormat.ruler(project.duration)) · \(date)"
    }

    var body: some View {
        @Bindable var state = state
        NavigationStack {
            Form {
                Section(L.Project.list) {
                    Button { state.newProject(); dismiss() } label: { Label(L.Project.new, systemImage: "plus") }
                    ForEach(state.projectList) { project in
                        Button { state.openProject(project.id); dismiss() } label: {
                            HStack(spacing: 12) {
                                ProjectPicture(item: project.picture)
                                VStack(alignment: .leading) {
                                    Text(project.name).foregroundStyle(StudioTheme.text)
                                    Text(Self.details(project)).font(.caption).foregroundStyle(StudioTheme.secondary)
                                }
                                Spacer()
                                if project.id == state.document.id { Image(systemName: "checkmark") }
                            }
                        }
                        .swipeActions { Button(L.Common.delete) { projectToDelete = project }.tint(StudioTheme.danger) }
                        .contextMenu {
                            Button(L.Project.duplicate, systemImage: "plus.square.on.square") { state.duplicateProject(project.id); dismiss() }
                            Button(L.Common.delete, systemImage: "trash", role: .destructive) { projectToDelete = project }
                        }
                    }
                }
                Section(L.Project.storage) {
                    if damaged > 0 { Text(L.Project.damaged(damaged)).font(.footnote).foregroundStyle(StudioTheme.danger) }
                    if unused > 0 {
                        Button(L.Project.unused(ByteCountFormatter.string(fromByteCount: Int64(unused), countStyle: .file)), role: .destructive) { asksAboutUnused = true }
                    } else { Text(L.Project.allUsed).font(.footnote).foregroundStyle(StudioTheme.secondary) }
                }
                PackSettings()
                Section(L.Settings.transcription) {
                    Picker(L.Transcript.model, selection: $state.whisperModel) {
                        Text(L.Transcript.modelAccurate).tag(WhisperModel.accurate)
                        Text(L.Transcript.modelTurbo).tag(WhisperModel.turbo)
                        Text(L.Transcript.modelQuick).tag(WhisperModel.quick)
                    }
                    // Reading the revision refreshes the row after deleting.
                    let isReady = modelRevision >= 0 && WhisperKitService.downloadedFolder(state.whisperModel) != nil
                    Text(isReady ? L.Transcript.modelReady : L.Transcript.modelNotReady).font(.footnote).foregroundStyle(StudioTheme.secondary)
                    if isReady {
                        Button(L.Transcript.modelDelete, role: .destructive) {
                            WhisperKitService.delete(state.whisperModel)
                            modelRevision += 1
                        }
                    }
                    VStack(alignment: .leading) {
                        Text(L.Transcript.fillerList).font(.footnote).foregroundStyle(StudioTheme.secondary)
                        TextField(L.Transcript.fillerList, text: $fillers, axis: .vertical).textInputAutocapitalization(.never).autocorrectionDisabled()
                    }
                }
                Section { NavigationLink(L.Scan.title) { ScanView() } }
                Section(L.Settings.shortcuts) { Text(L.Settings.shortcutsList).font(.footnote) }
                Section { Text(L.Settings.privacy).font(.footnote).foregroundStyle(StudioTheme.secondary) }
            }
            .scrollContentBackground(.hidden)
            .background(StudioTheme.panel)
            .navigationTitle(L.Settings.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button(L.Common.done) { dismiss() } } }
        }
        .onAppear {
            state.save()
            state.reloadProjects()
            damaged = AppState.damagedProjects()
            unused = state.unusedFiles().bytes
            fillers = state.document.fillerWords.joined(separator: ", ")
        }
        .confirmationDialog(L.Project.unusedQuestion, isPresented: $asksAboutUnused, titleVisibility: .visible) {
            Button(L.Common.delete, role: .destructive) {
                state.deleteUnusedFiles()
                unused = state.unusedFiles().bytes
            }
        }
        .onChange(of: fillers) { _, text in
            let words = text.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
            state.edit("fillers") { $0.fillerWords = words }
        }
        .confirmationDialog(L.Project.deleteQuestion, isPresented: Binding(get: { projectToDelete != nil }, set: { if !$0 { projectToDelete = nil } }), titleVisibility: .visible) {
            Button(L.Project.delete, role: .destructive) {
                if let project = projectToDelete { state.deleteProject(project.id) }
                projectToDelete = nil
            }
        }
    }
}

private struct ProjectPicture: View {
    let item: MediaItem?
    private let cache = TimelineMediaCache.shared

    var body: some View {
        StudioTheme.well
            .overlay {
                // Reading the revision redraws the row when the picture is ready.
                if cache.revision >= 0, let item, let image = cache.thumbnail(item, at: 0) { Image(decorative: image, scale: 1).resizable().scaledToFill() }
            }
            .frame(width: 72, height: 46)
            .clipShape(RoundedRectangle(cornerRadius: StudioTheme.radius))
            .accessibilityHidden(true)
    }
}
