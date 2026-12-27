import XCTest
@testable import Kadr

/// Rows and places of the timeline, and gestures that go on while other work changes the film
final class TimelineTests: XCTestCase {
    private func bar(_ start: Double, _ end: Double, _ lane: TimelineLane = .overlays) -> TimelineBar {
        let id = UUID()
        return TimelineBar(id: id, lane: lane, selection: .overlay(id), start: start, end: end, title: "")
    }

    private func film() -> ProjectDocument {
        var film = ProjectDocument(name: "Test")
        let main = MediaItem(kind: .video, fileName: "a.mov", title: "A", duration: 30, width: 1920, height: 1080)
        film.media[main.id] = main
        film.clips = [VideoClip(mediaID: main.id, sourceStart: 2, sourceEnd: 12), VideoClip(mediaID: main.id, sourceStart: 20, sourceEnd: 30)]
        film.overlays = [OverlayClip(mediaID: main.id, start: 1, duration: 2)]
        film.titles = [TitleClip(text: "Tekst", start: 5, duration: 2, style: CaptionStyle())]
        return film
    }

    private func layout(_ bars: [TimelineBar], height: CGFloat = 260, scroll: CGFloat = 0) -> TimelineLayout {
        var lines: [TimelineLane: Int] = [.video: 1, .overlays: 1, .voice: 1]
        for bar in bars { lines[bar.lane] = max(lines[bar.lane] ?? 1, bar.lines) }
        return TimelineLayout(size: CGSize(width: 1180, height: height), headerWidth: TimelineLayout.header, pointsPerSecond: 60, currentTime: 2, lines: lines, scroll: scroll)
    }

    // MARK: Rows

    func testOverlappingElementsGetTheirOwnRows() {
        let bars = [bar(0, 3), bar(1, 4), bar(6, 8)].stacked()
        let layout = layout(bars)
        let rects = bars.map(layout.rect)
        XCTAssertTrue(rects[0].intersection(rects[1]).isEmpty)
        XCTAssertEqual(rects[0].height, rects[1].height, accuracy: 0.01)
        XCTAssertGreaterThanOrEqual(rects[0].height, 22, "still high enough for a name and a picture")
        XCTAssertEqual(rects[2].height, layout.row(.overlays).height, accuracy: 0.01, "nothing lies over it")
        XCTAssertLessThanOrEqual(rects[1].maxY, layout.row(.overlays).y + layout.row(.overlays).height + 0.01)
    }

    func testRowsAreUsedAgainAndHaveALimit() {
        XCTAssertEqual([bar(0, 3), bar(1, 9), bar(3, 5)].stacked().map(\.line), [0, 1, 0])
        let many = (0..<5).map { bar(Double($0) * 0.1, 5) }.stacked()
        XCTAssertEqual(many.map(\.lines), [3, 3, 3, 3, 3])
        XCTAssertTrue(many.allSatisfy { $0.line < 3 })
        XCTAssertEqual([bar(0, 2), bar(2, 4)].stacked().map(\.lines), [1, 1], "one after the other")
        XCTAssertEqual([bar(0, 2, .titles), bar(1, 4)].stacked().map(\.lines), [1, 1], "every track by itself")
        XCTAssertEqual([bar(0, 2, .video), bar(1, 4, .video)].stacked().map(\.lines), [1, 1], "shots overlap in their transition only")
    }

    func testTheFilmGivesUpHeightFirst() {
        let single = [bar(0, 2, .titles), bar(0, 2, .captions), bar(0, 2, .music)]
        let double = (single + [bar(1, 3, .titles), bar(0, 3), bar(1, 3)]).stacked()
        for bars in [single, double] {
            let layout = layout(bars, height: 262)
            XCTAssertLessThanOrEqual(layout.rows.last.map { $0.y + $0.height } ?? 0, 262.01)
            XCTAssertGreaterThanOrEqual(layout.row(.video).height, 46 - 0.01)
        }
        XCTAssertLessThan(layout(double, height: 262).row(.video).height, layout(single, height: 262).row(.video).height)
    }

    /// Every track, three titles and three graphics at once
    private func fullFilm() -> [TimelineBar] {
        let single = TimelineLane.allCases.map { bar(0, 2, $0) }
        return (single + [bar(0.5, 3, .titles), bar(1, 3, .titles), bar(0.5, 3), bar(1, 3)]).stacked()
    }

