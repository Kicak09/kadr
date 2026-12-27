import XCTest
@testable import Kadr

/// Saving, loading, undo, the copies of earlier days and damaged files, on real folders.
final class ProjectStoreTests: XCTestCase {
    private var root = URL(fileURLWithPath: "/")
    private var store: ProjectStore!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("store-\(UUID().uuidString)")
        for name in ["Projects", "Versions", "Undo", "Media"] { try FileManager.default.createDirectory(at: root.appendingPathComponent(name), withIntermediateDirectories: true) }
        store = newStore()
    }

    override func tearDown() { try? FileManager.default.removeItem(at: root) }

    /// As after a new start of the app
    private func newStore() -> ProjectStore {
        ProjectStore(projects: root.appendingPathComponent("Projects"), versions: root.appendingPathComponent("Versions"), undo: root.appendingPathComponent("Undo"),
                     media: root.appendingPathComponent("Media"), list: root.appendingPathComponent("projects.json"))
    }

    private func film(_ name: String, file: String, isThere: Bool = true) throws -> ProjectDocument {
        var film = ProjectDocument(name: name)
        var item = MediaItem(kind: .video, fileName: file, title: file)
        item.duration = 10
        film.media[item.id] = item
        film.clips = [VideoClip(mediaID: item.id, sourceStart: 0, sourceEnd: 10)]
        if isThere { try Data(count: 1000).write(to: root.appendingPathComponent("Media").appendingPathComponent(file)) }
        return film
    }

    /// Notes from other threads
    private final class Notes: @unchecked Sendable {
        private let lock = NSLock()
        private var list: [String] = []
        func add(_ text: String) { lock.withLock { list.append(text) } }
        var all: [String] { lock.withLock { list } }
    }

    // MARK: Saving

    func testAFilmIsWrittenBesideTheWorkAndInOrder() throws {
        var film = try film("0", file: "a.mov")
        let notes = Notes()
        let gate = DispatchSemaphore(value: 0)
        for index in 1...20 {
            film.name = "\(index)"
            store.save(film, prepare: { film in
                if index == 1 { gate.wait() }
                notes.add(Thread.isMainThread ? "main" : film.name)
            })
        }
        // The first one is still being written, and nobody had to wait for it.
        XCTAssertEqual(notes.all, [])
        gate.signal()
        store.finish()
        XCTAssertEqual(notes.all, (1...20).map(String.init))
        XCTAssertEqual(store.load(film.id)?.name, "20")
    }

    func testLoadingAndLeavingWaitForWhatIsBeingWritten() throws {
        var film = try film("Pierwsza", file: "a.mov")
        store.save(film, prepare: { _ in Thread.sleep(forTimeInterval: 0.2) })
        XCTAssertEqual(store.load(film.id), film)
        film.name = "Druga"
        store.save(film, prepare: { _ in Thread.sleep(forTimeInterval: 0.2) })
        film.name = "Trzecia"
        XCTAssertNil(store.saveAndWait(film))
        XCTAssertEqual(newStore().load(film.id)?.name, "Trzecia")
    }

    func testAFilmThatCannotBeWrittenLeavesTheLastGoodOne() throws {
        var film = try film("Dobra", file: "a.mov")
        XCTAssertNil(store.saveAndWait(film))
        // JSON has no word for "not a number".
        film.lookIntensity = .nan
        XCTAssertNotNil(store.saveAndWait(film))
        XCTAssertEqual(newStore().load(film.id)?.name, "Dobra")
        film.lookIntensity = 1
        film.name = "Znowu dobra"
        XCTAssertNil(store.saveAndWait(film))
        XCTAssertEqual(newStore().load(film.id)?.name, "Znowu dobra")
    }

    func testAFileThatHasGoneIsWrittenAgain() throws {
        let film = try film("Film", file: "a.mov")
        XCTAssertNil(store.saveAndWait(film))
        try FileManager.default.removeItem(at: store.url(film.id))
        XCTAssertNil(store.saveAndWait(film))
        XCTAssertEqual(store.load(film.id), film)
    }

    // MARK: Undo

    func testTheLastStepsComeBackTomorrow() async throws {
        let film = try film("Film", file: "a.mov")
        let steps = (1...3).map { number in var step = film; step.name = "\(number)"; return step }
        store.saveSteps(steps, of: film)
        store.finish()
        let again = await newStore().steps(of: film)
        XCTAssertEqual(again.map(\.name), ["1", "2", "3"])

        var newer = film
        newer.modifiedAt += 5
        let none = await store.steps(of: newer)
        XCTAssertEqual(none, [], "Going back would jump over work that was saved after the steps")
        store.saveSteps([], of: film)
        let forgotten = await store.steps(of: film)
        XCTAssertEqual(forgotten, [])
    }

    func testAStepWithoutItsRecordingIsLeftOut() async throws {
        let film = try film("Film", file: "a.mov")
        var lost = try self.film("Zgubiony", file: "b.mov", isThere: false)
        lost.id = film.id
        store.saveSteps([lost, film], of: film)
        let steps = await store.steps(of: film)
        XCTAssertEqual(steps, [film])
    }

    // MARK: Copies of earlier days

    func testSevenCopiesAreKeptAndNoneIsReplaced() throws {
        var film = try film("0", file: "a.mov")
        let start = Date(timeIntervalSinceReferenceDate: 780_000_000)
        for day in 1...9 {
            film.name = "\(day)"
            store.keepCopy(of: film, day: start + Double(day) * 86_400)
            film.name = "później tego dnia"
            store.keepCopy(of: film, day: start + Double(day) * 86_400)
        }
        store.finish()
        XCTAssertEqual(store.versions(of: film.id).compactMap { store.read($0)?.name }, ["9", "8", "7", "6", "5", "4", "3"])
    }

    // MARK: Damaged files

    func testADamagedFilmIsShownAndNothingIsDeletedBecauseOfIt() async throws {
        let good = try film("Dobry", file: "a.mov")
        let bad = try film("Zły", file: "b.mov")
        XCTAssertNil(store.saveAndWait(good))
        XCTAssertNil(store.saveAndWait(bad))
        XCTAssertEqual(store.filesInUse(), ["a.mov", "b.mov"])
        let whole = try Data(contentsOf: store.url(bad.id))
        try whole.dropLast(40).write(to: store.url(bad.id))
        XCTAssertNil(store.load(bad.id))
        XCTAssertNil(store.filesInUse(), "Nobody knows which recordings the damaged film needs")
        let list = await store.all()
        XCTAssertEqual(list.films.map(\.name), ["Dobry"])
        XCTAssertEqual(list.damaged, [bad.id])
        XCTAssertEqual(try Data(contentsOf: store.url(bad.id)), whole.dropLast(40), "The file stays as it is")
        try whole.write(to: store.url(bad.id))
        let again = await store.all()
        XCTAssertEqual(again.damaged, [])
    }

    func testAFolderThatCannotBeReadIsNotAnEmptyOne() throws {
        XCTAssertNil(store.saveAndWait(try film("Film", file: "a.mov")))
        try FileManager.default.moveItem(at: root.appendingPathComponent("Projects"), to: root.appendingPathComponent("Away"))
        XCTAssertNil(store.filesInUse())
        try FileManager.default.moveItem(at: root.appendingPathComponent("Away"), to: root.appendingPathComponent("Projects"))
        XCTAssertEqual(store.filesInUse(), ["a.mov"])
        try FileManager.default.removeItem(at: root.appendingPathComponent("Undo"))
        XCTAssertNil(store.filesInUse())
    }

    // MARK: Recordings in use

    func testRecordingsAreKeptForFilmsCopiesAndSteps() throws {
        let gone = try film("Usunięty", file: "wspólny.mov")
        XCTAssertNil(store.saveAndWait(gone))
        store.saveSteps([gone], of: gone)
        var other = try film("Inny", file: "inny.mov")
        store.keepCopy(of: try { var old = other; old.media = try film("", file: "wczoraj.mov").media; return old }())
        store.saveSteps([try { var old = other; old.media = try film("", file: "cofnij.mov").media; return old }()], of: other)
        other.media.merge(gone.media) { first, _ in first }
        XCTAssertNil(store.saveAndWait(other))
        store.delete(gone.id)
        XCTAssertNil(store.load(gone.id))
        for store in [store!, newStore()] {
            XCTAssertEqual(store.filesInUse(), ["wspólny.mov", "inny.mov", "wczoraj.mov", "cofnij.mov"])
            XCTAssertEqual(store.filesInUse(withVersions: false), ["wspólny.mov", "inny.mov", "cofnij.mov"])
            XCTAssertEqual(store.filesInUse(withSteps: false), ["wspólny.mov", "inny.mov", "wczoraj.mov"])
        }
        XCTAssertEqual(store.size(of: ["inny.mov", "cofnij.mov", "nie ma"]), 2000)
        store.deleteVersions()
        store.deleteSteps()
        XCTAssertEqual(store.filesInUse(), ["wspólny.mov", "inny.mov"])
    }

    // MARK: List

    /// The list of a hundred long films must not read all of them at every start, but it must notice a file that was changed elsewhere.
    func testTheListIsRememberedUntilAFileChanges() async throws {
        var old = try film("Stary", file: "a.mov")
        old.modifiedAt -= 100
        let new = try film("Nowy", file: "b.mov")
        XCTAssertNil(store.saveAndWait(old))
        XCTAssertNil(store.saveAndWait(new))
        let first = await store.all()
        XCTAssertEqual(first.films.map(\.name), ["Nowy", "Stary"])
        XCTAssertEqual(first.films.map(\.bytes), [1000, 1000])
        XCTAssertEqual(first.films[0].duration, 10, accuracy: 0.001)

        // Same length, same date, other contents: only somebody who reads the file would see it.
        let file = store.url(old.id)
        let date = try XCTUnwrap(FileManager.default.attributesOfItem(atPath: file.path)[.modificationDate] as? Date)
        try Data(count: Data(contentsOf: file).count).write(to: file)
        try FileManager.default.setAttributes([.modificationDate: date], ofItemAtPath: file.path)
        let next = newStore()
        let remembered = await next.all()
        XCTAssertEqual(remembered.films.map(\.name), ["Nowy", "Stary"])
        XCTAssertNil(next.filesInUse(), "Before anything is deleted the file itself is read")
        try FileManager.default.setAttributes([.modificationDate: date + 60], ofItemAtPath: file.path)
        let changed = await newStore().all()
        XCTAssertEqual(changed.damaged, [old.id])
    }
}
