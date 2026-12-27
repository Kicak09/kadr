import XCTest
#if canImport(FoundationXML)
import FoundationXML
#endif
@testable import Kadr

final class FCPXMLExporterTests: XCTestCase {
    private final class Collector: NSObject, XMLParserDelegate {
        var elements: [(name: String, attributes: [String: String])] = []
        func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?,
                    qualifiedName qName: String?, attributes attributeDict: [String: String]) {
            elements.append((elementName, attributeDict))
        }
    }

    private func frames(_ value: String?) throws -> Int {
        let text = try XCTUnwrap(value).dropLast()
        return Int(text.split(separator: "/")[0]) ?? -1
    }

    func testValidGaplessCutList() throws {
        var document = ProjectDocument(name: "Mój <film> & \"test\"")
        let video = MediaItem(kind: .video, fileName: "a b.mov", title: "Ujęcie", duration: 20, hasAudio: true, pauseCuts: [TimeSpan(start: 2, end: 3.337)])
        let image = MediaItem(kind: .image, fileName: "s.png", title: "Zrzut")
        document.media = [video.id: video, image.id: image]
        document.clips = [VideoClip(mediaID: video.id, sourceStart: 0, sourceEnd: 6),
                          VideoClip(mediaID: video.id, sourceStart: 8, sourceEnd: 14, transition: ClipTransition(kind: .filmDissolve, duration: 0.6))]
        document.overlays = [OverlayClip(mediaID: image.id, start: 3, duration: 2)]
        document.markers = [TimelineMarker(time: 5)]

        let xml = FCPXMLExporter.export(document) { URL(fileURLWithPath: "/Media/\($0)") }
        let parser = XMLParser(data: Data(xml.utf8))
        let collector = Collector()
        parser.delegate = collector
        XCTAssertTrue(parser.parse(), String(describing: parser.parserError))

        let clips = collector.elements.filter { $0.name == "asset-clip" }
        XCTAssertEqual(clips.count, 3)
        var cursor = 0
        for clip in clips {
            XCTAssertEqual(try frames(clip.attributes["offset"]), cursor, "no gaps and no overlaps")
            cursor += try frames(clip.attributes["duration"])
        }
        XCTAssertEqual(cursor, Int((document.edl.duration * 30).rounded()))
        XCTAssertEqual(collector.elements.filter { $0.name == "transition" }.count, 1)
        XCTAssertEqual(collector.elements.filter { $0.name == "marker" }.count, 1)
        XCTAssertEqual(collector.elements.first { $0.name == "video" }?.attributes["lane"], "1")
        XCTAssertEqual(collector.elements.first { $0.name == "project" }?.attributes["name"], document.name)
        XCTAssertTrue(xml.contains("a%20b.mov"))
    }

    func testSoundGoesAlong() throws {
        var document = ProjectDocument(name: "Dźwięk")
        var video = MediaItem(kind: .video, fileName: "a.mov", title: "a", duration: 20, width: 3840, height: 2160, frameRate: 29.97, hasAudio: true)
        video.externalAudio = ExternalAudioLink(fileName: "mikrofon.wav", offset: 1.5, confidence: 0.9)
        document.media = [video.id: video]
        document.clips = [VideoClip(mediaID: video.id, sourceStart: 2, sourceEnd: 12)]
        document.audioClips = [AudioClip(lane: .music, asset: AudioAssetRef(origin: .user, path: "music/song.m4a", title: "Song"), volume: 0.5, loops: true)]
        let xml = FCPXMLExporter.export(document, soundLength: { $0.contains("song") ? 6 : nil }) { URL(fileURLWithPath: "/Media/\($0)") }
        let parser = XMLParser(data: Data(xml.utf8))
        let collector = Collector()
        parser.delegate = collector
        XCTAssertTrue(parser.parse(), String(describing: parser.parserError))
        let clips = collector.elements.filter { $0.name == "asset-clip" }
        XCTAssertEqual(clips.first?.attributes["srcEnable"], "video")
        let voice = try XCTUnwrap(clips.first { $0.attributes["lane"] == "-1" })
        XCTAssertEqual(voice.attributes["start"], "105/30s", "2 s into the film file is 3.5 s into the recorder")
        XCTAssertGreaterThan(clips.filter { $0.attributes["lane"] == "-3" }.count, 1, "the loop is written as passes")
        XCTAssertTrue(collector.elements.contains { $0.name == "format" && $0.attributes["frameDuration"] == "1001/30000s" })
        XCTAssertTrue(xml.contains("dzwiek-song.m4a"))
    }

    /// The written project only points to its files: cleaning up has to know them.
    func testTheWrittenProjectNamesItsFiles() {
        var film = ProjectDocument(name: "Pliki")
        let video = MediaItem(kind: .video, fileName: "Żółw & \"raz\" <2>.mov", title: "a", duration: 20, width: 3840, height: 2160, frameRate: 30, hasAudio: true)
        film.media = [video.id: video]
        film.clips = [VideoClip(mediaID: video.id, sourceStart: 2, sourceEnd: 12)]
        film.audioClips = [AudioClip(lane: .music, asset: AudioAssetRef(origin: .user, path: "music/song.m4a", title: "Song"), volume: 0.5, loops: true)]
        let xml = FCPXMLExporter.export(film, soundLength: { _ in 6 }) { URL(fileURLWithPath: "/Media/\($0)") }
        XCTAssertEqual(FCPXMLExporter.files(in: xml), [video.fileName, film.audioClips[0].asset.exportName])
        XCTAssertEqual(FCPXMLExporter.files(in: ""), [])
    }
}
