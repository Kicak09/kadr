import Foundation

/// Turns touches into a stroke: calm width, a little less tremor, few points.
struct InkCapture {
    private(set) var points: [InkPoint] = []
    let pen: InkPen
    /// Width by height of the frame
    let ratio: Double
    private let began: Double
    private var width = 1.0

    /// - Parameter time: any clock in seconds
    init(pen: InkPen, ratio: Double, time: Double) { (self.pen, self.ratio, began) = (pen, ratio, time) }

    /// - Parameter force: 0...1 of a pencil; `nil` for a finger, whose speed counts instead
    mutating func add(x: Double, y: Double, time: Double, force: Double?) {
        let time = max(points.last?.time ?? 0, time - began)
        let step = points.last.map { InkCurve.distance($0, InkPoint(x: x, y: y, time: time), ratio) } ?? 0
        if let last = points.last, step < 0.0002, time - last.time < 0.05 { return }
        if pen == .pen {
            let wanted: Double
            if let force { wanted = 0.55 + 1.05 * max(0, force).squareRoot() } else if let last = points.last {
                wanted = 1.2 - 0.5 * min(1, step / max(time - last.time, 0.004) / 2.2)
            } else { wanted = 1 }
            // The hand does not change its pressure within a hundredth of a second.
            width += (wanted - width) * (points.isEmpty ? 1 : 0.35)
        }
        points.append(InkPoint(x: min(max(x, 0), 1), y: min(max(y, 0), 1), time: time, width: width))
    }

    func stroke(color: Int, width: Double, start: Double) -> InkStroke {
        InkStroke(pen: pen, color: color, width: width, start: start, points: InkCurve.simplified(InkCurve.calmed(points), ratio: ratio))
    }
}

/// The line through the points of a stroke, in pixels of any picture
struct InkCurve {
    struct Sample: Equatable {
        var x: Double
        var y: Double
        var radius: Double
        var time: Double
    }

    /// In shares of the shorter side
    static func distance(_ a: InkPoint, _ b: InkPoint, _ ratio: Double) -> Double {
        ratio >= 1 ? hypot((a.x - b.x) * ratio, a.y - b.y) : hypot(a.x - b.x, (a.y - b.y) / ratio)
    }

    /// Every point moves a little towards its neighbours; the ends stay.
    static func calmed(_ points: [InkPoint]) -> [InkPoint] {
        guard points.count > 2 else { return points }
        var result = points
        for index in 1..<points.count - 1 {
            result[index].x = (points[index - 1].x + points[index].x * 2 + points[index + 1].x) / 4
            result[index].y = (points[index - 1].y + points[index].y * 2 + points[index + 1].y) / 4
        }
        return result
    }

    /// Leaves out what the line through the others shows anyway: place, width and pace.
    static func simplified(_ points: [InkPoint], ratio: Double, tolerance: Double = 0.0005) -> [InkPoint] {
        guard points.count > 2 else { return points }
        var keeps = [Bool](repeating: false, count: points.count)
        (keeps[0], keeps[points.count - 1]) = (true, true)
        var open = [(0, points.count - 1)]
        while let (first, last) = open.popLast() {
            guard last > first + 1 else { continue }
            let (a, b) = (points[first], points[last])
            var worst = (error: 1.0, index: 0)
            let chord = distance(a, b, ratio)
            for index in first + 1..<last {
                let point = points[index]
                // Nearest place on the straight line between both ends
                let (dx, dy) = ratio >= 1 ? ((b.x - a.x) * ratio, b.y - a.y) : (b.x - a.x, (b.y - a.y) / ratio)
                let (px, py) = ratio >= 1 ? ((point.x - a.x) * ratio, point.y - a.y) : (point.x - a.x, (point.y - a.y) / ratio)
                let share = chord < 1e-9 ? 0 : min(max((px * dx + py * dy) / (chord * chord), 0), 1)
                let error = max(hypot(px - dx * share, py - dy * share) / tolerance, abs(a.width + (b.width - a.width) * share - point.width) / 0.1,
                                abs(a.time + (b.time - a.time) * share - point.time) / 0.035)
                if error > worst.error { worst = (error, index) }
            }
            guard worst.index > 0 else { continue }
            keeps[worst.index] = true
            open += [(first, worst.index), (worst.index, last)]
        }
        return points.indices.filter { keeps[$0] }.map { points[$0] }
    }

