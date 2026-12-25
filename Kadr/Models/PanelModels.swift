import Foundation

/// The words in the top bar. A page arranges the panels for one kind of work.
enum WorkspacePage: String, CaseIterable, Identifiable {
    case edit, text, color, sound, reel
    var id: String { rawValue }
}

enum BrowserTab: String, CaseIterable, Identifiable {
    case looks, styles, packs, media, sounds
    var id: String { rawValue }
}
