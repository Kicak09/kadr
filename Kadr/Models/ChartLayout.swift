import Foundation

/// One stroke, surface or line of text of a chart. Drawn by `ChartDrawing`, so that everything that can be wrong is tested without a screen.
struct ChartMark: Sendable, Equatable {
    enum Tone: Sendable { case main, accent, ground }
    enum Side: Sendable { case leading, middle, trailing }

    struct Words: Sendable, Equatable {
        /// What stands there in the end; it takes the room from the beginning, so that nothing moves aside while digits count.
        var whole: String
        var shown: String
        /// Side of `x` and the line on which the letters stand
        var side: Side
        var x: Double
        var baseline: Double
        var size: Double
    }

    enum Shape: Sendable, Equatable {
        /// - fill: strength of the surface inside, 0 = none
        case path([CGPoint], isClosed: Bool, width: Double, fill: Double)
        case words(Words)
    }

    var shape: Shape
    var tone = Tone.main
    var opacity = 1.0
}

/// Places everything of a chart in a picture 1000 wide. Letters are measured by whoever draws them.
struct ChartLayout {
    /// Width of a text at size 1
    typealias Measure = (String) -> Double

    static let width = 1000.0
    private static let (stroke, thin) = (16.0, 5.0)
    /// Letters smaller than this cannot be read on a phone.
    static let least = 34.0

    private let spec: ChartSpec
    private let parts: [Double]
    private let measure: Measure
    private let height: Double
    private var marks: [ChartMark] = []
    /// What is still free
    private var (left, right, top, bottom) = (0.0, 0.0, 0.0, 0.0)
    private var room: Double { right - left }

    /// - Parameters:
    ///   - ratio: width by height of the picture
    ///   - parts: how far every value has grown
    static func marks(_ spec: ChartSpec, ratio: Double, parts: [Double], measure: @escaping Measure) -> [ChartMark] {
        var layout = ChartLayout(spec, ratio: ratio, parts: parts, measure: measure)
        layout.draw()
        return layout.marks
    }

    private init(_ spec: ChartSpec, ratio: Double, parts: [Double], measure: @escaping Measure) {
        (self.spec, self.parts, self.measure, height) = (spec, parts, measure, Self.width / min(max(ratio, 0.2), 8))
        let edge = min(spec.ground == .none ? 28 : 64, height * 0.12)
        (left, right, top, bottom) = (edge, Self.width - edge, edge, height - edge)
    }

    private mutating func draw() {
        if spec.ground != .none {
            marks.append(ChartMark(shape: .path(Self.rounded(CGRect(x: 0, y: 0, width: Self.width, height: height), 44), isClosed: true, width: 0, fill: 1), tone: .ground))
        }
        if let title = spec.title, !title.isEmpty {
            let wanted = min(60, height * 0.14)
            // A long title gets a second line before its letters get small.
            let lines = measure(title) * min(wanted, 46) > room && height > 500 ? Self.halves(title, measure) : [title]
            let (size, words, _) = fitted(lines, size: wanted, room: room)
            for (index, line) in words.enumerated() { add(line, .leading, left, top + size * (0.8 + 1.15 * Double(index)), size) }
            top += size * (1.45 + 1.15 * Double(words.count - 1))
        }
        switch spec.kind {
        case .number, .ring: ring()
        case .pie: pie()
        case .bars: bars()
        case .rows, .comparison: rows()
        case .line: line()
        case .progress: progress()
        case .battery: battery()
        }
    }

    // MARK: One value

