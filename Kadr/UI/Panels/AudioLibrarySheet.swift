import SwiftUI

struct AudioLibrarySheet: View {
    @Environment(AppState.self) private var state
    @Environment(\.dismiss) private var dismiss
    @State private var lane = AudioLane.ambient
    @State private var onlyFavorites = false
    @State private var isImporting = false
    @State private var query = ""
    @State private var mood: String?

    var body: some View {
        let library = state.audioLibrary
        let all = library.sounds.filter { $0.lane == lane }
        let moods = unique(all.compactMap(\.mood))
        let sounds = all.filter { sound in
            (!onlyFavorites || library.favorites.contains(sound.id)) && (mood == nil || sound.mood == mood)
                && (query.isEmpty || [sound.asset.title, sound.category, sound.mood ?? ""].contains { $0.localizedStandardContains(query) })
        }
        let sections = unique(sounds.map(section))
        NavigationStack {
            List {
                ForEach(sections, id: \.self) { name in
                    Section(name) {
                        ForEach(sounds.filter { section($0) == name }) { row($0, library) }
                    }
                }
                .listRowBackground(StudioTheme.raised)
            }
            .scrollContentBackground(.hidden)
            .overlay { if sounds.isEmpty { Text(all.isEmpty ? L.Audio.empty : L.Audio.noResults).foregroundStyle(StudioTheme.secondary) } }
            .safeAreaInset(edge: .top) {
                VStack(spacing: 8) {
                    HStack {
                        Picker("", selection: $lane) {
                            ForEach(AudioLane.allCases) { Text(L.Audio.lane($0)).tag($0) }
                        }
                        .pickerStyle(.segmented)
                        Button { onlyFavorites.toggle() } label: { Image(systemName: onlyFavorites ? "star.fill" : "star") }
                            .buttonStyle(.studio(active: onlyFavorites)).accessibilityLabel(L.Audio.favorites)
                    }
                    .padding(.horizontal, 20)
                    if !moods.isEmpty {
                        ScrollView(.horizontal) {
                            HStack(spacing: 8) {
                                Button(L.Audio.allMoods) { mood = nil }.buttonStyle(.studio(active: mood == nil))
                                ForEach(moods, id: \.self) { name in
                                    Button(name) { mood = mood == name ? nil : name }.buttonStyle(.studio(active: mood == name))
                                }
                            }
                            .padding(.horizontal, 20)
                        }
                        .scrollIndicators(.hidden)
                    }
                }
                .padding(.vertical, 8)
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
        .onChange(of: lane) { mood = nil }
        .onDisappear { library.stopPlayback() }
    }

    /// Ambient and music are grouped by mood, effects and imported files by category.
    private func section(_ sound: LibrarySound) -> String { sound.mood ?? sound.category }

    private func unique(_ names: [String]) -> [String] {
        names.reduce(into: []) { if !$0.contains($1) { $0.append($1) } }
    }

    private func row(_ sound: LibrarySound, _ library: AudioLibraryManager) -> some View {
        HStack(spacing: 12) {
            Button { library.togglePlayback(sound) } label: {
                Image(systemName: library.playingID == sound.id ? "stop.fill" : "play.fill").frame(width: 36, height: 36)
            }
            .accessibilityLabel("\(L.Preview.play): \(sound.asset.title)")
            VStack(alignment: .leading, spacing: 2) {
                Text(sound.asset.title)
                if !sound.license.isEmpty { Text("\(sound.category) · \(sound.license)").font(.caption).foregroundStyle(StudioTheme.secondary) }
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
