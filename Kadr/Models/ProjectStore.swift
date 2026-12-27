import Foundation

/// One film in the list of all films
struct ProjectSummary: Codable, Sendable, Equatable, Identifiable {
    var id: UUID
    var name: String
    var modifiedAt: Date
    var duration = 0.0
    /// Of its recordings, measured anew for every list
    var bytes = 0
    /// The first shot, without the words that were spoken in it
    var picture: MediaItem?

    init(_ film: ProjectDocument) {
        (id, name, modifiedAt, duration) = (film.id, film.name, film.modifiedAt, film.edl.duration)
        guard let clip = film.clips.first, var item = film.media[clip.mediaID] else { return }
        (item.transcript, item.pauseCuts, item.joinCuts, item.keptSilences, item.reframePath) = ([], [], nil, nil, [])
        picture = item
    }
}

/// The films on disk, their copies of earlier days and their last steps back.
/// Everything is encoded and written beside the work, in the order in which it was asked for: an older state never lands on a newer one.
/// A file is replaced as a whole or not at all, so a full disk leaves the last good one.
final class ProjectStore: @unchecked Sendable {
    static let shared = ProjectStore(projects: AppFolders.projects, versions: AppFolders.versions, undo: AppFolders.undo, media: AppFolders.media,
                                     list: AppFolders.undo.deletingLastPathComponent().appendingPathComponent("projects.json"))

    /// The last steps back, for tomorrow
    private struct Steps: Codable {
        var modifiedAt: Date
        var steps: [ProjectDocument]
    }

    /// Only the names of the files, for everything that has to be kept
    private struct Names: Decodable {
        struct Item: Decodable {
            struct Sound: Decodable { var fileName: String }
            var fileName: String
            var externalAudio: Sound?
        }
        var media: [UUID: Item]
        var all: [String] { media.values.flatMap { [$0.fileName, $0.externalAudio?.fileName].compactMap { $0 } } }
    }

    private struct StepNames: Decodable { var steps: [Names] }

    /// What is known about a file as long as it stays the same
    private struct Entry: Codable {
        var size: Int
        var changed: Date
        /// `nil` = cannot be read as a film
        var film: ProjectSummary?
        var files: Set<String> = []
        /// Read or written since the start. Nothing is deleted because of what an old list says.
        var isSeen = false

        private enum CodingKeys: String, CodingKey { case size, changed, film, files }
    }

    private let projects: URL
    private let versions: URL
    private let undo: URL
    private let media: URL
    private let list: URL
    private let films = DispatchQueue(label: "pl.kadr.films", qos: .userInitiated)
    /// Every step holds a whole film: they must not keep the films waiting.
    private let steps = DispatchQueue(label: "pl.kadr.steps", qos: .utility)
    private let lists = DispatchQueue(label: "pl.kadr.lists", qos: .userInitiated)
    private let lock = NSLock()
    private var known: [URL: Entry] = [:]
    private var hasReadList = false
    private var changes = 0
    /// What was written last; used on the queue of the films only
    private var written: ProjectDocument?

    init(projects: URL, versions: URL, undo: URL, media: URL, list: URL) {
        (self.projects, self.versions, self.undo, self.media, self.list) = (projects, versions, undo, media, list)
    }

    /// Another number means that something was saved or deleted since: what was in use then may not be all that is in use now.
    var revision: Int { lock.withLock { changes } }
    private func noteChange() { lock.withLock { changes += 1 } }

    // MARK: Films

    func url(_ id: UUID) -> URL { projects.appendingPathComponent(id.uuidString + ".json") }

    /// - Parameters:
    ///   - prepare: last changes to what goes into the file; they take time, so they are made beside the work too
    ///   - done: called from the background, with the error when the film could not be written
    func save(_ film: ProjectDocument, prepare: @escaping @Sendable (inout ProjectDocument) -> Void = { _ in }, done: @escaping @Sendable ((any Error)?) -> Void = { _ in }) {
        noteChange()
        films.async { [self] in
            var film = film
            prepare(&film)
            do {
                try write(film)
                done(nil)
            } catch {
                done(error)
            }
        }
    }

    /// Returns when the film is on disk, or the error when it is not.
    func saveAndWait(_ film: ProjectDocument, prepare: @escaping @Sendable (inout ProjectDocument) -> Void = { _ in }) -> (any Error)? {
        final class Answer: @unchecked Sendable { var error: (any Error)? }
        let answer = Answer()
        save(film, prepare: prepare) { answer.error = $0 }
        films.sync {}
        return answer.error
    }