    private mutating func ring() {
        let radius = max(20, min(room, bottom - top) / 2 - 18)
        let middle = CGPoint(x: Self.width / 2, y: (top + bottom) / 2)
        if spec.kind == .number {
            // The circle is only a frame, drawn while the digits run.
            path(Self.arc(middle, radius, 0, 360 * parts[0]), tone: spec.accent == nil ? .main : .accent)
        } else {
            path(Self.arc(middle, radius, 0, 360), width: 11, opacity: 0.45)
            let part = min(1, spec.values[0].value / spec.top) * parts[0]
            if part > 0.001 { path(Self.arc(middle, radius, 0, 360 * part), width: radius * 0.14, tone: spec.accent == nil ? .main : .accent) }
        }
        guard spec.showsValues || spec.kind == .number else { return label(spec.values[0].label, at: middle, radius) }
        let whole = spec.text(spec.values[0].value)
        let size = min(radius * 0.72, radius * 1.42 / measure(whole))
        let hasLabel = spec.values[0].label != nil
        number(0, .middle, middle.x, middle.y + size * 0.36 - (hasLabel ? size * 0.18 : 0), size)
        if hasLabel { label(spec.values[0].label, at: CGPoint(x: middle.x, y: middle.y + size * 0.36 + radius * 0.16), radius) }
    }

    private mutating func label(_ text: String?, at place: CGPoint, _ radius: Double) {
        guard let text else { return }
        let (size, words, _) = fitted([text], size: radius * 0.2, least: radius * 0.13, room: radius * 1.35)
        add(words[0], .middle, place.x, place.y + size * 0.36, size)
    }

    private mutating func progress() {
        let hasWords = spec.showsValues || spec.values[0].label != nil
        let size = min(104, (bottom - top) * 0.46)
        let bar = min(38, (bottom - top) * 0.2)
        let whole = hasWords ? size * 0.72 + size * 0.42 + bar : bar
        let start = (top + bottom - whole) / 2
        if hasWords {
            let baseline = start + size * 0.72
            let taken = spec.showsValues ? min(room * 0.7, measure(spec.text(spec.values[0].value)) * size) : 0
            if spec.showsValues { number(0, .trailing, right, baseline, min(size, room * 0.7 / measure(spec.text(spec.values[0].value)))) }
            if let text = spec.values[0].label {
                let (small, words, _) = fitted([text], size: size * 0.62, room: room - taken - 40)
                add(words[0], .leading, left, baseline, small)
            }
        }
        beam(min(1, spec.values[0].value / spec.top) * parts[0], y: start + whole - bar / 2, width: bar, tone: spec.accent == nil ? .main : .accent, hasTrack: true)
    }

    private mutating func battery() {
        let text = spec.values[0].label
        let free = bottom - top
        // The number stands below: neither cream nor ink can be read on the filled part.
        let size = spec.showsValues ? min(150, free * 0.24) : 0
        let small = text == nil ? 0 : min(56, free * 0.1)
        let words = (size > 0 ? size * 1.12 : 0) + (small > 0 ? small * 1.5 : 0)
        let high = min(free - words, room * 0.46) - Self.stroke
        let wide = high * 1.95
        let start = (top + bottom - high - words) / 2
        let body = CGRect(x: Self.width / 2 - wide / 2 - 14, y: start, width: wide, height: high)
        path(Self.rounded(body, high * 0.16), isClosed: true)
        path([CGPoint(x: body.maxX + 30, y: body.midY - high * 0.15), CGPoint(x: body.maxX + 30, y: body.midY + high * 0.15)], width: 22)
        let inside = body.insetBy(dx: Self.stroke * 1.9, dy: Self.stroke * 1.9)
        let part = min(1, spec.values[0].value / spec.top) * parts[0]
        if part > 0.004 {
            let fill = CGRect(x: inside.minX, y: inside.minY, width: inside.width * part, height: inside.height)
            path(Self.rounded(fill, min(high * 0.08, fill.width / 2)), isClosed: true, width: 0, fill: 1, tone: spec.accent == nil ? .main : .accent)
        }
        var baseline = start + high + size * 1.02
        if size > 0 { number(0, .middle, Self.width / 2, baseline, min(size, room / measure(spec.text(spec.values[0].value)))) }
        if let text {
            baseline += small * 1.4
            let (small, words, _) = fitted([text], size: small, least: min(small, Self.least), room: room)
            add(words[0], .middle, Self.width / 2, baseline, small)
        }
    }

    // MARK: Bars

