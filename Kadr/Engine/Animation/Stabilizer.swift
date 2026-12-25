import Foundation

/// Small brightness picture for the motion analysis.
struct GrayFrame: Sendable {
    var width: Int
    var height: Int
    var pixels: [UInt8]

    /// Half the size, each pixel the mean of four.
    var half: GrayFrame {
        let (w, h) = (width / 2, height / 2)
        var result = [UInt8](repeating: 0, count: w * h)
        pixels.withUnsafeBufferPointer { source in
            result.withUnsafeMutableBufferPointer { target in
                for y in 0..<h {
                    for x in 0..<w {
                        let i = y * 2 * width + x * 2
                        let above = Int(source[i]) + Int(source[i + 1])
                        let below = Int(source[i + width]) + Int(source[i + width + 1])
                        target[y * w + x] = UInt8((above + below + 2) / 4)
                    }
                }
            }
        }
        return GrayFrame(width: w, height: h, pixels: result)
    }
}

/// Shift, turn and zoom around the middle of the frame. Lengths in frame heights, y down.
struct Similarity: Sendable, Equatable {
    var x = 0.0
    var y = 0.0
    /// Radians
    var angle = 0.0
    /// Natural logarithm of the scale
    var zoom = 0.0

    static let identity = Similarity()

    func apply(_ px: Double, _ py: Double) -> (x: Double, y: Double) {
        let (c, s) = (cos(angle) * exp(zoom), sin(angle) * exp(zoom))
        return (c * px - s * py + x, s * px + c * py + y)
    }

    /// Applies `self` first, then `next`.
    func then(_ next: Similarity) -> Similarity {
        let moved = next.apply(x, y)
        return Similarity(x: moved.x, y: moved.y, angle: angle + next.angle, zoom: zoom + next.zoom)
    }

    var inverse: Similarity {
        let turned = Similarity(angle: -angle, zoom: -zoom)
        let moved = turned.apply(-x, -y)
        return Similarity(x: moved.x, y: moved.y, angle: -angle, zoom: -zoom)
    }

    // Named, not operators: more meanings of * and + slow the type checker down everywhere.
    func scaled(_ k: Double) -> Similarity { Similarity(x: x * k, y: y * k, angle: angle * k, zoom: zoom * k) }
    func plus(_ other: Similarity) -> Similarity { Similarity(x: x + other.x, y: y + other.y, angle: angle + other.angle, zoom: zoom + other.zoom) }
}

/// Camera movement between two frames, from matching blocks. Things that move on their own are outvoted.
struct MotionEstimator {
    private var previous: [GrayFrame] = []

    /// Movement of the picture since the last frame; no movement for the first one or without texture.
    mutating func add(_ frame: GrayFrame) -> Similarity {
        let half = frame.half
        let levels = [frame, half, half.half]
        defer { previous = levels }
        guard previous.count == 3, previous[0].width == frame.width, previous[0].height == frame.height else { return .identity }
        return Self.motion(from: previous, to: levels)
    }

    private static let block = 32

