import Foundation

/// Unpacks packs into the folders that the app reads anyway: fonts, sounds, LUTs and styles.
enum PackLibrary {
    /// The descriptions of all packs. The library, the fonts and the sounds ask for them one after another, but the files are read once.
    private final class Shelf: @unchecked Sendable {
        private let lock = NSRecursiveLock()
        private var packs: [AssetPack]?
        /// How many descriptions have been read from the disk
        private var reads = 0

        func all() -> [AssetPack] {
            lock.withLock {
                if let packs { return packs }
                let folders = (try? FileManager.default.contentsOfDirectory(at: AppFolders.packs, includingPropertiesForKeys: nil)) ?? []
                let list = folders.compactMap { try? AssetPack.decode(Data(contentsOf: $0.appendingPathComponent("pack.json"))) }
                    .sorted { $0.name.localizedCompare($1.name) == .orderedAscending }
                reads += folders.count
                packs = list
                return list
            }
        }

        func count() -> Int { lock.withLock { reads } }

        /// Nobody reads the packs while one of them is being replaced.
        func change<Value>(_ work: () throws -> Value) rethrows -> Value {
            try lock.withLock {
                defer { packs = nil }
                return try work()
            }
        }
    }

    private static let shelf = Shelf()
    static var readDescriptions: Int { shelf.count() }

    static func installed() -> [AssetPack] { shelf.all() }

    static func effectURL(_ file: String, of pack: AssetPack) -> URL {
        AppFolders.packs.appendingPathComponent(pack.id).appendingPathComponent(pack.installedName(file))
    }

    /// The packs that come with the app, by their id
    static let bundled: [String: URL] = {
        let files = Bundle.main.urls(forResourcesWithExtension: AssetPack.fileExtension, subdirectory: nil)?.map { $0 as URL } ?? []
        return Dictionary(files.map { ($0.deletingPathExtension().lastPathComponent, $0) }, uniquingKeysWith: { first, _ in first })
    }()

