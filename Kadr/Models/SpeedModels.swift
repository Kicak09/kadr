import Foundation

/// Monotonic relation between timeline seconds (from 0) and source seconds, as straight pieces.
/// Tracks, captions, waveforms and cuts all read the same map, so they cannot drift apart.
struct TimeMap: Sendable, Equatable {
    struct Knot: Sendable, Equatable {
        var source: Double
        var time: Double
    }

    struct Piece: Sendable, Equatable {
        var source: TimeSpan
        var time: TimeSpan
        var rate: Double { source.duration / max(time.duration, 1e-9) }
    }

    /// At least two, both columns strictly rising.
    let knots: [Knot]

    init(knots: [Knot]) { self.knots = knots }

    init(sourceStart: Double, sourceEnd: Double, rate: Double = 1) {
        knots = [Knot(source: sourceStart, time: 0), Knot(source: sourceEnd, time: max(sourceEnd - sourceStart, 1e-9) / rate)]
    }

    init(sourceStart: Double, duration: Double, rate: Double) {
        knots = [Knot(source: sourceStart, time: 0), Knot(source: sourceStart + max(duration, 1e-9) * rate, time: max(duration, 1e-9))]
    }

    var sourceStart: Double { knots[0].source }
    var sourceEnd: Double { knots[knots.count - 1].source }
    var duration: Double { knots[knots.count - 1].time }
    var headRate: Double { rate(of: 1) }
    var tailRate: Double { rate(of: knots.count - 1) }
    var isRealTime: Bool { pieces.allSatisfy { abs($0.rate - 1) < 1e-6 } }
    var slowestRate: Double { pieces.map(\.rate).min() ?? 1 }

    var pieces: [Piece] {
        zip(knots, knots.dropFirst()).map { Piece(source: TimeSpan(start: $0.source, end: $1.source), time: TimeSpan(start: $0.time, end: $1.time)) }
    }

    private func rate(of index: Int) -> Double {
        (knots[index].source - knots[index - 1].source) / max(knots[index].time - knots[index - 1].time, 1e-12)
    }

    /// Index of the right knot of the piece that contains the value.
    private func upper(_ value: Double, _ column: KeyPath<Knot, Double>) -> Int {
        var low = 1
        var high = knots.count - 1
        while low < high {
            let middle = (low + high) / 2
            if knots[middle][keyPath: column] < value { low = middle + 1 } else { high = middle }
        }
        return low
    }

    /// Continues with the speed of the edge outside of the range.
    func source(at time: Double) -> Double {
        let index = upper(time, \.time)
        return knots[index - 1].source + (time - knots[index - 1].time) * rate(of: index)
    }

    func time(ofSource source: Double) -> Double {
        let index = upper(source, \.source)
        return knots[index - 1].time + (source - knots[index - 1].source) / max(rate(of: index), 1e-9)
    }

    /// The part between two timeline moments, starting at 0 again. The moments may lie outside of the range.
    func window(_ from: Double, _ to: Double) -> TimeMap {
        let end = max(to, from + 1e-6)
        let inner = knots.filter { $0.time > from + 1e-9 && $0.time < end - 1e-9 }
        let all = [Knot(source: source(at: from), time: from)] + inner + [Knot(source: source(at: end), time: end)]
        return TimeMap(knots: all.map { Knot(source: $0.source, time: $0.time - from) })
    }

    /// The same movement in another file, for example the external microphone.
    func shifted(bySource offset: Double) -> TimeMap {
        TimeMap(knots: knots.map { Knot(source: $0.source + offset, time: $0.time) })
    }
}

/// A point of the speed curve. The position is a share of the clip's source range.
struct SpeedPoint: Codable, Sendable, Equatable {
    var position: Double
    var rate: Double
}

enum SpeedShape: String, CaseIterable, Sendable, Identifiable {
    case constant, montage, slowMiddle, fastMiddle, rampUp, rampDown
    var id: String { rawValue }

    var points: [SpeedPoint] {
        let values: [(Double, Double)] = switch self {
        case .constant: []
        case .montage: [(0, 1), (0.2, 3.5), (0.4, 3.5), (0.55, 0.5), (0.75, 0.5), (1, 1)]
        case .slowMiddle: [(0, 1.8), (0.3, 1.8), (0.42, 0.4), (0.62, 0.4), (0.75, 1.8), (1, 1.8)]
        case .fastMiddle: [(0, 1), (0.25, 1), (0.4, 4), (0.6, 4), (0.75, 1), (1, 1)]
        case .rampUp: [(0, 0.6), (0.5, 1), (1, 3.5)]
        case .rampDown: [(0, 3.5), (0.5, 1), (1, 0.6)]
        }
        return values.map { SpeedPoint(position: $0.0, rate: $0.1) }
    }
}

