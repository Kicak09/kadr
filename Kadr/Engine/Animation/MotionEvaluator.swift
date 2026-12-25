import Foundation

/// Turns motion settings into camera scale, reframing and entry animations for one moment.
struct MotionEvaluator: Sendable {
    var settings: MotionSettings

    /// Camera scale of a segment.
    /// - Parameter local: seconds since the start of the segment
    func zoom(segmentIndex: Int, local: Double, duration: Double) -> Double {
        let amount = settings.zoomAmount - 1
        guard amount > 0, duration > 0 else { return 1 }
        switch settings.zoomMode {
        case .none:
            return 1
        case .punchIn:
            let every = max(1, settings.punchEvery)
            guard segmentIndex % every == every - 1 else { return 1 }
            return 1 + amount * settings.spring.solver.value(at: local)
        case .breathing:
            // Alternate the direction, so neighbouring pieces do not jump back.
            let progress = settings.curve.value(at: min(max(local / duration, 0), 1))
            return 1 + amount * (segmentIndex.isMultiple(of: 2) ? progress : 1 - progress)
        }
    }

    /// Subject position at a source time, interpolated between analysed keys.
    static func focus(in path: [ReframeKey], at time: Double) -> (x: Double, y: Double) {
        guard let first = path.first, let last = path.last else { return (0.5, 0.5) }
        if time <= first.time { return (first.x, first.y) }
        if time >= last.time { return (last.x, last.y) }
        var low = 0
        var high = path.count - 1
        while high - low > 1 {
            let middle = (low + high) / 2
            if path[middle].time <= time { low = middle } else { high = middle }
        }
        let a = path[low]
        let b = path[high]
        let t = CubicBezierCurve.easeInOut.value(at: (time - a.time) / max(b.time - a.time, 1e-9))
        return (a.x + (b.x - a.x) * t, a.y + (b.y - a.y) * t)
    }

    /// Entry and exit of an overlay: opacity 0...1 and scale around its centre.
    func overlayPresence(local: Double, duration: Double, springIn: Bool) -> (opacity: Double, scale: Double) {
        let fadeIn = CubicBezierCurve.easeOut.value(at: local / 0.35)
        let fadeOut = CubicBezierCurve.easeInOut.value(at: (duration - local) / 0.28)
        guard springIn else { return (min(fadeIn, fadeOut), 1) }
        let arrive = settings.spring.solver.value(at: local)
        let drift = 0.015 * min(max(local / max(duration, 0.01), 0), 1)
        return (min(fadeIn, fadeOut), 0.94 + 0.06 * arrive + drift)
    }
}
