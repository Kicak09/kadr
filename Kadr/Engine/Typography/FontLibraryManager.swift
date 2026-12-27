import CoreText
import Foundation
import UIKit

struct FontEntry: Sendable, Equatable, Identifiable {
    /// Family name, also the value stored in projects.
    var id: String
    var category: FontCategory
    var file: URL?
    var italicFile: URL?
}

/// Bundled OFL fonts, imported fonts, and a system fallback for anything that is missing.
/// Fonts load straight from their files, so a wrong PostScript name can never cause a crash.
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

    private struct Key: Hashable {
        var id: String
        var weight: Int
        var italic: Bool
        var size: Int
    }

    private let lock = NSLock()
    private var catalog: [FontEntry] = []
    private var descriptors: [URL: CTFontDescriptor] = [:]
    private var cache: [Key: CTFont] = [:]

    private init() { reload() }

    var entries: [FontEntry] { lock.withLock { catalog } }

    /// Another number means that a name may stand for another font now.
    var revision: Int { lock.withLock { changes } }
    private var changes = 0

    func reload() {
        let folder = Bundle.main.url(forResource: "Fonts", withExtension: nil)
        var result = Self.bundled.map { font -> FontEntry in
            func existing(_ name: String) -> URL? {
                guard let url = folder?.appendingPathComponent(name + ".ttf"), FileManager.default.fileExists(atPath: url.path) else { return nil }
                return url
            }
            return FontEntry(id: font.name, category: font.category, file: existing(font.file),
                             italicFile: font.hasItalic ? existing(font.file + "-Italic") : nil)
        }
        let userFiles = (try? FileManager.default.contentsOfDirectory(at: AppFolders.userFonts, includingPropertiesForKeys: nil)) ?? []
        var packed: [String: AssetPack.Font] = [:]
        for pack in PackLibrary.installed() { for font in pack.fonts { packed[pack.installedName(font.file)] = font } }
        for url in userFiles.sorted(by: { $0.lastPathComponent < $1.lastPathComponent }) {
            guard let descriptor = Self.loadDescriptor(url) else { continue }
            // Makes the font available to SwiftUI pickers too. "Already registered" is not a problem.
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
            let known = packed[url.lastPathComponent]
            let name = known?.name ?? Self.displayName(descriptor) ?? url.deletingPathExtension().lastPathComponent
            if !result.contains(where: { $0.id == name }) { result.append(FontEntry(id: name, category: known.flatMap { FontCategory(rawValue: $0.category) } ?? .user, file: url)) }
        }
        lock.withLock {
            catalog = result
            cache.removeAll()
            changes += 1
        }
    }

    /// Copies a .ttf/.otf into Documents/UserFonts. Returns the font name and missing Polish letters.
    func importFont(from source: URL) throws -> (name: String, missingPolish: String) {
        let isScoped = source.startAccessingSecurityScopedResource()
        defer { if isScoped { source.stopAccessingSecurityScopedResource() } }
        guard ["ttf", "otf"].contains(source.pathExtension.lowercased()), let descriptor = Self.loadDescriptor(source) else {
            throw KadrError.fontNotReadable
        }
        let target = AppFolders.userFonts.appendingPathComponent(source.lastPathComponent)
        if target.standardizedFileURL != source.standardizedFileURL {
            if FileManager.default.fileExists(atPath: target.path) { try FileManager.default.removeItem(at: target) }
            try FileManager.default.copyItem(at: source, to: target)
        }
        lock.withLock { descriptors[target] = nil }
        reload()
        let font = CTFontCreateWithFontDescriptor(descriptor, 20, nil)
        let missing = Self.polishCharacters.filter { character in
            var units = Array(String(character).utf16)
            var glyphs = [CGGlyph](repeating: 0, count: units.count)
            return !CTFontGetGlyphsForCharacters(font, &units, &glyphs, units.count)
        }
        return (Self.displayName(descriptor) ?? source.deletingPathExtension().lastPathComponent, missing)
    }

    /// Never fails: a missing font becomes SF Pro, New York or SF Mono.
    func font(_ id: String, weight: Double, italic: Bool, size: Double) -> CTFont {
        let key = Key(id: id, weight: Int(weight), italic: italic, size: Int((size * 4).rounded()))
        lock.lock()
        defer { lock.unlock() }
        if let font = cache[key] { return font }
        let font = makeFont(id, weight: weight, italic: italic, size: CGFloat(size))
        if cache.count > 200 { cache.removeAll() }
        cache[key] = font
        return font
    }

    private func makeFont(_ id: String, weight: Double, italic: Bool, size: CGFloat) -> CTFont {
        let entry = catalog.first { $0.id == id }
        let file = italic ? entry?.italicFile ?? entry?.file : entry?.file
        guard let entry, let file, let descriptor = descriptors[file] ?? Self.loadDescriptor(file) else {
            return Self.systemFont(category: entry?.category ?? .sans, weight: weight, italic: italic, size: size)
        }
        descriptors[file] = descriptor
        // 'wght' axis. Static fonts ignore the attribute, variable ones clamp it to their range.
        let variation = [NSNumber(value: 0x7767_6874): NSNumber(value: weight)] as CFDictionary
        let weighted = CTFontDescriptorCreateCopyWithAttributes(descriptor, [kCTFontVariationAttribute: variation] as CFDictionary)
        if italic, entry.italicFile == nil {
            // No drawn italic: a light slant.
            var slant = CGAffineTransform(a: 1, b: 0, c: 0.2, d: 1, tx: 0, ty: 0)
            return CTFontCreateWithFontDescriptor(weighted, size, &slant)
        }
        return CTFontCreateWithFontDescriptor(weighted, size, nil)
    }

    private static func loadDescriptor(_ url: URL) -> CTFontDescriptor? {
        (CTFontManagerCreateFontDescriptorsFromURL(url as CFURL) as? [CTFontDescriptor])?.first
    }

    private static func displayName(_ descriptor: CTFontDescriptor) -> String? {
        CTFontDescriptorCopyAttribute(descriptor, kCTFontDisplayNameAttribute) as? String
    }

    private static func systemFont(category: FontCategory, weight: Double, italic: Bool, size: CGFloat) -> CTFont {
        let uiWeight: UIFont.Weight = switch weight {
        case ..<350: .light
        case ..<450: .regular
        case ..<550: .medium
        case ..<650: .semibold
        default: .bold
        }
        let design: UIFontDescriptor.SystemDesign = switch category {
        case .serif: .serif
        case .mono: .monospaced
        case .handwritten: .rounded
        case .sans, .user: .default
        }
        let base = UIFont.systemFont(ofSize: size, weight: uiWeight).fontDescriptor
        var descriptor = base.withDesign(design) ?? base
        if italic { descriptor = descriptor.withSymbolicTraits(descriptor.symbolicTraits.union(.traitItalic)) ?? descriptor }
        return UIFont(descriptor: descriptor, size: size) as CTFont
    }
}
