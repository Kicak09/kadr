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
}
