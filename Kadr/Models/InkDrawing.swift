import Foundation

enum InkPen: String, Codable, CaseIterable, Sendable, Identifiable {
    /// Thicker under pressure, thin at both ends
    case pen
    /// One width, like a technical pen
    case fineliner
    case highlighter
    var id: String { rawValue }

    var opacity: Double { self == .highlighter ? 0.38 : 1 }
    /// Times the chosen width
    var breadth: Double {
        switch self {
        case .pen: 1
        case .fineliner: 0.62
        case .highlighter: 4.6
        }
    }
}

struct InkPoint: Sendable, Hashable {
    /// Shares of the frame in which it was written, y down
    var x: Double
    var y: Double
    /// Seconds since the beginning of the stroke
    var time: Double
    /// Times the width of the stroke: pressure of the pencil, or speed of the finger
    var width: Double = 1
}

/// From touching the glass to leaving it
struct InkStroke: Sendable, Hashable, Codable {
    var pen: InkPen
    /// Number of the colour in the drawing
    var color: Int
    /// Share of the shorter side of the frame
    var width: Double
    /// When it began, in seconds since the writing did. Written to a running film: since the element came.
    var start: Double
    var points: [InkPoint]

    var length: Double { points.last?.time ?? 0 }

    init(pen: InkPen, color: Int, width: Double, start: Double, points: [InkPoint]) {
        (self.pen, self.color, self.width, self.start) = (pen, color, width, start)
        // What is kept is what is saved, so that a film opens exactly as it was closed.
        self.points = Self.unpacked(Self.packed(points))
    }

    // MARK: Saving

    private enum CodingKeys: String, CodingKey { case pen, color, width, start, points }

    init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        pen = try values.decode(InkPen.self, forKey: .pen)
        color = max(0, try values.decode(Int.self, forKey: .color))
        width = try values.decode(Double.self, forKey: .width)
        start = try values.decode(Double.self, forKey: .start)
        points = Self.unpacked(try values.decode(Data.self, forKey: .points))
    }

    func encode(to encoder: any Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encode(pen, forKey: .pen)
        try values.encode(color, forKey: .color)
        try values.encode(width, forKey: .width)
        try values.encode((start * 1000).rounded() / 1000, forKey: .start)
        try values.encode(Self.packed(points), forKey: .points)
    }

    /// Steps of the saved numbers: a fifth of a pixel of a 4K film, a millisecond, a fiftieth of the width
    private static let grid = (place: 16384.0, time: 1000.0, width: 50.0)

    /// Differences between neighbours, seven bits per byte: a point of handwriting takes about six bytes.
    private static func packed(_ points: [InkPoint]) -> Data {
        var data = Data()
        var last = [0, 0, 0, 0]
        for point in points {
            let now = [point.x * grid.place, point.y * grid.place, point.time * grid.time, point.width * grid.width].map { $0.isFinite ? Int(min(max($0, -1e8), 1e8).rounded()) : 0 }
            for index in 0..<4 {
                let step = now[index] - last[index]
                var rest = UInt64(bitPattern: Int64(step << 1 ^ step >> 63))
                while rest > 127 { data.append(UInt8(rest & 127) | 128); rest >>= 7 }
                data.append(UInt8(rest))
            }
            last = now
        }
        return data
    }

    private static func unpacked(_ data: Data) -> [InkPoint] {
        var points: [InkPoint] = []
        var last = [0, 0, 0, 0]
        var (index, value, shift) = (0, UInt64(0), UInt64(0))
        for byte in data {
            // A damaged file gives a strange line, never a crash.
            if shift < 63 { value |= UInt64(byte & 127) << shift }
            shift += 7
            guard byte < 128 else { continue }
            last[index] &+= Int(Int64(bitPattern: value >> 1) ^ -Int64(value & 1))
            (index, value, shift) = (index + 1, 0, 0)
            guard index == 4 else { continue }
            points.append(InkPoint(x: Double(last[0]) / grid.place, y: Double(last[1]) / grid.place, time: max(points.last?.time ?? 0, Double(last[2]) / grid.time), width: min(max(Double(last[3]) / grid.width, 0.05), 4)))
            index = 0
        }
        return points
    }
}

