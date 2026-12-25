import Foundation

/// A set of looks, styles, fonts, sounds and light effects in one .kadrpack file.
struct AssetPack: Codable, Sendable, Equatable, Identifiable {
    static let fileExtension = "kadrpack"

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
    }

    /// Transparent picture: arrow, label, frame of a word.
    struct Graphic: Codable, Sendable, Equatable, Identifiable {
        var id: String
        var name: String
        var file: String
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
            // An installed pack is already complete and names no base.
            let base = item["base"] as? String ?? EditingRecipePreset.igMinimal.id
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
        (root["looks"], root["styles"]) = (looks, styles)
        for key in ["fonts", "sounds", "effects", "graphics"] where root[key] == nil { root[key] = [Any]() }
        let pack = try JSONDecoder().decode(AssetPack.self, from: JSONSerialization.data(withJSONObject: root))
        guard !pack.id.isEmpty, pack.id.count <= 40, pack.id.allSatisfy({ $0.isASCII && ($0.isLowercase || $0.isNumber || $0 == "-") }) else { throw Failure.invalid("id") }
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