/// Speed of a clip: one rate, or a curve multiplied by it. The pitch of the sound is kept.
struct ClipSpeed: Codable, Sendable, Equatable {
    static let range = 0.1...10.0

    var rate = 1.0
    /// Empty, or at least two points sorted by position.
    var curve: [SpeedPoint] = []

    var isNormal: Bool { curve.isEmpty && rate == 1 }

    static func text(_ rate: Double) -> String {
        let rounded = (rate * 100).rounded() / 100
        return (rounded == rounded.rounded() ? String(format: "%.0f", rounded) : String(format: "%.4g", rounded)) + "×"
    }

    /// Straight line between two points on a logarithmic scale: twice as fast feels as far as twice as slow.
    func rate(at position: Double) -> Double {
        var factor = 1.0
        if let first = curve.first, let last = curve.last {
            if position <= first.position {
                factor = first.rate
            } else if position >= last.position {
                factor = last.rate
            } else if let next = curve.firstIndex(where: { $0.position > position }), next > 0 {
                let (a, b) = (curve[next - 1], curve[next])
                let share = (position - a.position) / max(b.position - a.position, 1e-9)
                factor = a.rate * pow(b.rate / a.rate, share)
            }
        }
        return min(max(rate * factor, Self.range.lowerBound), Self.range.upperBound)
    }

    /// Map for a part of the clip.
    /// - Parameter clip: whole source range of the clip, on which the curve is defined
    func map(_ part: TimeSpan, in clip: TimeSpan) -> TimeMap {
        guard !curve.isEmpty, clip.duration > 0, part.duration > 0 else {
            return TimeMap(sourceStart: part.start, sourceEnd: part.end, rate: min(max(rate, Self.range.lowerBound), Self.range.upperBound))
        }
        // Small steps are added up into pieces whose speed changes by less than an audible or visible jump.
        let count = max(1, Int((part.duration / max(1.0 / 60, clip.duration / 3000)).rounded(.up)))
        let step = part.duration / Double(count)
        var knots = [TimeMap.Knot(source: part.start, time: 0)]
        var time = 0.0
        var pieceRate: Double?
        for index in 0..<count {
            let source = part.start + (Double(index) + 0.5) * step
            let current = rate(at: (source - clip.start) / clip.duration)
            if let pieceRate, abs(log(current / pieceRate)) > 0.06 {
                knots.append(.init(source: part.start + Double(index) * step, time: time))
            }
            if knots.last?.time == time { pieceRate = current }
            time += step / current
        }
        knots.append(.init(source: part.end, time: time))
        return TimeMap(knots: knots)
    }

    /// Curve for a clip that was trimmed or extended to these positions. The remaining picture keeps its speed.
    func sliced(from start: Double, to end: Double) -> ClipSpeed {
        guard !curve.isEmpty, end - start > 1e-9 else { return self }
        func plain(_ position: Double) -> Double { ClipSpeed(rate: 1, curve: curve).rate(at: position) }
        let inner = curve.filter { $0.position > start + 1e-6 && $0.position < end - 1e-6 }
            .map { SpeedPoint(position: ($0.position - start) / (end - start), rate: $0.rate) }
        return ClipSpeed(rate: rate, curve: [SpeedPoint(position: 0, rate: plain(start))] + inner + [SpeedPoint(position: 1, rate: plain(end))])
    }
}

extension KeyedDecodingContainer {
    /// Projects saved before speed changes existed stay readable.
    func decode(_ type: ClipSpeed.Type, forKey key: Key) throws -> ClipSpeed { try decodeIfPresent(type, forKey: key) ?? ClipSpeed() }
}

extension VideoClip {
    var sourceRange: TimeSpan { TimeSpan(start: sourceStart, end: sourceEnd) }
    var map: TimeMap { speed.map(sourceRange, in: sourceRange) }

    /// Changes the source range without changing the speed of the picture that stays.
    mutating func trim(start: Double? = nil, end: Double? = nil) {
        let old = sourceRange
        sourceStart = start ?? sourceStart
        sourceEnd = end ?? sourceEnd
        guard old.duration > 0 else { return }
        speed = speed.sliced(from: (sourceStart - old.start) / old.duration, to: (sourceEnd - old.start) / old.duration)
    }
}

extension OverlayClip {
    /// Inserts have one speed; their length on the timeline is set by hand.
    var map: TimeMap { TimeMap(sourceStart: sourceStart, duration: duration, rate: speed.rate) }
}
