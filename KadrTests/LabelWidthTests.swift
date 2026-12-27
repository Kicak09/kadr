import XCTest
@testable import Kadr
#if canImport(UIKit)
import UIKit

/// The words of the studio fit into their places at 1180 points without getting smaller.
@MainActor
final class LabelWidthTests: XCTestCase {
    private let panels = PanelWidths.fitting(width: 1180, height: 820, ratio: 16.0 / 9)

    private func width(_ text: String, _ size: CGFloat, _ weight: UIFont.Weight = .medium) -> Double {
        Double((text as NSString).size(withAttributes: [.font: UIFont.systemFont(ofSize: size, weight: weight)]).width)
    }

    /// A row of buttons that share the room equally
    private func assertEqualParts(_ names: [String], in room: Double, padding: Double, icon: Double = 0, _ message: String) {
        let part = (room - 6 * Double(names.count - 1)) / Double(names.count)
        for name in names { XCTAssertLessThanOrEqual(width(name, 13) + icon + 2 * padding, part, "\(message): \(name)") }
    }

    func testChoicesFit() {
        // The words get what they need, so only their sum counts.
        func row(_ names: [String], _ room: Double) { XCTAssertLessThanOrEqual(names.reduce(0) { $0 + width($1, 12) + 6 } + Double(names.count - 1), room, names.joined(separator: ", ")) }
        row(SoundShelf.allCases.map(L.Audio.shelf), panels.left - 20)
        row(GraphicShelf.allCases.map(L.Graphics.shelf), panels.left - 14 - 44)
        row([L.Browser.onlyLooks, L.Browser.tab(.styles)], panels.left - 20)
        let tabs = BrowserTab.tabs.map { width(L.Browser.tab($0), 12, .semibold) + 8 }
        XCTAssertLessThanOrEqual(tabs.reduce(0) { $0 + max(40, $1) }, panels.left - 10)
    }

    func testFirstRowOfAnElementFits() {
        let seconds = 2 * (34 + 10 + 6.0)
        assertEqualParts([L.Timeline.startHere, L.Timeline.endHere], in: panels.right - 24 - seconds, padding: 5, "first row")
        assertEqualParts([L.Timeline.trimBefore, L.Timeline.trimAfter], in: panels.right - 24, padding: 5, "shot")
        assertEqualParts([L.Again.toShot, L.Again.toFilm], in: panels.right - 24, padding: 5, "reach")
        assertEqualParts([L.Again.copy, L.Again.moveHere], in: panels.right - 24, padding: 5, icon: 24, "copies")
        assertEqualParts([L.Again.pasteLook, L.Again.beside], in: panels.right - 24, padding: 5, icon: 24, "look")
        assertEqualParts([L.Colors.matchAll], in: panels.left - 20, padding: 11, icon: 24, "all colours")
    }

    func testToolsDoNotTouchEachOther() throws {
        let plan = BarPlan.fitting(width: 1180)
        let tool = try XCTUnwrap(plan.editing)
        let names = [L.Tool.film, L.Tool.graphic, L.Tool.title, L.Tool.sound, L.Tool.crop, L.Tool.split, L.Tool.delete, L.Again.copy, L.Again.paste, L.Tool.marker].map { width($0, 11, .regular) }
        // Three points on each side belong to the name itself.
        XCTAssertLessThanOrEqual(names.reduce(0) { $0 + max(tool, $1 + 6) }, tool * 10 + 9)
        for (left, right) in zip(names, names.dropFirst()) { XCTAssertGreaterThanOrEqual((max(tool, left + 6) - left) / 2 + (max(tool, right + 6) - right) / 2, 6) }
    }

    func testWritingToolsHaveNames() {
        // Each name stands below its picture in 44 points, with 3 points on both sides.
        let names = InkPen.allCases.map(L.Ink.short) + [L.Ink.eraser, L.Ink.board, L.Bar.undo, L.Bar.redo]
        for name in names { XCTAssertLessThanOrEqual(width(name, 11, .regular), 40, name) }
        let tools = 7 * 44 + 3 * 44 + 7 * 44.0
        let words = width(L.Common.cancel, 13) + 52 + 44 + width(L.Ink.live, 13) + 24 + 22
        XCTAssertLessThanOrEqual(tools + words + 4 * 9 + 4 + 8, 1180 - 20, "one row")
    }

    func testTrackNamesFit() {
        for lane in TimelineLane.allCases { XCTAssertLessThanOrEqual(width(lane.title, 11, .regular) + 14 + 5 + 10, TimelineLayout.header, lane.title) }
    }
}
#endif
