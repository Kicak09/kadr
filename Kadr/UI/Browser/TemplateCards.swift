import PhotosUI
import SwiftUI

/// Templates of one pack: a strip shows the shots and where texts stand.
struct TemplateList: View {
    let pack: AssetPack
    let templates: [FilmTemplate]
    @Environment(AppState.self) private var state
    @State private var chosen: FilmTemplate?
    @State private var isPicking = false
    @State private var picked: [PhotosPickerItem] = []
    @State private var renamed: FilmTemplate?
    @State private var newName = ""
    @State private var deleted: FilmTemplate?

    var body: some View {
        VStack(spacing: 8) {
            ForEach(templates) { template in
                Menu {
                    Button(L.Templates.newFilm, systemImage: "film.stack") { chosen = template; isPicking = true }
                    Button(L.Templates.apply, systemImage: "square.3.layers.3d.down.right") { state.applyTemplate(template, of: pack) }.disabled(state.document.clips.isEmpty)
                    if pack.id == PackLibrary.ownID {
                        Divider()
                        Button(L.Packs.rename, systemImage: "pencil") { (renamed, newName) = (template, template.name) }
                        Button(L.Common.delete, systemImage: "trash", role: .destructive) { deleted = template }
                    }
                } label: { TemplateCard(template: template) }
                .buttonStyle(.plain)
            }
        }
        .confirmationDialog(L.Templates.deleteQuestion(deleted?.name ?? ""), isPresented: Binding(get: { deleted != nil }, set: { if !$0 { deleted = nil } }), titleVisibility: .visible) {
            Button(L.Common.delete, role: .destructive) { if let deleted { state.changeOwn(.template(deleted.id), name: nil) } }
        }
        .photosPicker(isPresented: $isPicking, selection: $picked, maxSelectionCount: 30, selectionBehavior: .ordered, matching: .videos, preferredItemEncoding: .current)
        .onChange(of: picked) {
            guard let chosen, !picked.isEmpty else { return }
            state.newFilm(from: chosen, of: pack, items: picked)
            picked = []
        }
        .alert(L.Packs.rename, isPresented: Binding(get: { renamed != nil }, set: { if !$0 { renamed = nil } })) {
            TextField(L.Packs.name, text: $newName)
            Button(L.Common.save) { if let renamed, !newName.isEmpty { state.changeOwn(.template(renamed.id), name: newName) } }
            Button(L.Common.cancel, role: .cancel) {}
        }
    }
}

struct TemplateCard: View {
    let template: FilmTemplate

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(template.name).font(StudioTheme.ui(13, weight: .semibold)).foregroundStyle(StudioTheme.text)
                Spacer(minLength: 4)
                Text(L.Templates.shots(template.scenes.count)).font(StudioTheme.ui(11)).foregroundStyle(StudioTheme.secondary)
            }
            Text(template.about).font(StudioTheme.ui(12)).foregroundStyle(StudioTheme.secondary).multilineTextAlignment(.leading)
            HStack(alignment: .top, spacing: 2) {
                ForEach(Array(template.scenes.enumerated()), id: \.offset) { index, scene in
                    VStack(alignment: .leading, spacing: 3) {
                        RoundedRectangle(cornerRadius: 2).fill(StudioTheme.raised)
                            .overlay {
                                if template.titles.contains(where: { $0.scene == index }) { Capsule().fill(StudioTheme.accent).frame(height: 3).padding(.horizontal, 5) }
                            }
                            .frame(height: 22)
                        Text("\(index + 1)").font(StudioTheme.number(11)).foregroundStyle(StudioTheme.secondary)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            let hints = template.scenes.enumerated().filter { !$0.element.hint.isEmpty }.map { "\($0.offset + 1) \($0.element.hint)" }
            if !hints.isEmpty {
                Text(hints.joined(separator: "  ·  ")).font(StudioTheme.ui(11)).foregroundStyle(StudioTheme.secondary).multilineTextAlignment(.leading)
            }
        }
        .padding(8)
        .background(StudioTheme.well, in: RoundedRectangle(cornerRadius: StudioTheme.radius))
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}
