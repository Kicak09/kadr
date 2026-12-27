import Foundation

/// Fonts, colour tables and sounds: what a film does not copy but looks up by name every time it is shown.
struct PackNeeds: Sendable, Equatable {
    /// Name of the film, style or pack that needs it
    var name = ""
    var fonts: Set<String> = []
    var tables: Set<String> = []
    var sounds: Set<String> = []
    var isEmpty: Bool { fonts.isEmpty && tables.isEmpty && sounds.isEmpty }

    func shared(with other: PackNeeds) -> PackNeeds {
        PackNeeds(name: name, fonts: fonts.intersection(other.fonts), tables: tables.intersection(other.tables), sounds: sounds.intersection(other.sounds))
    }
}

extension PackNeeds {
    /// Reads a saved film, style or pack. Looks at the plain JSON, so that nothing is forgotten: hidden scenes, single shots, copies of templates.
    init?(json data: Data) {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        name = root["name"] as? String ?? ""
        collect(root)
    }

    /// Of something that is not on disk yet
    init?(of value: some Encodable) {
        guard let data = try? JSONEncoder().encode(value) else { return nil }
        self.init(json: data)
    }

    private mutating func collect(_ value: Any) {
        if let list = value as? [Any] { list.forEach { collect($0) } }
        guard let object = value as? [String: Any] else { return }
        for (key, value) in object {
            switch (key, value) {
            // A chart calls it only "font".
            case ("fontID", let font as String), ("accentFontID", let font as String), ("font", let font as String): fonts.insert(font)
            case ("lutFileName", let table as String): tables.insert(table)
            case ("path", let path as String): if object["origin"] as? String == AudioAssetRef.Origin.user.rawValue { sounds.insert(path) }
            default: collect(value)
            }
        }
    }
}