    private mutating func bars() {
        let slot = room / Double(spec.values.count)
        noteUnit(slot)
        let base = labels(slot)
        let size = valueSize(slot - 22)
        let roof = top + (spec.showsValues ? size * 1.15 : 0)
        lines(roof, base)
        path([CGPoint(x: left, y: base), CGPoint(x: right, y: base)])
        let wide = min(slot * 0.56, 150) - Self.stroke
        for (index, value) in spec.values.enumerated() {
            let middle = left + slot * (Double(index) + 0.5)
            let high = max(0, min(1, value.value / spec.top)) * (base - roof) * parts[index]
            if high > 2 {
                let (a, b) = (middle - wide / 2, middle + wide / 2)
                let corners = [CGPoint(x: a, y: base), CGPoint(x: a, y: base - high), CGPoint(x: b, y: base - high), CGPoint(x: b, y: base)]
                path(corners, fill: spec.accent == index ? 0.3 : 0, tone: tone(index))
            }
            if spec.showsValues { number(index, .middle, middle, base - high - size * 0.36, size, opacity: appearing(index)) }
        }
    }

    private mutating func rows() {
        let count = Double(spec.values.count)
        let slot = min((bottom - top) / count, spec.kind == .comparison ? 300 : 210)
        let start = (top + bottom - slot * count) / 2
        if slot < 95 { return narrowRows(slot, start) }
        let hasWords = spec.showsValues || spec.values.contains { $0.label != nil }
        var size = min(spec.kind == .comparison ? 76 : 60, slot * 0.46)
        let bar = min(spec.kind == .comparison ? 46 : 32, slot * (hasWords ? 0.2 : 0.4))
        if spec.showsValues { size = min(size, room * 0.6 / (spec.values.map { measure(spec.text($0.value)) }.max() ?? 1)) }
        let taken = spec.showsValues ? (spec.values.map { measure(spec.text($0.value)) }.max() ?? 0) * size + 36 : 0
        let small = fitted(spec.values.map { $0.label ?? "" }, size: size * 0.86, room: room - taken)
        for index in spec.values.indices {
            let y = start + slot * Double(index)
            // Words and bar are one group in the middle of their row.
            let group = hasWords ? size * 0.72 + size * 0.34 + bar : bar
            let from = y + (slot - group) / 2
            if hasWords {
                if spec.showsValues { number(index, .trailing, right, from + size * 0.72, size, opacity: appearing(index)) }
                if spec.values[index].label != nil { add(small.words[index], .leading, left, from + size * 0.72, small.size, opacity: spec.pause > 0 ? appearing(index) : 1) }
            }
            beam(min(1, spec.values[index].value / spec.top) * parts[index], y: from + group - bar / 2, width: bar, tone: tone(index), hasTrack: false)
        }
    }

    /// Many rows in a low picture: name, bar and number share one line, so that the letters stay large.
    private mutating func narrowRows(_ slot: Double, _ start: Double) {
        let size = min(46, slot * 0.6)
        let digits = spec.showsValues ? (spec.values.map { measure(spec.text($0.value)) }.max() ?? 0) * size : 0
        let names = fitted(spec.values.map { $0.label ?? "" }, size: size, least: size * 0.8, room: room * 0.36)
        let named = (names.words.map(measure).max() ?? 0) * names.size
        let full = (left, right)
        for index in spec.values.indices {
            let y = start + slot * (Double(index) + 0.5)
            if spec.showsValues { number(index, .trailing, full.1, y + size * 0.36, size, opacity: appearing(index)) }
            if spec.values[index].label != nil { add(names.words[index], .leading, full.0, y + names.size * 0.36, names.size, opacity: spec.pause > 0 ? appearing(index) : 1) }
            (left, right) = (full.0 + (named > 0 ? named + 24 : 0), full.1 - (digits > 0 ? digits + 24 : 0))
            beam(min(1, spec.values[index].value / spec.top) * parts[index], y: y, width: slot * 0.34, tone: tone(index), hasTrack: false)
            (left, right) = full
        }
    }

    // MARK: Line

