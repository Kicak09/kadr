import SwiftUI

struct AudioLibrarySheet: View {
    @Environment(AppState.self) private var state
    @Environment(\.dismiss) private var dismiss
    @State private var lane = AudioLane.ambient
    @State private var onlyFavorites = false
    @State private var isImporting = false
    @State private var query = ""

    var body: some View {
        let library = state.audioLibrary
        let sounds = library.sounds.filter { sound in
            sound.lane == lane && (!onlyFavorites || library.favorites.contains(sound.id))
                && (query.isEmpty || sound.asset.title.localizedStandardContains(query))
        }
        let categories = sounds.reduce(into: [String]()) { if !$0.contains($1.category) { $0.append($1.category) } }
        NavigationStack {
            List {
                ForEach(categories, id: \.self) { category in
                    Section(category) {
                        ForEach(sounds.filter { $0.category == category }) { row($0, library) }
                    }
                }
                .listRowBackground(StudioTheme.raised)
            }
            .scrollContentBackground(.hidden)
            .overlay { if sounds.isEmpty { Text(L.Audio.empty).foregroundStyle(StudioTheme.secondary) } }
            .safeAreaInset(edge: .top) {
                HStack {
                    Picker("", selection: $lane) {
                        ForEach(AudioLane.allCases) { Text(L.Audio.lane($0)).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    Button { onlyFavorites.toggle() } label: { Image(systemName: onlyFavorites ? "star.fill" : "star") }
                        .buttonStyle(.studio(active: onlyFavorites)).accessibilityLabel(L.Audio.favorites)
                }
                .padding(.horizontal, 20).padding(.vertical, 8)
                .background(StudioTheme.panel)
            }
            .background(StudioTheme.panel)
            .searchable(text: $query)
            .navigationTitle(L.Audio.library)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button(L.Audio.importFiles) { isImporting = true } }
                ToolbarItem(placement: .confirmationAction) { Button(L.Common.done) { dismiss() } }
            }
        }
        .fileImporter(isPresented: $isImporting, allowedContentTypes: [.audio], allowsMultipleSelection: true) { result in
            guard case .success(let urls) = result else { return }
            do { try library.importSounds(urls, lane: lane) } catch { state.message = error.localizedDescription }
        }
        .onDisappear { library.stopPlayback() }
    }

    private func row(_ sound: LibrarySound, _ library: AudioLibraryManager) -> some View {
        HStack(spacing: 12) {
            Button { library.togglePlayback(sound) } label: {
                Image(systemName: library.playingID == sound.id ? "stop.fill" : "play.fill").frame(width: 36, height: 36)
            }
            .accessibilityLabel("\(L.Preview.play): \(sound.asset.title)")
            VStack(alignment: .leading, spacing: 2) {
                Text(sound.asset.title)
                if !sound.license.isEmpty { Text(sound.license).font(.caption).foregroundStyle(StudioTheme.secondary) }
            }
            Spacer()
            Button { library.toggleFavorite(sound) } label: {
                Image(systemName: library.favorites.contains(sound.id) ? "star.fill" : "star").frame(width: 36, height: 36)
            }
            .foregroundStyle(library.favorites.contains(sound.id) ? StudioTheme.cream : StudioTheme.secondary)
            .accessibilityLabel(L.Audio.favorites)
            Button(L.Common.add) {
                state.addSound(sound)
                dismiss()
            }
            .buttonStyle(.studio)
        }
        .buttonStyle(.borderless)
        .swipeActions {
            if sound.asset.origin == .user { Button(L.Common.delete, role: .destructive) { library.delete(sound) } }
        }
    }
}