/// How the strokes come into the film
enum InkPace: String, Codable, CaseIterable, Sendable, Identifiable {
    /// As they were written, without the long pauses
    case written
    /// Within a chosen time
    case timed
    /// All at once
    case still
    /// Written to the running film: every stroke has its moment there
    case live
    var id: String { rawValue }
}

/// A page below the writing that covers the film
struct InkBoard: Codable, Sendable, Hashable {
    enum Paper: String, Codable, CaseIterable, Sendable, Identifiable {
        case cream, white, graphite
        var id: String { rawValue }
        var color: RGBAColor {
            switch self {
            case .cream: RGBAColor(hex: 0xF3EADA)
            case .white: RGBAColor(hex: 0xF8F8F6)
            case .graphite: RGBAColor(hex: 0x26282B)
            }
        }
        /// Dots and lines of the page
        var ruling: RGBAColor {
            switch self {
            case .cream: RGBAColor(hex: 0xCDBFA6)
            case .white: RGBAColor(hex: 0xC9CDD2)
            case .graphite: RGBAColor(hex: 0x43474C)
            }
        }
        var isDark: Bool { self == .graphite }
    }
    enum Pattern: String, Codable, CaseIterable, Sendable, Identifiable {
        case plain, dots, grid
        var id: String { rawValue }
    }
    var paper = Paper.cream
    var pattern = Pattern.plain
}

/// Writing or drawing on the film that appears as if somebody was writing it now
struct InkDrawing: Codable, Sendable, Hashable {
    var strokes: [InkStroke] = []
    /// Width by height of the frame in which it was written
    var ratio: Double
    var colors: [RGBAColor] = []
    var pace = InkPace.written
    /// Seconds of the writing when they are chosen
    var seconds = 3.0
    var board: InkBoard?
    /// The part of the writing that this element shows, in seconds of the whole. Set when an element is divided.
    var from: Double?
    var to: Double?

    static let ink = RGBAColor(hex: 0x23262B)
    /// Shares of the shorter side: thin, medium, thick
    static let widths = [0.0042, 0.0075, 0.0135]

    init(ratio: Double, board: InkBoard? = nil) { (self.ratio, self.board) = (ratio, board) }

    func color(of stroke: InkStroke) -> RGBAColor { colors.indices.contains(stroke.color) ? colors[stroke.color] : .cream }

    /// Number of a colour, which is added when it is new
    mutating func index(of color: RGBAColor) -> Int {
        if let known = colors.firstIndex(of: color) { return known }
        colors.append(color)
        return colors.count - 1
    }

    // MARK: Page

    /// The colour of the pen until somebody chooses another one
    static func usual(on board: InkBoard?) -> RGBAColor { board.map { !$0.paper.isDark } ?? false ? ink : .cream }

    /// A colour after a change of the page. An own one stays as long as it can be seen; honey on cream paper can.
    static func color(_ color: RGBAColor, from old: InkBoard?, to new: InkBoard?) -> RGBAColor {
        if color == usual(on: old) { return usual(on: new) }
        guard let paper = new?.paper.color else { return color }
        let contrast = FilmPalette.contrast(FilmPalette.luminance(color), FilmPalette.luminance(paper))
        return contrast < 1.4 ? usual(on: new) : color
    }

    /// Strokes on another page, with colours that can be read there
    mutating func recolored(_ strokes: [InkStroke], from old: InkBoard?, to new: InkBoard?) -> [InkStroke] {
        strokes.map { stroke in
            var stroke = stroke
            let was = color(of: stroke)
            // A highlighter is meant to be pale.
            let isOwn = stroke.pen == .highlighter && was != Self.usual(on: old)
            if !isOwn { stroke.color = index(of: Self.color(was, from: old, to: new)) }
            return stroke
        }
    }

