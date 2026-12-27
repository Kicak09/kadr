import XCTest
@testable import Kadr

final class InkTests: XCTestCase {
    /// A wavy line, as a pencil delivers it: 240 points a second
    private func wave(from start: Double, seconds: Double = 1, y: Double = 0.5, pen: InkPen = .pen, ratio: Double = 16.0 / 9) -> InkStroke {
        var capture = InkCapture(pen: pen, ratio: ratio, time: 100)
        let count = Int(seconds * 240)
        for number in 0...count {
            let share = Double(number) / Double(count)
            capture.add(x: 0.1 + 0.8 * share, y: y + 0.05 * sin(share * 20), time: 100 + share * seconds, force: 0.3 + 0.2 * sin(share * 6))
        }
        return capture.stroke(color: 0, width: InkDrawing.widths[1], start: start)
    }

    private func drawing(_ strokes: [InkStroke], ratio: Double = 16.0 / 9) -> InkDrawing {
        var drawing = InkDrawing(ratio: ratio)
        (drawing.strokes, drawing.colors) = (strokes, [.cream])
        return drawing
    }

    private func pixels(_ ink: InkDrawing, at moment: Double, width: Int = 320, height: Int = 80) -> [UInt8] {
        let raster = InkRaster(ink, width: width, height: height)
        _ = raster.write(until: moment)
        return raster.copy(raster.whole)
    }

    private func covered(_ pixels: [UInt8]) -> Int { stride(from: 3, to: pixels.count, by: 4).filter { pixels[$0] > 127 }.count }

    // MARK: Saving

    func testDrawingComesBackAsItWas() throws {
        var ink = drawing([wave(from: 0), wave(from: 1.4, y: 0.7, pen: .highlighter)])
        ink.board = InkBoard(paper: .graphite, pattern: .dots)
        ink.pace = .timed
        XCTAssertEqual(try JSONDecoder().decode(InkDrawing.self, from: JSONEncoder().encode(ink)), ink)
    }

    func testOldElementOpensWithoutWriting() throws {
        var clip = OverlayClip(mediaID: UUID(), start: 0, duration: 3)
        let old = try JSONEncoder().encode(clip)
        XCTAssertFalse(String(decoding: old, as: UTF8.self).contains("writing"))
        XCTAssertNil(try JSONDecoder().decode(OverlayClip.self, from: old).writing)
        clip.writing = drawing([wave(from: 0)])
        XCTAssertEqual(try JSONDecoder().decode(OverlayClip.self, from: JSONEncoder().encode(clip)), clip)
    }

    func testAPageOfNotesStaysSmall() throws {
        // Twelve lines of forty letters
        let strokes = (0..<480).map { number in
            var capture = InkCapture(pen: .pen, ratio: 1.5, time: 0)
            for step in 0...70 {
                let turn = Double(step) / 70 * 7
                capture.add(x: 0.05 + Double(number % 40) * 0.022 + 0.008 * cos(turn), y: 0.08 + Double(number / 40) * 0.07 + 0.016 * sin(turn * 1.3), time: Double(step) / 240, force: 0.4 + 0.2 * sin(turn))
            }
            return capture.stroke(color: 0, width: InkDrawing.widths[0], start: Double(number) * 0.4)
        }
        XCTAssertLessThan(try JSONEncoder().encode(drawing(strokes)).count, 200_000)
    }

    // MARK: Line

    func testSimplifyingKeepsTheLine() {
        let stroke = wave(from: 0)
        XCTAssertLessThan(stroke.points.count, 80)
        for number in 0...200 {
            let share = Double(number) / 200
            let place = (x: 0.1 + 0.8 * share, y: 0.5 + 0.05 * sin(share * 20))
            XCTAssertNotNil(drawing([stroke]).stroke(at: place.x, place.y, reach: 0.001))
        }
        XCTAssertNil(drawing([stroke]).stroke(at: 0.5, 0.8, reach: 0.02))
    }