    private static func motion(from old: [GrayFrame], to new: [GrayFrame]) -> Similarity {
        let (width, height) = (old[0].width, old[0].height)
        let columns = max(3, min(12, width / 36))
        let rows = max(3, min(12, height / 36))
        var points: [(x: Double, y: Double, dx: Double, dy: Double)] = []
        for row in 0..<rows {
            for column in 0..<columns {
                // Multiples of 4 stay whole pixels on every level.
                let x = (width - block) * column / (columns - 1) / 4 * 4
                let y = (height - block) * row / (rows - 1) / 4 * 4
                guard texture(old[1], x / 2, y / 2, block / 2) > 3.0, let shift = match(old, new, x, y) else { continue }
                points.append((Double(x + block / 2) - Double(width) / 2, Double(y + block / 2) - Double(height) / 2, shift.x, shift.y))
            }
        }
        guard points.count >= 6 else { return .identity }

        // Starts at the median shift, then drops blocks that disagree step by step.
        func median(_ values: [Double]) -> Double { values.sorted()[values.count / 2] }
        var (a, b, tx, ty) = (1.0, 0.0, median(points.map(\.dx)), median(points.map(\.dy)))
        var limit = Double(height) * 0.03
        for _ in 0..<8 {
            var (sw, sx, sy, su, sv, sxx, sxu, sxv) = (0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0)
            for p in points {
                let (u, v) = (p.x + p.dx, p.y + p.dy)
                let ex = a * p.x - b * p.y + tx - u
                let ey = b * p.x + a * p.y + ty - v
                let r = (ex * ex + ey * ey) / (limit * limit)
                guard r < 1 else { continue }
                let w = (1 - r) * (1 - r)
                sw += w; sx += w * p.x; sy += w * p.y; su += w * u; sv += w * v
                sxx += w * (p.x * p.x + p.y * p.y)
                sxu += w * (p.x * u + p.y * v)
                sxv += w * (p.x * v - p.y * u)
            }
            guard sw > 2.5 else { return .identity }
            let spread = sxx - (sx * sx + sy * sy) / sw
            guard spread > 1 else { return .identity }
            a = (sxu - (sx * su + sy * sv) / sw) / spread
            b = (sxv - (sx * sv - sy * su) / sw) / spread
            tx = (su - a * sx + b * sy) / sw
            ty = (sv - b * sx - a * sy) / sw
            limit = max(limit * 0.7, 1.5)
        }
        let zoom = log(max((a * a + b * b).squareRoot(), 1e-6))
        let angle = atan2(b, a)
        // No hand turns or zooms this much between two frames: a cut or a flash.
        guard abs(zoom) < 0.08, abs(angle) < 0.12 else { return .identity }
        return Similarity(x: tx / Double(height), y: ty / Double(height), angle: angle, zoom: zoom)
    }

    /// Mean difference between neighbours.
    private static func texture(_ frame: GrayFrame, _ x: Int, _ y: Int, _ size: Int) -> Double {
        var (sumX, sumY) = (0, 0)
        for row in y..<y + size - 1 {
            for column in x..<x + size - 1 {
                let i = row * frame.width + column
                sumX += abs(Int(frame.pixels[i]) - Int(frame.pixels[i + 1]))
                sumY += abs(Int(frame.pixels[i]) - Int(frame.pixels[i + frame.width]))
            }
        }
        // Both directions are needed: along an edge nothing can be measured.
        return Double(min(sumX, sumY)) / Double((size - 1) * (size - 1)) * 2
    }

    private static func match(_ old: [GrayFrame], _ new: [GrayFrame], _ x: Int, _ y: Int) -> (x: Double, y: Double)? {
        var (dx, dy) = (0, 0)
        for level in [2, 1, 0] {
            let size = block >> level
            let reach = level == 2 ? 6 : 1
            var best = Int.max
            var (bestX, bestY) = (dx, dy)
            for sy in dy - reach...dy + reach {
                for sx in dx - reach...dx + reach {
                    let cost = difference(old[level], new[level], x >> level, y >> level, sx, sy, size, best)
                    if cost < best { (best, bestX, bestY) = (cost, sx, sy) }
                }
            }
            guard best < Int.max else { return nil }
            (dx, dy) = level == 0 ? (bestX, bestY) : (bestX * 2, bestY * 2)
            if level == 0 {
                if best > size * size * 24 { return nil }
                func at(_ sx: Int, _ sy: Int) -> Double? {
                    let cost = difference(old[0], new[0], x, y, sx, sy, size, .max)
                    return cost == .max ? nil : Double(cost)
                }
                func fraction(_ low: Double?, _ high: Double?) -> Double {
                    guard let low, let high else { return 0 }
                    let middle = Double(best)
                    // Absolute differences form a V, not a parabola.
                    let slope = max(low, high) - middle
                    return slope > 0 ? min(max((low - high) / (2 * slope), -0.5), 0.5) : 0
                }
                return (Double(dx) + fraction(at(dx - 1, dy), at(dx + 1, dy)), Double(dy) + fraction(at(dx, dy - 1), at(dx, dy + 1)))
            }
        }
        return nil
    }

    /// Sum of absolute differences; `.max` outside of the frame or above the limit.
    private static func difference(_ old: GrayFrame, _ new: GrayFrame, _ x: Int, _ y: Int, _ dx: Int, _ dy: Int, _ size: Int, _ limit: Int) -> Int {
        guard x + dx >= 0, y + dy >= 0, x + dx + size <= new.width, y + dy + size <= new.height else { return .max }
        return old.pixels.withUnsafeBufferPointer { a in
            new.pixels.withUnsafeBufferPointer { b in
                var sum = 0
                for row in 0..<size {
                    let i = (y + row) * old.width + x
                    let j = (y + dy + row) * new.width + x + dx
                    for column in 0..<size { sum += abs(Int(a[i + column]) - Int(b[j + column])) }
                    if sum >= limit { return .max }
                }
                return sum
            }
        }
    }
}

