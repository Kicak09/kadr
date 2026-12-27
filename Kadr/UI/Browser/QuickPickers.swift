import SwiftUI

/// Opens at the button "Grafika": a graphic at the red line in two taps, wherever in the app somebody is.
struct GraphicPicker: View {
    let done: () -> Void
    @Environment(AppState.self) private var state
    @State private var query = ""
    @State private var chosen: GraphicCategory?

    var body: some View {
        let items = GraphicItem.all(in: state.packs)
        let groups = Dictionary(grouping: items, by: \.category)
        VStack(spacing: 0) {
            LibrarySearchField(query: $query)
            if query.isEmpty { CategoryRow(present: GraphicCategory.sorted(groups.keys), chosen: $chosen) }
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 8) {
                    if !query.isEmpty {
                        let search = LibrarySearch(query)
                        let found = items.filter { $0.matches(search) }
                        if found.isEmpty { Text(L.Search.none).font(StudioTheme.ui(12)).foregroundStyle(StudioTheme.secondary).padding(.vertical, 20) }
                        grid(found).padding(.top, 8)
                    } else if let chosen {
                        grid(groups[chosen] ?? []).padding(.top, 8)
                    } else {
                        let recent = state.recentGraphics.compactMap { id in items.first { $0.id == id } }
                        if !recent.isEmpty {
                            GraphicHeader(title: L.Graphics.recent)
                            grid(Array(recent.prefix(8)))
                        }
                        ForEach(GraphicCategory.sorted(groups.keys)) { category in
                            GraphicHeader(title: L.Graphics.category(category))
                            grid(groups[category] ?? [])
                        }
                    }
                }
                .padding(.horizontal, 10).padding(.bottom, 10)
            }
            // Another category starts at its top.
            .id(chosen)
            GraphicBar(showsTools: false)
            // The surface opens when the panel is gone.
            HStack(spacing: 6) {
                Button { done(); state.beginInk() } label: { Label(L.Ink.write, systemImage: "pencil.and.scribble").frame(maxWidth: .infinity) }
                Button { done(); state.beginInk(board: InkBoard()) } label: { Label(L.Ink.newBoard, systemImage: "rectangle.and.pencil.and.ellipsis").frame(maxWidth: .infinity) }
            }
            .buttonStyle(.studio).padding([.horizontal, .top], 10)
            .overlay(alignment: .top) { StudioTheme.separator.frame(height: 1) }
            HStack(spacing: 6) {
                PackImportButton(done: done)
                Button { state.openGraphics(); done() } label: { Label(L.Graphics.library, systemImage: "sidebar.left").frame(maxWidth: .infinity) }
            }
            .buttonStyle(.studio).padding(10)
            .overlay(alignment: .top) { StudioTheme.separator.frame(height: 1) }
        }
        .quickPicker()
    }

    private func grid(_ items: [GraphicItem]) -> some View { GraphicGrid(items: items, columns: 4, done: done) }
}

/// The same for the button "Dźwięk". It closes when a sound is in the film.
struct SoundPicker: View {
    let done: () -> Void
    @Environment(AppState.self) private var state
    @State private var query = ""

    var body: some View {
        VStack(spacing: 0) {
            LibrarySearchField(query: $query)
            if query.isEmpty { SoundBrowser() } else {
                let search = LibrarySearch(query)
                let found = state.audioLibrary.sounds.filter { $0.matches(search) }
                ScrollView {
                    LazyVStack(spacing: 0) {
                        if found.isEmpty { Text(L.Search.none).font(StudioTheme.ui(12)).foregroundStyle(StudioTheme.secondary).padding(20) }
                        else { UnderVoiceSwitch().padding(.horizontal, 10) }
                        ForEach(found) { SoundRow(sound: $0) }
                    }
                }
            }
        }
        .quickPicker()
        .onChange(of: state.document.audioClips.map(\.id)) { done() }
        .onDisappear { state.stopListening() }
    }
}

private extension View {
    /// A popover of this size, or a sheet where the window is narrow
    func quickPicker() -> some View {
        frame(minWidth: 300, idealWidth: 420, maxWidth: .infinity, minHeight: 280, idealHeight: 560, maxHeight: .infinity)
            .background(StudioTheme.panel).foregroundStyle(StudioTheme.text).preferredColorScheme(.dark)
    }
}