    /// Everything saved on this iPad that may look something up in a pack: films, styles and the pack "Moje".
    /// - Parameters:
    ///   - withCopies: also the copies of earlier days
    ///   - withOwn: also the pack "Moje"
    /// - Returns: `isWhole` is `false` when one of the files cannot be read
    static func savedWork(withCopies: Bool, withOwn: Bool = true) -> (list: [PackNeeds], isWhole: Bool) {
        func files(_ folder: URL) -> [URL] { (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [] }
        var all = files(AppFolders.projects).filter { $0.pathExtension == "json" } + files(AppFolders.presets).filter { $0.pathExtension == EditingRecipePreset.fileExtension }
        if withCopies { all += files(AppFolders.versions).flatMap(files).filter { $0.pathExtension == "json" } }
        let own = AppFolders.packs.appendingPathComponent(ownID).appendingPathComponent("pack.json")
        if withOwn, FileManager.default.fileExists(atPath: own.path) { all.append(own) }
        let list = all.compactMap { file in autoreleasepool { (try? Data(contentsOf: file)).flatMap(PackNeeds.init(json:)) } }
        return (list, list.count == all.count)
    }

    private static let licenceEnding = ".OFL.txt"

    /// Licences of the fonts in the packs: of those that come with the app and of those that were added
    static func fontLicences() -> [(font: String, text: String)] {
        var texts: [String: String] = [:]
        func add(_ name: String, _ data: Data?) { if let data { texts[(name as NSString).lastPathComponent.replacingOccurrences(of: licenceEnding, with: "")] = String(decoding: data, as: UTF8.self) } }
        for url in bundled.values {
            guard let archive = try? ZipArchive(Data(contentsOf: url, options: .mappedIfSafe)) else { continue }
            for name in archive.names where name.hasSuffix(licenceEnding) { add(name, try? archive.contents(of: name)) }
        }
        for pack in installed() where bundled[pack.id] == nil {
            let files = (try? FileManager.default.contentsOfDirectory(at: AppFolders.packs.appendingPathComponent(pack.id), includingPropertiesForKeys: nil)) ?? []
            for file in files where file.lastPathComponent.hasSuffix(licenceEnding) { add(file.lastPathComponent, try? Data(contentsOf: file)) }
        }
        return texts.sorted { $0.key < $1.key }.map { (font: $0.key, text: $0.value) }
    }

    /// Only the description, without unpacking anything
    static func manifest(of url: URL) throws -> AssetPack {
        guard let data = try ZipArchive(Data(contentsOf: url, options: .mappedIfSafe)).contents(of: "pack.json") else { throw ZipArchive.Failure.notAnArchive }
        return try AssetPack.decode(data)
    }

    static func install(_ url: URL) throws -> AssetPack {
        let isScoped = url.startAccessingSecurityScopedResource()
        defer { if isScoped { url.stopAccessingSecurityScopedResource() } }
        let archive = try ZipArchive(Data(contentsOf: url, options: .mappedIfSafe))
        guard let manifest = try archive.contents(of: "pack.json") else { throw ZipArchive.Failure.notAnArchive }
        var pack = try AssetPack.decode(manifest)
        // What the user has saved is never replaced by a file from somewhere else.
        if pack.id == ownID { pack.id = "zestaw-" + ownID }
        // Everything is checked before the first file is written.
        var files: [(name: String, target: URL)] = []
        for font in pack.fonts { files.append((font.file, AppFolders.userFonts.appendingPathComponent(pack.installedName(font.file)))) }
        for sound in pack.sounds {
            guard let lane = AudioLane(rawValue: sound.kind) else { throw AssetPack.Failure.invalid(sound.kind) }
            files.append((sound.file, AppFolders.userAudio.appendingPathComponent(lane.rawValue).appendingPathComponent(pack.installedName(sound.file))))
        }
        for effect in pack.effects {
            files.append((effect.file, effectURL(effect.file, of: pack)))
            files.append((effect.picture, effectURL(effect.picture, of: pack)))
        }
        for file in pack.graphics.flatMap(\.files) { files.append((file, effectURL(file, of: pack))) }
        for table in Set(pack.looks.compactMap(\.look.lutFileName) + pack.styles.compactMap(\.look.lutFileName)) {
            files.append((table, AppFolders.luts.appendingPathComponent(pack.installedName(table))))
        }
        let names = Set(archive.names)
        for file in files where !names.contains(file.name) { throw AssetPack.Failure.invalid(file.name) }

        // The fonts keep their licences.
        for name in archive.names where name.hasSuffix(licenceEnding) { files.append((name, AppFolders.packs.appendingPathComponent(pack.id).appendingPathComponent((name as NSString).lastPathComponent))) }

        // Unpacked next to the old version first: a full disk must not leave the user with neither.
        let waiting = FileManager.default.temporaryDirectory.appendingPathComponent("pack-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: waiting, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: waiting) }
        for (index, file) in files.enumerated() {
            if let data = try archive.contents(of: file.name) { try data.write(to: waiting.appendingPathComponent("\(index)")) }
        }
        for index in pack.looks.indices { pack.looks[index].look.lutFileName = pack.looks[index].look.lutFileName.map(pack.installedName) }
        for index in pack.styles.indices {
            pack.styles[index].look.lutFileName = pack.styles[index].look.lutFileName.map(pack.installedName)
            pack.styles[index].id = pack.installedName(pack.styles[index].id)
        }
        let ready = pack
        return try shelf.change {
            remove(ready.id)
            for (index, file) in files.enumerated() {
                try FileManager.default.createDirectory(at: file.target.deletingLastPathComponent(), withIntermediateDirectories: true)
                try? FileManager.default.removeItem(at: file.target)
                try FileManager.default.moveItem(at: waiting.appendingPathComponent("\(index)"), to: file.target)
            }
            let folder = AppFolders.packs.appendingPathComponent(ready.id)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try JSONEncoder().encode(ready).write(to: folder.appendingPathComponent("pack.json"), options: .atomic)
            return ready
        }
    }

    /// Films that use something from the pack fall back to the system font, silence or no LUT.
    static func remove(_ id: String) {
        shelf.change {
            guard let pack = installed().first(where: { $0.id == id }) else { return }
            for font in pack.fonts { try? FileManager.default.removeItem(at: AppFolders.userFonts.appendingPathComponent(pack.installedName(font.file))) }
            for sound in pack.sounds { try? FileManager.default.removeItem(at: AppFolders.userAudio.appendingPathComponent(sound.kind).appendingPathComponent(pack.installedName(sound.file))) }
            for table in Set((pack.looks.map(\.look) + pack.styles.map(\.look)).compactMap(\.lutFileName)) { try? FileManager.default.removeItem(at: AppFolders.luts.appendingPathComponent(table)) }
            try? FileManager.default.removeItem(at: AppFolders.packs.appendingPathComponent(pack.id))
        }
    }

    /// Everything the user has saved, kept as a pack of its own that can be edited and shared.
    static let ownID = AssetPack.ownID

    static func updateOwn(_ change: (inout AssetPack) throws -> Void) throws {
        try shelf.change {
            let file = AppFolders.packs.appendingPathComponent(ownID).appendingPathComponent("pack.json")
            // A damaged file still holds everything that was saved: an empty pack must not take its place.
            var pack = FileManager.default.fileExists(atPath: file.path) ? try AssetPack.decode(Data(contentsOf: file))
                : AssetPack(id: ownID, name: L.Packs.own, version: 0, about: L.Packs.ownAbout, looks: [], styles: [], fonts: [], sounds: [], effects: [], titles: [], graphics: [])
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try change(&pack)
            pack.version += 1
            try JSONEncoder().encode(pack).write(to: file, options: .atomic)
        }
    }

    /// One file with the saved elements, the user's styles and the fonts they need.
    /// - Parameter removed: graphics that the user has taken out of the library
    static func exportOwn(styles: [EditingRecipePreset], without removed: Set<String>) throws -> URL {
        guard var pack = installed().first(where: { $0.id == ownID }) ?? (styles.isEmpty ? nil : AssetPack(id: ownID, name: L.Packs.own, version: 1, about: L.Packs.ownAbout, looks: [], styles: [], fonts: [], sounds: [], effects: [], titles: [], graphics: [])) else { throw AssetPack.Failure.invalid(ownID) }
        pack.graphics.removeAll { removed.contains(AssetPack.key($0.id, in: ownID)) }
        var files: [(name: String, data: Data)] = []
        for graphic in pack.graphics { files.append((graphic.file, try Data(contentsOf: effectURL(graphic.file, of: pack)))) }
        pack.styles = styles
        func packed(_ look: inout LookParameters) {
            guard let name = look.lutFileName else { return }
            guard let table = try? Data(contentsOf: AppFolders.luts.appendingPathComponent(name)) else { look.lutFileName = nil; return }
            look.lutFileName = "luts/\(name)"
            if !files.contains(where: { $0.name == "luts/\(name)" }) { files.append(("luts/\(name)", table)) }
        }
        for index in pack.looks.indices { packed(&pack.looks[index].look) }
        for index in pack.templates.indices where pack.templates[index].recipe != nil {
            // The table is found again only when a saved look brings it along.
            pack.templates[index].recipe?.look.lutFileName = nil
        }
        for index in pack.styles.indices { packed(&pack.styles[index].look) }
        let used = PackNeeds(of: pack)?.fonts ?? []
        pack.fonts = []
        for font in FontLibraryManager.shared.entries where used.contains(font.id) {
            // Fonts of the app itself are on every device.
            guard let url = font.file, url.path.hasPrefix(AppFolders.userFonts.path), let data = try? Data(contentsOf: url) else { continue }
            pack.fonts.append(AssetPack.Font(file: "fonts/\(url.lastPathComponent)", name: font.id, category: font.category.rawValue))
            files.append(("fonts/\(url.lastPathComponent)", data))
        }
        // A new name, so that opening the file never replaces what somebody else has saved.
        pack.id = "zestaw-\(UUID().uuidString.lowercased().prefix(8))"
        files.insert(("pack.json", try JSONEncoder().encode(pack)), at: 0)
        let url = AppFolders.exports.appendingPathComponent("Moje").appendingPathExtension(AssetPack.fileExtension)
        try ZipWriter.archive(files).write(to: url, options: .atomic)
        return url
    }

    /// Colour table from Documents/LUT.
    static func lut(named name: String) -> CubeLUT? {
        try? CubeLUTParser.parse(SubtitleParser.decodeText(Data(contentsOf: AppFolders.luts.appendingPathComponent(name))))
    }
}

/// Colour tables of single shots. Read once, not at every change of the film.
final class LUTCache: @unchecked Sendable {
    static let shared = LUTCache()
    private let lock = NSLock()
    private var tables: [String: (date: Date?, lut: CubeLUT?)] = [:]

    func table(_ name: String) -> CubeLUT? {
        let path = AppFolders.luts.appendingPathComponent(name).path
        let date = (try? FileManager.default.attributesOfItem(atPath: path))?[.modificationDate] as? Date
        lock.lock()
        defer { lock.unlock() }
        if let known = tables[name], known.date == date { return known.lut }
        let lut = PackLibrary.lut(named: name)
        tables[name] = (date, lut)
        return lut
    }
}