    func save(_ film: ProjectDocument) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
            save(film, done: { error in if let error { continuation.resume(throwing: error) } else { continuation.resume() } })
        }
    }

    private func write(_ film: ProjectDocument) throws {
        let file = url(film.id)
        // Leaving the app asks twice, and nothing may have changed since the last time.
        if film == written, entry(file) != nil { return }
        try JSONEncoder().encode(film).write(to: file, options: .atomic)
        written = film
        remember(file, film: ProjectSummary(film), files: film.usedFileNames)
    }

    /// `nil` when there is no such film or its file is damaged
    func load(_ id: UUID) -> ProjectDocument? { films.sync { read(url(id)) } }

    /// The film with everything that belongs to it, except its recordings
    func delete(_ id: UUID) {
        noteChange()
        films.sync {
            if written?.id == id { written = nil }
            try? FileManager.default.removeItem(at: url(id))
            try? FileManager.default.removeItem(at: folder(id))
        }
        steps.async { [self] in try? FileManager.default.removeItem(at: stepsFile(id)) }
    }

    /// Everything asked for so far is on disk.
    func finish() {
        films.sync {}
        steps.sync {}
    }

    func read(_ file: URL) -> ProjectDocument? { (try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode(ProjectDocument.self, from: $0) } }

    // MARK: Earlier days

    private func folder(_ id: UUID) -> URL { versions.appendingPathComponent(id.uuidString, isDirectory: true) }

    /// Copies of the last days, the newest first
    func versions(of id: UUID) -> [URL] { files(folder(id)).sorted { $0.lastPathComponent > $1.lastPathComponent } }

    /// The film as it was before the first change of a day. The copy of a day is never replaced, and seven of them are kept.
    func keepCopy(of film: ProjectDocument, day: Date = Date()) {
        noteChange()
        films.async { [self] in
            let format = DateFormatter()
            format.locale = Locale(identifier: "en_US_POSIX")
            format.dateFormat = "yyyy-MM-dd"
            let file = folder(film.id).appendingPathComponent(format.string(from: day) + ".json")
            guard !FileManager.default.fileExists(atPath: file.path) else { return }
            try? FileManager.default.createDirectory(at: folder(film.id), withIntermediateDirectories: true)
            guard (try? JSONEncoder().encode(film).write(to: file, options: .atomic)) != nil else { return }
            for old in versions(of: film.id).dropFirst(7) { try? FileManager.default.removeItem(at: old) }
        }
    }

    func deleteVersions() { films.sync { for folder in contents(versions) ?? [] { try? FileManager.default.removeItem(at: folder) } } }

    // MARK: Steps back

    private func stepsFile(_ id: UUID) -> URL { undo.appendingPathComponent(id.uuidString + ".json") }

    /// Written when the film is put away.
    func saveSteps(_ list: [ProjectDocument], of film: ProjectDocument, done: @escaping @Sendable () -> Void = {}) {
        noteChange()
        steps.async { [self] in
            if list.isEmpty { try? FileManager.default.removeItem(at: stepsFile(film.id)) } else {
                try? JSONEncoder().encode(Steps(modifiedAt: film.modifiedAt, steps: list)).write(to: stepsFile(film.id), options: .atomic)
            }
            done()
        }
    }

    /// Steps whose recordings are all still there
    func steps(of film: ProjectDocument) async -> [ProjectDocument] {
        await withCheckedContinuation { continuation in
            steps.async { [self] in
                guard let data = try? Data(contentsOf: stepsFile(film.id)), let saved = try? JSONDecoder().decode(Steps.self, from: data),
                      // After a crash the film is newer than its steps: going back would jump over work.
                      abs(saved.modifiedAt.timeIntervalSince(film.modifiedAt)) < 0.01 else { return continuation.resume(returning: []) }
                func missing(_ step: ProjectDocument) -> Int { Set(step.neededFiles.map(\.name)).count { !FileManager.default.fileExists(atPath: media.appendingPathComponent($0).path) } }
                let most = missing(film)
                continuation.resume(returning: saved.steps.filter { $0.id == film.id && missing($0) <= most })
            }
        }
    }

    func deleteSteps() { steps.sync { for file in files(undo) { try? FileManager.default.removeItem(at: file) } } }

    // MARK: List

    /// All films, the newest first, and those whose file is damaged. Only what is new is read.
    func all() async -> (films: [ProjectSummary], damaged: [UUID]) {
        await withCheckedContinuation { continuation in
            lists.async { [self] in continuation.resume(returning: readAll()) }
        }
    }

    private func readAll() -> (films: [ProjectSummary], damaged: [UUID]) {
        films.sync {}
        readList()
        let all = files(projects)
        var found: [ProjectSummary] = []
        var damaged: [UUID] = []
        for file in all {
            guard var film = (entry(file) ?? look(at: file))?.film else {
                if let id = UUID(uuidString: file.deletingPathExtension().lastPathComponent) { damaged.append(id) }
                continue
            }
            film.bytes = size(of: lock.withLock { known[file]?.files ?? [] })
            found.append(film)
        }
        writeList(all)
        return (found.sorted { $0.modifiedAt > $1.modifiedAt }, damaged)
    }

    private func readList() {
        guard !lock.withLock({ hasReadList }) else { return }
        let saved = (try? Data(contentsOf: list)).flatMap { try? JSONDecoder().decode([String: Entry].self, from: $0) } ?? [:]
        lock.withLock {
            hasReadList = true
            for (name, entry) in saved where known[projects.appendingPathComponent(name)] == nil { known[projects.appendingPathComponent(name)] = entry }
        }
    }

    private func writeList(_ files: [URL]) {
        let entries = lock.withLock { Dictionary(files.compactMap { file in known[file].map { (file.lastPathComponent, $0) } }, uniquingKeysWith: { first, _ in first }) }
        try? JSONEncoder().encode(entries).write(to: list, options: .atomic)
    }

    // MARK: Files in use

    /// Names of the recordings that somebody still needs. `nil` when a film cannot be read: then nobody knows, and nothing may be deleted.
    func filesInUse(withVersions: Bool = true, withSteps: Bool = true) -> Set<String>? {
        finish()
        guard let folder = contents(projects) else { return nil }
        var result = Set<String>()
        for file in folder where file.pathExtension == "json" {
            guard let entry = entry(file, isSeen: true) ?? look(at: file), entry.film != nil else { return nil }
            result.formUnion(entry.files)
        }
        var others: [(file: URL, decode: (Data) throws -> [String])] = []
        if withVersions {
            guard let days = contents(versions) else { return nil }
            others += days.flatMap(files).map { ($0, { try JSONDecoder().decode(Names.self, from: $0).all }) }
        }
        if withSteps {
            guard contents(undo) != nil else { return nil }
            others += files(undo).map { ($0, { try JSONDecoder().decode(StepNames.self, from: $0).steps.flatMap(\.all) }) }
        }
        for (file, decode) in others {
            guard let names = names(in: file, decode) else { return nil }
            result.formUnion(names)
        }
        return result
    }

    /// Bytes of recordings
    func size(of names: Set<String>) -> Int { names.reduce(0) { $0 + (stamp(media.appendingPathComponent($1))?.size ?? 0) } }

    /// A damaged copy cannot be opened, so it needs nothing. `nil` = the file could not be read just now
    private func names(in file: URL, _ decode: (Data) throws -> [String]) -> Set<String>? {
        if let entry = entry(file, isSeen: true) { return entry.files }
        guard let stamp = stamp(file), let data = try? Data(contentsOf: file) else { return nil }
        let names = Set((try? decode(data)) ?? [])
        lock.withLock { known[file] = Entry(size: stamp.size, changed: stamp.changed, files: names, isSeen: true) }
        return names
    }

    // MARK: Files

    private func files(_ folder: URL) -> [URL] { (contents(folder) ?? []).filter { $0.pathExtension == "json" } }
    /// The addresses are put together from the names, so the same file always has the same one.
    private func contents(_ folder: URL) -> [URL]? { (try? FileManager.default.contentsOfDirectory(atPath: folder.path))?.map { folder.appendingPathComponent($0) } }

    private func stamp(_ file: URL) -> (size: Int, changed: Date)? {
        guard let values = try? FileManager.default.attributesOfItem(atPath: file.path), let size = values[.size] as? Int, let date = values[.modificationDate] as? Date else { return nil }
        return (size, date)
    }

    /// What is known about a file, if it is still the same file
    private func entry(_ file: URL, isSeen: Bool = false) -> Entry? {
        guard let entry = lock.withLock({ known[file] }), let stamp = stamp(file), entry.size == stamp.size, abs(entry.changed.timeIntervalSince(stamp.changed)) < 0.001, entry.isSeen || !isSeen else { return nil }
        return entry
    }

    /// Reads a whole film.
    private func look(at file: URL) -> Entry? {
        guard let stamp = stamp(file), let data = try? Data(contentsOf: file) else { return nil }
        let film = try? JSONDecoder().decode(ProjectDocument.self, from: data)
        let entry = Entry(size: stamp.size, changed: stamp.changed, film: film.map(ProjectSummary.init), files: film?.usedFileNames ?? [], isSeen: true)
        lock.withLock { known[file] = entry }
        return entry
    }

    private func remember(_ file: URL, film: ProjectSummary, files: Set<String>) {
        guard let stamp = stamp(file) else { return }
        lock.withLock { known[file] = Entry(size: stamp.size, changed: stamp.changed, film: film, files: files, isSeen: true) }
    }
}