    private mutating func line() {
        let count = spec.values.count
        let slot = room / Double(count)
        let second = spec.second
        if second != nil, let names = spec.names, names.contains(where: { !$0.isEmpty }) { legend(names) }
        noteUnit(slot)
        let base = labels(slot)
        let size = second == nil ? valueSize(slot - 16) : valueSize(slot * 1.6)
        // With little room only the end and the chosen value have numbers.
        let showsAll = spec.showsValues && second == nil && size >= 40
        let shown = spec.showsValues ? size * 1.3 : 0
        let all = spec.values.map(\.value) + (second ?? [])
        let low = min(0, all.min() ?? 0)
        let high = max(spec.top, low + 1e-9, (all.max() ?? 0))
        let floor = base - (low < 0 ? shown : 0)
        let roof = top + shown
        func y(_ value: Double) -> Double { floor - (value - low) / max(high - low, 1e-9) * (floor - roof) }
        lines(roof, floor)
        // Where it says zero, not at the lower edge
        path([CGPoint(x: left, y: y(0)), CGPoint(x: right, y: y(0))])

        let accent: ChartMark.Tone = spec.accent == nil ? .main : .accent
        for (series, values) in [spec.values.map(\.value), second ?? []].enumerated().reversed() where !values.isEmpty {
            let color = series == 0 ? accent : .main
            let places = values.enumerated().map { CGPoint(x: left + slot * (Double($0.offset) + 0.5), y: y($0.element)) }
            // The first value only appears; from there on the pen moves.
            let head = parts.lastIndex { $0 > 0 } ?? 0
            let from = max(0, head - 1)
            let part = head == 0 ? 0 : parts[head]
            let tip = CGPoint(x: places[from].x + (places[head].x - places[from].x) * part, y: places[from].y + (places[head].y - places[from].y) * part)
            let drawn = Array(places.prefix(from + 1)) + [tip]
            let begun = min(1, parts[0] * 3)
            if spec.area, series == 0, head > 0 {
                path(drawn + [CGPoint(x: tip.x, y: y(0)), CGPoint(x: places[0].x, y: y(0))], isClosed: true, width: 0, fill: 0.2, tone: color)
            }
            if head > 0 { path(drawn, width: series == 0 ? Self.stroke : 11, tone: color, opacity: series == 0 ? 1 : 0.8) }
            for index in places.indices where index <= from || (index == head && part >= 1) {
                path(Self.arc(places[index], 7, 0, 360), isClosed: true, width: Self.stroke, fill: 1, tone: series == 0 && index == spec.accent ? .accent : .main, opacity: index == 0 ? begun : 1)
            }
            if part < 1, head > 0 { path(Self.arc(tip, 9, 0, 360), isClosed: true, width: Self.stroke, fill: 1, tone: color) }
            guard spec.showsValues else { continue }
            let spots = places.indices.map { spot($0, places, written(values[$0]), size, other: second.map { (series == 0 ? $0 : spec.values.map(\.value)).map(y) }, zero: y(0)) }
            for index in places.indices where index < head {
                // Each number stays where the pen has left it.
                let left = index < head - 1 ? 1 : min(max((part - 0.45) / 0.4, 0), 1)
                guard showsAll || (series == 0 && index == spec.accent && second == nil) else { continue }
                add(written(values[index]), .middle, spots[index].x, spots[index].y, size, opacity: left)
            }
            let value = head == 0 ? spec.counted(values[0], parts[0]) : part >= 1 ? values[head] : spec.counted(values[from] + (values[head] - values[from]) * part, 0.999_999)
            // From below the line to above it and back: the number is away while it changes sides.
            let changes = spots[from].isBelow != spots[head].isBelow
            let side = changes ? (part < 0.5 ? from : head) : from
            let end = changes ? side : head
            let x = tip.x + (spots[side].x - places[side].x) * (1 - part) + (spots[end].x - places[end].x) * part
            let height = tip.y + (spots[side].y - places[side].y) * (1 - part) + (spots[end].y - places[end].y) * part
            add(written(value), .middle, head == 0 ? spots[0].x : x, head == 0 ? spots[0].y : height, size, opacity: begun * (changes ? min(1, abs(part - 0.5) * 5) : 1))
        }
    }