    mutating func setBoard(_ new: InkBoard?) {
        strokes = recolored(strokes, from: board, to: new)
        board = new
    }

    /// When a stroke begins that is written while the film of a live drawing stands: never before the last one, and never by the clock on the wall
    /// - Parameter film: where the film stands, in seconds since the element came
    func moment(standing film: Double) -> Double {
        guard !strokes.isEmpty else { return max(0, film) }
        return max(InkTiming(self).total + InkTiming.pause, film)
    }

    /// Length of one unit of width in shares of the frame
    var unit: (x: Double, y: Double) { ratio >= 1 ? (1 / ratio, 1) : (1, ratio) }

    /// The part of the frame that is covered with ink; the whole frame with a page below. `nil` = nothing was written
    var area: CGRect? {
        if board != nil { return CGRect(x: 0, y: 0, width: 1, height: 1) }
        var (left, top, right, bottom) = (Double.infinity, Double.infinity, -Double.infinity, -Double.infinity)
        for stroke in strokes {
            // A little more for the bends of a curve between its points
            let room = stroke.width * stroke.pen.breadth * 0.5 + 0.004
            for point in stroke.points {
                let (x, y) = (room * max(point.width, 1) * unit.x, room * max(point.width, 1) * unit.y)
                (left, right) = (min(left, point.x - x), max(right, point.x + x))
                (top, bottom) = (min(top, point.y - y), max(bottom, point.y + y))
            }
        }
        return right > left && bottom > top ? CGRect(x: left, y: top, width: right - left, height: bottom - top) : nil
    }

    /// Brightness of the colour that covers most, for a tint of the whole drawing
    var tone: Double {
        if let board { return Self.brightness(board.paper.color) }
        var sums = [Double](repeating: 0, count: colors.count)
        for stroke in strokes where sums.indices.contains(stroke.color) { sums[stroke.color] += Double(stroke.points.count) * stroke.width * stroke.pen.breadth }
        return sums.indices.max { sums[$0] < sums[$1] }.map { Self.brightness(colors[$0]) } ?? 0.9
    }

    private static func brightness(_ color: RGBAColor) -> Double { max(0.08, color.red * 0.3 + color.green * 0.59 + color.blue * 0.11) }

    /// The stroke below a finger, the newest first
    /// - Parameter reach: share of the shorter side
    func stroke(at x: Double, _ y: Double, reach: Double) -> Int? {
        strokes.indices.reversed().first { index in
            let stroke = strokes[index]
            let limit = reach + stroke.width * stroke.pen.breadth / 2
            var last: (x: Double, y: Double)?
            for point in stroke.points {
                let now = (x: (point.x - x) / unit.x, y: (point.y - y) / unit.y)
                let from = last ?? now
                let (dx, dy) = (now.x - from.x, now.y - from.y)
                let share = min(max(-(from.x * dx + from.y * dy) / max(dx * dx + dy * dy, 1e-12), 0), 1)
                if hypot(from.x + dx * share, from.y + dy * share) < limit { return true }
                last = now
            }
            return false
        }
    }

    /// The same writing seen through a movement of the frame.
    /// - Parameter scale: how much larger it gets
    func moved(by matrix: Affine2D, scale: Double) -> InkDrawing {
        var copy = self
        for index in copy.strokes.indices {
            let stroke = copy.strokes[index]
            copy.strokes[index] = InkStroke(pen: stroke.pen, color: stroke.color, width: stroke.width * scale, start: stroke.start, points: stroke.points.map { point in
                let place = matrix.apply(point.x, point.y)
                return InkPoint(x: place.x, y: place.y, time: point.time, width: point.width)
            })
        }
        return copy
    }
}

// MARK: Time

/// When which part of a drawing is written
struct InkTiming: Sendable, Equatable {
    /// Longest pause between two strokes
    static let pause = 0.25
    /// Beginnings and ends of the strokes in seconds of the whole writing
    private(set) var spans: [TimeSpan] = []
    var total: Double { spans.last?.end ?? 0 }
    private let ink: (pace: InkPace, seconds: Double, from: Double?, to: Double?)

