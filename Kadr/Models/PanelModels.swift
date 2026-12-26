import Foundation

/// The words in the top bar. A page arranges the panels for one kind of work.
enum WorkspacePage: String, CaseIterable, Identifiable {
    case edit, text, color, sound, reel
    var id: String { rawValue }
}

enum BrowserTab: String, CaseIterable, Identifiable {
    case graphics, looks, sounds, media, packs
    /// Shown under the filters
    case styles
    var id: String { rawValue }
    static let tabs: [BrowserTab] = [.graphics, .looks, .sounds, .media, .packs]
}