    func testEveryRowIsHighEnoughForAFingerAndCanBeReached() {
        for height in [CGFloat(150), 208, 254, 400, 900] {
            let bars = fullFilm()
            let start = layout(bars, height: height)
            for bar in bars { XCTAssertGreaterThanOrEqual(start.rect(bar).height, 22 - 0.01) }
            for (upper, lower) in zip(start.rows, start.rows.dropFirst()) { XCTAssertGreaterThanOrEqual(lower.y, upper.y + upper.height) }
            let end = layout(bars, height: height, scroll: 10_000)
            XCTAssertEqual(end.scroll, start.wholeHeight > height ? start.wholeHeight - height : 0, accuracy: 0.01)
            XCTAssertLessThanOrEqual(end.rows.last.map { $0.y + $0.height } ?? .infinity, height + 0.01, "the last track is seen")
            XCTAssertEqual(layout(bars, height: height, scroll: -50).scroll, 0)
            // Whatever is chosen can be brought into sight, from above and from below.
            for bar in bars {
                for from in [start, end] {
                    let shown = layout(bars, height: height, scroll: from.scroll(showing: bar)).rect(bar)
                    XCTAssertGreaterThanOrEqual(shown.minY, TimelineLayout.rulerHeight)
                    XCTAssertLessThanOrEqual(shown.maxY, height + 0.01)
                }
            }
        }
        XCTAssertGreaterThan(layout(fullFilm(), height: 254).overflow, 0)
        XCTAssertEqual(layout([bar(0, 2, .titles), bar(0, 2, .captions)], height: 254).overflow, 0)
    }

    func testNothingChangesItsRowInTheHand() {
        let before = [bar(0, 3), bar(1, 4), bar(8, 10)].stacked()
        let rows = Dictionary(uniqueKeysWithValues: before.map { ($0.id, $0.line) })
        XCTAssertEqual(before.stacked(keeping: rows, moving: [before[1].id]), before, "taken up, not moved yet")
        // The second one goes past the start of the first: sorted anew they would swap.
        var moved = before
        (moved[1].start, moved[1].end) = (-0.5, 2.5)
        XCTAssertEqual(moved.stacked().map(\.line), [1, 0, 0])
        XCTAssertEqual(moved.stacked(keeping: rows, moving: [before[1].id]).map(\.line), [0, 1, 0])
        // Far away it still keeps its row, and the others get their height back.
        (moved[1].start, moved[1].end) = (5, 7)
        let away = moved.stacked(keeping: rows, moving: [before[1].id])
        XCTAssertEqual(away.map(\.line), [0, 1, 0])
        XCTAssertEqual(away.map(\.lines), [1, 2, 1])
        // Over one that stands in its row it steps aside, and the other one stays.
        (moved[0].start, moved[0].end) = (8, 11)
        XCTAssertEqual(moved.stacked(keeping: rows, moving: [before[0].id]).map(\.line), [1, 1, 0])
    }

    func testTracksHaveDifferentNames() {
        XCTAssertEqual(Set(TimelineLane.allCases.map(\.title)).count, TimelineLane.allCases.count)
        XCTAssertNotEqual(L.Captions.arrangement, L.Captions.placement)
    }

    /// The two quick cuts are buttons where there is room, and never cost the other tools their names.
    func testTheQuickCutsTakeOnlySpareRoom() {
        XCTAssertTrue(BarPlan.fitting(width: 1180).hasTrims, "the smallest iPad on its side")
        XCTAssertFalse(BarPlan.fitting(width: 1180).hasCompare)
        XCTAssertFalse(BarPlan.fitting(width: 1180, comparesColours: true).hasTrims, "one full row: they are in the menu")
        XCTAssertTrue(BarPlan.fitting(width: 1180, comparesColours: true).hasCompare)
        XCTAssertEqual(BarPlan.fitting(width: 1180).editing, BarPlan.named)
        XCTAssertTrue(BarPlan.fitting(width: 820).hasTrims, "two rows")
        for width in stride(from: 320.0, through: 1600, by: 10) {
            let plan = BarPlan.fitting(width: width)
            guard plan.hasTrims, !plan.scrolls, plan.rows == 2 else { continue }
            let tools = (plan.editing.map { $0 * 10 + 14 + 124 } ?? BarPlan.icon * 12 + 5) + (plan.zooming ?? BarPlan.icon) * 3
            XCTAssertLessThanOrEqual(tools, width - 16)
        }
    }

    // MARK: The film below the playhead

    /// The piece that is drawn stays the same while the playhead moves a little, always covers the screen and always stands in the right place.
    func testTheDrawnPieceFollowsThePlayhead() {
        let base = layout([])
        var pieces: [TimelineLayout] = []
        for step in 0..<100 {
            let now = base.at(Double(step) * 0.1)
            let window = now.window
            if pieces.last != window.layout { pieces.append(window.layout) }
            for time in [now.visible.start, now.currentTime, now.visible.end] { XCTAssertEqual(window.x + window.layout.x(time), now.x(time), accuracy: 0.001) }
            XCTAssertLessThanOrEqual(window.x, now.headerWidth)
            XCTAssertGreaterThanOrEqual(window.x + window.layout.size.width, now.size.width)
        }
        XCTAssertLessThanOrEqual(pieces.count, 3, "100 steps, two or three drawings")
    }

