import Foundation

/// The same fonts as on the iPad. The window has loaded every file under its own name; a font that is missing is replaced by the closest one of ours.
final class FontLibraryManager: @unchecked Sendable {
    static let shared = FontLibraryManager()
    static let polishCharacters = "ąćęłńóśźżĄĆĘŁŃÓŚŹŻ"

    private static let bundled: [(name: String, file: String, hasItalic: Bool, category: FontCategory)] = [
        ("Cormorant Garamond", "CormorantGaramond", true, .serif), ("EB Garamond", "EBGaramond", true, .serif),
        ("Playfair Display", "PlayfairDisplay", true, .serif), ("Libre Baskerville", "LibreBaskerville", true, .serif),
        ("Instrument Serif", "InstrumentSerif", true, .serif), ("Fraunces", "Fraunces", true, .serif),
        ("Noto Serif", "NotoSerif", false, .serif), ("Vollkorn", "Vollkorn", true, .serif),
        ("Inter", "Inter", false, .sans), ("Plus Jakarta Sans", "PlusJakartaSans", false, .sans),
        ("DM Sans", "DMSans", false, .sans), ("Space Grotesk", "SpaceGrotesk", false, .sans),
        ("Noto Sans", "NotoSans", false, .sans), ("Caveat", "Caveat", false, .handwritten),
        ("JetBrains Mono", "JetBrainsMono", false, .mono), ("IBM Plex Mono", "IBMPlexMono", false, .mono),
    ]

    private var catalog: [FontEntry] = []
    private var measures: [URL: FontMeasures] = [:]
    /// Counts up whenever other letters may come out for the same name.
    private(set) var revision = 0

    private init() { reload() }

    var entries: [FontEntry] { catalog }

    func reload() {
        let folder = Bundle.main.url(forResource: "Fonts", withExtension: nil)
        var result = Self.bundled.map { font -> FontEntry in
            func existing(_ name: String) -> URL? { folder?.appendingPathComponent(name + ".ttf") }
            return FontEntry(id: font.name, category: font.category, file: existing(font.file), italicFile: font.hasItalic ? existing(font.file + "-Italic") : nil)
        }
        let userFiles = (try? FileManager.default.contentsOfDirectory(at: AppFolders.userFonts, includingPropertiesForKeys: nil)) ?? []
        var packed: [String: AssetPack.Font] = [:]
        for pack in PackLibrary.installed() { for font in pack.fonts { packed[pack.installedName(font.file)] = font } }
        for url in userFiles.sorted(by: { $0.lastPathComponent < $1.lastPathComponent }) {
            let known = packed[url.lastPathComponent]
            guard let name = known?.name ?? measures(url)?.name else { continue }
            if !result.contains(where: { $0.id == name }) { result.append(FontEntry(id: name, category: known.flatMap { FontCategory(rawValue: $0.category) } ?? .user, file: url)) }
        }
        catalog = result
        revision += 1
        CTFont.forgetWidths()
    }

    private func measures(_ file: URL) -> FontMeasures? {
        if let known = measures[file] { return known }
        guard let data = try? Data(contentsOf: file), let found = FontMeasures(data) else { return nil }
        measures[file] = found
        return found
    }

    /// Copies a .ttf/.otf into UserFonts. Returns the font name and missing Polish letters.
    func importFont(from source: URL) throws -> (name: String, missingPolish: String) {
        guard ["ttf", "otf"].contains(source.pathExtension.lowercased()), let found = (try? Data(contentsOf: source)).flatMap(FontMeasures.init) else { throw KadrError.fontNotReadable }
        let target = AppFolders.userFonts.appendingPathComponent(source.lastPathComponent)
        if target.path != source.path {
            if FileManager.default.fileExists(atPath: target.path) { try FileManager.default.removeItem(at: target) }
            try FileManager.default.copyItem(at: source, to: target)
        }
        measures[target] = nil
        reload()
        return (found.name ?? source.deletingPathExtension().lastPathComponent, Self.polishCharacters.filter { letter in !letter.unicodeScalars.allSatisfy(found.has) })
    }

    func font(_ id: String, weight: Double, italic: Bool, size: Double) -> CTFont {
        let entry = catalog.first { $0.id == id } ?? catalog.first { $0.id == Self.replacement(of: .sans) }
        let file = italic ? entry?.italicFile ?? entry?.file : entry?.file
        guard let file else { return CTFont(style: "sans-serif", size: size, measures: FontMeasures(), isSlanted: italic) }
        // The window calls a font by the name of its file.
        return CTFont(style: "\(Int(weight)) \"\(file.lastPathComponent)\"", size: size, measures: measures(file) ?? FontMeasures(), isSlanted: italic && entry?.italicFile == nil)
    }

    static func replacement(of category: FontCategory) -> String {
        switch category {
        case .serif: "Noto Serif"
        case .mono: "JetBrains Mono"
        case .handwritten: "Caveat"
        case .sans, .user: "Inter"
        }
    }
}