    /// Where the number of a point stands: off the line, inside the frame
    /// - Parameters:
    ///   - other: heights of the other line
    ///   - zero: height of the axis
    private func spot(_ index: Int, _ places: [CGPoint], _ text: String, _ size: Double, other: [Double]?, zero: Double) -> (x: Double, y: Double, isBelow: Bool) {
        let (x, y) = (Double(places[index].x), Double(places[index].y))
        let half = measure(text) * size / 2
        let (over, under) = (y - size * 0.5 - 6, y + size * 1.22 + 6)
        func inside(_ x: Double) -> Double { min(max(x, left + half), right - half) }
        // Above the axis a number below its point must not touch it.
        let hasRoom = y > zero + 1 || under + 14 < zero
        if let other {
            let isLower = y > other[index] || (y == other[index] && index % 2 == 1)
            if isLower { return hasRoom ? (inside(x), under, true) : (inside(x), over, false) }
            // The lower number has no room below its own line and stands between both.
            let isTaken = other[index] <= zero && other[index] + size * 1.22 + 20 >= zero
            return (inside(x), isTaken ? min(over, other[index] - size * 0.5 - 6 - size * 1.1) : over, false)
        }
        let before = index > 0 ? Double(places[index - 1].y) : y, after = index < places.count - 1 ? Double(places[index + 1].y) : y
        // A line that climbs like a wall would cut the corner of the number.
        let step = places.count > 1 ? Double(places[1].x - places[0].x) : 1
        let aside = max(abs(after - y), abs(before - y)) > step * 1.2 ? half + 4 : half - 16
        let isSteep = abs(before - after) > 40
        if before < y, after < y, hasRoom { return (inside(x), under, true) }
        if before > y, after > y { return (inside(x), over, false) }
        guard isSteep else { return y > zero + 1 ? (inside(x), under, true) : (inside(x), over, false) }
        // On a slope one side above and the other one below is free.
        let isRising = before > after
        let above = (x: isRising ? x - aside : x + aside, y: over, isBelow: false)
        let below = (x: isRising ? x + aside : x - aside, y: under, isBelow: true)
        let fitsAbove = abs(inside(above.x) - above.x) < half * 0.2
        let best = hasRoom && (y > zero + 1 || !fitsAbove) ? below : above
        return (inside(best.x), best.y, best.isBelow)
    }

    private mutating func legend(_ names: [String]) {
        let size = 42.0
        let fit = fitted(Array(names.prefix(2)).map { $0.isEmpty ? "–" : $0 }, size: size, room: (room - 160) / 2)
        var x = left
        for (index, name) in fit.words.enumerated() {
            path([CGPoint(x: x + 8, y: top + size * 0.45), CGPoint(x: x + 44, y: top + size * 0.45)], width: index == 0 ? Self.stroke : 11, tone: index == 0 && spec.accent != nil ? .accent : .main, opacity: index == 0 ? 1 : 0.8)
            add(name, .leading, x + 66, top + size * 0.8, fit.size)
            x += 66 + measure(name) * fit.size + 48
        }
        top += size * 1.5
    }

    // MARK: Circle