/// Measured movement of the camera, frame by frame.
struct CameraMotion: Codable, Sendable, Equatable {
    var id = UUID()
    /// width / height of the encoded frame
    var aspect: Double
    /// Source seconds of every frame
    private(set) var times: [Double] = []
    private(set) var steps: [Similarity] = []

    init(aspect: Double) { self.aspect = aspect }

    var range: TimeSpan { TimeSpan(start: times.first ?? 0, end: times.last ?? 0) }

    mutating func append(_ time: Double, _ step: Similarity) {
        times.append(time)
        steps.append(step)
    }

    static func == (a: CameraMotion, b: CameraMotion) -> Bool { a.id == b.id }

    // One text instead of thousands of numbers keeps the project file small.
    private enum CodingKeys: CodingKey { case id, aspect, frames }

    func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(aspect, forKey: .aspect)
        var data = Data(capacity: times.count * 20)
        for (time, step) in zip(times, steps) {
            for value in [time, step.x, step.y, step.angle, step.zoom] {
                withUnsafeBytes(of: Float(value).bitPattern.littleEndian) { data.append(contentsOf: $0) }
            }
        }
        try container.encode(data, forKey: .frames)
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        aspect = try container.decode(Double.self, forKey: .aspect)
        let bytes = [UInt8](try container.decode(Data.self, forKey: .frames))
        func value(_ index: Int) -> Double {
            let i = index * 4
            return Double(Float(bitPattern: UInt32(bytes[i]) | UInt32(bytes[i + 1]) << 8 | UInt32(bytes[i + 2]) << 16 | UInt32(bytes[i + 3]) << 24))
        }
        for frame in 0..<bytes.count / 20 {
            let i = frame * 5
            append(value(i), Similarity(x: value(i + 1), y: value(i + 2), angle: value(i + 3), zoom: value(i + 4)))
        }
    }
}

struct Stabilization: Codable, Sendable, Equatable {
    var isOn = false
    /// 0...1
    var strength = 0.5
    var motion: CameraMotion?

    var isActive: Bool { isOn && motion != nil }
}

extension KeyedDecodingContainer {
    func decode(_ type: Stabilization.Type, forKey key: Key) throws -> Stabilization { try decodeIfPresent(type, forKey: key) ?? Stabilization() }
}

/// Corrections that turn the measured path into a calm one.
struct StabilizedPath: Sendable {
    static let largestZoom = 1.25
    let aspect: Double
    let times: [Double]
    /// Moves every frame to where a calm camera would have put it.
    let corrections: [Similarity]
    /// Constant enlargement that hides the moving borders
    let zoom: Double

