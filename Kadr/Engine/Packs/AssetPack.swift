import Foundation

/// A set of looks, styles, fonts, sounds and light effects in one .kadrpack file.
struct AssetPack: Codable, Sendable, Equatable, Identifiable {
    static let fileExtension = "kadrpack"
    /// The pack of everything the user has saved
    static let ownID = "moje"
    /// Up to this version all packs came with the app. Some are extra files now, and those are newer.
    static let lastSharedVersion = 8

    /// Name of a graphic beyond its pack
    static func key(_ graphic: String, in pack: String) -> String { "\(pack)/\(graphic)" }

    /// Whether a pack of the app has to be unpacked.
    /// - Parameters:
    ///   - installed: versions of the packs on this iPad
    ///   - offered: packs the app has unpacked before; when one of them is gone, somebody deleted it
    func isWanted(installed: [String: Int], offered: Set<String>) -> Bool {
        if let present = installed[id] { return present < version }
        return !offered.contains(id)
    }

    /// Whether a pack that is no longer part of the app may go by itself: only the copy that came with the app, and only when nothing needs it.
    /// - Parameter work: every film, style and own template; `nil` when one of them cannot be read
    func mayRetire(offered: Set<String>, others: [AssetPack], work: [PackNeeds]?) -> Bool {
        guard version <= Self.lastSharedVersion, offered.contains(id), let work else { return false }
        let own = provides(besides: others)
        return work.allSatisfy { $0.shared(with: own).isEmpty }
    }

    /// What films lose without this pack. Pictures and light effects are copied into every film, so they are not among it.
    func provides(besides others: [AssetPack]) -> PackNeeds {
        PackNeeds(fonts: Set(fonts.map(\.name)).subtracting(others.flatMap(\.fonts).map(\.name)),
                  tables: Set((looks.map(\.look) + styles.map(\.look)).compactMap(\.lutFileName)),
                  sounds: Set(sounds.map { $0.kind + "/" + installedName($0.file) }))
    }

    /// The same pack without the graphics that the user has taken out of the library. Films and templates still find them.
    func hiding(_ removed: Set<String>) -> AssetPack {
        var pack = self
        for index in graphics.indices { pack.graphics[index].isRemoved = removed.contains(Self.key(graphics[index].id, in: id)) ? true : nil }
        return pack
    }

    struct Look: Codable, Sendable, Equatable, Identifiable {
        var id: String
        var name: String
        var look: LookParameters
    }

    struct Font: Codable, Sendable, Equatable {
        var file: String
        var name: String
        var category: String
    }

    struct Sound: Codable, Sendable, Equatable {
        var file: String
        var title: String
        /// ambient, music or sfx
        var kind: String
        var category: String
        var mood: String?
        var license: String
        var author: String?
        var source: String?
    }

    /// Light on black, laid over the film.
    struct Effect: Codable, Sendable, Equatable, Identifiable {
        var id: String
        var name: String
        var file: String
        var picture: String
    }

    /// A text ready to be put into the film and rewritten.
    struct Title: Codable, Sendable, Equatable, Identifiable {
        var id: String
        var name: String
        var text: String
        var style: CaptionStyle
        var rotation: Double?
        var loop: ElementLoop?
        var countsUp: Bool?
        var motionLength: Double?
        /// Words that also find it
        var tags: [String]?
    }

    /// Transparent picture: arrow, label, frame of a word.
    struct Graphic: Codable, Sendable, Equatable, Identifiable {
        var id: String
        var name: String
        var file: String
        var animation: ElementAnimation?
        /// What the object itself does
        var object: ObjectMotion?
        /// Values that the app draws; the file only gives proportion and colours.
        var chart: ChartSpec?
        /// Group in the list of all graphics
        var category: String?
        /// Several colours that belong together; not matched to the film by itself
        var isColorful: Bool?
        var tags: [String]?
        /// Width as a fraction of the canvas and distance from the usual place
        var scale: Double?
        var x: Double?
        var y: Double?
        /// Stands from the first to the last second
        var isWholeFilm: Bool?
        /// Fills the picture: frames, dimmed edges
        var isFullscreen: Bool?
        /// Saved from a film with everything the user has set: place, crop, colour, movement
        var template: OverlayClip?
        /// Belongs to a film template only
        var isHidden: Bool?
        /// Taken out of the library by the user. Set when packs are read, never written into one.
        var isRemoved: Bool?
        /// Name of the style in which it is drawn, to find others that go with it
        var look: String?
        /// Words that are written on it
        var text: PlateText?
        /// The film behind it is blurred, as behind real frosted glass
        var isFrosted: Bool?
        /// Degrees by which it lies askew, words included
        var turn: Double?
        /// Drawn for other formats of the film, and with dark lines for a bright one
        var forms: [Form]?

