import Foundation

/// Placement of a picture or text relative to where its layout puts it.
struct FrameTransform: Codable, Sendable, Equatable {
    /// Shift as a share of the canvas width and height, y down.
    var x = 0.0
    var y = 0.0
    var scale = 1.0
    /// Degrees, clockwise
    var rotation = 0.0
    var opacity = 1.0

    static let identity = FrameTransform()
    /// The same to the eye: a slider pulled back by hand rarely ends exactly where it was.
    func isClose(to other: FrameTransform) -> Bool {
        abs(x - other.x) < 0.01 && abs(y - other.y) < 0.01 && abs(scale - other.scale) < 0.02 * max(scale, 0.1) && abs(rotation - other.rotation) < 0.5 && abs(opacity - other.opacity) < 0.02
    }
    var movesPicture: Bool { x != 0 || y != 0 || scale != 1 || rotation != 0 }

    fileprivate static let components: [WritableKeyPath<FrameTransform, Double> & Sendable] = [\.x, \.y, \.scale, \.rotation, \.opacity]

    /// Canvas point (0...1, y down) to its new place, turning and scaling around the pivot.
    /// - Parameter aspect: width / height of the canvas
    func matrix(aspect: Double, pivot: (x: Double, y: Double) = (0.5, 0.5)) -> Affine2D {
        let angle = rotation * .pi / 180
        return Affine2D.translation(-pivot.x, -pivot.y)
            .then(.scale(aspect * scale, scale))
            .then(Affine2D(a: cos(angle), b: sin(angle), c: -sin(angle), d: cos(angle)))
            .then(.scale(1 / aspect, 1))
            .then(.translation(pivot.x + x, pivot.y + y))
    }
}

struct TransformKey: Codable, Sendable, Equatable {
    /// Main track: source seconds, so the key stays on its picture through cuts and speed changes.
    /// Inserts and titles: seconds since their start.
    var time: Double
    var value: FrameTransform
}

/// Resting placement, or movement between keyframes.
struct TransformTrack: Codable, Sendable, Equatable {
    /// Keys closer than this are the same key.
    static let tolerance = 0.04

    var base = FrameTransform()
    private(set) var keys: [TransformKey] = []
    /// Constant speed between keys instead of soft starts and stops.
    var isLinear = false

    init(base: FrameTransform = .identity) { self.base = base }

    var isNeutral: Bool { keys.isEmpty && base == .identity }
    var largestScale: Double { keys.map(\.value.scale).max() ?? base.scale }

    func key(near time: Double) -> Int? { keys.firstIndex { abs($0.time - time) < Self.tolerance } }

    func value(at time: Double) -> FrameTransform {
        guard let first = keys.first, let last = keys.last else { return base }
        if time <= first.time { return first.value }
        if time >= last.time { return last.value }
        let next = keys.firstIndex { $0.time > time } ?? keys.count - 1
        let (a, b) = (keys[next - 1], keys[next])
        let length = max(b.time - a.time, 1e-9)
        let t = (time - a.time) / length
        var result = FrameTransform()
        for path in FrameTransform.components {
            let (from, to) = (a.value[keyPath: path], b.value[keyPath: path])
            guard !isLinear else {
                result[keyPath: path] = from + (to - from) * t
                continue
            }
            // Cubic Hermite: rests at the ends and at turning points, flows through the keys in between.
            let leaving = tangent(next - 1, path) * length
            let arriving = tangent(next, path) * length
            let (t2, t3) = (t * t, t * t * t)
            result[keyPath: path] = from * (2 * t3 - 3 * t2 + 1) + leaving * (t3 - 2 * t2 + t) + to * (3 * t2 - 2 * t3) + arriving * (t3 - t2)
        }
        return result
    }

    /// Harmonic mean of both neighbouring slopes: never overshoots a key.
    private func tangent(_ index: Int, _ path: KeyPath<FrameTransform, Double>) -> Double {
        guard index > 0, index < keys.count - 1 else { return 0 }
        func slope(_ i: Int) -> Double {
            (keys[i + 1].value[keyPath: path] - keys[i].value[keyPath: path]) / max(keys[i + 1].time - keys[i].time, 1e-9)
        }
        let (before, after) = (slope(index - 1), slope(index))
        return before * after <= 0 ? 0 : 2 * before * after / (before + after)
    }

