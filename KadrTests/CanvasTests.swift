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
}
