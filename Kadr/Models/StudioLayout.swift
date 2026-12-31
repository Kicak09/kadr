import Foundation

/// Good news over the picture. Only mistakes and questions get a dialog.
struct StudioNote: Sendable, Equatable {
    var text: String
    /// Date of the change that "Cofnij" takes back; another change makes the button go away.
    var change: Date?
    /// Film whose writing was given up a moment ago; a button brings it back.
    var ink: UUID?

    /// Long enough to be read, and to reach the button
    static func seconds(for text: String, undoes: Bool) -> Double { min(max(Double(text.count) * 0.065, undoes ? 6 : 2.2), 10) }
}

/// Widths of the panels beside the picture. They take the room that the picture of this format leaves empty.
struct PanelWidths: Sendable, Equatable {
    /// Library and settings
    var left: Double, right: Double

    /// Heights around the picture on the editing page: top bar, tools, and the space around the picture itself
    static let bars = 98.0, margin = 24.0

    /// The timeline of the editing page. The widths follow it on every page, so they only change with the format.
    static func timelineHeight(_ window: Double) -> Double { min(max(window * 0.36, 280), 390) }

    /// - Parameter hasLibrary: narrow windows have room for one panel
    static func fitting(width: Double, height: Double, ratio: Double, hasLibrary: Bool = true) -> PanelWidths {
        let least = PanelWidths(left: hasLibrary ? min(max(width * 0.205, 236), 280) : 0, right: min(max(width * 0.25, 292), 340))
        let picture = max(0, height - bars - timelineHeight(height) - margin) * ratio + margin
        let spare = width - picture - least.left - least.right - (hasLibrary ? 2 : 1)
        // A wide film needs all of the width: every point more for a panel would make it smaller.
        guard spare > 0 else { return least }
        let share = min(max(width / 1180, 0.9), 1.15)
        let wish = ratio < 0.7 ? (left: 340.0, right: 360.0) : (left: 310.0, right: 335.0)
        let more = (left: hasLibrary ? max(0, wish.left * share - least.left) : 0, right: max(0, wish.right * share - least.right))
        let part = min(1, spare / max(more.left + more.right, 1))
        return PanelWidths(left: (least.left + more.left * part).rounded(.down), right: (least.right + more.right * part).rounded(.down))
    }
}

/// The windows of the studio as somebody has arranged them. `nil` = the size that suits this film and this screen.
struct DeskLayout: Codable, Sendable, Equatable {
    enum Part: String, Codable, Sendable, CaseIterable, Identifiable {
        case library, settings, timeline
        var id: String { rawValue }
    }

    var library: Double?, settings: Double?, timeline: Double?
    /// The words and the steps of a reel need more room than the timeline, so they have a height of their own.
    var words: Double?
    /// Upright: heights of the timeline, of the words, and of both panels below it, and the part of the width that the library has
    var uprightTimeline: Double?, uprightWords: Double?, uprightPanels: Double?, share: Double?
    var hidden: Set<Part> = []
    /// The library stands beside the tools and the timeline too.
    var isTall = false

    static let strip = 24.0, grip = 14.0
    static let least = (library: 200.0, settings: 240.0, timeline: 110.0, stage: 260.0, picture: 150.0)
    static let key = "deskLayout"

    var isUsual: Bool { self == DeskLayout() }
    func shows(_ part: Part) -> Bool { !hidden.contains(part) }
    mutating func turn(_ part: Part) { if hidden.remove(part) == nil { hidden.insert(part) } }

    static func saved() -> DeskLayout { UserDefaults.standard.data(forKey: key).flatMap { try? JSONDecoder().decode(DeskLayout.self, from: $0) } ?? DeskLayout() }
    func save() { UserDefaults.standard.set(try? JSONEncoder().encode(self), forKey: Self.key) }

    /// A size as it was dragged. Far below the least one the panel goes away and keeps the size it had before.
    mutating func drag(_ part: Part, _ path: WritableKeyPath<DeskLayout, Double?>, to size: Double, least: Double, before: Double?) {
        if size < least * 0.6 { self[keyPath: path] = before; hidden.insert(part) } else { self[keyPath: path] = max(size, least).rounded(); hidden.remove(part) }
    }

    /// Widths beside the picture, which always keeps some room, however small the window gets
    /// - Parameter hasLibrary: narrow windows have room for one panel, the right one
    func widths(_ window: Double, usual: PanelWidths, hasLibrary: Bool = true) -> PanelWidths {
        var left = !hasLibrary ? 0 : shows(.library) ? max(library ?? usual.left, Self.least.library) : Self.strip
        var right = shows(.settings) ? settings ?? usual.right : Self.strip
        let over = left + right + Self.least.stage - window
        guard over > 0, library != nil || settings != nil else { return PanelWidths(left: left, right: right) }
        // Both give in proportion to what they have to spare.
        let spare = (left: hasLibrary && shows(.library) ? left - Self.least.library : 0, right: shows(.settings) ? max(0, right - Self.least.settings) : 0)
        let part = min(1, over / max(spare.left + spare.right, 1))
        (left, right) = ((left - spare.left * part).rounded(), (right - spare.right * part).rounded())
        return PanelWidths(left: left, right: right)
    }