    func testStrokeGetsThinAtItsEndsAndADotStaysRound() throws {
        let frame = CGRect(x: 0, y: 0, width: 1600, height: 900)
        let line = InkCurve.samples(of: wave(from: 0), in: frame)
        let middle = line[line.count / 2].radius
        XCTAssertLessThan(try XCTUnwrap(line.first).radius, middle * 0.6)
        XCTAssertLessThan(try XCTUnwrap(line.last).radius, middle * 0.6)
        XCTAssertEqual(InkCurve.samples(of: wave(from: 0, pen: .fineliner), in: frame).map(\.radius).min(), InkCurve.samples(of: wave(from: 0, pen: .fineliner), in: frame).map(\.radius).max())
        var dot = InkCapture(pen: .pen, ratio: 1, time: 0)
        dot.add(x: 0.5, y: 0.5, time: 0, force: 0.4)
        let samples = InkCurve.samples(of: dot.stroke(color: 0, width: 0.02, start: 0), in: frame)
        XCTAssertEqual(samples.count, 1)
        XCTAssertGreaterThan(samples[0].radius, 5)
    }

    func testCurvePassesThroughItsPointsInOrder() {
        let stroke = wave(from: 0)
        let samples = InkCurve.samples(of: stroke, in: CGRect(x: 0, y: 0, width: 1600, height: 900))
        for point in stroke.points { XCTAssertTrue(samples.contains { hypot($0.x - point.x * 1600, $0.y - point.y * 900) < 0.01 }) }
        XCTAssertTrue(zip(samples, samples.dropFirst()).allSatisfy { $0.time <= $1.time })
    }

    // MARK: Time

    func testLongPausesGetShortAndShortOnesStay() {
        let timing = InkTiming(drawing([wave(from: 0), wave(from: 1.1), wave(from: 9)]))
        XCTAssertEqual(timing.spans[1].start - timing.spans[0].end, 0.1, accuracy: 0.01)
        XCTAssertEqual(timing.spans[2].start - timing.spans[1].end, InkTiming.pause, accuracy: 0.01)
        XCTAssertEqual(timing.total, 3.35, accuracy: 0.02)
    }

    func testWritingIsAlwaysFinishedBeforeTheElementGoes() {
        for pace in InkPace.allCases {
            var ink = drawing([wave(from: 0, seconds: 3), wave(from: 3.2, seconds: 3)])
            (ink.pace, ink.seconds) = (pace, 5)
            let timing = InkTiming(ink)
            for duration in [0.4, 1, 3, 6, 20.0] {
                let exit = min(0.4, duration * 0.45)
                XCTAssertEqual(timing.written(at: duration - exit, of: duration, lead: 0, exit: exit), timing.total, accuracy: 1e-9, "\(pace) \(duration)")
            }
        }
    }

    func testPacesTakeTheirTime() {
        var ink = drawing([wave(from: 0, seconds: 2)])
        XCTAssertEqual(InkTiming(ink).written(at: 1.3, of: 10, lead: 0.3, exit: 0.4), 1, accuracy: 0.01)
        XCTAssertEqual(InkTiming(ink).written(at: 0.2, of: 10, lead: 0.3, exit: 0.4), 0)
        (ink.pace, ink.seconds) = (.timed, 4)
        XCTAssertEqual(InkTiming(ink).written(at: 2, of: 10, lead: 0, exit: 0.4), 1, accuracy: 0.01)
        ink.pace = .still
        XCTAssertEqual(InkTiming(ink).written(at: 0, of: 10, lead: 0, exit: 0.4), InkTiming(ink).total)
    }

    func testLiveStrokesKeepTheirMoment() {
        var ink = drawing([wave(from: 2), wave(from: 7)])
        ink.pace = .live
        let timing = InkTiming(ink)
        XCTAssertEqual(timing.spans.map(\.start), [2, 7])
        XCTAssertEqual(timing.written(at: 7.5, of: 12, lead: 0, exit: 0.4), 7.5, accuracy: 1e-9)
    }

    /// A letter corrected on the standing film, a minute later by the clock on the wall
    func testAStrokeAddedOnTheStandingFilmLeavesTheOthersInTime() {
        var ink = drawing([wave(from: 2), wave(from: 5)])
        ink.pace = .live
        XCTAssertEqual(ink.moment(standing: 5.5), 6.25, accuracy: 0.01)
        XCTAssertEqual(ink.moment(standing: 8), 8, accuracy: 0.01)
        ink.strokes.append(wave(from: ink.moment(standing: 5.5)))
        let timing = InkTiming(ink)
        XCTAssertEqual(timing.spans[0].start, 2, accuracy: 0.001)
        XCTAssertEqual(timing.spans[1].start, 5, accuracy: 0.001)
        XCTAssertEqual(timing.total, 7.25, accuracy: 0.02)
        XCTAssertEqual(drawing([]).moment(standing: 3), 3)
    }

