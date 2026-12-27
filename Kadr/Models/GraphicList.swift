import Foundation

/// Groups in the list of all graphics: by what somebody looks for, not by pack.
/// A pack may bring a group of its own, which is shown under exactly the name that stands in the pack.
struct GraphicCategory: RawRepresentable, Hashable, Sendable, Identifiable {
    let rawValue: String
    init(rawValue: String) { self.rawValue = rawValue }
    var id: String { rawValue }

    static let cards = Self(rawValue: "cards"), notes = Self(rawValue: "notes"), tags = Self(rawValue: "tags"), bubbles = Self(rawValue: "bubbles")
    static let shapes = Self(rawValue: "shapes"), frames = Self(rawValue: "frames"), arrows = Self(rawValue: "arrows"), marks = Self(rawValue: "marks")
    static let numbers = Self(rawValue: "numbers"), charts = Self(rawValue: "charts"), cinema = Self(rawValue: "cinema")
    static let time = Self(rawValue: "time"), paper = Self(rawValue: "paper"), screens = Self(rawValue: "screens"), objects = Self(rawValue: "objects")
    static let people = Self(rawValue: "people"), music = Self(rawValue: "music"), nature = Self(rawValue: "nature"), travel = Self(rawValue: "travel")
    static let holidays = Self(rawValue: "holidays")
    /// Saved by the user
    static let other = Self(rawValue: "other")

    /// What nearly every film needs, whatever it is about
    static let everyday: [Self] = [.cards, .notes, .tags, .bubbles, .shapes, .frames, .arrows, .marks, .numbers, .charts, .cinema]
    /// Pictures of a subject
    static let pictures: [Self] = [.time, .paper, .screens, .objects, .people, .music, .nature, .travel, .holidays]
    static let builtIn = everyday + pictures + [.other]
    /// The groups of the app by their key and by the name they have on the screen
    private static let known = Dictionary(builtIn.flatMap { [($0.rawValue, $0), (L.Graphics.category($0).lowercased(), $0)] }, uniquingKeysWith: { first, _ in first })

    /// - Parameter text: as written in a pack. "święta" and "Święta" are the same group.
    init?(text: String?) {
        // Asked for every drawing of the list, nearly always with a key of the app.
        if let text, let known = Self.known[text] { self = known; return }
        guard let text = text?.trimmingCharacters(in: .whitespacesAndNewlines), let first = text.first else { return nil }
        self = Self.known[text.lowercased()] ?? Self(rawValue: first.uppercased() + text.dropFirst())
    }

    var isBuiltIn: Bool { Self.builtIn.contains(self) }
    var isPicture: Bool { self != .other && !Self.everyday.contains(self) }

    /// Those of the app in their usual order, then those that packs have brought
    static func sorted(_ present: some Collection<GraphicCategory>) -> [GraphicCategory] {
        builtIn.filter(present.contains) + present.filter { !$0.isBuiltIn }.sorted { $0.rawValue.localizedStandardCompare($1.rawValue) == .orderedAscending }
    }
}

/// The parts of the list of graphics
enum GraphicShelf: CaseIterable, Sendable {
    case everyday, pictures, used

    /// Where the graphics of one pack are looked for first
    static func start(of pack: AssetPack) -> GraphicShelf {
        let items = GraphicItem.every(in: [pack])
        return items.contains { !$0.category.isPicture && $0.graphic.text != nil } || !items.contains { $0.category.isPicture } ? .everyday : .pictures
    }
}

/// A graphic together with its pack
struct GraphicItem: Identifiable, Sendable, Equatable {
    var graphic: AssetPack.Graphic
    var pack: AssetPack
    var id: String { AssetPack.key(graphic.id, in: pack.id) }
    /// A pack that says nothing about a graphic gives it its own name.
    var category: GraphicCategory { GraphicCategory(text: graphic.category) ?? (pack.id == AssetPack.ownID ? nil : GraphicCategory(text: pack.name)) ?? .other }
    /// How it moves by itself, with that of a saved template
    var moves: Bool { motion != nil || (graphic.chart ?? graphic.template?.chart)?.isAnimated == true }
    var motion: ObjectMotion? { (graphic.object ?? graphic.template?.object).flatMap { $0.count > 1 ? $0 : nil } }

    static func == (a: Self, b: Self) -> Bool { a.id == b.id && a.graphic == b.graphic && a.pack.version == b.pack.version }

    /// What makes two drawings of different packs the same one. Those of the user are never the same.
    private struct Likeness: Hashable {
        var name: String
        var category: GraphicCategory
    }
    private var likeness: Likeness? { category == .other ? nil : Likeness(name: graphic.name, category: category) }

    /// All graphics that fit. The same drawing in several packs is shown once, unless one pack is wanted.
    static func all(in packs: [AssetPack], pack: String? = nil, movingOnly: Bool = false, shelf: GraphicShelf? = nil, look: String? = nil) -> [GraphicItem] {
        var known: Set<Likeness> = []
        return every(in: packs.filter { pack == nil || $0.id == pack }).filter { item in
            if let shelf, item.category.isPicture != (shelf == .pictures) { return false }
            if let look, item.graphic.look != look { return false }
            if movingOnly, !item.moves { return false }
            guard pack == nil, let likeness = item.likeness else { return true }
            return known.insert(likeness).inserted
        }
    }

    static func every(in packs: [AssetPack]) -> [GraphicItem] {
        packs.flatMap { pack in pack.visibleGraphics.map { GraphicItem(graphic: $0, pack: pack) } }
    }

    /// Everything that has to go so that these are gone: otherwise the same drawing of another pack takes the free place.
    static func twins(of items: [GraphicItem], in packs: [AssetPack]) -> Set<String> {
        let wanted = Set(items.compactMap(\.likeness))
        return Set(items.map(\.id)).union(every(in: packs).filter { $0.likeness.map(wanted.contains) == true }.map(\.id))
    }
}
