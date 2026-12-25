import Foundation

/// Closed-form damped harmonic oscillator that moves from 0 to 1.
/// Evaluated at any time without simulation steps, so preview and export always match.
struct SpringSolver: Codable, Sendable, Equatable {
    var mass: Double
    var stiffness: Double
    var damping: Double
    var initialVelocity: Double = 0

    init(mass: Double, stiffness: Double, damping: Double, initialVelocity: Double = 0) {
        self.mass = max(mass, 1e-6)
        self.stiffness = max(stiffness, 1e-6)
        self.damping = max(damping, 0)
        self.initialVelocity = initialVelocity
    }

    private var naturalFrequency: Double { (stiffness / mass).squareRoot() }
    var dampingRatio: Double { damping / (2 * (stiffness * mass).squareRoot()) }

    /// Displacement from the target is `x(t)` with x(0) = -1 and x'(0) = v0. Returns 1 + x(t).
    func value(at time: Double) -> Double {
        guard time > 0 else { return 0 }
        let w0 = naturalFrequency
        let zeta = dampingRatio
        let x0 = -1.0
        let v0 = initialVelocity
        if zeta < 1 - 1e-4 {
            let wd = w0 * (1 - zeta * zeta).squareRoot()
            let b = (v0 + zeta * w0 * x0) / wd
            return 1 + exp(-zeta * w0 * time) * (x0 * cos(wd * time) + b * sin(wd * time))
        }
        if zeta <= 1 + 1e-4 {
            // Critical branch: avoids the division by wd ~ 0 on both sides.
            return 1 + exp(-w0 * time) * (x0 + (v0 + w0 * x0) * time)
        }
        let root = (zeta * zeta - 1).squareRoot()
        let r1 = -w0 * (zeta - root)
        let r2 = -w0 * (zeta + root)
        let c2 = (v0 - r1 * x0) / (r2 - r1)
        let c1 = x0 - c2
        return 1 + c1 * exp(r1 * time) + c2 * exp(r2 * time)
    }

    func velocity(at time: Double) -> Double {
        let h = 1e-4
        return (value(at: time + h) - value(at: max(0, time - h))) / (time >= h ? 2 * h : time + h)
    }

    /// Time after which the motion stays within `tolerance` of the target.
    func settlingTime(tolerance: Double = 0.005) -> Double {
        let zeta = dampingRatio
        guard zeta > 0 else { return .infinity }
        let w0 = naturalFrequency
        let slowest = zeta <= 1 ? zeta * w0 : w0 * (zeta - (zeta * zeta - 1).squareRoot())
        return -log(tolerance) / slowest * (abs(zeta - 1) < 0.05 ? 1.4 : 1)
    }
}
