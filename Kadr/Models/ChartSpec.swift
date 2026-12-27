import Foundation

/// A chart or a single number that the app draws itself, so that its values can be typed and grow in the film.
struct ChartSpec: Codable, Sendable, Hashable {
    enum Kind: String, Codable, CaseIterable, Sendable {
        case number, ring, pie, bars, rows, line, progress, battery, comparison
        /// Schemes: words at every place instead of values
        case axis, steps, map, venn

        /// How many values it shows
        var room: ClosedRange<Int> {
            switch self {
            case .number, .ring, .progress, .battery: 1...1
            case .pie, .bars, .rows, .line, .axis: 2...8
            case .comparison: 2...4
            case .steps: 2...5
            case .map: 3...7
            case .venn: 2...3
            }
        }

        var isSingle: Bool { room.upperBound == 1 }
        var hasMaximum: Bool { self != .number && !isScheme }
        var isScheme: Bool { self == .axis || self == .steps || self == .map || self == .venn }
        var allowsNegative: Bool { self == .line || self == .bars }
        /// One movement goes through all of its values: a sweep, a pen.
        var isSwept: Bool { self == .pie || self == .line || self == .axis || self == .steps }

        /// Pixels of its picture file
        func size(_ shape: Shape) -> (width: Int, height: Int) {
            switch self {
            case .number, .ring: (600, 600)
            case .progress: (1000, 260)
            case .battery: (700, 600)
            case .comparison where shape == .wide: (1000, 520)
            case .axis where shape == .wide: (1200, 420)
            case .steps where shape == .wide: (1200, 300)
            default: shape.size
            }
        }

        /// Part of the width of a wide film that it usually takes
        var usualWidth: Double {
            switch self {
            case .number: 0.26
            case .ring: 0.22
            case .battery: 0.24
            case .axis, .steps: 0.6
            case .map: 0.5
            default: 0.42
            }
        }
    }

    /// Card behind it
    enum Ground: String, Codable, CaseIterable, Sendable { case none, dark, light }

    /// Proportion in which it is drawn; the picture file of the element has it.
    enum Shape: CaseIterable, Sendable {
        case wide, square, tall

        var size: (width: Int, height: Int) {
            switch self {
            case .wide: (1000, 720)
            case .square: (900, 900)
            case .tall: (800, 1000)
            }
        }

        init(ratio: Double) { self = ratio > 1.15 ? .wide : ratio < 0.9 ? .tall : .square }
    }

    struct Value: Codable, Sendable, Hashable {
        var value: Double
        var label: String?

        init(_ value: Double, _ label: String? = nil) { (self.value, self.label) = (value, label) }

        /// Packs may write a plain number.
        init(from decoder: any Decoder) throws {
            if let number = try? decoder.singleValueContainer().decode(Double.self) { self.init(number); return }
            let values = try decoder.container(keyedBy: CodingKeys.self)
            self.init(try values.decode(Double.self, forKey: .value), try values.decodeIfPresent(String.self, forKey: .label))
        }
    }

    var kind: Kind
    var values: [Value]
    /// The second line of a line chart
    var second: [Double]?
    /// What the two lines are
    var names: [String]?
    var title: String?
    var unit = ""
    /// `nil` = as many as the values need
    var decimals: Int?
    /// `nil` = follows from the values
    var maximum: Double?
    /// Which value has the accent colour: `nil` = the usual one, -1 = none
    var highlight: Int?
    var showsValues = true
    var grid = false
    /// A single large number stands in a ring.
    var circle = false
    var area = false
    var ground = Ground.none
    var isAnimated = true
    /// Seconds in which everything has grown
    var length = 1.4
    /// Seconds between the values, so that each can be talked about
    var pause = 0.0
    /// `nil` = the usual one
    var font: String?

    /// Fast, then ever slower: the last digits can be read as they come.
    private static let growing = CubicBezierCurve(0.33, 1, 0.68, 1)
    static let lengths = 0.3...5.0, pauses = 0.0...5.0
    static let limit = 999_999_999.0, labelLimit = 32

