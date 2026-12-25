import XCTest
@testable import Kadr

final class PackTests: XCTestCase {
    /// The pack in the repository, next to the tests.
    private func analog() throws -> Data {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        let candidates = [root.appendingPathComponent("Packs/analog.kadrpack"), URL(fileURLWithPath: "/home/user/kadr/Packs/analog.kadrpack")]
        guard let url = candidates.first(where: { FileManager.default.fileExists(atPath: $0.path) }) else { throw XCTSkip("no pack") }
        return try Data(contentsOf: url)
    }

    func testAnalogPackIsComplete() throws {
        let archive = try ZipArchive(analog())
        let pack = try AssetPack.decode(XCTUnwrap(archive.contents(of: "pack.json")))
        XCTAssertEqual(pack.id, "analog")
        XCTAssertEqual(pack.looks.count, 12)
        XCTAssertEqual(pack.styles.count, 3)
        let fonts = Set(pack.fonts.map(\.name))
        for style in pack.styles { XCTAssertTrue(fonts.contains(style.captionStyle.fontID) && fonts.contains(style.titleStyle.fontID), style.id) }
        for file in pack.fonts.map(\.file) + pack.sounds.map(\.file) + pack.effects.flatMap({ [$0.file, $0.picture] }) {
            XCTAssertGreaterThan(try XCTUnwrap(archive.contents(of: file), file).count, 1000, file)
        }
        for look in pack.looks {
            let name = try XCTUnwrap(look.look.lutFileName)
            let table = try CubeLUTParser.parse(String(decoding: XCTUnwrap(archive.contents(of: name)), as: UTF8.self))
            XCTAssertEqual(table.size, 25)
            XCTAssertEqual(look.look.contrast, 1, "values that a pack leaves out are neutral")
        }
    }

    func testRejectsDamagedAndForeignFiles() throws {
        XCTAssertThrowsError(try ZipArchive(Data("not a pack at all, just a longer piece of text".utf8)))
        XCTAssertThrowsError(try ZipArchive(analog().prefix(5000)))
        XCTAssertThrowsError(try AssetPack.decode(Data(#"{"id":"../x","name":"x","version":1,"about":""}"#.utf8)))
    }

    func testFilesStayInsideTheirFolder() throws {
        let pack = try AssetPack.decode(Data(#"{"id":"demo","name":"x","version":1,"about":""}"#.utf8))
        XCTAssertEqual(pack.installedName("../../Library/evil.ttf"), "demo-evil.ttf")
    }
}