    private mutating func pie() {
        let values = spec.values.map(\.value)
        let open = max(1, spec.top / max(values.reduce(0, +), 1e-9))
        let angles = spec.shares.map { $0 * 360 / open }
        let hasLabels = spec.values.contains { $0.label != nil }
        let hasWords = spec.showsValues || hasLabels
        let (size, small) = (56.0, 44.0)
        let widest = max(spec.showsValues ? (values.map { measure(spec.text($0)) }.max() ?? 0) * size : 0, hasLabels ? min(250, (spec.values.map { measure($0.label ?? "") }.max() ?? 0) * small) : 0)
        let reach = 44.0
        let radius = max(60, min((bottom - top) / 2, hasWords ? room / 2 - reach - max(150, min(widest, 270)) : room / 2) - Self.stroke / 2)
        let middle = CGPoint(x: Self.width / 2, y: (top + bottom) / 2)
        let side = room / 2 - radius - reach
        let block = (spec.showsValues ? size * 0.95 : 0) + (hasLabels ? small * 1.15 : 0) + 14
        // Many narrow slices at one spot: the circle begins elsewhere, so that their words stand beside them.
        func distance(_ turn: Double) -> Double {
            var (from, places): (Double, [(isRight: Bool, y: Double)]) = (turn, [])
            for angle in angles {
                let half = (from + angle / 2) * .pi / 180
                from += angle
                if angle > 0.01 { places.append((sin(half) >= 0, middle.y - cos(half) * (radius + 26))) }
            }
            return [true, false].map { isRight -> Double in
                let own = places.filter { $0.isRight == isRight }.map(\.y).sorted()
                let apart = own.isEmpty ? 0 : min(block, (bottom - top) / Double(own.count))
                return zip(own, Self.spread(own, apart: apart, from: top + apart / 2, to: bottom - apart / 2)).map { abs($0 - $1) }.max() ?? 0
            }.max() ?? 0
        }
        let start = hasWords && distance(0) > block * 1.6 ? stride(from: 0.0, to: 360, by: 15).min { distance($0) < distance($1) } ?? 0 : 0
        let stroke = min(Self.stroke, radius * 0.07)

        var entries: [(index: Int, angle: Double, isRight: Bool, y: Double)] = []
        var from = start
        for (index, angle) in angles.enumerated() {
            let (a, drawn) = (from, angle * parts[index])
            from += angle
            guard angle > 0.01 else { continue }
            if parts[index] > 0.001 { path(Self.slice(middle, radius, a, a + drawn), isClosed: true, width: stroke, fill: spec.accent == index ? 0.35 : 0, tone: tone(index)) }
            let half = (a + angle / 2) * .pi / 180
            entries.append((index, half, sin(half) >= 0, middle.y - cos(half) * (radius + 26)))
        }
        guard hasWords else { return }
        for isRight in [true, false] {
            let own = entries.filter { $0.isRight == isRight }.sorted { $0.y < $1.y }
            guard !own.isEmpty else { continue }
            let shrink = min(1, (bottom - top) / (block * Double(own.count)))
            let (large, little) = (size * shrink, small * shrink)
            let block = block * shrink
            let ys = Self.spread(own.map(\.y), apart: block, from: top + block / 2, to: bottom - block / 2)
            let fit = fitted(own.map { spec.values[$0.index].label ?? "" }, size: little, least: min(little, 32), room: side)
            let digits = min(large, side / max(0.01, own.map { measure(spec.text(values[$0.index])) }.max() ?? 1))
            for (place, entry) in own.enumerated() {
                let sign = isRight ? 1.0 : -1.0
                // Not before the pen comes near the middle of the slice
                let shown = min(max((parts[entry.index] - 0.3) * 3, 0), 1)
                let rim = CGPoint(x: middle.x + sin(entry.angle) * (radius + 16), y: middle.y - cos(entry.angle) * (radius + 16))
                let end = CGPoint(x: middle.x + sign * (radius + reach - 14), y: ys[place])
                if abs(rim.x - end.x) + abs(rim.y - end.y) > 26 {
                    path([rim, end], width: Self.thin, opacity: 0.55 * shown)
                }
                let x = middle.x + sign * (radius + reach)
                let hasLabel = spec.values[entry.index].label != nil
                let tall = (spec.showsValues ? digits * 0.72 : 0) + (hasLabel ? (spec.showsValues ? fit.size * 1.15 : fit.size * 0.72) : 0)
                var baseline = ys[place] - tall / 2
                if spec.showsValues {
                    baseline += digits * 0.72
                    number(entry.index, isRight ? .leading : .trailing, x, baseline, digits, opacity: shown)
                }
                if hasLabel { add(fit.words[place], isRight ? .leading : .trailing, x, baseline + fit.size * (spec.showsValues ? 1.1 : 0.72), fit.size, opacity: shown) }
            }
        }
    }