    init(_ kind: Kind, _ values: [Value]) {
        (self.kind, self.values) = (kind, values)
        clean()
    }

    /// Packs only say what differs from the usual.
    init(from decoder: any Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        kind = try box.decode(Kind.self, forKey: .kind)
        values = try box.decode([Value].self, forKey: .values)
        second = try box.decodeIfPresent([Double].self, forKey: .second)
        names = try box.decodeIfPresent([String].self, forKey: .names)
        title = try box.decodeIfPresent(String.self, forKey: .title)
        unit = try box.decodeIfPresent(String.self, forKey: .unit) ?? ""
        decimals = try box.decodeIfPresent(Int.self, forKey: .decimals)
        maximum = try box.decodeIfPresent(Double.self, forKey: .maximum)
        highlight = try box.decodeIfPresent(Int.self, forKey: .highlight)
        showsValues = try box.decodeIfPresent(Bool.self, forKey: .showsValues) ?? true
        grid = try box.decodeIfPresent(Bool.self, forKey: .grid) ?? false
        circle = try box.decodeIfPresent(Bool.self, forKey: .circle) ?? false
        area = try box.decodeIfPresent(Bool.self, forKey: .area) ?? false
        ground = try box.decodeIfPresent(Ground.self, forKey: .ground) ?? .none
        isAnimated = try box.decodeIfPresent(Bool.self, forKey: .isAnimated) ?? true
        length = try box.decodeIfPresent(Double.self, forKey: .length) ?? 1.4
        pause = try box.decodeIfPresent(Double.self, forKey: .pause) ?? 0
        font = try box.decodeIfPresent(String.self, forKey: .font)
        clean()
    }

    /// Every value within what can be drawn
    mutating func clean() {
        values = values.prefix(kind.room.upperBound).map { Value(allowed($0.value), $0.label.flatMap { $0.isEmpty ? nil : String($0.prefix(Self.labelLimit)) }) }
        while values.count < kind.room.lowerBound { values.append(Value(0)) }
        if kind != .line { second = nil }
        if var other = second {
            other = other.prefix(values.count).map(allowed)
            while other.count < values.count { other.append(0) }
            second = other
        }
        maximum = maximum.flatMap { $0.isFinite && $0 > 0 ? min($0, Self.limit) : nil }
        decimals = decimals.map { min(max($0, 0), 2) }
        if let place = highlight, place >= values.count { highlight = nil }
        length = length.isFinite ? min(max(length, Self.lengths.lowerBound), Self.lengths.upperBound) : 1.4
        pause = pause.isFinite ? min(max(pause, 0), Self.pauses.upperBound) : 0
    }

    /// Only bars and lines go below zero.
    func allowed(_ value: Double) -> Double {
        guard value.isFinite else { return 0 }
        return min(max(value, kind.allowsNegative ? -Self.limit : 0), Self.limit)
    }

    /// The value in the accent colour
    var accent: Int? {
        guard let highlight else { return kind == .pie || kind == .rows || kind == .comparison || kind == .map ? 0 : values.count - 1 }
        return highlight < 0 ? nil : highlight
    }

    /// Another kind of drawing for the same numbers
    func taking(valuesOf other: ChartSpec) -> ChartSpec {
        var spec = self
        // Words of a scheme have no values and the other way round.
        if kind.isScheme != other.kind.isScheme {
            (spec.ground, spec.font) = (other.ground, other.font)
            return spec
        }
        let own = other.values.prefix(kind.room.upperBound)
        // A chart that needs more values than there are keeps the rest of its own.
        spec.values = Array(own) + values.prefix(kind.room.lowerBound).dropFirst(own.count)
        if kind == .line, other.kind == .line { (spec.second, spec.names) = (other.second, other.names) } else { (spec.second, spec.names) = (nil, nil) }
        (spec.unit, spec.decimals, spec.title, spec.ground, spec.font) = (other.unit, other.decimals, other.title, other.ground, other.font)
        (spec.isAnimated, spec.length, spec.pause, spec.showsValues) = (other.isAnimated, other.length, other.pause, other.showsValues)
        spec.highlight = nil
        spec.clean()
        return spec
    }

