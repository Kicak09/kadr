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
        try checkGraphics(of: pack, in: archive)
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

    private func checkGraphics(of pack: AssetPack, in archive: ZipArchive) throws {
        XCTAssertGreaterThanOrEqual(pack.graphics.count, 55, pack.id)
        XCTAssertEqual(Set(pack.graphics.map(\.id)).count, pack.graphics.count, pack.id)
        XCTAssertGreaterThanOrEqual(pack.graphics.filter { $0.object != nil }.count, 28, pack.id)
        for graphic in pack.graphics {
            XCTAssertNotNil(graphic.category.flatMap(GraphicCategory.init), "\(pack.id) \(graphic.id)")
            let picture = MovingPicture(try XCTUnwrap(archive.contents(of: graphic.file), graphic.file))
            XCTAssertEqual(picture?.parts.count, graphic.object?.count, "\(pack.id) \(graphic.id)")
            // Something really moves.
            if let picture { XCTAssertGreaterThan(Set(picture.parts.map(\.data)).count, 4, "\(pack.id) \(graphic.id)") }
        }
    }

    /// Grounds for words in ten looks: every look has every form, and the words have a place and a font.
    func testNotesAndFramesAreComplete() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Packs")
        let folder = FileManager.default.fileExists(atPath: root.path) ? root : URL(fileURLWithPath: "/home/user/kadr/Packs")
        let archive = try ZipArchive(Data(contentsOf: folder.appendingPathComponent("notatki.kadrpack")))
        let pack = try AssetPack.decode(XCTUnwrap(archive.contents(of: "pack.json")))
        let fonts = Set(pack.fonts.map(\.name)).union(["Caveat", "Playfair Display"])
        XCTAssertGreaterThanOrEqual(pack.graphics.count, 160)
        XCTAssertGreaterThanOrEqual(Dictionary(grouping: pack.graphics.filter { $0.text != nil }, by: \.look).filter { $0.value.count >= 10 }.count, 10)
        for graphic in pack.graphics {
            XCTAssertEqual(graphic.category.flatMap(GraphicCategory.init)?.isPicture, false, graphic.id)
            for file in graphic.files { XCTAssertNotNil(try archive.contents(of: file), file) }
            for text in (graphic.forms ?? []).compactMap(\.text) { XCTAssertTrue(fonts.contains(text.style.fontID), graphic.id) }
            // What covers the picture is drawn for a phone and for a square as well.
            if graphic.isFullscreen == true, graphic.forms != nil { XCTAssertGreaterThanOrEqual(graphic.forms?.count ?? 0, 5, graphic.id) }
            guard let text = graphic.text else { continue }
            XCTAssertTrue(fonts.contains(text.style.fontID), graphic.id)
            XCTAssertLessThanOrEqual(text.area.x + text.area.width, 1, graphic.id)
            XCTAssertLessThanOrEqual(text.area.y + text.area.height, 1, graphic.id)
            XCTAssertFalse(text.sample.isEmpty)
        }
        let everyday = GraphicItem.all(in: [pack], shelf: .everyday)
        XCTAssertEqual(everyday.count, pack.graphics.count)
        XCTAssertTrue(GraphicItem.all(in: [pack], shelf: .pictures).isEmpty)
        XCTAssertEqual(GraphicItem.all(in: [pack], shelf: .everyday, look: "matowe szkło").count, 13)
        XCTAssertTrue(pack.graphics.contains { $0.isFrosted == true && $0.look == "matowe szkło" })
    }

    func testAGraphicTakesTheFormOfTheFilm() {
        var graphic = AssetPack.Graphic(id: "line", name: "line", file: "line.png", scale: 0.4)
        graphic.forms = [.init(ratio: 9.0 / 16, file: "line.tall.png", scale: 0.9), .init(ratio: 16.0 / 9, isDark: true, file: "line.dark.png"),
                         .init(ratio: 9.0 / 16, isDark: true, file: "line.tall.dark.png", scale: 0.9)]
        XCTAssertEqual(graphic.fitted(to: 16.0 / 9).file, "line.png")
        XCTAssertEqual(graphic.fitted(to: 9.0 / 16).file, "line.tall.png")
        XCTAssertEqual(graphic.fitted(to: 9.0 / 16).scale, 0.9)
        XCTAssertEqual(graphic.fitted(to: 4.0 / 5).file, "line.tall.png")
        XCTAssertEqual(graphic.fitted(to: 16.0 / 9, isDark: true).file, "line.dark.png")
        XCTAssertEqual(graphic.fitted(to: 16.0 / 9, isDark: true).scale, 0.4)
        XCTAssertEqual(graphic.fitted(to: 9.0 / 16, isDark: true).file, "line.tall.dark.png")
        XCTAssertEqual(graphic.files.count, 4)
    }

    func testAmbientMusicIsNotASoundOfAPlace() {
        XCTAssertEqual(SoundShelf(lane: .music, category: "Ambient"), .ambient)
        XCTAssertEqual(SoundShelf(lane: .music, category: "Lo-fi"), .music)
        XCTAssertEqual(SoundShelf(lane: .ambient, category: "Morze"), .places)
        XCTAssertEqual(SoundShelf.ambient.lane, .music)
        XCTAssertEqual(SoundShelf.places.lane, .ambient)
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
            try checkGraphics(of: pack, in: archive)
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

final class ObjectMotionTests: XCTestCase {
    func testPicturesFollowTheWayOfPlaying() {
        var motion = ObjectMotion(count: 10, rate: 10)
        func pictures(_ times: [Double], duration: Double = 4, delay: Double = 0) -> [Int?] { times.map { motion.picture(local: $0, duration: duration, delay: delay) } }
        XCTAssertEqual(pictures([0, 0.55, 0.95, 3]), [0, 5, 9, 9])
        XCTAssertEqual(pictures([0, 0.3, 0.85], delay: 0.3), [0, 0, 5], "waits for the entrance")
        motion.isReversed = true
        XCTAssertEqual(pictures([0, 3]), [9, 0], "charging is running down backwards")
        motion.isReversed = false
        motion.play = .loop
        XCTAssertEqual(pictures([0.05, 1.05, 2.55]), [0, 0, 5])
        motion.play = .backForth
        XCTAssertEqual(pictures([0.05, 0.95, 1.05, 1.85]), [0, 9, 8, 0])
        motion.play = .whole
        XCTAssertEqual(pictures([0, 2, 4]), [0, 5, 9])
        motion.isOn = false
        XCTAssertEqual(pictures([1]), [nil])
        motion.held = 0.3
        XCTAssertEqual(pictures([0, 3]), [3, 3], "stands where it was put")
    }

    func testAFileWithPicturesIsReadAndAPlainOneIsNot() {
        func chunk(_ name: String, _ body: [UInt8]) -> Data {
            let length = withUnsafeBytes(of: UInt32(body.count).bigEndian) { Array($0) }
            return Data(length + Array(name.utf8) + body + [0, 0, 0, 0])
        }
        let start = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]) + chunk("IHDR", [1, 2, 3])
        XCTAssertNil(MovingPicture(start + chunk("IEND", [])))
        let moving = MovingPicture(start + chunk("kaDf", [0, 5, 1, 0, 42]) + chunk("kaDf", [0, 0, 0, 0]) + chunk("IEND", []))
        XCTAssertEqual(moving?.parts, [.init(x: 5, y: 256, data: Data([42])), .init(x: 0, y: 0, data: Data())])
        XCTAssertNil(MovingPicture(Data([1, 2, 3])))
    }
}