        struct Form: Codable, Sendable, Equatable {
            /// Width by height of the film it is made for
            var ratio: Double
            var isDark: Bool?
            /// What is left out is the same as in the usual form.
            var file: String?
            var scale: Double?
            var x: Double?
            var y: Double?
            var text: PlateText?
        }

        /// Ratio for which the graphic itself is drawn
        static let usualRatio = 16.0 / 9

        /// The form that suits the film best
        func fitted(to ratio: Double, isDark: Bool = false) -> Graphic {
            func distance(_ form: Double) -> Double { abs(log(form / ratio)) }
            let own = (forms ?? []).filter { ($0.isDark ?? false) == isDark }
            guard let best = own.min(by: { distance($0.ratio) < distance($1.ratio) }), isDark || distance(best.ratio) < distance(Self.usualRatio) else { return self }
            var graphic = self
            graphic.file = best.file ?? file
            graphic.scale = best.scale ?? scale
            graphic.x = best.x ?? x
            graphic.y = best.y ?? y
            graphic.text = best.text ?? text
            return graphic
        }

        var hasDarkForm: Bool { forms?.contains { $0.isDark == true } ?? false }
        /// Every picture that belongs to it
        var files: [String] { [file] + Set((forms ?? []).compactMap(\.file)).subtracting([file]).sorted() }
    }

    var id: String
    var name: String
    var version: Int
    var about: String
    var looks: [Look]
    var styles: [EditingRecipePreset]
    var fonts: [Font]
    var sounds: [Sound]
    var effects: [Effect]
    var titles: [Title]
    var graphics: [Graphic]
    var templates: [FilmTemplate] = []
    var visibleGraphics: [Graphic] { graphics.filter { $0.isHidden != true && $0.isRemoved != true } }

    /// Every file is named after its pack, so packs never overwrite each other or the user's own files.
    func installedName(_ file: String) -> String { id + "-" + (file.split(separator: "/").last.map(String.init) ?? file) }

    enum Failure: Error { case invalid(String) }

    /// Values that a pack leaves out come from the neutral look or from the named built-in style,
    /// so older packs stay valid when the app learns new settings.
    static func decode(_ data: Data) throws -> AssetPack {
        guard var root = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { throw Failure.invalid("root") }
        let neutral = try object(LookParameters.neutral)
        func list(_ key: String) -> [[String: Any]] { root[key] as? [[String: Any]] ?? [] }
        let looks = list("looks").map { item in
            var item = item
            item["look"] = merged(neutral, item["look"] as? [String: Any] ?? [:])
            return item
        }
        let styles = try list("styles").map { item -> [String: Any] in
            // An installed pack is already complete, and what it leaves out is meant to be empty.
            guard let base = item["base"] as? String else { return item }
            guard let base = EditingRecipePreset.builtIn.first(where: { $0.id == base }) else { throw Failure.invalid("base") }
            var style = merged(try object(base), item)
            style["base"] = nil
            style["isBuiltIn"] = false
            return style
        }
        let plain = try object(CaptionStyle())
        root["titles"] = list("titles").map { item in
            var item = item
            item["style"] = merged(plain, item["style"] as? [String: Any] ?? [:])
            return item
        }
        root["graphics"] = list("graphics").map { item in
            func complete(_ part: [String: Any]) -> [String: Any] {
                guard var words = part["text"] as? [String: Any] else { return part }
                words["style"] = merged(plain, words["style"] as? [String: Any] ?? [:])
                return part.merging(["text": words]) { $1 }
            }
            var item = complete(item)
            // Other forms bring words of their own.
            if let forms = item["forms"] as? [[String: Any]] { item["forms"] = forms.map(complete) }
            return item
        }
        (root["looks"], root["styles"]) = (looks, styles)
        for key in ["fonts", "sounds", "effects", "graphics", "templates"] where root[key] == nil { root[key] = [Any]() }
        let pack = try JSONDecoder().decode(AssetPack.self, from: JSONSerialization.data(withJSONObject: root))
        guard !pack.id.isEmpty, pack.id.count <= 40, pack.id.allSatisfy({ $0.isASCII && ($0.isLowercase || $0.isNumber || $0 == "-" || $0 == "_") }) else { throw Failure.invalid("id") }
        return pack
    }

    private static func object(_ value: some Encodable) throws -> [String: Any] {
        try JSONSerialization.jsonObject(with: JSONEncoder().encode(value)) as? [String: Any] ?? [:]
    }

    private static func merged(_ base: [String: Any], _ changes: [String: Any]) -> [String: Any] {
        base.merging(changes) { old, new in
            if let old = old as? [String: Any], let new = new as? [String: Any] { return merged(old, new) }
            return new
        }
    }
}
