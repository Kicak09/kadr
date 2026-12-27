import Foundation

/// A whole film in one file: cuts, texts, recordings, sounds, fonts and colour tables.
/// The recordings are copied piece by piece, so a film of many gigabytes does not have to fit into memory.
enum FilmArchive {
    static let fileExtension = "kadrfilm"
    private static let magic = Data("KADRFILM1\n".utf8)
    private static let piece = 4 << 20

    enum Failure: Error { case notAFilm, damaged }

    struct Entry: Codable, Sendable, Equatable {
        /// Name of the folder in the documents of Kadr
        var folder: String
        var name: String
        var size: Int
    }

    private struct Contents: Codable {
        var film: ProjectDocument
        var files: [Entry]
    }

    /// Files a film needs besides what every Kadr brings along
    static func files(of film: ProjectDocument, fonts: [URL]) -> [(entry: Entry, url: URL)] {
        var found: [(entry: Entry, url: URL)] = []
        func add(_ folder: String, _ name: String, _ url: URL) {
            guard !found.contains(where: { $0.entry.folder == folder && $0.entry.name == name }),
                  let size = (try? FileManager.default.attributesOfItem(atPath: url.path))?[.size] as? Int else { return }
            found.append((Entry(folder: folder, name: name, size: size), url))
        }
        for name in film.usedFileNames.sorted() { add("Media", name, AppFolders.media.appendingPathComponent(name)) }
        for sound in film.ownSounds { add("UserAudio", sound.path, AppFolders.userAudio.appendingPathComponent(sound.path)) }
        for name in film.lookTables { add("LUT", name, AppFolders.luts.appendingPathComponent(name)) }
        for url in fonts { add("UserFonts", url.lastPathComponent, url) }
        return found
    }

    /// - Parameter progress: 0...1
    static func write(_ film: ProjectDocument, fonts: [URL], to url: URL, progress: (Double) -> Void = { _ in }) throws {
        let files = files(of: film, fonts: fonts)
        let head = try JSONEncoder().encode(Contents(film: film, files: files.map(\.entry)))
        guard FileManager.default.createFile(atPath: url.path, contents: nil) else { throw CocoaError(.fileWriteNoPermission) }
        do {
            let target = try FileHandle(forWritingTo: url)
            defer { try? target.close() }
            try target.write(contentsOf: magic)
            try target.write(contentsOf: Data((0..<8).map { UInt8(truncatingIfNeeded: head.count >> (8 * $0)) }))
            try target.write(contentsOf: head)
            let total = Double(max(1, files.reduce(0) { $0 + $1.entry.size }))
            var done = 0
            for (entry, source) in files {
                let handle = try FileHandle(forReadingFrom: source)
                defer { try? handle.close() }
                try copy(entry.size, from: handle, to: target) { done += $0; progress(Double(done) / total) }
            }
        } catch {
            try? FileManager.default.removeItem(at: url)
            throw error
        }
    }

    /// Puts the files into their folders and returns the film as a new one. Files that are already here are used again.
    static func read(_ url: URL, progress: (Double) -> Void = { _ in }) throws -> ProjectDocument {
        let source = try FileHandle(forReadingFrom: url)
        defer { try? source.close() }
        guard let start = try source.read(upToCount: magic.count), start == magic, let digits = try source.read(upToCount: 8), digits.count == 8 else { throw Failure.notAFilm }
        let length = digits.enumerated().reduce(0) { $0 | Int($1.element) << (8 * $1.offset) }
        guard length > 0, length < 1 << 30, let head = try source.read(upToCount: length), head.count == length else { throw Failure.damaged }
        var contents = try JSONDecoder().decode(Contents.self, from: head)
        let total = Double(max(1, contents.files.reduce(0) { $0 + max(0, $1.size) }))
        var done = 0
        var made: [URL] = []
        do {
            for file in contents.files {
                // Only names, never a way out of the folder.
                guard let folder = folder(file.folder), file.size >= 0, !file.name.isEmpty, !file.name.split(separator: "/").contains("..") else { throw Failure.damaged }
                let wanted = folder.appendingPathComponent(file.name)
                let known = (try? FileManager.default.attributesOfItem(atPath: wanted.path))?[.size] as? Int
                if known == file.size {
                    try source.seek(toOffset: source.offset() + UInt64(file.size))
                    done += file.size
                    progress(Double(done) / total)
                    continue
                }
                let place = known == nil ? wanted : AppFolders.free(wanted.deletingPathExtension().lastPathComponent, wanted.pathExtension, in: wanted.deletingLastPathComponent())
                try FileManager.default.createDirectory(at: place.deletingLastPathComponent(), withIntermediateDirectories: true)
                guard FileManager.default.createFile(atPath: place.path, contents: nil) else { throw CocoaError(.fileWriteNoPermission) }
                made.append(place)
                let target = try FileHandle(forWritingTo: place)
                defer { try? target.close() }
                try copy(file.size, from: source, to: target) { done += $0; progress(Double(done) / total) }
                if place != wanted { contents.film.rename(file.folder, file.name, to: String(file.name.dropLast(wanted.lastPathComponent.count)) + place.lastPathComponent) }
            }
        } catch {
            for file in made { try? FileManager.default.removeItem(at: file) }
            throw error
        }
        contents.film.id = UUID()
        contents.film.modifiedAt = Date()
        return contents.film
    }

