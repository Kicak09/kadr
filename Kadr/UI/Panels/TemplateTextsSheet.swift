import SwiftUI

/// Name of the film and all its texts in one place, right after a template was used.
struct TemplateTextsSheet: View {
    @Environment(AppState.self) private var state
    @Environment(\.dismiss) private var dismiss
    @State private var texts: [UUID: String] = [:]
    @State private var wantsCaptions = false

    var body: some View {
        NavigationStack {
            Form {
                Section(L.Project.name) { TextField(L.Project.name, text: state.binding(\.name, key: "name")) }
                Section {
                    ForEach(titles) { title in
                        HStack(alignment: .firstTextBaseline, spacing: 12) {
                            Text(TimeFormat.short(title.start)).font(StudioTheme.number(12)).foregroundStyle(StudioTheme.secondary).frame(width: 48, alignment: .leading)
                            TextField(title.text, text: Binding(get: { texts[title.id] ?? title.text }, set: { texts[title.id] = $0 }), axis: .vertical)
                        }
                    }
                } footer: { Text(L.Templates.textsHint) }
                if state.speechSources.contains(where: \.transcript.isEmpty) {
                    Section { Toggle(L.Templates.captions, isOn: $wantsCaptions) }
                }
            }
            .scrollContentBackground(.hidden)
            .background(StudioTheme.panel)
            .navigationTitle(L.Templates.texts)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(L.Common.cancel) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button(L.Common.done) { apply() } }
            }
        }
    }

    private var titles: [TitleClip] { state.document.titles.filter { $0.isFromTemplate == true }.sorted { $0.start < $1.start } }

    private func apply() {
        let changed = texts
        if !changed.isEmpty {
            state.edit { document in
                for (id, text) in changed {
                    let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
                    if text.isEmpty { document.titles.removeAll { $0.id == id } } else { document.titles.update(id) { $0.text = text } }
                }
            }
        }
        dismiss()
        if wantsCaptions { state.transcribe() }
    }
}