    /// The kinds that can show just these values, with its own
    var fitting: [Kind] {
        Kind.allCases.filter { other in
            if other == kind { return true }
            guard other.isScheme == kind.isScheme, other.isSingle == kind.isSingle, other.room.contains(values.count) else { return false }
            return other.allowsNegative || !values.contains { $0.value < 0 }
        }
    }

    /// The same values in another kind of drawing
    func turned(into other: Kind) -> ChartSpec {
        var spec = self
        spec.kind = other
        // The sum of a circle is not the length of a bar.
        if (kind == .pie) != (other == .pie) { spec.maximum = nil }
        spec.clean()
        return spec
    }

    /// What the colours of its drawing follow from
    struct ColorSource: Hashable {
        var mediaID: UUID
        var ground: Ground?
        var isInk: Bool?
    }

    // MARK: Size of the values

    /// Rows of "%" are parts of a whole.
    var isShare: Bool {
        guard kind == .rows || kind == .comparison, unit.trimmingCharacters(in: .whitespaces) == "%" else { return false }
        return maximum == nil && !values.contains { $0.value > 100 }
    }


    /// What fills the whole ring, bar or circle
    var top: Double {
        if let maximum, kind.hasMaximum { return maximum }
        if isShare { return 100 }
        let greatest = max((values.map(\.value) + (second ?? [])).max() ?? 0, 0)
        switch kind {
        case .number, .bars, .rows, .line, .comparison, .axis, .steps, .map, .venn: return greatest > 0 ? greatest : 1
        case .pie: return max(values.reduce(0) { $0 + $1.value }, 1e-9)
        case .ring, .progress, .battery: return greatest <= 100 ? 100 : Self.round(above: greatest)
        }
    }

    /// 1, 2, 2,5 or 5 with zeros
    static func round(above value: Double) -> Double {
        guard value > 0 else { return 1 }
        let step = pow(10, floor(log10(value)))
        return [1, 2, 2.5, 5, 10].map { $0 * step }.first { $0 >= value * (1 - 1e-9) } ?? value
    }

    // MARK: Writing

    /// Digits behind the comma
    var places: Int { decimals ?? Self.places(of: values.map(\.value) + (second ?? [])) }

    static func places(of values: [Double]) -> Int {
        (0...2).first { places in values.allSatisfy { abs($0 * pow(10, Double(places)) - ($0 * pow(10, Double(places))).rounded()) < 1e-4 } } ?? 2
    }

    /// 1 850,5 zł
    func text(_ value: Double) -> String { Self.text(value, places: places) + suffix }

    private var suffix: String {
        let unit = unit.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let first = unit.first else { return "" }
        // "%" and "°" stand at the number, words behind a space that never breaks.
        return "%‰°×".contains(first) ? unit : "\u{A0}" + unit
    }

    static func text(_ value: Double, places: Int, isGrouped: Bool = true) -> String {
        let parts = String(format: "%.\(places)f", abs(value)).split(separator: ".")
        var whole = ""
        for (index, digit) in parts[0].enumerated() {
            if isGrouped, index > 0, (parts[0].count - index) % 3 == 0 { whole.append("\u{202F}") }
            whole.append(digit)
        }
        let digits = parts.count > 1 ? whole + "," + parts[1] : whole
        return value < 0 && digits.contains(where: { $0 != "0" && $0 != "," }) ? "−" + digits : digits
    }

    /// The same number while it grows; whole numbers never run ahead of the shape.
    func counted(_ value: Double, _ part: Double) -> Double {
        guard part < 1 else { return value }
        let scale = pow(10, Double(places))
        return (value * max(part, 0) * scale).rounded(.towardZero) / scale
    }