    private static func folder(_ name: String) -> URL? {
        switch name {
        case "Media": AppFolders.media
        case "UserAudio": AppFolders.userAudio
        case "LUT": AppFolders.luts
        case "UserFonts": AppFolders.userFonts
        default: nil
        }
    }

    private static func copy(_ size: Int, from source: FileHandle, to target: FileHandle, done: (Int) -> Void) throws {
        var rest = size
        while rest > 0 {
            try Task.checkCancellation()
            let data = try source.read(upToCount: min(rest, piece)) ?? Data()
            guard !data.isEmpty else { throw Failure.damaged }
            try target.write(contentsOf: data)
            rest -= data.count
            done(data.count)
        }
    }
}

extension ProjectDocument {
    /// Colour tables of the film and of single shots
    var lookTables: Set<String> { Set([look.lutFileName].compactMap { $0 } + clips.compactMap { $0.look?.lutFileName }) }

    /// Sounds that do not come with the app, also those whose scene is cut out
    fileprivate var ownSounds: [AudioAssetRef] { (audioClips + (parked ?? []).compactMap(\.audio)).map(\.asset).filter { $0.origin == .user } }

    /// What the film asks for and this iPad does not have. A file of the film cannot bring it along either.
    /// - Parameter fonts: all that are here
    func lost(besides fonts: Set<String>) -> [String] {
        func isGone(_ folder: URL, _ name: String) -> Bool { !FileManager.default.fileExists(atPath: folder.appendingPathComponent(name).path) }
        var film = self
        // Only a pattern: it is neither seen nor heard.
        film.templateCopy = nil
        let sounds = Set(ownSounds.filter { isGone(AppFolders.userAudio, $0.path) }.map { L.Travel.sound($0.title) }).sorted()
        let tables = lookTables.filter { isGone(AppFolders.luts, $0) }.sorted().map { L.Travel.table(($0 as NSString).deletingPathExtension) }
        let unknown = (PackNeeds(of: film)?.fonts ?? []).subtracting(fonts).sorted().map { L.Travel.font($0) }
        return sounds + tables + unknown
    }

    fileprivate mutating func rename(_ folder: String, _ old: String, to new: String) {
        switch folder {
        case "Media":
            for id in Array(media.keys) {
                if media[id]?.fileName == old { media[id]?.fileName = new }
                if media[id]?.externalAudio?.fileName == old { media[id]?.externalAudio?.fileName = new }
            }
        case "UserAudio":
            for index in audioClips.indices where audioClips[index].asset.origin == .user && audioClips[index].asset.path == old { audioClips[index].asset.path = new }
            for index in (parked ?? []).indices where parked?[index].audio?.asset.origin == .user && parked?[index].audio?.asset.path == old { parked?[index].audio?.asset.path = new }
        case "LUT":
            if look.lutFileName == old { look.lutFileName = new }
            for index in clips.indices where clips[index].look?.lutFileName == old { clips[index].look?.lutFileName = new }
        default: break
        }
    }
}
