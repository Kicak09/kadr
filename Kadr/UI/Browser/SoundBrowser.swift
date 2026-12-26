import SwiftUI

/// The sound library: listen, mark favourites, add. Ambient and music are sorted by mood.
struct SoundBrowser: View {
    @Environment(AppState.self) private var state
    @State private var isImporting = false
    @State private var chosen: [URL] = []
    @State private var asksForLane = false

    var body: some View {
        @Bindable var state = state
        let library = state.audioLibrary
        let (lane, mood, onlyFavorites) = (state.panels.soundLane, state.panels.soundMood, state.panels.onlyFavorites)
        let all = library.sounds.filter { $0.lane == lane }
        let moods = unique(all.compactMap(\.mood))
        let sounds = all.filter { sound in
            (!onlyFavorites || library.favorites.contains(sound.id)) && (mood == nil || sound.mood == mood)
        }
        VStack(spacing: 0) {
            // One row of choices, so that the list gets the room. The field at the top of the panel searches the sounds too.
            Segments(selection: $state.panels.soundLane, options: AudioLane.allCases, label: L.Audio.lane).padding(.horizontal, 10).padding(.top, 8)
            HStack(spacing: 4) {
                if moods.isEmpty { Spacer() } else {
                    MenuRow(title: L.Audio.mood, selection: $state.panels.soundMood, options: [nil] + moods.map(Optional.some)) { $0 ?? L.Audio.allMoods }
                }
                Button { state.panels.onlyFavorites.toggle() } label: { Image(systemName: onlyFavorites ? "star.fill" : "star") }
                    .buttonStyle(.tool(active: onlyFavorites)).accessibilityLabel(L.Audio.favorites)
            }
            .padding(.leading, 10).padding(.trailing, 2)
            if sounds.isEmpty {
                Text(all.isEmpty ? L.Audio.empty : L.Audio.noResults).font(StudioTheme.ui(12)).foregroundStyle(StudioTheme.secondary)
                    .multilineTextAlignment(.center).padding(20).frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(unique(sounds.map(section)), id: \.self) { name in
                            Text(name)
                                .font(StudioTheme.ui(12, weight: .semibold)).padding(.horizontal, 10)
                                .frame(maxWidth: .infinity, minHeight: 26, alignment: .leading).background(StudioTheme.bar)
                            ForEach(sounds.filter { section($0) == name }) { SoundRow(sound: $0) }
                        }
                        importButton
                    }
                }
            }
            if sounds.isEmpty { importButton }
        }
        .fileImporter(isPresented: $isImporting, allowedContentTypes: [.audio], allowsMultipleSelection: true) { result in
            guard case .success(let urls) = result else { return }
            (chosen, asksForLane) = (urls, true)
        }
        .confirmationDialog(L.Audio.whatIsIt, isPresented: $asksForLane, titleVisibility: .visible) {
            ForEach([AudioLane.music, .narration, .ambient, .sfx], id: \.self) { kind in
                Button(L.Audio.lane(kind)) {
                    do {
                        try library.importSounds(chosen, lane: kind)
                        state.panels.soundLane = kind
                    } catch { state.message = error.localizedDescription }
                }
            }
        }
        .onChange(of: lane) { state.panels.soundMood = nil }
        .onDisappear { library.stopPlayback() }
    }

    private var importButton: some View {
        Button { isImporting = true } label: { Text(L.Audio.importFiles).frame(maxWidth: .infinity) }.buttonStyle(.studio).padding(10)
    }

    /// Effects and imported files have no mood, so they are grouped by category.
    private func section(_ sound: LibrarySound) -> String { sound.mood ?? sound.category }

    private func unique(_ names: [String]) -> [String] {
        names.reduce(into: []) { if !$0.contains($1) { $0.append($1) } }
    }
}

struct SoundRow: View {
    let sound: LibrarySound
    @Environment(AppState.self) private var state
    @State private var asks = false

    var body: some View {
        let library = state.audioLibrary
        let isPlaying = library.playingID == sound.id
        let isFavorite = library.favorites.contains(sound.id)
        return HStack(spacing: 0) {
            Button { library.togglePlayback(sound) } label: {
                HStack(spacing: 8) {
                    Image(systemName: isPlaying ? "stop.fill" : "play.fill").font(StudioTheme.ui(11)).foregroundStyle(isPlaying ? StudioTheme.playhead : StudioTheme.secondary).frame(width: 18)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(sound.asset.title).font(StudioTheme.ui(13)).foregroundStyle(StudioTheme.text).lineLimit(1)
                        if sound.mood != nil { Text(sound.category).font(StudioTheme.ui(11)).foregroundStyle(StudioTheme.secondary).lineLimit(1) }
                    }
                    Spacer(minLength: 0)
                }
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(L.Preview.play): \(sound.asset.title)")
            Button { library.toggleFavorite(sound) } label: { Image(systemName: isFavorite ? "star.fill" : "star").font(StudioTheme.ui(13)).frame(width: 32) }
                .buttonStyle(.tool(active: isFavorite)).accessibilityLabel(L.Audio.favorites)
            if sound.asset.origin == .user {
                Button { asks = true } label: { Image(systemName: "trash").font(StudioTheme.ui(13)).frame(width: 32) }
                    .buttonStyle(.tool).accessibilityLabel("\(L.Common.delete): \(sound.asset.title)")
            }
            Button { state.addSound(sound) } label: { Image(systemName: "plus").font(StudioTheme.ui(14)).frame(width: 32) }
                .buttonStyle(.tool).accessibilityLabel("\(L.Common.add): \(sound.asset.title)")
        }
        .padding(.leading, 8)
        .frame(height: 44)
        .overlay(alignment: .bottom) { StudioTheme.separator.frame(height: 1) }
        .confirmationDialog(L.Audio.deleteQuestion(sound.asset.title), isPresented: $asks, titleVisibility: .visible) {
            Button(L.Common.delete, role: .destructive) { library.delete(sound) }
        }
    }
}