    // MARK: Editing

    /// Without keys the resting placement changes; with keys the one at this time does, or a new one appears.
    mutating func change(at time: Double, _ edit: (inout FrameTransform) -> Void) {
        guard !keys.isEmpty else {
            edit(&base)
            return
        }
        var value = value(at: time)
        edit(&value)
        setKey(value, at: time)
    }

    mutating func setKey(_ value: FrameTransform, at time: Double) {
        if let index = key(near: time) {
            keys[index].value = value
        } else {
            keys.append(TransformKey(time: time, value: value))
            keys.sort { $0.time < $1.time }
        }
    }

    mutating func toggleKey(at time: Double) {
        guard let index = key(near: time) else {
            setKey(value(at: time), at: time)
            return
        }
        let removed = keys.remove(at: index)
        // The picture stays where it was after the last key is gone.
        if keys.isEmpty { base = removed.value }
    }

    mutating func removeKeys() { keys = [] }

    /// The same moves in a shot of another length. A slow one is stretched; a short one keeps its length and goes where a text would go:
    /// with the opening, with the end, or to the same share of the shot.
    mutating func fitKeys(from old: Double, to new: Double) {
        guard old > 0, new > 0, !keys.isEmpty else { return }
        let factor = new / old
        var moves: [Range<Int>] = []
        var first = 0
        while first < keys.count {
            var end = first + 1
            if end < keys.count, keys[end].value != keys[first].value {
                // A step closer and back again is one gesture, with the time between.
                let back = keys.indices.first { $0 > end && keys[$0].value.isClose(to: keys[first].value) && keys[$0].time - keys[first].time <= old * 0.5 }
                // Otherwise a move ends where the picture stands still.
                if let back { end = back + 1 } else { while end < keys.count, keys[end].value != keys[end - 1].value { end += 1 } }
            }
            moves.append(first..<end)
            first = end
        }
        let edge = min(4, old * 0.3)
        var times = keys.map(\.time)
        for move in moves {
            let (start, end) = (keys[move.lowerBound].time, keys[move.upperBound - 1].time)
            for index in move {
                let time = keys[index].time
                times[index] = end - start > old * 0.5 ? time * factor : start <= edge ? time : old - end < edge ? time + new - old : start * factor + time - start
            }
        }
        // Too little room for all of them: everything moves closer together.
        let fits = zip(times, times.dropFirst()).allSatisfy { $0 < $1 } && times[0] >= 0 && times[times.count - 1] <= new + 0.01
        for index in keys.indices { keys[index].time = fits ? times[index] : keys[index].time * factor }
    }

    /// The same movement of another point
    func mapped(_ change: (FrameTransform) -> FrameTransform) -> TransformTrack {
        var track = self
        track.base = change(base)
        for index in track.keys.indices { track.keys[index].value = change(keys[index].value) }
        return track
    }

    mutating func shiftKeys(by seconds: Double) { for index in keys.indices { keys[index].time += seconds } }
}

extension KeyedDecodingContainer {
    /// Projects saved before keyframes existed stay readable.
    func decode(_ type: TransformTrack.Type, forKey key: Key) throws -> TransformTrack { try decodeIfPresent(type, forKey: key) ?? TransformTrack() }
}

/// Ready-made camera moves over the whole element.
enum CameraMove: String, CaseIterable, Sendable, Identifiable {
    case pushIn, pullOut, panLeft, panRight, tiltUp
    var id: String { rawValue }

    func track(from start: Double, to end: Double) -> TransformTrack {
        let (a, b): (FrameTransform, FrameTransform) = switch self {
        case .pushIn: (.identity, FrameTransform(scale: 1.18))
        case .pullOut: (FrameTransform(scale: 1.18), .identity)
        case .panLeft: (FrameTransform(x: -0.06, scale: 1.16), FrameTransform(x: 0.06, scale: 1.16))
        case .panRight: (FrameTransform(x: 0.06, scale: 1.16), FrameTransform(x: -0.06, scale: 1.16))
        case .tiltUp: (FrameTransform(y: -0.06, scale: 1.16), FrameTransform(y: 0.06, scale: 1.16))
        }
        var track = TransformTrack()
        track.setKey(a, at: start)
        track.setKey(b, at: max(end, start + TransformTrack.tolerance * 2))
        return track
    }
}