    static func == (a: InkTiming, b: InkTiming) -> Bool { a.spans == b.spans && a.ink == b.ink }

    init(_ drawing: InkDrawing) {
        ink = (drawing.pace, drawing.seconds, drawing.from, drawing.to)
        var (cursor, last) = (0.0, 0.0)
        for (index, stroke) in drawing.strokes.enumerated() {
            let gap = stroke.start - last
            if drawing.pace == .live {
                cursor = max(cursor, stroke.start)
            } else if index > 0 {
                // Erased and later strokes leave holes and overlaps: the hand moves on in its own time.
                cursor += gap < 0 ? Self.pause / 2 : min(gap, Self.pause)
            }
            // A dot takes a moment as well.
            let end = cursor + max(stroke.length, 0.03)
            spans.append(TimeSpan(start: cursor, end: end))
            (cursor, last) = (end, stroke.start + stroke.length)
        }
    }

    private var range: (from: Double, to: Double) {
        let from = min(max(ink.from ?? 0, 0), total)
        return (from, min(max(ink.to ?? total, from), total))
    }

    /// Seconds the writing takes in an element of this length. It is always finished before the element goes.
    /// - Parameters:
    ///   - lead: seconds before the first stroke
    ///   - exit: seconds in which the element leaves
    func length(in duration: Double, lead: Double, exit: Double) -> Double {
        guard ink.pace != .still else { return 0 }
        let (from, to) = range
        // The first half of a divided element goes on in the second one, so nothing waits at its end.
        let goesOn = ink.to != nil && to < total - 0.001
        let rest = goesOn ? 0 : exit + min(0.6, duration * 0.15)
        return min(ink.pace == .timed ? ink.seconds : to - from, max(0.05, duration - lead - rest))
    }

    /// How far the writing is, in seconds of the whole
    func written(at local: Double, of duration: Double, lead: Double, exit: Double) -> Double {
        let (from, to) = range
        guard ink.pace != .still else { return to }
        let length = length(in: duration, lead: lead, exit: exit)
        if ink.pace == .live, from == 0, to == total { return film(local - lead, in: length) }
        let share = (local - lead) / max(length, 0.001)
        return share >= 1 ? to : from + (to - from) * max(0, share)
    }

    /// Strokes written to the film keep their moment. Without room for all of them only the last ones hurry.
    private func film(_ local: Double, in length: Double) -> Double {
        if local >= length { return total }
        guard total > length else { return max(0, local) }
        let calm = spans.last { $0.start < length && total - $0.start <= (length - $0.start) * 4 }?.start ?? 0
        if local <= calm { return max(0, local) }
        return calm + (local - calm) * (total - calm) / max(length - calm, 0.001)
    }
}

extension InkDrawing {
    /// Both halves of an element that is divided while it is being written
    func divided(at local: Double, of duration: Double, lead: Double, exit: Double) -> (InkDrawing, InkDrawing) {
        let timing = InkTiming(self)
        let place = timing.written(at: local, of: duration, lead: lead, exit: exit)
        var (left, right) = (self, self)
        if place >= (to ?? timing.total) - 0.001 || pace == .still {
            right.pace = .still
        } else {
            (left.to, right.from) = (place, place)
            let length = timing.length(in: duration, lead: lead, exit: exit)
            // Both go on at the pace of the moment.
            (left.pace, right.pace) = (.timed, .timed)
            (left.seconds, right.seconds) = (max(0.05, local - lead), max(0.05, length - max(0, local - lead)))
        }
        return (left, right)
    }

    /// Seconds an element needs to show all of it calmly
    func comfortableLength(lead: Double, exit: Double) -> Double {
        let time = pace == .still ? 0 : pace == .timed ? seconds : InkTiming(self).total
        return lead + time + max(1.5, min(4, time * 0.4)) + exit
    }
}
