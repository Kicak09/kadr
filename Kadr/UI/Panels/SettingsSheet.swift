import SwiftUI

struct SettingsSheet: View {
    @Environment(AppState.self) private var state
    @Environment(\.dismiss) private var dismiss
    @State private var fillers = ""
    @State private var projectToDelete: AppState.ProjectSummary?
    @State private var modelRevision = 0

    var body: some View {
        @Bindable var state = state
        NavigationStack {
            Form {
                Section(L.Project.list) {
                    Button { state.newProject(); dismiss() } label: { Label(L.Project.new, systemImage: "plus") }
                    ForEach(state.projectList) { project in
                        Button { state.openProject(project.id); dismiss() } label: {
                            HStack {
                                VStack(alignment: .leading) {
                                    Text(project.name).foregroundStyle(StudioTheme.text)
                                    Text(project.modifiedAt, format: .dateTime.day().month().hour().minute()).font(.caption).foregroundStyle(StudioTheme.secondary)
                                }
                                Spacer()
                                if project.id == state.document.id { Image(systemName: "checkmark") }
                            }
                        }
                        .swipeActions { Button(L.Common.delete) { projectToDelete = project }.tint(StudioTheme.danger) }
                    }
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
            fillers = state.document.fillerWords.joined(separator: ", ")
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