    /// - Parameter frame: where the frame in which it was written lies in the picture, in pixels
    /// - Parameter tapers: which ends run thin, when this is only a part of a stroke
    static func samples(of stroke: InkStroke, in frame: CGRect, tapers: (start: Bool, end: Bool) = (true, true)) -> [Sample] {
        let shorter = Double(min(frame.width, frame.height))
        let radius = stroke.width * stroke.pen.breadth * shorter / 2
        let points = stroke.points.map { (x: Double(frame.minX) + $0.x * Double(frame.width), y: Double(frame.minY) + $0.y * Double(frame.height), width: $0.width, time: $0.time) }
        guard let first = points.first else { return [] }
        var result = [Sample(x: first.x, y: first.y, radius: radius * first.width, time: first.time)]
        let step = min(max(radius * 0.6, 1.2), 8)
        for index in points.indices.dropLast() {
            let (b, c) = (points[index], points[index + 1])
            let (a, d) = (points[max(0, index - 1)], points[min(points.count - 1, index + 2)])
            let length = hypot(c.x - b.x, c.y - b.y)
            let count = max(1, Int((length / step).rounded(.up)))
            // Catmull-Rom with the square root of the distances: passes through every point and never loops between two close ones.
            func knot(_ p: (x: Double, y: Double, width: Double, time: Double), _ q: (x: Double, y: Double, width: Double, time: Double)) -> Double { hypot(q.x - p.x, q.y - p.y).squareRoot() }
            let (ab, bc, cd) = (knot(a, b), max(knot(b, c), 1e-6), knot(c, d))
            func tangent(_ value: (Double, Double, Double, Double)) -> (Double, Double) {
                let (a, b, c, d) = value
                let out = ab < 1e-6 ? c - b : (b - a) / ab * bc - (c - a) / (ab + bc) * bc + (c - b)
                let into = cd < 1e-6 ? c - b : (c - b) - (d - b) / (bc + cd) * bc + (d - c) / cd * bc
                return (out, into)
            }
            let (tx, ty) = (tangent((a.x, b.x, c.x, d.x)), tangent((a.y, b.y, c.y, d.y)))
            for number in 1...count {
                let t = Double(number) / Double(count)
                let (t2, t3) = (t * t, t * t * t)
                let (h0, h1, h2, h3) = (2 * t3 - 3 * t2 + 1, t3 - 2 * t2 + t, 3 * t2 - 2 * t3, t3 - t2)
                result.append(Sample(x: b.x * h0 + tx.0 * h1 + c.x * h2 + tx.1 * h3, y: b.y * h0 + ty.0 * h1 + c.y * h2 + ty.1 * h3,
                                     radius: radius * (b.width + (c.width - b.width) * t), time: b.time + (c.time - b.time) * t))
            }
        }
        if stroke.pen == .pen, tapers.start || tapers.end { taper(&result, radius, tapers) }
        return result
    }

    /// Ink runs thin where the pen comes and goes. A dot stays a dot.
    private static func taper(_ samples: inout [Sample], _ radius: Double, _ tapers: (start: Bool, end: Bool)) {
        var ways = [0.0]
        for index in samples.indices.dropFirst() { ways.append(ways[index - 1] + hypot(samples[index].x - samples[index - 1].x, samples[index].y - samples[index - 1].y)) }
        let whole = ways[ways.count - 1]
        let reach = min(radius * 5, whole * 0.35)
        guard reach > 0.01 else { return }
        let thinnest = 1 - 0.6 * min(1, whole / (radius * 10))
        for index in samples.indices {
            let share = min(1, min(tapers.start ? ways[index] : .infinity, tapers.end ? whole - ways[index] : .infinity) / reach)
            samples[index].radius *= thinnest + (1 - thinnest) * share * (2 - share)
        }
    }

    /// Closed shapes that together are the stroke, all turning the same way, to be filled in one go
    static func shapes(of samples: [Sample]) -> [[CGPoint]] {
        var shapes: [[CGPoint]] = []
        func circle(_ sample: Sample) {
            shapes.append((0..<16).map { CGPoint(x: sample.x + cos(Double($0) * .pi / 8) * sample.radius, y: sample.y + sin(Double($0) * .pi / 8) * sample.radius) })
        }
        guard let first = samples.first else { return [] }
        circle(first)
        for (from, to) in zip(samples, samples.dropFirst()) {
            let length = hypot(to.x - from.x, to.y - from.y)
            if length > 0.001 {
                let (nx, ny) = (-(to.y - from.y) / length, (to.x - from.x) / length)
                shapes.append([CGPoint(x: from.x - nx * from.radius, y: from.y - ny * from.radius), CGPoint(x: to.x - nx * to.radius, y: to.y - ny * to.radius),
                               CGPoint(x: to.x + nx * to.radius, y: to.y + ny * to.radius), CGPoint(x: from.x + nx * from.radius, y: from.y + ny * from.radius)])
            }
            circle(to)
        }
        return shapes
    }
}