    // MARK: Reading

    /// "1 850,5", "−12.4", "75%"
    static func number(_ text: String) -> Double? {
        var plain = text.filter { !$0.isWhitespace }.replacingOccurrences(of: "−", with: "-").replacingOccurrences(of: "–", with: "-")
        while let last = plain.last, !last.isASCII || !last.isNumber { plain.removeLast() }
        // "1.250,5" and "1,250.5": the last mark is the comma, the others group.
        let marks = plain.filter { $0 == "," || $0 == "." }
        if marks.count > 1, let last = marks.last {
            let hasTwoKinds = Set(marks).count > 1
            let cut = plain.lastIndex(of: last) ?? plain.endIndex
            plain = plain[..<cut].filter { $0 != "," && $0 != "." } + (hasTwoKinds ? "." : "") + plain[plain.index(after: cut)...]
        }
        plain = plain.replacingOccurrences(of: ",", with: ".")
        guard plain.range(of: #"^-?(\d+(\.\d*)?|\.\d+)$"#, options: .regularExpression) != nil, let value = Double(plain), abs(value) <= limit * 1000 else { return nil }
        return min(max(value, -limit), limit)
    }

    /// The words of a scheme: one in each line, or divided by ";" or ","
    static func names(_ text: String) -> [Value] {
        func parts(_ mark: (Character) -> Bool) -> [String] { text.split(whereSeparator: mark).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty } }
        let lines = parts(\.isNewline)
        let found = lines.count > 1 ? lines : text.contains(";") ? parts { $0 == ";" } : parts { $0 == "," }
        return found.map { Value(0, String($0.prefix(labelLimit))) }
    }