final class GraphicListTests: XCTestCase {
    func testAllPacksAreOneListWithoutRepeats() {
        func pack(_ id: String, _ graphics: [AssetPack.Graphic]) -> AssetPack { AssetPack(id: id, name: id, version: 7, about: "", looks: [], styles: [], fonts: [], sounds: [], effects: [], titles: [], graphics: graphics) }
        var battery = AssetPack.Graphic(id: "battery", name: "Bateria", file: "a.png")
        (battery.category, battery.object) = ("screens", ObjectMotion(count: 36, rate: 12, play: .whole))
        var arrow = AssetPack.Graphic(id: "arrow", name: "Strzałka", file: "b.png")
        arrow.category = "arrows"
        let own = AssetPack.Graphic(id: "x", name: "Strzałka", file: "c.png")
        let packs = [pack("a", [battery, arrow]), pack("b", [arrow]), pack("own", [own])]
        XCTAssertEqual(GraphicItem.all(in: packs).map(\.id), ["a/battery", "a/arrow", "own/x"], "a drawing of the user is never hidden")
        XCTAssertEqual(GraphicItem.all(in: packs, pack: "b").map(\.id), ["b/arrow"])
        XCTAssertEqual(GraphicItem.all(in: packs, movingOnly: true).map(\.id), ["a/battery"])
        XCTAssertEqual(GraphicItem.all(in: packs).map(\.category), [.screens, .arrows, .other])
    }
}
