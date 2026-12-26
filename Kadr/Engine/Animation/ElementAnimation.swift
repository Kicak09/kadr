import Foundation

/// How a shape, picture or insert appears. Leaving uses the same movements backwards.
enum ElementMove: String, Codable, CaseIterable, Sendable, Identifiable {
    case none, fade, soft, pop, grow, drop, slideLeft, slideRight, slideUp, spin
    /// The picture is uncovered as if somebody was drawing it.
    case drawRight, drawLeft, drawUp, drawAround
    var id: String { rawValue }
}

/// Movement while the element stands in the picture.
enum ElementLoop: String, Codable, CaseIterable, Sendable, Identifiable {
    case none, pulse, heartbeat, float, sway, wiggle, spin, blink
    /// Uncovered from left to right during its whole time: progress bar, route on a map
    case progress
    var id: String { rawValue }
}

struct ElementAnimation: Codable, Sendable, Equatable {
    var entrance = ElementMove.pop
    var loop = ElementLoop.none
    var exit = ElementMove.fade
    /// Seconds of the entrance and of the exit
    var length: Double = 0.5
    /// 1 = as designed
    var strength: Double = 1

    static let off = ElementAnimation(entrance: .none, loop: .none, exit: .none)

    /// - Parameter spring: spring of the recipe, for the soft entrance
    func pose(local: Double, duration: Double, spring: SpringSolver) -> ElementPose {
        // Short elements still show their resting state.
        let time = max(0.05, min(length, duration * 0.45))
        var pose = ElementPose()
        entrance.apply(progress: local / time, seconds: local, spring: spring, to: &pose)
        exit.apply(progress: (duration - local) / time, seconds: nil, spring: spring, to: &pose)
        loop.apply(local: local, duration: duration, strength: strength, to: &pose)
        return pose
    }
}

/// Difference to the resting place.
struct ElementPose: Sendable, Equatable {
    enum Reveal: UInt32, Sendable { case none, right, left, up, around }
    var opacity: Double = 1
    var scale: Double = 1
    /// Fractions of the canvas
    var x: Double = 0
    var y: Double = 0
    /// Degrees
    var rotation: Double = 0
    var reveal = Reveal.none
    /// Part of the picture that is already drawn
    var drawn: Double = 1
}

extension ElementMove {
    /// Bounces over the target and settles within one unit of time.
    private static let bounce = SpringSolver(mass: 1, stiffness: 110, damping: 13.4)

    /// - Parameter seconds: real time of an entrance; `nil` for an exit, which never bounces
    fileprivate func apply(progress: Double, seconds: Double?, spring: SpringSolver, to pose: inout ElementPose) {
        let p = min(max(progress, 0), 1)
        let eased = CubicBezierCurve.easeOut.value(at: p)
        // A slide starts from rest: no jump of a third of the picture in one frame.
        let away = 1 - CubicBezierCurve.cinematic.value(at: p)
        let fade = min(1, p / 0.4)
        switch self {
        case .none: break
        case .fade: pose.opacity *= eased
        case .soft:
            pose.opacity *= eased
            pose.scale *= seconds.map { 0.94 + 0.06 * spring.value(at: $0) } ?? (0.94 + 0.06 * eased)
        case .pop:
            pose.opacity *= min(1, p / 0.15)
            pose.scale *= seconds == nil ? eased : (progress >= 1.6 ? 1 : max(0, Self.bounce.value(at: progress)))
        case .grow:
            pose.opacity *= fade
            pose.scale *= eased
        case .drop:
            pose.opacity *= fade
            pose.y -= 0.28 * (seconds == nil ? away : (progress >= 1.6 ? 0 : 1 - Self.bounce.value(at: progress)))
        case .slideLeft:
            pose.opacity *= fade
            pose.x -= 0.3 * away
        case .slideRight:
            pose.opacity *= fade
            pose.x += 0.3 * away
        case .slideUp:
            pose.opacity *= fade
            pose.y += 0.24 * away
        case .spin:
            pose.opacity *= fade
            pose.scale *= eased
            pose.rotation -= 200 * (1 - eased)
        case .drawRight, .drawLeft, .drawUp, .drawAround:
            // Entrance and exit may both draw; the one in progress decides the direction.
            guard p < 1 else { return }
            pose.reveal = switch self {
            case .drawLeft: .left
            case .drawUp: .up
            case .drawAround: .around
            default: .right
            }
            pose.drawn = CubicBezierCurve.easeInOut.value(at: p)
        }
    }
}

extension ElementLoop {
    func apply(local: Double, duration: Double, strength: Double, to pose: inout ElementPose) {
        // The loop fades in, so it does not start with a jerk.
        let amount = strength * min(max(local / 0.5, 0), 1)
        let turn = local * 2 * .pi
        switch self {
        case .none: break
        case .progress:
            pose.reveal = .right
            pose.drawn = min(max(local / max(duration, 0.01), 0), 1)
        case .pulse: pose.scale *= 1 + 0.06 * amount * sin(turn * 0.8)
        case .heartbeat:
            let beat = local.truncatingRemainder(dividingBy: 1.1)
            pose.scale *= 1 + amount * (0.14 * exp(-pow((beat - 0.12) / 0.06, 2)) + 0.09 * exp(-pow((beat - 0.36) / 0.07, 2)))
        case .float: pose.y += 0.012 * amount * sin(turn * 0.4)
        case .sway: pose.rotation += 7 * amount * sin(turn * 0.45)
        case .wiggle:
            // Eight new positions per second look like an animated drawing.
            let step = (local * 8).rounded(.down)
            pose.rotation += 2.4 * amount * sin(step * 12.9)
            pose.x += 0.0022 * amount * sin(step * 7.3)
            pose.y += 0.0022 * amount * cos(step * 5.1)
        case .spin: pose.rotation += 60 * strength * local
        case .blink: pose.opacity *= 1 - min(1, amount) * (0.5 + 0.5 * tanh(6 * sin(turn * 0.9 - .pi / 2)))
        }
    }
}