    /// Several values at once: "12, 18, 30", "Maj 12" in lines, columns of a table. `nil` when it is only one number.
    static func values(_ text: String) -> [Value]? {
        let lines = text.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        let parts: [String]
        if lines.count > 1 { parts = lines } else {
            guard let line = lines.first else { return nil }
            // Lines that lost their breaks on the way: "Maj 12 Czerwiec 18"
            if let pair = try? NSRegularExpression(pattern: #"\p{L}[^\d;,\t]*?\s+[-−]?\d+([.,]\d+)?%?(?=\s|$)"#) {
                let hits = pair.matches(in: line, range: NSRange(line.startIndex..., in: line)).compactMap { Range($0.range, in: line) }
                let rest = line.count - hits.reduce(0) { $0 + line.distance(from: $1.lowerBound, to: $1.upperBound) }
                if hits.count > 1, rest == hits.count - 1 { return hits.compactMap { entry(String(line[$0])) } }
            }
            // A comma with a space behind it separates; one between digits belongs to the number.
            if line.contains(";") { parts = line.split(separator: ";").map(String.init) }
            else if line.contains("\t") { parts = line.split(separator: "\t").map(String.init) }
            else if line.range(of: #",\s"#, options: .regularExpression) != nil { parts = line.replacingOccurrences(of: #",\s+"#, with: "\n", options: .regularExpression).split(separator: "\n").map(String.init) }
            else if line.filter({ $0 == "," }).count > 1 { parts = line.split(separator: ",").map(String.init) }
            else if line.contains(" "), line.split(separator: " ").allSatisfy({ number(String($0)) != nil && $0.last?.isNumber == true }), !isGrouped(line) { parts = line.split(separator: " ").map(String.init) }
            else { parts = [line] }
        }
        let found = parts.compactMap(entry)
        return found.count > 1 || found.first?.label != nil ? found : nil
    }

    /// "1 850" is one number, "12 180" could be two but is read as one too.
    private static func isGrouped(_ line: String) -> Bool { line.range(of: #"^[-−]?\d{1,3}(\p{Zs}\d{3})+([.,]\d+)?$"#, options: .regularExpression) != nil }

    /// "Maj 12", "12 Maj", "Maj: 1 200 zł"
    private static func entry(_ text: String) -> Value? {
        let part = text.trimmingCharacters(in: .whitespaces)
        if !part.contains(where: \.isWhitespace) || isGrouped(part), let value = number(part), part.first.map({ $0.isNumber || "-−–".contains($0) }) == true, part.last?.isNumber == true { return Value(value) }
        let digits = #"[-−–]?\d{1,3}(\p{Zs}\d{3})+(?!\d)([.,]\d+)?|[-−–]?\d+([.,]\d+)?"#
        // The last number is the value: "Klasa 3 18" is class 3 with 18. "2024 12" as well.
        guard let expression = try? NSRegularExpression(pattern: digits), let hit = expression.matches(in: part, range: NSRange(part.startIndex..., in: part)).last,
              let range = Range(hit.range, in: part), let value = number(String(part[range])) else { return nil }
        let marks = CharacterSet.whitespaces.union(CharacterSet(charactersIn: ":;-–—=|,\t"))
        let (before, after) = (part[..<range.lowerBound].trimmingCharacters(in: marks), part[range.upperBound...].trimmingCharacters(in: marks))
        let label = before.isEmpty ? (after.count > 1 ? after : "") : before
        return Value(value, label.isEmpty ? nil : String(label.prefix(labelLimit)))
    }

    // MARK: Time

    /// When each value grows, in seconds since the drawing can be seen
    var runs: [TimeSpan] {
        let count = values.count
        guard count > 1 else { return [TimeSpan(start: 0, end: length)] }
        if kind.isSwept, pause > 0 {
            // One stretch after the other
            let each = max(0.35, length / Double(count))
            return (0..<count).map { TimeSpan(start: Double($0) * (each + pause), end: Double($0) * (each + pause) + each) }
        }
        let step = kind.isSwept ? 0 : min(0.12, 0.5 / Double(count - 1)) * length
        let span = length - step * Double(count - 1)
        return (0..<count).map { TimeSpan(start: Double($0) * (step + pause), end: Double($0) * (step + pause) + span) }
    }

    /// Seconds until everything stands
    var growth: Double { isAnimated ? runs.last?.end ?? length : 0 }

    /// How far every value has grown, 0...1. Equal numbers are equal pictures.
    /// - Parameters:
    ///   - local: seconds since the element came
    ///   - delay: what its entrance hides
    func parts(local: Double, duration: Double, delay: Double = 0) -> [Double] {
        let count = values.count
        guard isAnimated else { return Array(repeating: 1, count: count) }
        let wait = min(delay, duration * 0.3)
        // Everything stands before a short element leaves.
        let hurry = max(1, growth / max(0.1, duration * 0.85 - wait))
        let time = max(0, local - wait) * hurry
        if kind.isSwept, pause == 0 {
            // One movement through all of them: a sweep, a pen
            return Self.shared(CubicBezierCurve.easeInOut.value(at: min(1, time / length)), kind == .pie ? shares : Array(repeating: 1 / Double(count), count: count))
        }
        return runs.map { run in
            let part = min(max((time - run.start) / max(run.duration, 0.01), 0), 1)
            return part >= 1 ? 1 : (kind.isSwept ? CubicBezierCurve.easeInOut : Self.growing).value(at: part)
        }
    }

    /// Parts of the circle, without what is left open
    var shares: [Double] {
        let sum = max(values.reduce(0) { $0 + $1.value }, 1e-9)
        return values.map { $0.value / sum }
    }

    /// One movement handed to its stretches one after the other
    static func shared(_ whole: Double, _ shares: [Double]) -> [Double] {
        var from = 0.0
        return shares.map { share in
            defer { from += share }
            return whole >= 1 ? 1 : share <= 1e-9 ? (whole >= from ? 1 : 0) : min(max((whole - from) / share, 0), 1)
        }
    }
}

extension OverlayClip {
    /// Another one means that the colours of the drawing have to be read again.
    var colorSource: ChartSpec.ColorSource { .init(mediaID: mediaID, ground: chart?.ground, isInk: isInk) }
}
