import Foundation

/// Groups in the list of all graphics: by what somebody looks for, not by pack.
enum GraphicCategory: String, CaseIterable, Sendable, Identifiable {
    case arrows, marks, numbers, labels, time, paper, screens, objects, people, music, nature, travel, holidays
    /// Saved by the user or from a pack that does not say
    case other
    var id: String { rawValue }
}

/// A graphic together with its pack
struct GraphicItem: Identifiable, Sendable, Equatable {
    var graphic: AssetPack.Graphic
    var pack: AssetPack
    var id: String { "\(pack.id)/\(graphic.id)" }
    var category: GraphicCategory { graphic.category.flatMap(GraphicCategory.init) ?? .other }
    /// How it moves by itself, with that of a saved template
    var motion: ObjectMotion? { (graphic.object ?? graphic.template?.object).flatMap { $0.count > 1 ? $0 : nil } }

    static func == (a: Self, b: Self) -> Bool { a.id == b.id && a.graphic == b.graphic && a.pack.version == b.pack.version }

    /// All graphics that fit. The same drawing in several packs is shown once, unless one pack is wanted.
    static func all(in packs: [AssetPack], pack: String? = nil, movingOnly: Bool = false) -> [GraphicItem] {
        var known: Set<String> = []
        var items: [GraphicItem] = []
        for source in packs where pack == nil || source.id == pack {
            for graphic in source.visibleGraphics {
                let item = GraphicItem(graphic: graphic, pack: source)
                if movingOnly, item.motion == nil { continue }
                if pack == nil, item.category != .other, !known.insert(graphic.name).inserted { continue }
                items.append(item)
            }
        }
        return items
    }
}