    /// Moves neighbours apart, each as little as possible.
    static func spread(_ wanted: [Double], apart: Double, from: Double, to: Double) -> [Double] {
        var groups: [(sum: Double, count: Int)] = []
        func start(_ group: (sum: Double, count: Int)) -> Double {
            let own = group.sum / Double(group.count) - apart * Double(group.count - 1) / 2
            return max(from, min(own, to - apart * Double(group.count - 1)))
        }
        for y in wanted {
            groups.append((y, 1))
            while groups.count > 1 {
                let (above, below) = (groups[groups.count - 2], groups[groups.count - 1])
                guard start(above) + apart * Double(above.count) > start(below) + 1e-6 else { break }
                groups.removeLast(2)
                groups.append((above.sum + below.sum, above.count + below.count))
            }
        }
        return groups.flatMap { group in (0..<group.count).map { start(group) + apart * Double($0) } }
    }

    // MARK: Parts

    private func tone(_ index: Int) -> ChartMark.Tone { spec.accent == index ? .accent : .main }
    private func appearing(_ index: Int) -> Double { min(1, parts[index] * 4) }

    private mutating func path(_ points: [CGPoint], isClosed: Bool = false, width: Double = ChartLayout.stroke, fill: Double = 0, tone: ChartMark.Tone = .main, opacity: Double = 1) {
        guard points.count > 1, opacity > 0 else { return }
        marks.append(ChartMark(shape: .path(points, isClosed: isClosed, width: width, fill: fill), tone: tone, opacity: opacity))
    }

    private mutating func add(_ text: String, whole: String? = nil, _ side: ChartMark.Side, _ x: Double, _ baseline: Double, _ size: Double, opacity: Double = 1) {
        guard !text.isEmpty, opacity > 0 else { return }
        marks.append(ChartMark(shape: .words(.init(whole: whole ?? text, shown: text, side: side, x: x, baseline: baseline, size: size)), opacity: opacity))
    }

    private mutating func number(_ index: Int, _ side: ChartMark.Side, _ x: Double, _ baseline: Double, _ size: Double, opacity: Double = 1) {
        let value = spec.values[index].value
        let now = spec.counted(value, parts[index])
        add(written(now), whole: written(value), side, x, baseline, size, opacity: opacity)
    }

    /// A thick line with round ends that never leaves the frame
    private mutating func beam(_ part: Double, y: Double, width: Double, tone: ChartMark.Tone, hasTrack: Bool) {
        let (a, b) = (left + width / 2, right - width / 2)
        if hasTrack { path([CGPoint(x: a, y: y), CGPoint(x: b, y: y)], width: 11, opacity: 0.45) }
        if part > 0.001 { path([CGPoint(x: a, y: y), CGPoint(x: a + max(0.5, (b - a) * part), y: y)], width: width, tone: tone) }
    }

    private mutating func lines(_ roof: Double, _ base: Double) {
        guard spec.grid else { return }
        for step in 1...4 {
            let y = base - (base - roof) * Double(step) / 4
            path([CGPoint(x: left, y: y), CGPoint(x: right, y: y)], width: Self.thin, opacity: 0.28)
        }
    }

    /// Letters of the numbers above bars and points
    private func valueSize(_ slot: Double) -> Double {
        guard spec.showsValues else { return 0 }
        let all = spec.values.map(\.value) + (spec.second ?? [])
        let widest = all.map { measure(written($0)) }.max() ?? 1
        return min(62, (bottom - top) * 0.12, slot / max(widest, 0.01))
    }

    /// The unit stands once above the drawing when it would make the numbers too small.
    private var leavesUnit = false
    private func written(_ value: Double) -> String { leavesUnit ? ChartSpec.text(value, places: spec.places) : spec.text(value) }
    private mutating func noteUnit(_ slot: Double) {
        guard spec.showsValues, !spec.unit.isEmpty, spec.second == nil, valueSize(slot - 16) < 44 else { return }
        leavesUnit = true
        let size = 42.0
        add(spec.unit.trimmingCharacters(in: .whitespaces), .leading, left, top + size * 0.8, size, opacity: 0.8)
        top += size * 1.35
    }