    /// Height of the timeline or of what stands in its place
    /// - Parameter bars: height of everything else but the picture
    func height(_ window: Double, own: Double?, usual: Double, bars: Double) -> Double {
        guard shows(.timeline) else { return Self.strip }
        guard let own else { return usual }
        return min(max(own, Self.least.timeline), max(Self.least.timeline, window - bars - Self.least.picture))
    }

    /// Height of both panels below the timeline of an upright iPad
    func panels(_ window: Double, bars: Double) -> Double {
        guard shows(.library) || shows(.settings) else { return Self.strip }
        guard let uprightPanels else { return window * 0.31 }
        return min(max(uprightPanels, 140), max(140, window - bars - Self.least.picture))
    }

    /// How many cards stand beside each other in a panel of this width
    static func columns(_ width: Double?, card: Double, least: Int) -> Int { width.map { max(least, Int(($0 - 20) / card)) } ?? least }
}

/// What of the tools between picture and timeline fits into the window: in one row or two, with names or without.
struct BarPlan: Sendable, Equatable {
    var rows = 1
    /// Room for one tool with its name; `nil` = only its picture
    var editing: Double?
    var viewing: Double?
    var zooming: Double?
    /// "Utnij przed" and "Utnij po" stand beside "Podziel"; without room they are in its menu.
    var hasTrims = false
    /// "Porównaj", "Oryginał" and "Strefy" stand beside "Podgląd"; without room comparing and the zones are in its menu, and "Oryginał" waits on the page "Kolor".
    var hasCompare = true
    /// Too narrow even for the pictures: the tools move sideways.
    var scrolls = false

    /// Height of the whole bar
    var height: Double { rows == 2 ? 101 : 50 }

    static let icon = 38.0, named = 48.0, tight = 44.0

    /// - Parameters:
    ///   - scale: size of the letters, 1 = usual
    ///   - hasHours: the time code of a very long film is wider
    ///   - comparesColours: on the page "Kolor" comparing is worth more than the quick cuts, everywhere else it is the other way round
    static func fitting(width: Double, scale: Double = 1, hasHours: Bool = false, comparesColours: Bool = false) -> BarPlan {
        let room = width - 16
        // The line between the tools, and the names that are wider than their tool: "Znacznik", "Porównaj", "Oryginał"
        func edit(_ tool: Double?) -> Double { tool.map { ($0 * 10 + 14) * scale } ?? icon * 10 + 5 }
        func view(_ tool: Double?) -> Double { tool.map { ($0 * 4 + 9) * scale } ?? icon * 4 }
        func zoom(_ tool: Double?) -> Double { tool.map { $0 * 3 * scale } ?? icon * 3 }
        func trims(_ tool: Double?) -> Double { tool == nil ? icon * 2 : 124 * scale }
        // Four steps, play, tempo and the time
        let playback = 254 + (hasHours ? 127 : 95) * scale
        let single: [(editing: Double?, viewing: Double?)] = [(named, named), (named, nil), (tight, nil), (nil, nil)]
        if let fit = single.first(where: { edit($0.editing) + playback + view($0.viewing) + zoom(nil) <= room }) {
            let used = edit(fit.editing) + playback + view(fit.viewing) + zoom(nil)
            // Only the large preview, and both quick cuts with their names
            if !comparesColours, used + trims(fit.editing) > room, edit(named) + trims(named) + playback + (named + 3) * scale + zoom(nil) <= room {
                return BarPlan(editing: named * scale, viewing: named * scale, hasTrims: true, hasCompare: false)
            }
            return BarPlan(editing: fit.editing.map { $0 * scale }, viewing: fit.viewing.map { $0 * scale }, hasTrims: used + trims(fit.editing) <= room)
        }
        let upper: [(editing: Double?, zooming: Double?)] = [(named, named), (named, nil), (tight, nil), (nil, nil)]
        guard playback + view(nil) <= room, let fit = upper.first(where: { edit($0.editing) + zoom($0.zooming) <= room }) else { return BarPlan(rows: 2, hasTrims: true, scrolls: true) }
        return BarPlan(rows: 2, editing: fit.editing.map { $0 * scale }, viewing: playback + view(named) <= room ? named * scale : nil, zooming: fit.zooming.map { $0 * scale },
                       hasTrims: edit(fit.editing) + zoom(fit.zooming) + trims(fit.editing) <= room)
    }
}