    /// Too little room at the end of the film: only the last stroke hurries.
    func testWithoutRoomOnlyTheLastStrokesHurry() {
        var ink = drawing([wave(from: 2), wave(from: 5), wave(from: 6.3)])
        ink.pace = .live
        let timing = InkTiming(ink)
        for time in [1, 2.5, 5, 5.9] {
            XCTAssertEqual(timing.written(at: time, of: 7.5, lead: 0, exit: 0.2), time, accuracy: 0.001)
        }
        XCTAssertEqual(timing.written(at: 7.3, of: 7.5, lead: 0, exit: 0.2), timing.total, accuracy: 0.001)
        var last = 0.0
        for step in 0...150 {
            let now = timing.written(at: Double(step) * 0.05, of: 7.5, lead: 0, exit: 0.2)
            XCTAssertGreaterThanOrEqual(now, last)
            last = now
        }
    }

    // MARK: Page

    func testUsualInkCanBeReadOnEveryPage() {
        let boards = [nil] + InkBoard.Paper.allCases.map { InkBoard(paper: $0) }
        for old in boards {
            for paper in InkBoard.Paper.allCases {
                var ink = drawing([wave(from: 0)])
                ink.board = old
                ink.colors = [InkDrawing.usual(on: old)]
                ink.setBoard(InkBoard(paper: paper))
                let color = ink.color(of: ink.strokes[0])
                let contrast = FilmPalette.contrast(FilmPalette.luminance(color), FilmPalette.luminance(paper.color))
                XCTAssertGreaterThan(contrast, 7, "\(paper)")
            }
        }
    }

    func testOwnColoursStayWhileTheyCanBeSeen() {
        let honey = RGBAColor(hex: 0xE8C15A)
        let night = RGBAColor(hex: 0x2B2D30)
        var ink = drawing([wave(from: 0), wave(from: 1)])
        ink.colors = [honey, night]
        ink.strokes[1].color = 1
        ink.setBoard(InkBoard(paper: .cream))
        XCTAssertEqual(ink.strokes.map(ink.color), [honey, night])
        // Nearly the colour of the page
        ink.setBoard(InkBoard(paper: .graphite))
        XCTAssertEqual(ink.strokes.map(ink.color), [honey, .cream])
    }

    func testBothHalvesOfADividedElementGoOn() {
        let ink = drawing([wave(from: 0, seconds: 2), wave(from: 2.1, seconds: 2)])
        let whole = InkTiming(ink)
        let (left, right) = ink.divided(at: 1.5, of: 8, lead: 0, exit: 0.4)
        XCTAssertEqual(InkTiming(left).written(at: 1.5, of: 1.5, lead: 0, exit: 0), 1.5, accuracy: 0.01)
        XCTAssertEqual(InkTiming(left).written(at: 0.7, of: 1.5, lead: 0, exit: 0), 0.7, accuracy: 0.01)
        XCTAssertEqual(InkTiming(right).written(at: 0, of: 6.5, lead: 0, exit: 0.4), 1.5, accuracy: 0.01)
        for time in [1.6, 2.5, 4, 7] {
            XCTAssertEqual(InkTiming(right).written(at: time - 1.5, of: 6.5, lead: 0, exit: 0.4), whole.written(at: time, of: 8, lead: 0, exit: 0.4), accuracy: 0.01)
        }
        // Divided after the last word: the second half just shows it.
        XCTAssertEqual(ink.divided(at: 6, of: 8, lead: 0, exit: 0.4).1.pace, .still)
    }

    // MARK: Picture

