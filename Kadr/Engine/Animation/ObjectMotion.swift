import Foundation

/// What a drawn object does by itself: a battery runs down, a switch switches. Independent of how the whole shape comes, moves and leaves.
struct ObjectMotion: Codable, Sendable, Equatable {
    enum Play: String, Codable, CaseIterable, Sendable, Identifiable {
        /// Once, then the last picture stays
        case once
        case loop
        case backForth
        /// Stretched over the whole time of the element
        case whole
        var id: String { rawValue }
    }

    /// Pictures in the file
    var count: Int
    /// Pictures per second as designed
    var rate: Double
    var play = Play.once
    var isOn = true
    /// Charging instead of running down
    var isReversed = false
    var speed: Double = 1
    /// Place of the drawing at rest within the movement, 0…1
    var rest: Double?
    /// Where the movement stands while it is switched off; `nil` = at rest
    var held: Double?
    /// What both directions are called: "Rozładowuje się", "Ładuje się"
    var ways: [String]?

    init(count: Int, rate: Double, play: Play = .once, isOn: Bool = true, isReversed: Bool = false, speed: Double = 1) {
        (self.count, self.rate, self.play, self.isOn, self.isReversed, self.speed) = (count, rate, play, isOn, isReversed, speed)
    }

    /// Packs only say what differs from the usual.
    init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        count = try values.decode(Int.self, forKey: .count)
        rate = try values.decode(Double.self, forKey: .rate)
        play = try values.decodeIfPresent(Play.self, forKey: .play) ?? .once
        isOn = try values.decodeIfPresent(Bool.self, forKey: .isOn) ?? true
        isReversed = try values.decodeIfPresent(Bool.self, forKey: .isReversed) ?? false
        speed = try values.decodeIfPresent(Double.self, forKey: .speed) ?? 1
        rest = try values.decodeIfPresent(Double.self, forKey: .rest)
        held = try values.decodeIfPresent(Double.self, forKey: .held)
        ways = try values.decodeIfPresent([String].self, forKey: .ways)
    }

    /// Seconds of one run
    var length: Double { Double(count) / max(rate * speed, 0.01) }

    /// Number of the picture at a moment, `nil` for the drawing at rest.
    /// - Parameters:
    ///   - local: seconds since the element came
    ///   - delay: time of its entrance; what happens only once waits until it can be seen
    func picture(local: Double, duration: Double, delay: Double) -> Int? {
        guard count > 1 else { return nil }
        let last = count - 1
        guard isOn else { return held.map { min(last, max(0, Int(($0 * Double(last)).rounded()))) } }
        let steps = max(0, local * rate * speed)
        let index: Int
        switch play {
        case .once: index = min(last, Int(max(0, local - min(delay, duration * 0.3)) * rate * speed))
        case .loop: index = Int(steps) % count
        case .backForth:
            let place = Int(steps) % (2 * last)
            index = place <= last ? place : 2 * last - place
        case .whole: index = min(last, max(0, Int((local / max(duration, 0.01) * Double(last)).rounded())))
        }
        return isReversed ? last - index : index
    }
}

/// A PNG file that carries further pictures of itself. Every other program shows the drawing at rest.
///
/// Each picture stores only the part that differs from the drawing at rest, so any of them can be read alone.
struct MovingPicture: Sendable {
    struct Part: Sendable, Equatable {
        var x: Int
        var y: Int
        /// PNG of the part; empty when nothing differs
        var data: Data
    }

    static let chunk = Array("kaDf".utf8)
    private(set) var parts: [Part] = []

    /// `nil` for files without further pictures
    init?(_ file: Data) {
        let data = file.startIndex == 0 ? file : Data(file)
        guard data.count > 20, data.prefix(4).elementsEqual([0x89, 0x50, 0x4E, 0x47]) else { return nil }
        func number(_ position: Int, _ bytes: Int) -> Int { data[position..<(position + bytes)].reduce(0) { $0 << 8 | Int($1) } }
        var position = 8
        while position + 12 <= data.count {
            let length = number(position, 4)
            let body = position + 8
            guard length >= 0, body + length + 4 <= data.count else { break }
            if length >= 4, data[(position + 4)..<body].elementsEqual(Self.chunk) {
                parts.append(Part(x: number(body, 2), y: number(body + 2, 2), data: data.subdata(in: (body + 4)..<(body + length))))
            }
            position = body + length + 4
        }
        if parts.count < 2 { return nil }
    }
}
