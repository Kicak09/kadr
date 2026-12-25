import Foundation

/// CSS-style timing curve from (0,0) to (1,1).
struct CubicBezierCurve: Codable, Sendable, Equatable {
    var x1: Double
    var y1: Double
    var x2: Double
    var y2: Double

    init(_ x1: Double, _ y1: Double, _ x2: Double, _ y2: Double) {
        // x must be monotonic, otherwise the curve is not a function of time.
        self.x1 = min(max(x1, 0), 1)
        self.y1 = y1
        self.x2 = min(max(x2, 0), 1)
        self.y2 = y2
    }

    static let cinematic = CubicBezierCurve(0.45, 0.05, 0.25, 1.0)
    static let easeInOut = CubicBezierCurve(0.42, 0, 0.58, 1)
    static let easeOut = CubicBezierCurve(0.16, 1, 0.3, 1)

    private static func sample(_ a: Double, _ b: Double, _ t: Double) -> Double {
        let c = 3 * a
        let d = 3 * (b - a) - c
        return ((1 - c - d) * t + d) * t * t + c * t
    }

    private static func slope(_ a: Double, _ b: Double, _ t: Double) -> Double {
        let c = 3 * a
        let d = 3 * (b - a) - c
        return (3 * (1 - c - d) * t + 2 * d) * t + c
    }

    private func parameter(forX x: Double) -> Double {
        var t = x
        for _ in 0..<8 {
            let error = Self.sample(x1, x2, t) - x
            if abs(error) < 1e-7 { return t }
            let derivative = Self.slope(x1, x2, t)
            if abs(derivative) < 1e-6 { break }
            let next = t - error / derivative
            guard next >= 0, next <= 1 else { break }
            t = next
        }
        // Newton stalled on a flat part: bisection always converges.
        var low = 0.0
        var high = 1.0
        t = x
        for _ in 0..<60 {
            let value = Self.sample(x1, x2, t)
            if abs(value - x) < 1e-7 { break }
            if value < x { low = t } else { high = t }
            t = (low + high) / 2
        }
        return t
    }

    func value(at x: Double) -> Double {
        if x <= 0 { return 0 }
        if x >= 1 { return 1 }
        return Self.sample(y1, y2, parameter(forX: x))
    }

    func velocity(at x: Double) -> Double {
        let h = 1e-3
        let a = max(0, x - h)
        let b = min(1, x + h)
        return (value(at: b) - value(at: a)) / (b - a)
    }
}