    func testHalfTheTimeShowsHalfTheStroke() {
        var straight = InkCapture(pen: .fineliner, ratio: 2, time: 0)
        for number in 0...100 { straight.add(x: 0.1 + 0.008 * Double(number), y: 0.5, time: Double(number) / 100, force: 0.5) }
        let ink = drawing([straight.stroke(color: 0, width: 0.05, start: 0)], ratio: 2)
        let (none, half, all) = (covered(pixels(ink, at: 0)), covered(pixels(ink, at: 0.5)), covered(pixels(ink, at: 1)))
        XCTAssertLessThan(none, all / 20)
        XCTAssertEqual(Double(half) / Double(all), 0.5, accuracy: 0.05)
        let picture = pixels(ink, at: 0.5)
        var right: UInt8 = 0
        for row in 0..<80 { for column in 180..<320 { right = max(right, picture[(row * 320 + column) * 4 + 3]) } }
        XCTAssertEqual(right, 0, "Nothing is written there yet")
    }

    /// A jump back goes on from a picture that was kept, and shows the same as writing everything anew.
    func testAJumpBackShowsTheSamePicture() {
        var ink = drawing((0..<9).map { wave(from: Double($0) * 0.6, seconds: 0.5, y: 0.1 + Double($0) * 0.09, pen: $0 % 3 == 1 ? .highlighter : .pen) })
        ink.board = InkBoard(paper: .cream, pattern: .dots)
        let all = InkTiming(ink).total
        InkStops.shared.purge()
        let expected = stride(from: 0.0, through: all, by: all / 23).map { ($0, pixels(ink, at: $0, width: 200, height: 120)) }
        for (moment, picture) in expected.reversed() {
            let raster = InkRaster(ink, width: 200, height: 120, from: moment)
            XCTAssertEqual(raster.write(until: moment), raster.whole)
            XCTAssertEqual(raster.copy(raster.whole), picture, "\(moment)")
        }
        XCTAssertTrue(InkRaster(ink, width: 200, height: 120, from: all).isFinished)
        XCTAssertFalse(InkRaster(ink, width: 201, height: 120, from: all).isFinished, "Another size")
    }

    func testStepByStepAndAtOnceAreTheSamePicture() {
        var ink = drawing([wave(from: 0), wave(from: 1.2, y: 0.52, pen: .highlighter), wave(from: 2.3, y: 0.48, pen: .fineliner)])
        ink.colors = [RGBAColor(hex: 0xE8C15A)]
        for board in [nil, InkBoard(paper: .white, pattern: .grid)] {
            ink.board = board
            let raster = InkRaster(ink, width: 300, height: 170)
            var picture = [UInt8](repeating: 0, count: 300 * 170 * 4)
            for moment in stride(from: 0, through: 3.4, by: 1.0 / 30) {
                // Only what is reported as changed is copied, as into a texture.
                if let region = raster.write(until: moment) {
                    let part = raster.copy(region)
                    for row in 0..<region.height {
                        let to = ((region.top + row) * 300 + region.left) * 4
                        picture.replaceSubrange(to..<to + region.width * 4, with: part[row * region.width * 4..<(row + 1) * region.width * 4])
                    }
                }
                XCTAssertEqual(picture, pixels(ink, at: moment, width: 300, height: 170), "\(moment)")
            }
            XCTAssertTrue(raster.isFinished)
        }
    }

    func testInkFillsItsPictureAndAPageFillsTheFilm() {
        var ink = drawing([wave(from: 0)])
        let picture = pixels(ink, at: 9)
        func column(_ x: Int) -> UInt8 { (0..<80).map { picture[($0 * 320 + x) * 4 + 3] }.max() ?? 0 }
        XCTAssertGreaterThan(column(8), 0)
        XCTAssertGreaterThan(column(311), 0)
        ink.board = InkBoard()
        let page = pixels(ink, at: 0)
        XCTAssertTrue(stride(from: 3, to: page.count, by: 4).allSatisfy { page[$0] == 255 })
        XCTAssertEqual([page[2], page[1], page[0]], [0xF3, 0xEA, 0xDA])
    }

    // MARK: Place