    init(_ motion: CameraMotion, strength: Double) {
        aspect = motion.aspect
        times = motion.times
        let count = times.count
        guard count > 2 else {
            corrections = [Similarity](repeating: .identity, count: count)
            zoom = 1
            return
        }
        let step = max(motion.range.duration / Double(count - 1), 1e-3)
        let sigma = (0.12 + 0.9 * strength) / step
        let reach = max(1, Int((sigma * 3).rounded()))
        let weights = (0...reach).map { exp(-0.5 * pow(Double($0) / sigma, 2)) }

        var raw: [Similarity] = []
        for index in 0..<count {
            // Weighted straight line through the places the content has around this frame. In the middle of the shot
            // that is their mean; at both ends it keeps a pan going instead of pulling it back.
            var (s0, s1, s2) = (weights[0], 0.0, 0.0)
            var sum = Similarity.identity
            var moment = Similarity.identity
            var ahead = Similarity.identity
            var behind = Similarity.identity
            for distance in 1...reach {
                let (weight, offset) = (weights[distance], Double(distance))
                if index + distance < count {
                    ahead = ahead.then(motion.steps[index + distance])
                    sum = sum.plus(ahead.scaled(weight))
                    moment = moment.plus(ahead.scaled(weight * offset))
                    s0 += weight; s1 += weight * offset; s2 += weight * offset * offset
                }
                if index - distance >= 0 {
                    behind = behind.then(motion.steps[index - distance + 1].inverse)
                    sum = sum.plus(behind.scaled(weight))
                    moment = moment.plus(behind.scaled(-weight * offset))
                    s0 += weight; s1 -= weight * offset; s2 += weight * offset * offset
                }
            }
            let determinant = max(s0 * s2 - s1 * s1, 1e-12)
            raw.append(sum.scaled(s2 / determinant).plus(moment.scaled(-s1 / determinant)))
        }

        // Where a jolt needs more than the largest zoom, the correction eases off before and after it.
        let limit = Self.largestZoom
        let allowed = raw.map { correction -> Double in
            if Self.neededZoom(correction, motion.aspect) <= limit { return 1 }
            var (low, high) = (0.0, 1.0)
            for _ in 0..<12 {
                let middle = (low + high) / 2
                if Self.neededZoom(correction.scaled(middle), motion.aspect) <= limit { low = middle } else { high = middle }
            }
            return low
        }
        let radius = max(1, Int(0.4 / step))
        let lowest = (0..<count).map { index in allowed[max(0, index - radius)...min(count - 1, index + radius)].min() ?? 1 }
        var sums = [0.0]
        for value in lowest { sums.append(sums[sums.count - 1] + value) }
        let eased = raw.indices.map { index -> Similarity in
            // The same reach on both sides, so the mean never exceeds what the frame itself allows.
            let (first, last) = (max(0, index - radius), min(count - 1, index + radius))
            let mean = (sums[last + 1] - sums[first]) / Double(last - first + 1)
            return raw[index].scaled(min(mean, allowed[index]))
        }
        corrections = eased
        zoom = min(eased.map { Self.neededZoom($0, motion.aspect) }.max() ?? 1, limit)
    }

    /// Enlargement at which the corrected frame still covers the whole picture.
    static func neededZoom(_ correction: Similarity, _ aspect: Double) -> Double {
        let inverse = correction.inverse
        var (low, high) = (1.0, 4.0)
        func covers(_ zoom: Double) -> Bool {
            for (x, y) in [(-0.5, -0.5), (0.5, -0.5), (-0.5, 0.5), (0.5, 0.5)] {
                let point = inverse.apply(x * aspect / zoom, y / zoom)
                if abs(point.x) > aspect / 2 + 1e-9 || abs(point.y) > 0.5 + 1e-9 { return false }
            }
            return true
        }
        if covers(1) { return 1 }
        for _ in 0..<16 {
            let middle = (low + high) / 2
            if covers(middle) { high = middle } else { low = middle }
        }
        return high
    }

    /// Texture position without stabilization to the one with it, 0...1.
    func texture(at time: Double) -> Affine2D {
        guard let correction = correction(at: time) else { return .identity }
        let inverse = correction.inverse
        let (c, s) = (cos(inverse.angle) * exp(inverse.zoom), sin(inverse.angle) * exp(inverse.zoom))
        return Affine2D.translation(-0.5, -0.5)
            .then(.scale(aspect / zoom, 1 / zoom))
            .then(Affine2D(a: c, b: s, c: -s, d: c, tx: inverse.x, ty: inverse.y))
            .then(.scale(1 / aspect, 1))
            .then(.translation(0.5, 0.5))
    }

    /// The film shows the last frame that has started.
    private func correction(at time: Double) -> Similarity? {
        guard !times.isEmpty else { return nil }
        var (low, high) = (0, times.count)
        while low < high {
            let middle = (low + high) / 2
            if times[middle] <= time + 0.002 { low = middle + 1 } else { high = middle }
        }
        return corrections[max(0, low - 1)]
    }
}

/// Paths are asked for with every change of the project, but change only with the strength.
final class StabilizerCache: @unchecked Sendable {
    static let shared = StabilizerCache()
    private let lock = NSLock()
    private var paths: [String: StabilizedPath] = [:]

    func path(for settings: Stabilization) -> StabilizedPath? {
        guard settings.isOn, let motion = settings.motion else { return nil }
        let key = "\(motion.id)-\(settings.strength)"
        return lock.withLock {
            if let path = paths[key] { return path }
            if paths.count > 24 { paths.removeAll() }
            let path = StabilizedPath(motion, strength: settings.strength)
            paths[key] = path
            return path
        }
    }
}
