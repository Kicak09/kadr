// The whole way needs the folders and the fonts of the app.
#if canImport(UIKit)
import XCTest
@testable import Kadr

final class PackImportTests: XCTestCase {
    /// 1 x 1 point, transparent
    private static let picture = Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==")!

    /// A pack as somebody would send it, in the temporary folder
    private func file(_ id: String, name: String, version: Int = 9, graphics: [String], without missing: String? = nil) throws -> URL {
        let list = graphics.map { ["id": $0, "name": $0.capitalized, "file": "graphics/\($0).png", "category": "święta"] }
        let manifest: [String: Any] = ["id": id, "name": name, "version": version, "about": "Próba", "graphics": list]
        var files: [(name: String, data: Data)] = [("pack.json", try JSONSerialization.data(withJSONObject: manifest))]
        for graphic in graphics where graphic != missing { files.append(("graphics/\(graphic).png", Self.picture)) }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(id)-\(UUID().uuidString.prefix(6)).kadrpack")
        try ZipWriter.archive(files).write(to: url)
        return url
    }

    func testAPackIsUnpackedAndRemovedWithoutTraces() throws {
        let url = try file("proba-a", name: "Próba", graphics: ["tree", "bell"])
        defer { PackLibrary.remove("proba-a"); try? FileManager.default.removeItem(at: url) }
        let pack = try PackLibrary.install(url)
        XCTAssertEqual(GraphicItem.all(in: [pack]).map(\.category.rawValue), ["Święta", "Święta"])
        let picture = PackLibrary.effectURL(pack.graphics[0].file, of: pack)
        XCTAssertEqual(try Data(contentsOf: picture), Self.picture)
        XCTAssertTrue(PackLibrary.installed().contains { $0.id == "proba-a" })
        PackLibrary.remove("proba-a")
        XCTAssertFalse(FileManager.default.fileExists(atPath: picture.path))
        XCTAssertFalse(PackLibrary.installed().contains { $0.id == "proba-a" })
    }

    func testADamagedPackLeavesTheOldOneAlone() throws {
        let good = try file("proba-b", name: "Próba", graphics: ["tree"])
        let broken = try file("proba-b", name: "Próba", version: 10, graphics: ["tree", "bell"], without: "bell")
        let cut = FileManager.default.temporaryDirectory.appendingPathComponent("proba-cut.kadrpack")
        try Data(contentsOf: good).dropLast(60).write(to: cut)
        defer { PackLibrary.remove("proba-b"); for url in [good, broken, cut] { try? FileManager.default.removeItem(at: url) } }
        _ = try PackLibrary.install(good)
        XCTAssertThrowsError(try PackLibrary.install(broken)) { XCTAssertTrue($0 is AssetPack.Failure) }
        XCTAssertThrowsError(try PackLibrary.install(cut)) { XCTAssertTrue($0 is ZipArchive.Failure) }
        XCTAssertEqual(PackLibrary.installed().first { $0.id == "proba-b" }?.version, 9)
    }

    func testAFileNeverReplacesWhatTheUserHasSaved() throws {
        let url = try file(PackLibrary.ownID, name: "Moje", graphics: ["tree"])
        defer { PackLibrary.remove("zestaw-moje"); try? FileManager.default.removeItem(at: url) }
        XCTAssertEqual(try PackLibrary.install(url).id, "zestaw-moje")
    }

    /// Two packs at once: they are shown in the library, single graphics go and come back, and a pack loaded again is whole.
    @MainActor func testImportedGraphicsAreShownAndCanBeDeleted() async throws {
        let urls = [try file("proba-c", name: "Próba C", graphics: ["tree", "bell"]), try file("proba-d", name: "Próba D", graphics: ["snow"])]
        let state = AppState()
        let kept = state.removedGraphics
        defer {
            state.deletePack(AssetPack(id: "proba-c", name: "", version: 9, about: "", looks: [], styles: [], fonts: [], sounds: [], effects: [], titles: [], graphics: []))
            PackLibrary.remove("proba-d")
            for url in urls { try? FileManager.default.removeItem(at: url) }
        }
        state.message = nil
        state.importPacks([urls[0]])
        try await wait { state.job == nil && state.packs.contains { $0.id == "proba-c" } }
        XCTAssertNil(state.message)
        XCTAssertEqual(state.browserTab, .graphics)
        XCTAssertEqual(state.panels.graphicPack, "proba-c")
        XCTAssertEqual(state.panels.graphicShelf, .pictures)
        XCTAssertNotNil(state.note)

        let pack = try XCTUnwrap(state.packs.first { $0.id == "proba-c" })
        state.removeGraphics([GraphicItem(graphic: pack.graphics[0], pack: pack)])
        XCTAssertEqual(state.packs.first { $0.id == "proba-c" }?.visibleGraphics.map(\.id), ["bell"])
        XCTAssertTrue(AppState.savedRemovals.contains("proba-c/tree"))
        state.undoRemoval()
        XCTAssertEqual(state.packs.first { $0.id == "proba-c" }?.visibleGraphics.count, 2)
        state.removeGraphics(GraphicItem.every(in: state.packs.filter { $0.id == "proba-c" }))
        XCTAssertNil(state.panels.graphicPack, "no filter for a pack that shows nothing any more")

        state.importPacks(urls)
        try await wait { state.job == nil && state.packs.contains { $0.id == "proba-d" } }
        XCTAssertEqual(state.packs.first { $0.id == "proba-c" }?.visibleGraphics.count, 2, "loaded again it is whole again")
        XCTAssertNil(state.panels.graphicPack)
        XCTAssertEqual(state.removedGraphics, kept)
    }

    @MainActor private func wait(_ condition: () -> Bool) async throws {
        for _ in 0..<200 where !condition() { try await Task.sleep(for: .milliseconds(50)) }
        XCTAssertTrue(condition())
    }
}
#endif