    func testWritingOnGoesOnWhereItIsSeen() throws {
        let ink = drawing([wave(from: 0)])
        let area = try XCTUnwrap(ink.area)
        let aspect = 16.0 / 9
        let rest = CGRect(x: 0.2, y: 0.3, width: area.width * 0.8, height: area.height * 0.8)
        let place = InkPlacement.place(area, rest: rest)
        let seen = InkPlacement.seen(ink, rest: rest, place: place, crop: nil, isMirrored: false, aspect: aspect)
        for (a, b) in zip(ink.strokes[0].points, seen.strokes[0].points) {
            XCTAssertEqual(a.x, b.x, accuracy: 2e-4)
            XCTAssertEqual(a.y, b.y, accuracy: 2e-4)
        }
        XCTAssertEqual(ink.strokes[0].width, seen.strokes[0].width, accuracy: 1e-6)
        let mirrored = InkPlacement.seen(ink, rest: rest, place: place, crop: nil, isMirrored: true, aspect: aspect)
        XCTAssertEqual(mirrored.strokes[0].points[0].x, Double(area.maxX - (ink.strokes[0].points[0].x - area.minX)), accuracy: 2e-4)
    }

    /// What was turned and moved keeps its movements when somebody writes on it.
    func testMovementsStayAfterWritingOn() {
        var shown = FrameTransform()
        (shown.x, shown.y, shown.scale, shown.rotation) = (0.1, -0.05, 1.4, 20)
        var later = shown
        (later.x, later.rotation) = (0.3, 50)
        var track = TransformTrack(base: shown)
        track.setKey(shown, at: 0)
        track.setKey(later, at: 2)
        let (rest, newRest) = (CGRect(x: 0.3, y: 0.3, width: 0.3, height: 0.2), CGRect(x: 0.2, y: 0.2, width: 0.5, height: 0.4))
        let aspect = 16.0 / 9
        let new = InkPlacement.place(CGRect(x: 0.35, y: 0.1, width: 0.5, height: 0.4), rest: newRest)
        let carried = InkPlacement.carried(track, shown: shown, rest: rest, new: new, newRest: newRest, aspect: aspect)
        XCTAssertEqual(carried.value(at: 0).x, new.x, accuracy: 1e-9)
        XCTAssertEqual(carried.value(at: 0).rotation, 0, accuracy: 1e-9)
        XCTAssertEqual(carried.value(at: 2).rotation, 30, accuracy: 1e-9)
        // A corner of the new picture takes the same way as the point of the old one that lay there.
        let corner = (x: 0.35, y: 0.1)
        let old = shown.matrix(aspect: aspect, pivot: (0.45, 0.4)).inverse.then(later.matrix(aspect: aspect, pivot: (0.45, 0.4))).apply(corner.x, corner.y)
        let now = carried.value(at: 2).matrix(aspect: aspect, pivot: (0.45, 0.4)).apply(0.2, 0.2)
        XCTAssertEqual(old.x, now.x, accuracy: 1e-6)
        XCTAssertEqual(old.y, now.y, accuracy: 1e-6)
    }

    // MARK: Title animation "Pismo"

    func testAHandWritesWordAfterWord() {
        let title = TitleClip(text: "Zażółć gęślą jaźń", start: 0, duration: 6, style: CaptionStyle())
        let (cue, hand) = (title.cue, HandPace(title.cue))
        XCTAssertEqual(hand.pace, 14)
        var before = 0
        for word in cue.words {
            let (from, to) = (Double(before) / hand.pace, Double(before + word.text.count) / hand.pace)
            XCTAssertEqual(hand.share(of: word, at: from, before: before), 0)
            XCTAssertEqual(hand.share(of: word, at: (from + to) / 2, before: before), 0.5, accuracy: 1e-9)
            XCTAssertEqual(hand.share(of: word, at: to, before: before), 1, accuracy: 1e-9)
            before += word.text.count + 1
        }
        // A short title is written faster, so that it can be read.
        let short = HandPace(TitleClip(text: "Zażółć gęślą jaźń", start: 0, duration: 1, style: CaptionStyle()).cue)
        XCTAssertEqual(short.length, 0.6, accuracy: 1e-9)
    }

    func testMovedWritingKeepsItsShape() {
        let ink = drawing([wave(from: 0)])
        let moved = ink.moved(by: Affine2D(a: 0.5, b: 0, c: 0, d: 0.5, tx: 0.25, ty: 0.25), scale: 0.5)
        XCTAssertEqual(moved.strokes[0].width, ink.strokes[0].width * 0.5, accuracy: 1e-9)
        for (a, b) in zip(ink.strokes[0].points, moved.strokes[0].points) { XCTAssertEqual(a.x * 0.5 + 0.25, b.x, accuracy: 1e-4) }
    }
}
