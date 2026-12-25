import PhotosUI
import SwiftUI

/// Four slots, one button. Only takes and screenshots are needed; the recipe does the rest.
struct ReelTemplateBuilderView: View {
    @Environment(AppState.self) private var state

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 8) {
                Text(L.Reel.title).font(.headline)
                Picker(L.Presets.title, selection: Binding(get: { state.currentRecipe.id }, set: { id in
                    if let recipe = state.recipes.first(where: { $0.id == id }) { state.applyRecipe(recipe) }
                })) {
                    ForEach(state.recipes) { Text($0.name).tag($0.id) }
                }
                Text(state.currentRecipe.summary).font(.footnote).foregroundStyle(StudioTheme.secondary).lineLimit(1)
                Spacer(minLength: 4)
                if let id = state.currentRecipe.ambientSound, let sound = state.audioLibrary.sounds.first(where: { $0.asset.id == id }) {
                    Button { state.audioLibrary.togglePlayback(sound) } label: {
                        Label(sound.asset.title, systemImage: state.audioLibrary.playingID == sound.id ? "stop.fill" : "play.fill")
                    }
                    .buttonStyle(.studio)
                    .accessibilityLabel("\(L.Reel.sound): \(sound.asset.title)")
                }
                Button(L.Reel.build) { state.buildReel() }.buttonStyle(.studio)
                Button(L.Reel.toTimeline) {
                    if state.document.clips.isEmpty { state.buildReel() }
                    if !state.document.clips.isEmpty { state.bottomMode = .timeline }
                }
                .buttonStyle(.studioPrimary)
            }
            HStack(spacing: 10) {
                ForEach(state.document.slots) { ReelSlotCard(slot: $0) }
            }
            .frame(maxHeight: .infinity)
        }
        .padding(12)
    }
}

private struct ReelSlotCard: View {
    let slot: ReelSlot
    @Environment(AppState.self) private var state
    @State private var picked: [PhotosPickerItem] = []
    @State private var isPickingFiles = false
    @State private var cache = TimelineMediaCache()

    var body: some View {
        let item = slot.mediaID.flatMap { state.document.media[$0] }
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(slot.title).font(.subheadline.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.8)
                Spacer(minLength: 2)
                Text(L.Reel.length(Int(slot.suggestedDuration))).font(.caption2).foregroundStyle(StudioTheme.secondary)
            }
            if let item {
                Color.clear
                    .overlay {
                        // Reading the revision redraws the card when the picture is ready.
                        if cache.revision >= 0, let image = cache.thumbnail(item, at: 0) {
                            Image(decorative: image, scale: 1).resizable().scaledToFill()
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 6))
                    .accessibilityLabel(item.title)
            } else {
                Text(slot.hint).font(.footnote).foregroundStyle(StudioTheme.text.opacity(0.85))
                Text("\(L.Reel.automatic): \(slot.automation)").font(.caption).foregroundStyle(StudioTheme.secondary)
                Spacer(minLength: 0)
            }
            HStack(spacing: 6) {
                PhotosPicker(selection: $picked, maxSelectionCount: 1, matching: slot.role == .insert ? .any(of: [.videos, .images]) : .videos, preferredItemEncoding: .current) {
                    Text(item == nil ? L.Reel.add : L.Reel.replace).frame(maxWidth: .infinity)
                }
                Button { isPickingFiles = true } label: { Image(systemName: "folder") }.accessibilityLabel(L.Common.fromFiles)
            }
            .buttonStyle(.studio)
        }
        .padding(10)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(StudioTheme.background.opacity(0.6), in: RoundedRectangle(cornerRadius: StudioTheme.radius))
        .overlay(RoundedRectangle(cornerRadius: StudioTheme.radius).strokeBorder(item == nil ? StudioTheme.separator : StudioTheme.accent.opacity(0.4)))
        .dropDestination(for: URL.self) { urls, _ in
            guard let url = urls.first else { return false }
            state.importFiles([url], to: .slot(slot.id))
            return true
        }
        .onChange(of: picked) { _, items in
            state.importPhotos(items, to: .slot(slot.id))
            picked = []
        }
        .fileImporter(isPresented: $isPickingFiles, allowedContentTypes: slot.role == .insert ? [.movie, .image] : [.movie]) { result in
            if case .success(let url) = result { state.importFiles([url], to: .slot(slot.id)) }
        }
    }
}