    /// 20 minutes, 300 shots, 400 captions, 60 inserts
    func testALongFilmIsMadeReadyQuickly() {
        var film = ProjectDocument(name: "Test")
        let main = MediaItem(kind: .video, fileName: "a.mov", title: "A", duration: 1200, width: 1920, height: 1080)
        film.media[main.id] = main
        film.clips = (0..<300).map { VideoClip(mediaID: main.id, sourceStart: Double($0) * 4, sourceEnd: Double($0) * 4 + 3.9) }
        film.overlays = (0..<60).map { OverlayClip(mediaID: main.id, start: Double($0) * 19, duration: 25) }
        let edl = film.edl
        let start = Date()
        let content = TimelineContent(revision: 1, document: film, edl: edl, cues: [], soundLength: { _ in 1 })
        XCTAssertLessThan(Date().timeIntervalSince(start), 0.25, "without optimisation, on any machine")
        XCTAssertEqual(content.bars.count, 360)
        XCTAssertEqual(content.voice.count, 300)
        XCTAssertEqual(content.lines[.overlays], 2)
        XCTAssertEqual(content.pieces.count, 300)
    }

    // MARK: Gestures

    func testAGestureKeepsWhatOtherWorkBringsIn() throws {
        let start = film()
        var gesture = EditGesture(start)
        XCTAssertFalse(gesture.takeIn(start))
        // The first shot is shortened from its start, over the insert.
        let shot = start.clips[0].id
        var film = gesture.base
        film.moveEdge(of: shot, isStart: true, by: 6)
        XCTAssertTrue(film.overlays.isEmpty)
        XCTAssertEqual(film.parked?.count, 1)
        gesture.last = film

        // Meanwhile a recording arrives, and the words of the first one.
        let second = MediaItem(kind: .video, fileName: "b.mov", title: "B", duration: 8, width: 1920, height: 1080)
        let main = start.clips[0].mediaID
        film.media[second.id] = second
        film.clips.append(VideoClip(mediaID: second.id, sourceStart: 0, sourceEnd: 8))
        film.media[main]?.transcript = [TranscriptWord(text: "Słowo", start: 9, end: 9.5)]
        film.name = "Nowa nazwa"
        XCTAssertTrue(gesture.takeIn(film))

        // The next step starts from the film before the gesture, with the new things in it.
        XCTAssertEqual(gesture.base.clips.map(\.sourceStart), [2, 20, 0])
        XCTAssertEqual(gesture.base.overlays, start.overlays)
        XCTAssertNil(gesture.base.parked)
        XCTAssertEqual(gesture.base.titles, start.titles)
        XCTAssertEqual(gesture.base.media[main]?.transcript.count, 1)
        XCTAssertEqual(gesture.base.name, "Nowa nazwa")
        var next = gesture.base
        next.moveEdge(of: shot, isStart: true, by: 1)
        XCTAssertEqual(next.clips.map(\.sourceStart), [3, 20, 0])
        XCTAssertEqual(next.overlays.count, 1, "back again")
    }

    func testAGestureTakesInWhatWasRemovedOrChanged() {
        let start = film()
        var gesture = EditGesture(start)
        var film = start
        film.titles[0].start = 7
        gesture.last = film
        film.overlays = []
        film.titles[0].text = "Inny"
        film.markers = [TimelineMarker(time: 1)]
        XCTAssertTrue(gesture.takeIn(film))
        XCTAssertTrue(gesture.base.overlays.isEmpty)
        XCTAssertEqual(gesture.base.titles.map(\.text), ["Inny"])
        XCTAssertEqual(gesture.base.markers.count, 1)
        XCTAssertEqual(gesture.base.clips, start.clips)
    }

    // MARK: Deleting

    func testAShotTakesItsChosenElementsWithIt() {
        var film = film()
        film.titles[0].start = 4
        let ids: Set<UUID> = [film.clips[0].id, film.overlays[0].id, film.titles[0].id]
        let shot = film.clips[0]
        film.remove(ids)
        XCTAssertNil(film.parked, "nobody waits for a scene that was thrown away")
        film.editTimeline { $0.clips.insert(shot, at: 0) }
        XCTAssertTrue(film.overlays.isEmpty && film.titles.isEmpty)

        // Only the shot was chosen: then they come back with it.
        var other = self.film()
        let first = other.clips[0]
        other.remove([first.id])
        XCTAssertEqual(other.parked?.count, 2)
        other.editTimeline { $0.clips.insert(first, at: 0) }
        XCTAssertEqual([other.overlays.count, other.titles.count], [1, 1])
    }
}
