import XCTest
@testable import Kadr

final class CanvasTests: XCTestCase {
    func testFindsMovedElement() {
        var transform = FrameTransform.identity
        transform.x = 0.2
        let element = CanvasElement(selection: .captions, box: CGRect(x: 0.4, y: 0.6, width: 0.2, height: 0.1), transform: transform, pivot: (0.5, 0.65), aspect: 9.0 / 16)
        XCTAssertTrue(element.contains(CGPoint(x: 0.7, y: 0.65)))
        XCTAssertFalse(element.contains(CGPoint(x: 0.45, y: 0.65)))
        XCTAssertEqual(element.center.x, 0.7, accuracy: 1e-6)
    }

    func testTextBoxLiesWhereTheTextIsDrawn() throws {
        let renderer = CaptionRenderer()
        var title = TitleClip(text: "Zażółć gęślą jaźń", start: 0, style: CaptionStyle())
        title.duration = 2
        let box = try XCTUnwrap(renderer.bounds(cue: title.cue, style: title.style, canvasWidth: 540, canvasHeight: 960, aspect: .reels))
        let bitmap = try XCTUnwrap(renderer.render(cue: title.cue, style: title.style, time: 1.5, canvasWidth: 540, canvasHeight: 960, aspect: .reels, motion: MotionSettings()))
        XCTAssertLessThanOrEqual(bitmap.y, Int(box.minY))
        XCTAssertGreaterThanOrEqual(bitmap.y + bitmap.height, Int(box.maxY))
        XCTAssertEqual(Double(box.midX), 270, accuracy: 1)
    }

    /// A name and its role on labels of one colour stand on one plate with a bar in the accent colour.
    func testOnePlateHoldsBothLines() throws {
        let renderer = CaptionRenderer()
        var style = CaptionStyle()
        (style.side, style.shadowOpacity, style.boxColor, style.accentColor) = (.leading, 0, RGBAColor(red: 0, green: 0, blue: 1), RGBAColor(red: 1, green: 0, blue: 0))
        style.secondLine = SecondLineStyle(fontID: "Inter", boxColor: style.boxColor)
        /// Colours down the free strip between the edge and the letters: at the edge itself, and beside the bar
        func strips(_ style: CaptionStyle) throws -> (edge: [[UInt8]], beside: [[UInt8]]) {
            var title = TitleClip(text: "Imię i nazwisko\nrola", start: 0, style: style)
            title.duration = 3
            let box = try XCTUnwrap(renderer.bounds(cue: title.cue, style: style, canvasWidth: 1080, canvasHeight: 1920, aspect: .reels))
            let bitmap = try XCTUnwrap(renderer.render(cue: title.cue, style: style, time: 1.5, canvasWidth: 1080, canvasHeight: 1920, aspect: .reels, motion: MotionSettings()))
            let em = style.size * 1080
            func strip(_ x: Double) -> [[UInt8]] {
                stride(from: Int(Double(box.minY) + em * 0.3), to: Int(Double(box.maxY) - em * 0.2), by: 1).map { y in
                    let place = (y - bitmap.y) * bitmap.bytesPerRow + (Int(x) - bitmap.x) * 4
                    return [UInt8](bitmap.data[place..<place + 4])
                }
            }
            return (strip(Double(box.minX) + em * 0.026), strip(Double(box.minX) + em * 0.16))
        }
        let one = try strips(style)
        XCTAssertTrue(one.edge.allSatisfy { $0 == [0, 0, 255, 255] }, "The bar is missing")
        XCTAssertTrue(one.beside.allSatisfy { $0 == [255, 0, 0, 255] }, "The plate has a gap")
        style.secondLine?.boxColor = RGBAColor(red: 0, green: 1, blue: 0)
        let two = try strips(style)
        XCTAssertFalse(two.edge.contains([0, 0, 255, 255]))
        XCTAssertTrue(two.beside.contains([0, 255, 0, 255]), "Two colours are two labels")
    }
}
