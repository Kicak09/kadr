import SwiftUI

/// The sound library: listen, mark favourites, add. Music is sorted by mood, sounds of places and effects by kind.
struct SoundBrowser: View {
    @Environment(AppState.self) private var state
    @State private var isImporting = false
    @State private var chosen: [URL] = []
    @State private var asksForLane = false

    var body: some View {
        @Bindable var state = state
        let library = state.audioLibrary
        let (shelf, onlyFavorites) = (state.panels.soundShelf, state.panels.onlyFavorites)
        let all = library.sounds.filter { $0.shelf == shelf }
        // A choice is remembered, but counts only where there is something for it.
        let categories = unique(all.map(\.category))
        let category = state.panels.soundCategory.flatMap { categories.contains($0) ? $0 : nil }
        let moods = shelf.lane == .music ? unique(all.filter { category == nil || $0.category == category }.compactMap(\.mood)) : []
        let mood = state.panels.soundMood.flatMap { moods.contains($0) ? $0 : nil }
        let sounds = all.filter { sound in
            (!onlyFavorites || library.favorites.contains(sound.id)) && (category == nil || sound.category == category) && (mood == nil || sound.mood == mood)
        }
        VStack(spacing: 0) {
            // One row of choices, so that the list gets the room. The field at the top of the panel searches the sounds too.
            Segments(selection: $state.panels.soundShelf, options: SoundShelf.allCases, label: L.Audio.shelf).padding(.horizontal, 10).padding(.top, 8)
            if sounds.isEmpty {
                choices(categories, category, moods, mood)
                Text(all.isEmpty ? L.Audio.empty : L.Audio.noResults).font(StudioTheme.ui(12)).foregroundStyle(StudioTheme.secondary)
                    .multilineTextAlignment(.center).padding(20).frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    // They move away with the list: in a low panel the sounds need every point.
                    choices(categories, category, moods, mood)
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
                        state.panels.soundShelf = SoundShelf(lane: kind, category: "")
                    } catch { state.message = error.localizedDescription }
                }
            }
        }
        .onDisappear { state.stopListening() }
    }

    /// What narrows the list
    private func choices(_ categories: [String], _ category: String?, _ moods: [String], _ mood: String?) -> some View {
        let onlyFavorites = state.panels.onlyFavorites
        return VStack(spacing: 0) {
            HStack(spacing: 4) {
                if categories.count > 1 { filter(L.Audio.kind, category, categories) { state.panels.soundCategory = $0 } }
                if moods.count > 1 { filter(L.Audio.mood, mood, moods) { state.panels.soundMood = $0 } }
                Spacer(minLength: 0)
                Button { state.panels.onlyFavorites.toggle() } label: { Image(systemName: onlyFavorites ? "star.fill" : "star") }
                    .buttonStyle(.tool(active: onlyFavorites)).accessibilityLabel(L.Audio.favorites)
            }
            .frame(minHeight: 44).padding(.leading, 10).padding(.trailing, 2)
            UnderVoiceSwitch().padding(.horizontal, 10)
        }
    }

    /// Says what it chooses, and after a choice only what was chosen.
    private func filter(_ title: String, _ chosen: String?, _ options: [String], _ choose: @escaping (String?) -> Void) -> some View {
        Menu {
            Picker(title, selection: Binding(get: { chosen }, set: choose)) {
                Text(L.Audio.allMoods).tag(String?.none)
                ForEach(options, id: \.self) { Text($0).tag(Optional($0)) }
            }
        } label: { MenuLabel(text: chosen ?? title) }
        .accessibilityLabel(title).accessibilityValue(chosen ?? L.Audio.allMoods)
    }

    private var importButton: some View {
        Button { isImporting = true } label: { Text(L.Audio.importFiles).frame(maxWidth: .infinity) }.buttonStyle(.studio).padding(10)
    }

    /// The sea is looked for as the sea, a melody by what it feels like. Imported files have no mood.
    private func section(_ sound: LibrarySound) -> String { sound.lane == .music ? sound.mood ?? sound.category : sound.category }

    private func unique(_ names: [String]) -> [String] {
        names.reduce(into: []) { if !$0.contains($1) { $0.append($1) } }
    }
}

/// Alone, or the film with this sound in it: decides what a tap on a sound plays.
struct UnderVoiceSwitch: View {
    @Environment(AppState.self) private var state

    var body: some View {
        if !state.document.clips.isEmpty {
            ToggleRow(title: L.Audio.underVoice, isOn: Binding(get: { state.panels.triesUnderVoice }, set: { isOn in
                state.stopListening()
                state.panels.triesUnderVoice = isOn
            }))
        }
    }
}

