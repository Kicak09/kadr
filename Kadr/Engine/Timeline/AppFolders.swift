import Foundation

/// Every folder the app writes to. Documents is visible in the Files app.
enum AppFolders {
    static let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    static let projects = make(documents, "Projects")
    static let media = make(documents, "Media")
    static let userFonts = make(documents, "UserFonts")
    static let userAudio = make(documents, "UserAudio")
    static let versions = make(FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0], "Versions")
    static let undo = make(FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0], "Undo")
    static let presets = make(documents, "Presets")
    static let luts = make(documents, "LUT")
    static let packs = make(documents, "Packs")
    /// Finished films: iPadOS empties the temporary folder whenever it likes, so they are kept with the documents.
    static let exports = make(documents, "Exports")
    /// Styles and scans on their way to the share sheet
    static let shared = make(FileManager.default.temporaryDirectory, "Shared")
    static let models = make(FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0], "WhisperKit")
    static let audioCache = make(FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0], "Audio")

    private static func make(_ base: URL, _ name: String) -> URL {
        let url = base.appendingPathComponent(name, isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    /// Copies a picked file into a folder and keeps the name readable.
    static func importFile(_ source: URL, to folder: URL) throws -> URL {
        let isScoped = source.startAccessingSecurityScopedResource()
        defer { if isScoped { source.stopAccessingSecurityScopedResource() } }
        let stem = source.deletingPathExtension().lastPathComponent
        let suffix = source.pathExtension
        let target = free(stem, suffix, in: folder)
        let size = Int64((try? FileManager.default.attributesOfItem(atPath: source.path))?[.size] as? Int ?? 0)
        guard hasRoom(for: source, size, in: folder) else { throw KadrError.noRoom(size) }
        do { try FileManager.default.copyItem(at: source, to: target) } catch {
            // Half a recording would look like a whole one.
            try? FileManager.default.removeItem(at: target)
            throw (error as? CocoaError)?.code == .fileWriteOutOfSpace ? KadrError.noRoom(size) : error
        }
        return target
    }

    /// Asked before minutes of copying from a card or a disk. On the iPad itself a copy shares its place with the original.
    private static func hasRoom(for source: URL, _ size: Int64, in folder: URL) -> Bool {
        #if canImport(Darwin)
        let (from, to) = (try? source.resourceValues(forKeys: [.volumeIdentifierKey]), try? folder.resourceValues(forKeys: [.volumeIdentifierKey, .volumeAvailableCapacityForImportantUsageKey]))
        guard let from = from?.volumeIdentifier, let here = to?.volumeIdentifier, !from.isEqual(here), let free = to?.volumeAvailableCapacityForImportantUsage, free > 0 else { return true }
        return free > size + 200_000_000
        #else
        return true
        #endif
    }

    /// A name that is not taken yet: film.mp4, film-2.mp4
    static func free(_ stem: String, _ suffix: String, in folder: URL) -> URL {
        var target = folder.appendingPathComponent(stem).appendingPathExtension(suffix)
        var counter = 2
        while FileManager.default.fileExists(atPath: target.path) {
            target = folder.appendingPathComponent("\(stem)-\(counter)").appendingPathExtension(suffix)
            counter += 1
        }
        return target
    }

    /// Safe file name from a project or preset title.
    static func fileName(_ title: String) -> String {
        let cleaned = title.components(separatedBy: CharacterSet(charactersIn: "/\\:?%*|\"<>\n\r")).joined(separator: "-")
            .trimmingCharacters(in: .whitespaces)
        return cleaned.isEmpty ? "Kadr" : String(cleaned.prefix(80))
    }
}

extension MediaItem {
    /// The file is gone, for example deleted in the Files app.
    var isMissing: Bool { !FileManager.default.fileExists(atPath: AppFolders.media.appendingPathComponent(fileName).path) }

    /// Without a recorder sound whose file is gone: the camera is heard until somebody shows where the file is.
    var playable: MediaItem {
        guard let sound = externalAudio, !FileManager.default.fileExists(atPath: AppFolders.media.appendingPathComponent(sound.fileName).path) else { return self }
        var item = self
        item.externalAudio = nil
        return item
    }
}

extension ProjectDocument {
    /// Titles of sounds whose files are gone
    var missingSounds: [String] {
        audioClips.filter { clip in AudioLibraryManager.url(for: clip.asset).map { !FileManager.default.fileExists(atPath: $0.path) } ?? true }.map(\.asset.title)
    }

    /// Recordings, pictures and recorder sounds of the film whose files are gone
    var missingMedia: [NeededFile] {
        neededFiles.filter { !FileManager.default.fileExists(atPath: AppFolders.media.appendingPathComponent($0.name).path) }
    }

    var playable: ProjectDocument {
        var film = self
        film.media = media.mapValues(\.playable)
        return film
    }
}
