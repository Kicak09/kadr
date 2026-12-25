import Foundation

/// Where a followed object is on the canvas: centre and size, 0...1, y down.
struct TrackedPoint: Sendable, Equatable {
    var time: Double
    var x: Double
    var y: Double
    var size: Double
}

enum ObjectPath {
    /// Mean over neighbours: removes the jitter of the measured boxes without a delay.
    static func smoothed(_ points: [TrackedPoint], radius: Int = 2) -> [TrackedPoint] {
        points.indices.map { index in
            // The same number of neighbours on both sides keeps moving objects in place.
            let reach = min(radius, index, points.count - 1 - index)
            let near = points[index - reach...index + reach]
            var result = points[index]
            result.x = near.reduce(0) { $0 + $1.x } / Double(near.count)
            result.y = near.reduce(0) { $0 + $1.y } / Double(near.count)
            result.size = near.reduce(0) { $0 + $1.size } / Double(near.count)
            return result
        }
    }

    /// Only the points needed to stay within the tolerance, so the keyframes remain easy to edit.
    static func simplified(_ points: [TrackedPoint], tolerance: Double = 0.004) -> [TrackedPoint] {
        guard points.count > 2, let first = points.first, let last = points.last else { return points }
        var worst = (index: 0, error: 0.0)
        for index in 1..<points.count - 1 {
            let point = points[index]
            let t = (point.time - first.time) / max(last.time - first.time, 1e-9)
            let error = max(abs(first.x + (last.x - first.x) * t - point.x), abs(first.y + (last.y - first.y) * t - point.y),
                            abs(first.size + (last.size - first.size) * t - point.size) * 0.5)
            if error > worst.error { worst = (index, error) }
        }
        if worst.error <= tolerance { return [first, last] }
        return simplified(Array(points[...worst.index]), tolerance: tolerance).dropLast() + simplified(Array(points[worst.index...]), tolerance: tolerance)
    }

    /// Keyframes that keep an element at the same distance from the object as at `anchor`.
    /// - Parameters:
    ///   - points: film time
    ///   - start: film time of the element
    static func track(following points: [TrackedPoint], anchor: Double, base: FrameTransform, start: Double, followsSize: Bool) -> TransformTrack {
        guard let origin = points.min(by: { abs($0.time - anchor) < abs($1.time - anchor) }) else { return TransformTrack(base: base) }
        var track = TransformTrack(base: base)
        track.isLinear = true
        for point in simplified(points) {
            var value = base
            value.x += point.x - origin.x
            value.y += point.y - origin.y
            if followsSize { value.scale = min(max(base.scale * point.size / max(origin.size, 1e-4), 0.1), 4) }
            track.setKey(value, at: point.time - start)
        }
        return track
    }
}