struct SoundRow: View {
    let sound: LibrarySound
    @Environment(AppState.self) private var state
    @State private var asks = false

    var body: some View {
        let library = state.audioLibrary
        let isAlone = library.playingID == sound.id
        let isTried = state.isTrying(sound)
        let isPlaying = isAlone || isTried
        // An effect is over at once: the same tap plays it again.
        let isRepeated = isTried && sound.lane == .sfx
        let isFavorite = library.favorites.contains(sound.id)
        return VStack(spacing: 0) {
            HStack(spacing: 0) {
                Button { state.panels.triesUnderVoice && !state.document.clips.isEmpty ? state.tryUnderVoice(sound) : state.listen(to: sound) } label: {
                    HStack(spacing: 6) {
                        Image(systemName: isRepeated ? "arrow.counterclockwise" : isPlaying ? "stop.fill" : "play.fill").font(StudioTheme.ui(11)).foregroundStyle(isPlaying ? StudioTheme.playhead : StudioTheme.secondary).frame(width: 18)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(sound.asset.title).font(StudioTheme.ui(13)).foregroundStyle(StudioTheme.text).lineLimit(2).minimumScaleFactor(0.85)
                            if let about { Text(about).font(StudioTheme.ui(11)).foregroundStyle(StudioTheme.secondary).lineLimit(1).minimumScaleFactor(0.85) }
                        }
                        Spacer(minLength: 0)
                        if let length = sound.length { Text(length).font(StudioTheme.number(11)).foregroundStyle(StudioTheme.secondary).lineLimit(1).fixedSize() }
                    }
                    .padding(.vertical, 5)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(isPlaying && !isRepeated ? L.Audio.stop : L.Preview.play): \(sound.asset.title)")
                .accessibilityValue([sound.length, about].compactMap { $0 }.joined(separator: ", "))
                Button { library.toggleFavorite(sound) } label: { Image(systemName: isFavorite ? "star.fill" : "star").font(StudioTheme.ui(13)).frame(width: 44, height: 44) }
                    .buttonStyle(.tool(active: isFavorite)).accessibilityLabel("\(L.Audio.favorites): \(sound.asset.title)")
                Button { state.addSound(sound) } label: { Image(systemName: "plus").font(StudioTheme.ui(14)).frame(width: 44, height: 44) }
                    .buttonStyle(.tool).accessibilityLabel("\(L.Common.add): \(sound.asset.title)")
            }
            // Below the names, where a finger finds it; the rows above stay in their place.
            if isAlone { SoundProgress() }
        }
        .padding(.leading, 8)
        .overlay(alignment: .bottom) { StudioTheme.separator.frame(height: 1) }
        .contextMenu {
            if sound.asset.origin == .user { Button(L.Common.delete, systemImage: "trash", role: .destructive) { asks = true } }
        }
        .confirmationDialog(L.Audio.deleteQuestion(sound.asset.title), isPresented: $asks, titleVisibility: .visible) {
            Button(L.Common.delete, role: .destructive) {
                if isPlaying { state.stopListening() }
                library.delete(sound)
            }
        }
    }

    /// The kind of a melody, and that a short bed goes round
    private var about: String? {
        let kind = sound.lane == .music && sound.mood != nil ? sound.category : nil
        let loop = sound.lane.isBed && (sound.seconds ?? 60) < 60 ? L.Audio.loop : nil
        return kind == nil && loop == nil ? nil : [kind, loop].compactMap { $0 }.joined(separator: " · ")
    }
}

/// How far the sound has come. Pulling the line looks for another place in it.
private struct SoundProgress: View {
    @Environment(AppState.self) private var state
    @State private var dragStart = 0.0

    var body: some View {
        let library = state.audioLibrary
        let length = max(library.duration, 0.1)
        HStack(spacing: 8) {
            SliderTrack(position: min(library.position / length, 1), origin: 0)
                .overlay {
                    HorizontalPan(onChange: { share, isStart in
                        if isStart { dragStart = library.position }
                        library.hold(at: dragStart + share * length)
                    }, onReset: { library.hold(at: 0); library.release() }, onEnd: { library.release() })
                }
            Text(TimeFormat.ruler(library.position)).font(StudioTheme.number(11)).foregroundStyle(StudioTheme.text).frame(width: 40, alignment: .trailing)
        }
        .padding(.leading, 24).padding(.trailing, 12)
        .frame(height: 44)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L.Audio.place).accessibilityValue(TimeFormat.ruler(library.position))
        .accessibilityAdjustableAction { direction in
            library.hold(at: library.position + (direction == .increment ? 5 : -5))
            library.release()
        }
    }
}
