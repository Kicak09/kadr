import Foundation

/// Unpacks packs into the folders that the app reads anyway: fonts, sounds, LUTs and styles.
enum PackLibrary {
    static func installed() -> [AssetPack] {
        let folders = (try? FileManager.default.contentsOfDirectory(at: AppFolders.packs, includingPropertiesForKeys: nil)) ?? []
        return folders.compactMap { try? AssetPack.decode(Data(contentsOf: $0.appendingPathComponent("pack.json"))) }
            .sorted { $0.name.localizedCompare($1.name) == .orderedAscending }
    }

    static func effectURL(_ file: String, of pack: AssetPack) -> URL {
        AppFolders.packs.appendingPathComponent(pack.id).appendingPathComponent(pack.installedName(file))
    }

    static func install(_ url: URL) throws -> AssetPack {
        let isScoped = url.startAccessingSecurityScopedResource()
        defer { if isScoped { url.stopAccessingSecurityScopedResource() } }
        let archive = try ZipArchive(Data(contentsOf: url, options: .mappedIfSafe))
        guard let manifest = try archive.contents(of: "pack.json") else { throw ZipArchive.Failure.notAnArchive }
        var pack = try AssetPack.decode(manifest)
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
        for graphic in pack.graphics { files.append((graphic.file, effectURL(graphic.file, of: pack))) }
        for table in Set(pack.looks.compactMap(\.look.lutFileName) + pack.styles.compactMap(\.look.lutFileName)) {
            files.append((table, AppFolders.luts.appendingPathComponent(pack.installedName(table))))
        }
        for file in files where !archive.names.contains(file.name) { throw AssetPack.Failure.invalid(file.name) }

        remove(pack.id)
        for file in files {
            guard let data = try archive.contents(of: file.name) else { continue }
            try FileManager.default.createDirectory(at: file.target.deletingLastPathComponent(), withIntermediateDirectories: true)
            try data.write(to: file.target, options: .atomic)
        }
        for index in pack.looks.indices { pack.looks[index].look.lutFileName = pack.looks[index].look.lutFileName.map(pack.installedName) }
        for index in pack.styles.indices {
            pack.styles[index].look.lutFileName = pack.styles[index].look.lutFileName.map(pack.installedName)
            pack.styles[index].id = pack.installedName(pack.styles[index].id)
        }
        let folder = AppFolders.packs.appendingPathComponent(pack.id)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try JSONEncoder().encode(pack).write(to: folder.appendingPathComponent("pack.json"), options: .atomic)
        return pack
    }

    /// Films that use something from the pack fall back to the system font, silence or no LUT.
    static func remove(_ id: String) {
        guard let pack = installed().first(where: { $0.id == id }) else { return }
        for font in pack.fonts { try? FileManager.default.removeItem(at: AppFolders.userFonts.appendingPathComponent(pack.installedName(font.file))) }
        for sound in pack.sounds { try? FileManager.default.removeItem(at: AppFolders.userAudio.appendingPathComponent(sound.kind).appendingPathComponent(pack.installedName(sound.file))) }
        for table in Set((pack.looks.map(\.look) + pack.styles.map(\.look)).compactMap(\.lutFileName)) { try? FileManager.default.removeItem(at: AppFolders.luts.appendingPathComponent(table)) }
        try? FileManager.default.removeItem(at: AppFolders.packs.appendingPathComponent(pack.id))
    }

    /// Colour table from Documents/LUT.
    static func lut(named name: String) -> CubeLUT? {
        try? CubeLUTParser.parse(SubtitleParser.decodeText(Data(contentsOf: AppFolders.luts.appendingPathComponent(name))))
    }
}