    /// Names below the slots, in two rows when one is too narrow.
    /// - Returns: where the drawing ends
    private mutating func labels(_ slot: Double) -> Double {
        let names = spec.values.map { $0.label ?? "" }
        guard names.contains(where: { !$0.isEmpty }) else { return bottom - Self.stroke / 2 }
        let single = fitted(names, size: 46, room: slot - 16)
        let isDouble = single.isCut || single.size < 40
        let isStaggered = isDouble && names.count > 2
        let fit = isStaggered ? fitted(names, size: 44, room: slot * 1.5) : single
        let line = fit.size * 1.3
        for (index, name) in fit.words.enumerated() where !name.isEmpty {
            let half = measure(name) * fit.size / 2
            let x = min(max(left + slot * (Double(index) + 0.5), left + half), right - half)
            add(name, .middle, x, bottom - fit.size * 0.24 - (isStaggered && index.isMultiple(of: 2) ? line : 0), fit.size, opacity: spec.pause > 0 ? appearing(index) : 1)
        }
        return bottom - line * (isStaggered ? 2 : 1) - 18
    }

    /// One size for all of them; what is still too long ends with "…".
    private func fitted(_ texts: [String], size: Double, least: Double = ChartLayout.least, room: Double) -> (size: Double, words: [String], isCut: Bool) {
        let widest = texts.map(measure).max() ?? 0
        let size = max(min(size, least), min(size, room / max(widest, 0.01)))
        var isCut = false
        let words = texts.map { text -> String in
            guard measure(text) * size > room + 0.5 else { return text }
            isCut = true
            var short = text
            while !short.isEmpty, measure(short + "…") * size > room { short.removeLast() }
            return short.trimmingCharacters(in: .whitespaces) + "…"
        }
        return (size, words, isCut)
    }

    /// Two lines of about the same length
    private static func halves(_ text: String, _ measure: Measure) -> [String] {
        let words = text.split(separator: " ").map(String.init)
        guard words.count > 1 else { return [text] }
        let cuts = (1..<words.count).map { [words[..<$0].joined(separator: " "), words[$0...].joined(separator: " ")] }
        return cuts.min { max(measure($0[0]), measure($0[1])) < max(measure($1[0]), measure($1[1])) } ?? [text]
    }

    // MARK: Shapes

    /// Clockwise from the top, in degrees
    static func arc(_ middle: CGPoint, _ radius: Double, _ from: Double, _ to: Double) -> [CGPoint] {
        let steps = max(2, Int((abs(to - from) / 2).rounded(.up)))
        return (0...steps).map { step in
            let angle = (from + (to - from) * Double(step) / Double(steps)) * .pi / 180
            return CGPoint(x: middle.x + CGFloat(radius * sin(angle)), y: middle.y - CGFloat(radius * cos(angle)))
        }
    }

    /// A piece of the circle whose sides keep the same distance to their neighbours everywhere
    static func slice(_ middle: CGPoint, _ radius: Double, _ from: Double, _ to: Double) -> [CGPoint] {
        if to - from > 359 { return arc(middle, radius, from, to) }
        let gap = min(13, radius * 0.055)
        let shift = asin(min(1, gap / radius)) * 180 / .pi
        let half = (to - from) / 2 * .pi / 180
        // Too narrow for two sides: one line
        guard to - from > shift * 3.2 else { return [arc(middle, radius, (from + to) / 2, to)[0], arc(middle, radius * 0.45, (from + to) / 2, to)[0]] }
        let inner = arc(middle, min(radius * 0.8, gap / sin(half)), (from + to) / 2, to)[0]
        return arc(middle, radius, from + shift, to - shift) + [inner]
    }

    static func rounded(_ rect: CGRect, _ radius: Double) -> [CGPoint] {
        let radius = max(0, min(radius, Double(min(rect.width, rect.height)) / 2))
        let (x1, y1, x2, y2) = (Double(rect.minX) + radius, Double(rect.minY) + radius, Double(rect.maxX) - radius, Double(rect.maxY) - radius)
        let corners: [(x: Double, y: Double, from: Double)] = [(x2, y1, 0), (x2, y2, 90), (x1, y2, 180), (x1, y1, 270)]
        return corners.flatMap { corner -> [CGPoint] in
            (0...15).map { step -> CGPoint in
                let angle = (corner.from + Double(step) * 6) * .pi / 180
                return CGPoint(x: corner.x + radius * sin(angle), y: corner.y - radius * cos(angle))
            }
        }
    }
}
