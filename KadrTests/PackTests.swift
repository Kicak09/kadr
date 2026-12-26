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

    func testPacksOfTheAppAreUnpackedOnce() {
        func pack(_ id: String) -> AssetPack { AssetPack(id: id, name: id, version: 6, about: "", looks: [], styles: [], fonts: [], sounds: [], effects: [], titles: [], graphics: []) }
        let installed = ["analog": 6, "retro": 5]
        XCTAssertFalse(pack("analog").isWanted(installed: installed, offered: []))
        XCTAssertTrue(pack("retro").isWanted(installed: installed, offered: ["retro"]), "a newer one")
        XCTAssertTrue(pack("zima").isWanted(installed: installed, offered: []), "never seen")
        XCTAssertFalse(pack("zima").isWanted(installed: installed, offered: ["zima"]), "deleted by hand")
    }

    func testThemedPacksAreComplete() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Packs")
        let folder = FileManager.default.fileExists(atPath: root.path) ? root : URL(fileURLWithPath: "/home/user/kadr/Packs")
        let builtIn: Set<String> = ["EB Garamond", "Plus Jakarta Sans", "Inter", "JetBrains Mono", "Space Grotesk"]
        for id in ["nauka", "warsztat", "swiatlo", "zima", "technologia", "rozmowa", "retro", "miniatury", "podroze"] {
            let archive = try ZipArchive(Data(contentsOf: folder.appendingPathComponent("\(id).kadrpack")))
            let pack = try AssetPack.decode(XCTUnwrap(archive.contents(of: "pack.json")))
            XCTAssertEqual(pack.id, id)
            XCTAssertGreaterThanOrEqual(pack.titles.count, 11)
            XCTAssertGreaterThanOrEqual(pack.graphics.count, 23)
            let fonts = builtIn.union(pack.fonts.map(\.name))
            for style in pack.titles.map(\.style) + pack.styles.flatMap({ [$0.captionStyle, $0.titleStyle] }) {
                XCTAssertTrue(fonts.contains(style.fontID) && fonts.contains(style.accentFontID), "\(id): \(style.fontID)")
            }
            XCTAssertTrue(pack.titles.contains { $0.style.boxColor != nil })
            let tables = pack.looks.compactMap(\.look.lutFileName) + pack.styles.compactMap(\.look.lutFileName)
            for file in pack.fonts.map(\.file) + pack.graphics.map(\.file) + pack.effects.flatMap({ [$0.file, $0.picture] }) + tables {
                XCTAssertGreaterThan(try XCTUnwrap(archive.contents(of: file), file).count, 500, file)
            }
            // Templates use only what the pack contains, inside their own scenes.
            XCTAssertEqual(pack.templates.count, 2)
            for template in pack.templates {
                XCTAssertTrue(pack.styles.contains { $0.id == template.styleID }, "\(id) \(template.id)")
                for place in template.titles {
                    XCTAssertTrue(pack.titles.contains { $0.id == place.titleID }, "\(id) \(place.titleID ?? "")")
                    XCTAssertTrue(template.scenes.indices.contains(place.scene))
                }
                for place in template.graphics {
                    XCTAssertTrue(pack.graphics.contains { $0.id == place.graphicID }, "\(id) \(place.graphicID)")
                    XCTAssertTrue(template.scenes.indices.contains(place.scene))
                }
            }
            // What the app writes after unpacking can be read again.
            XCTAssertEqual(try AssetPack.decode(JSONEncoder().encode(pack)), pack)
        }
    }

    func testOldStylesHaveNoLabelAndCapitalsArePolish() throws {
        let old = try JSONDecoder().decode(CaptionStyle.self, from: JSONEncoder().encode(CaptionStyle()))
        XCTAssertNil(old.boxColor)
        var style = old
        style.isUppercase = true
        let cue = CaptionCue(id: UUID(), words: [CaptionWord(id: UUID(), text: "żółć", start: 0, end: 1, isEmphasized: false)], start: 0, end: 1)
        XCTAssertEqual(style.cased(cue).words[0].text, "ŻÓŁĆ")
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

    func testRewritingACaptionKeepsTheTime() throws {
        var document = ProjectDocument(name: "A")
        let words = ["To", "jest", "napist"].enumerated().map { TranscriptWord(text: $1, start: Double($0), end: Double($0) + 0.9) }
        let item = MediaItem(kind: .video, fileName: "a.mov", title: "a", duration: 3, transcript: words)
        document.media[item.id] = item
        let cue = CaptionCue(id: UUID(), words: words.map { CaptionWord(id: $0.id, text: $0.text, start: $0.start, end: $0.end, isEmphasized: false) }, start: 0, end: 2.9)
        var more = document
        more.rewrite(cue, as: "To jest mój nowy napis")
        XCTAssertEqual(more.media[item.id]?.transcript.map(\.text), ["To", "jest", "mój nowy napis"])
        document.rewrite(cue, as: "Napis")
        XCTAssertEqual(document.media[item.id]?.transcript.map(\.text), ["Napis"])
        XCTAssertEqual(document.media[item.id]?.transcript.last?.end, 2.9)
    }

    func testWrittenArchivesCanBeRead() throws {
        XCTAssertEqual(ZipWriter.checksum(Data("123456789".utf8)), 0xCBF4_3926)
        let files: [(name: String, data: Data)] = [("pack.json", Data("{}".utf8)), ("graphics/żółw.png", Data((0..<5000).map { UInt8($0 % 251) }))]
        let archive = try ZipArchive(ZipWriter.archive(files))
        for file in files { XCTAssertEqual(try archive.contents(of: file.name), file.data) }
    }

    func testSearchForgivesEndingsAndAccents() {
        XCTAssertTrue(LibrarySearch("strzalki").matches(["Strzałka w lewo"]))
        XCTAssertTrue(LibrarySearch("lewo strzałka").matches(["Strzałka w lewo"]))
        XCTAssertFalse(LibrarySearch("strzałka prosta").matches(["Strzałka w lewo"]))
        XCTAssertTrue(LibrarySearch("Łuk").matches(["łuk biały"]))
    }
}
